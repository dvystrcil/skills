#!/usr/bin/env python3
"""Pins the accessible-ui skill's contract.

2026-12-26: theme-guide's built-in success and error colors were found to be
nearly identical under a deuteranopia simulation (theme-guide#14), and no skill
in this repo mentioned color blindness. These are properties of the
instructions, not of code, so they are text checks.
"""

import re
import unittest
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parent.parent
SKILL = REPO / "claude" / "accessible-ui" / "SKILL.md"


class AccessibleUiSkill(unittest.TestCase):
    def setUp(self):
        self.assertTrue(SKILL.is_file(), f"{SKILL} is missing")
        _, front, self.body = SKILL.read_text().split("---", 2)
        self.description = yaml.safe_load(front)["description"].lower()

    def test_description_names_the_work_that_should_trigger_it(self):
        for word in ("ui", "chart", "dashboard", "theme", "status color", "private"):
            self.assertRegex(self.description, rf"\b{word}")

    def test_color_is_never_the_only_signal(self):
        self.assertIn("Color is never the only signal", self.body)
        for cue in ("icon", "label", "shape"):
            self.assertIn(cue, self.body)

    def test_contrast_minimums(self):
        self.assertIn("4.5:1", self.body)
        self.assertIn("3:1", self.body)

    def test_asks_for_a_grayscale_check_before_the_pr(self):
        self.assertRegex(self.body, r"(?i)grayscale")

    def test_theme_guide_is_the_source_and_no_colors_are_copied(self):
        self.assertIn("https://github.com/dvystrcil/theme-guide", self.body)
        # A palette copied here would drift from theme-guide.
        self.assertEqual(re.findall(r"#[0-9a-fA-F]{6}\b", self.body), [])

    def test_installs_on_the_work_workstation(self):
        self.assertIn("accessible-ui", (REPO / "portable-skills.txt").read_text().splitlines())


if __name__ == "__main__":
    unittest.main()
