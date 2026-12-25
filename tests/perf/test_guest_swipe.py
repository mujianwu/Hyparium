# SPDX-License-Identifier: GPL-2.0-or-later
"""Negative and ordering cases for the Android test guest screen cycle."""

import unittest

from guest_swipe import commands


class GuestSwipe(unittest.TestCase):
    def test_guards(self):
        guard = """echo 'CredentialType: NONE deviceLocked=0 NotificationShade orientation=1'
echo 'mWakefulness=Awake showing=true' || exit 71
"""
        for item in ("NONE", "deviceLocked=0", "NotificationShade", "orientation=1", "showing=true"):
            with self.assertRaises(ValueError):
                commands(guard.replace(item, ""), "true\n")
        menu = commands(guard, "true\n")
        self.assertEqual(menu["cycle"].count(guard), 2)
        self.assertNotIn("swipe", menu["cycle"])
        self.assertIn("Asleep", menu["wakeonly"])
        for name in ("swipe", "longswipe"):
            self.assertTrue(menu[name].startswith(guard))
            self.assertEqual(menu[name].count("input "), 1)
            self.assertNotIn("keyevent", menu[name])


if __name__ == "__main__":
    unittest.main()
