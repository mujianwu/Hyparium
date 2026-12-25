# SPDX-License-Identifier: GPL-2.0-or-later
"""Verify the isolated command adapter is bounded and installed as built."""

import argparse
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="isolated LiveRuntime Swift source")
    args = parser.parse_args()
    adapter = Path(__file__).with_name("TransitionCommands.swift.inc").read_text()
    source = args.source.read_text()
    if source.count(adapter) != 1:
        raise ValueError("expected exactly one matching adapter")
    before, after = source.split(adapter)
    if not all(
        marker in before
        for marker in ("#if DEBUG", "let deadline =", "self.runMark == mark", "op.utf8.count <= 16")
    ) or not after.lstrip().startswith("guard let cmd = commands[op]"):
        raise ValueError("missing isolated request guards")
    if adapter.count("runtimeShell(") != 1 or 'runtimeShell("read u rest < /proc/uptime;' not in adapter:
        raise ValueError("unexpected guest operation")
    if "0..<24" not in adapter or "UIApplication.shared.applicationState == .active" not in adapter:
        raise ValueError("missing calibration bounds or foreground guard")


if __name__ == "__main__":
    main()
