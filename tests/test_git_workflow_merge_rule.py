"""git-workflow rule 7: when an agent may merge its own PR.

The rule used to be a flat "never". On 2026-12-27 a session merged five PRs
after the user answered a numbered to-do list with "do 2 and 3"; one of the
five was created after that message. These checks pin the wording that decides
that case. They cannot prove a model follows it.
"""
import pathlib
import re
import unittest

SKILL = pathlib.Path(__file__).resolve().parents[1] / "claude/git-workflow/SKILL.md"


def rule_7(text):
    found = re.findall(r"^7\. .*?(?=^8\. )", text, re.M | re.S)
    assert len(found) == 1, f"expected one rule 7, found {len(found)}"
    return " ".join(found[0].split())


class TestMergeRule(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = SKILL.read_text()
        cls.rule = rule_7(cls.text)

    def test_default_is_still_never(self):
        self.assertIn("**Never merge your own PR unless the user explicitly tells you to.**", self.rule)

    def test_what_counts_as_permission(self):
        self.assertIn('names the PR or says "merge"', self.rule)

    def test_list_reference_is_not_permission(self):
        self.assertIn('"do 2 and 3"', self.rule)
        self.assertIn("is not permission", self.rule)

    def test_later_prs_are_never_covered(self):
        self.assertIn("never covers a PR created after it", self.rule)

    def test_description_agrees_with_the_rule(self):
        description = re.search(r"^description: .*$", self.text, re.M).group(0)
        self.assertIn("never merge your own PR unless the user explicitly tells you to", description)


if __name__ == "__main__":
    unittest.main()
