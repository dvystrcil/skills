#!/usr/bin/env python3
"""printed-part sends you to Print Preflight's own repository, not to vt350's old copy (fc-print-preflight#16)."""
import re
import unittest
from pathlib import Path

SKILL = (Path(__file__).resolve().parents[1] / "claude/printed-part/SKILL.md").read_text()
MODULES = "floating|meshcheck|printchamfer|printnote|teardrop|builtin_support|paramdoc|printcheck|partchain"


class PrintedPartPrintPreflight(unittest.TestCase):
    def test_no_print_preflight_file_is_named_under_platform(self):
        self.assertEqual([], re.findall(rf"platform/(?:freecad|chain)/(?:{MODULES})\.\w+", SKILL))

    def test_it_says_how_a_script_imports_the_package(self):
        self.assertIn('os.environ.get("PRINT_PREFLIGHT"', SKILL)
        self.assertIn("from print_preflight.chain import paramdoc as pd", SKILL)


if __name__ == "__main__":
    unittest.main()
