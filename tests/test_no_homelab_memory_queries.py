"""No skill may query the retired homelab_memory table.

homelab#415: the custom memory system was decommissioned, and its table
(public.homelab_memory in the homelab_memory database on owui-postgres) is
due to be dropped. The homelab-memory-pg skill was the last thing in this
repo that wrote to it; the cluster mcp-server exposed it as a tool, so a
model could still write rows into a store nothing reads. This test keeps a
new skill script from bringing that back.

Prose may still mention the name (history, provenance). Only SQL that names
the table counts: INSERT INTO / UPDATE / DELETE FROM / FROM / JOIN.

Run: python3 -m unittest tests.test_no_homelab_memory_queries
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
SQL = re.compile(
    r"\b(INSERT\s+INTO|UPDATE|DELETE\s+FROM|FROM|JOIN)\s+(public\.)?homelab_memory\b",
    re.IGNORECASE,
)
SKIP_DIRS = {".git", "__pycache__", "node_modules"}


def offenders(root=ROOT):
    hits = []
    for path in sorted(root.rglob("*")):
        if not path.is_file() or SKIP_DIRS & set(path.parts):
            continue
        if path.suffix == ".md" or path.name == pathlib.Path(__file__).name:
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        for n, line in enumerate(text.splitlines(), 1):
            if SQL.search(line):
                hits.append(f"{path.relative_to(root)}:{n}: {line.strip()}")
    return hits


class NoHomelabMemoryQueries(unittest.TestCase):
    def test_no_skill_queries_the_retired_table(self):
        self.assertEqual(offenders(), [])

    def test_detector_flags_sql_and_ignores_prose(self):
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            p = pathlib.Path(d)
            (p / "a.sh").write_text(
                "# homelab_memory was retired\n"
                "psql -c 'INSERT INTO homelab_memory (name) VALUES (1)'\n"
            )
            (p / "b.md").write_text("SELECT * FROM homelab_memory\n")
            self.assertEqual(len(offenders(p)), 1)
            self.assertIn("a.sh:2:", offenders(p)[0])


if __name__ == "__main__":
    unittest.main()
