# SPDX-License-Identifier: GPL-2.0-or-later
"""Build one bounded screen cycle for a foreground, swipe-only Android test guest."""

import subprocess


def commands(guard, home):
    """Use the same verified keyguard before sleeping and after waking."""
    for condition in ("CredentialType: NONE", "deviceLocked=0", "NotificationShade", "orientation=1",
                      "mWakefulness=Awake", "showing=true", "exit 71"):
        if condition not in guard:
            raise ValueError("missing swipe-only precondition")
    result = {
        "cycle": guard + """input keyevent KEYCODE_SLEEP || exit 73
sleep 3
input keyevent KEYCODE_WAKEUP || exit 74
sleep 4
""" + guard + "echo AWAKE",
        "wakeonly": guard.replace("mWakefulness=Awake", "mWakefulness=Asleep")
        + "input keyevent KEYCODE_WAKEUP || exit 74\nsleep 4\n" + guard + "echo AWAKE",
    }
    for name, y0, y1, duration in (("swipe", 846, 124, 425), ("longswipe", 894, 96, 600)):
        result[name] = (
            guard
            + f"input touchscreen swipe 694 {y0} 694 {y1} {duration} || exit 72\nsleep 5\n"
            + home
            + "echo HOME"
        )
    for script in result.values():
        if len(script.encode()) >= 4000:
            raise ValueError("command too large")
        subprocess.run(["/bin/sh", "-n"], input=script, text=True, check=True)
    return result
