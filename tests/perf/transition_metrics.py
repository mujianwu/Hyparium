# SPDX-License-Identifier: GPL-2.0-or-later
"""Reduce numeric device events. All input clocks and offsets are in nanoseconds."""

from collections import defaultdict
from statistics import median
from struct import iter_unpack, unpack_from

MS = 1_000_000


def decode(data):
    if len(data) < 8 or (len(data) - 8) % 48:
        raise ValueError("missing or truncated capture")
    if unpack_from("<Q", data)[0]:
        raise ValueError("trace overflow")
    return list(iter_unpack("<6Q", data[8:]))


def bracket(readings):
    """Bound host minus guest. /proc/uptime rounds down to a centisecond."""
    if not readings or any(end < begin for begin, _, end in readings):
        raise ValueError("invalid calibration")
    low = max(begin - uptime - 10 * MS for begin, uptime, _ in readings)
    high = min(end - uptime for _, uptime, end in readings)
    if low > high:
        raise ValueError("non-overlapping clock bounds")
    return low, high


def millis(ns):
    return round(ns / MS, 3)


def gaps(stamps):
    return _gap_counts([b - a for a, b in zip(stamps, stamps[1:])])


def _gap_counts(lengths):
    if any(delta <= 0 for delta in lengths):
        raise ValueError("invalid display order")
    return {
        "intervals": len(lengths),
        "ge33": sum(dt >= 33_300_000 for dt in lengths),
        "ge50": sum(dt >= 50 * MS for dt in lengths),
        "max_ms": millis(max(lengths, default=0)),
    }


def paired_changes(records, keys, order):
    """Compare consecutive opposite policies. Keep missing measures in their original pair."""
    if not records or len(records) % 2 or [r["policy"] for r in records] != list(order):
        raise ValueError("incomplete or reordered trial")
    differences = []
    for index in range(0, len(records), 2):
        pair = {r["policy"]: r for r in records[index:index + 2]}
        if set(pair) != {"direct", "spacing"}:
            raise ValueError("unbalanced pair")
        direct, spacing = pair["direct"], pair["spacing"]
        if direct["op"] != spacing["op"] or direct["op"] != records[0]["op"]:
            raise ValueError("mixed directions")
        differences.append({
            key: round(spacing[key] - direct[key], 3)
            for key in keys if direct.get(key) is not None and spacing.get(key) is not None
        })
    return {
        "deltas_ms": differences,
        "median_delta_ms": {
            key: round(median(row[key] for row in differences), 3)
            for key in keys if all(key in row for row in differences)
        },
    }


def adjacent_gaps(ids, times, flags):
    """Supplement full-window scores. Never bridge a missing presentation or unknown change."""
    pairs = []
    motion = []
    previous = changed = None
    for frame in ids:
        stamp = times.get(frame)
        if stamp is None:
            previous = changed = None
            continue
        if previous is not None:
            pairs.append(stamp - previous)
        previous = stamp
        if flags.get(frame) not in (0, 1):
            changed = None
        elif flags[frame]:
            if changed is not None:
                motion.append(stamp - changed)
            changed = stamp

    return {
        "possible": max(0, len(ids) - 1),
        "display": _gap_counts(pairs),
        "motion": _gap_counts(motion),
    }


def presentation(events, command, end, *, include_adjacent=False):
    """Describe both displayed content and observed motion, without bridging a missing timestamp."""
    sent, shown, flags, callbacks = {}, {}, {}, {}
    for kind, stamp, frame, value, _, _ in events:
        target = {1: sent, 2: shown, 3: flags}.get(kind)
        if target is None:
            continue
        if frame in target:
            raise ValueError("repeated generation")
        target[frame] = (stamp, value) if kind == 1 else value
        if kind == 3:
            callbacks[frame] = stamp
            # The recorder can retain its last comparison across windows.
            # Establish a local baseline even when the pre-roll was quiet.
            if len(callbacks) == 1:
                flags[frame] = 2
    ids = sorted(k for k, (_, arrival) in sent.items() if command <= arrival < end)
    if any(sent[k][1] > sent[k][0] for k in ids):
        raise ValueError("submission before arrival")
    valid = [k for k in ids if shown.get(k, 0) >= sent[k][0]]
    completed = [k for k in ids if callbacks.get(k, 0) >= sent[k][0]]
    changes = [k for k in valid if flags.get(k) == 1]
    # Ignore isolated clock/caret changes when locating the burst edges.
    # Keep every interior pause, however long. Report isolated changes separately.
    dense = set()
    for a, b in zip(changes, changes[1:]):
        if shown[b] - shown[a] <= 180 * MS:
            dense.update((a, b))
    latency = [shown[k] - sent[k][1] for k in valid]

    def stage(values):
        return millis(median(values)) if values else None

    result = {
        "submitted": len(ids),
        "shown": len(valid),
        "completed": len(completed),
        "arrival_to_submit_ms": stage([sent[k][0] - sent[k][1] for k in ids]),
        "submit_to_callback_ms": stage([callbacks[k] - sent[k][0] for k in completed]),
        "submit_to_display_ms": stage([shown[k] - sent[k][0] for k in valid]),
        "compared": sum(flags.get(k) in (0, 1) for k in valid),
        "changed": len(changes),
        "first_change_ms": millis(shown[changes[0]] - command) if changes else None,
        "first_shown_ms": millis(shown[valid[0]] - command) if valid else None,
        "age_ms": stage(latency),
    }
    if dense:
        first, last = min(dense), max(dense)
        active = [k for k in ids if first <= k <= last]
        if include_adjacent:
            result["adjacent"] = adjacent_gaps(active, {k: shown[k] for k in valid}, flags)
        result.update(
            onset_ms=millis(shown[first] - command),
            duration_ms=millis(shown[last] - shown[first]),
            skipped_generations=last - first + 1 - len(active),
        )
        if len(valid) == len(ids):
            result["display"] = gaps([shown[k] for k in active])
            if all(flags.get(k) in (0, 1) for k in active):
                result["motion"] = gaps([shown[k] for k in active if flags[k]])
    return result


def carrier_intervals(events):
    """Bracket CPU increments. Unobserved time is unknown, including long polling gaps."""
    previous = {}
    for kind, stamp, cpu, elapsed, state, word in events:
        if kind != 4:
            continue
        if cpu in previous:
            start, then, prior, wait = previous[cpu]
            duration, work = stamp - start, elapsed - then
            if duration <= 0 or work < 0:
                raise ValueError("nonmonotonic carrier sample")
            if duration <= 6 * MS:
                # TH_STATE_RUNNING includes both running and runnable. Require
                # both endpoints and no intervening marked host wait.
                stable = prior == state == 1 and wait == word and (word & 255) == 0
                yield cpu, start, stamp, work, stable, wait == word and (word & 255) != 0
        previous[cpu] = stamp, elapsed, state, word


def overlap_cpu(events, running, shift):
    """Use only intervals wholly inside a same-carrier guest execution slice.

    Keep uncapped counters to reveal accounting granularity. The low-CPU
    classification is evidence at sample resolution, not a scheduler trace.
    """
    per_cpu = defaultdict(list)
    total = covered = cpu_ns = low = longest = marked = 0
    for cpu, start, stop in running:
        if stop <= start:
            raise ValueError("empty running slice")
        total += stop - start
        per_cpu[cpu].append((start + shift, stop + shift))
    streak = {}
    for cpu, start, stop, work, stable, waiting in carrier_intervals(events):
        if not any(a <= start and stop <= b for a, b in per_cpu[cpu]):
            continue
        duration = stop - start
        covered += duration
        cpu_ns += work
        if waiting:
            marked += duration
        if stable and work * 10 < duration:
            low += duration
            prior, since = streak.get(cpu, (None, None))
            since = since if prior == start else start
            streak[cpu] = stop, since
            longest = max(longest, stop - since)
    return {
        "guest_ms": millis(total),
        "covered_ms": millis(covered),
        "cpu_ms": millis(cpu_ns),
        "marked_wait_ms": millis(marked),
        "runnable_low_cpu_ms": millis(low),
        "longest_ms": millis(longest),
    }


def fit_idle_clock(samples, switches, bounds, step=100_000):
    """Cross-check bracket against matching idle tasks and carrier idle waits.

    Use the intersection of the guest and host windows for every candidate.
    Estimate independently on odd/even CPUs to expose ambiguous fits.
    """
    from bisect import bisect_right

    changes = defaultdict(list)
    states = defaultdict(list)
    for item in switches:
        if item["prev"] == -1:
            continue
        cpu = item["cpu"]
        changes[cpu].append(item["ns"])
        states[cpu].append(item["next"] == 0)
    lo, hi = bounds
    if hi < lo or hi - lo > 200 * MS:
        raise ValueError("invalid clock bounds")
    groups = [[], []]
    for kind, stamp, cpu, _, state, wait in samples:
        if kind != 4 or state not in (1, 3):
            continue
        times = changes[cpu]
        if times and times[0] <= stamp - hi and stamp - lo < times[-1]:
            groups[cpu % 2].append((stamp, times, states[cpu], state == 3 and wait & 255 == 1))
    if not all(groups):
        raise ValueError("no common clock window")
    offsets = sorted(set(range(lo, hi, step)) | {hi})
    scores = [
        [
            sum(states[bisect_right(times, stamp - offset) - 1] == idle for stamp, times, states, idle in group)
            for offset in offsets
        ]
        for group in groups
    ]
    overall = [a + b for a, b in zip(*scores)]
    fits = [offsets[row.index(max(row))] for row in [*scores, overall]]
    count = sum(map(len, groups))
    return {
        "shift": fits[-1],
        "even_odd_delta_ms": millis(abs(fits[0] - fits[1])),
        "peak_pct": round(100 * max(overall) / count, 2),
        "worst_pct": round(100 * min(overall) / count, 2),
        "width_ms": millis(hi - lo),
        "observations": count,
    }
