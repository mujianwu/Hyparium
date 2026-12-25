# SPDX-License-Identifier: GPL-2.0-or-later
"""Synthetic tests for transition timing and host attribution."""

import unittest
from struct import pack

from transition_metrics import (
    MS, adjacent_gaps, bracket, decode, fit_idle_clock, gaps, overlap_cpu, paired_changes, presentation,
)


class Metrics(unittest.TestCase):
    def test_balanced_order(self):
        order = ["direct", "spacing", "spacing", "direct"]
        rows = [dict(op="start", policy=p, delay=v) for p, v in zip(order, [15, 10, 9, 8])]
        rows[1]["late"] = 100
        rows[0]["late"] = 0
        result = paired_changes(rows, ["delay", "late"], order)
        self.assertEqual(result["deltas_ms"], [{"delay": -5, "late": 100}, {"delay": 1}])
        self.assertEqual(result["median_delta_ms"], {"delay": -2})
        for group in [rows[:-1], rows[::-1][1:] + rows[:1], [*rows[:-1], dict(rows[-1], op="return")]]:
            with self.assertRaises(ValueError):
                paired_changes(group, ["delay"], order)
        with self.assertRaises(ValueError):
            paired_changes(rows[1:3], ["delay"], order[1:3])

    def test_clock(self):
        self.assertEqual(bracket([(20 * MS, 0, 21 * MS), (40 * MS, 10 * MS, 42 * MS)]), (20 * MS, 21 * MS))
        with self.assertRaises(ValueError):
            bracket([(0, 0, 1), (20 * MS, 0, 21 * MS)])

    def test_bounds(self):
        self.assertEqual(decode(bytes(56)), [(0,) * 6])
        for data in (bytes(3), bytes(10), pack("<Q", 1)):
            with self.assertRaises(ValueError):
                decode(data)
        self.assertEqual(gaps([0, 33_300_000, 83_300_000])["ge33"], 2)
        self.assertEqual(gaps([0, 33_300_000, 83_300_000])["ge50"], 1)

    def test_stationary_and_missing(self):
        events = []
        for frame, stamp in enumerate((20, 500, 517, 740, 757, 1800)):
            events.extend(
                [
                    (1, stamp * MS, frame, (stamp - 1) * MS, 0, 0),
                    (2, 0, frame, (stamp + 4) * MS, 0, 0),
                    (3, 0, frame, int(frame != 0), 0, 0),
                ]
            )
        result = presentation(events, 0, 2000 * MS)
        self.assertEqual(result["first_change_ms"], 504)
        self.assertEqual(result["display"]["max_ms"], 223)
        self.assertEqual(result["motion"]["intervals"], 3)
        del events[7]
        self.assertNotIn("display", presentation(events, 0, 2000 * MS))
        partial = presentation(events, 0, 2000 * MS, include_adjacent=True)
        self.assertNotIn("display", partial)
        self.assertEqual(partial["adjacent"]["display"]["max_ms"], 17)

    def test_partial_never_bridges_loss(self):
        times = {0: 0, 1: 10 * MS, 3: 500 * MS, 4: 516 * MS, 5: 532 * MS}
        flags = {i: 1 for i in times}
        flags[4] = 2
        result = adjacent_gaps(range(6), times, flags)
        self.assertEqual(result["possible"], 5)
        self.assertEqual(result["display"]["intervals"], 3)
        self.assertEqual(result["motion"]["intervals"], 1)
        self.assertEqual(result["motion"]["max_ms"], 10)
        self.assertEqual(result["display"]["max_ms"], 16)

    def test_idle_mapping(self):
        switches = [
            {"prev": 1, "cpu": cpu, "ns": t * MS, "next": int(t == 10)}
            for t in (0, 10, 20)
            for cpu in (0, 1)
        ]
        samples = [
            (4, (t + 5) * MS, cpu, 0, 3 if t < 10 else 1, int(t < 10))
            for cpu in (0, 1)
            for t in range(5, 15)
        ]
        result = fit_idle_clock(samples, switches, (MS, 9 * MS), MS)
        self.assertEqual(result["shift"], 5 * MS)
        self.assertEqual(result["peak_pct"], 100)
        self.assertEqual(result["even_odd_delta_ms"], 0)

    def test_callback_and_display_are_independent(self):
        events = [
            (1, 10 * MS, 1, 8 * MS, 0, 0),
            (3, 20 * MS, 1, 1, 0, 0),
            (2, 21 * MS, 1, 18 * MS, 0, 0),
            (1, 30 * MS, 2, 24 * MS, 0, 0),
            (3, 32 * MS, 2, 1, 0, 0),
            (2, 35 * MS, 2, 0, 0, 0),
        ]
        result = presentation(events, 0, 40 * MS)
        self.assertEqual(result["completed"], 2)
        self.assertEqual(result["shown"], 1)
        self.assertEqual(result["arrival_to_submit_ms"], 4)
        self.assertEqual(result["submit_to_callback_ms"], 6)
        self.assertEqual(result["submit_to_display_ms"], 8)
        self.assertEqual(result["age_ms"], 10)
        self.assertIsNone(result["first_change_ms"])
        self.assertIsNone(presentation(events, 40 * MS, 45 * MS)["submit_to_callback_ms"])
        with self.assertRaises(ValueError):
            presentation([(1, 0, 1, MS, 0, 0)], 0, 2 * MS)

    def test_migration_and_wait(self):
        events = [(4, t * MS, 1, 0, 1, word) for t, word in [(0, 0), (2, 0), (4, 0), (6, 257), (8, 257)]]
        result = overlap_cpu(events, [(0, 0, 10 * MS), (1, 0, 8 * MS)], 0)
        self.assertEqual(result["covered_ms"], 8)
        self.assertEqual(result["longest_ms"], 4)
        self.assertEqual(result["marked_wait_ms"], 2)
        self.assertEqual(overlap_cpu(events, [(1, 1, 2 * MS)], 0)["covered_ms"], 0)


if __name__ == "__main__":
    unittest.main()
