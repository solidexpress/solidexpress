#!/usr/bin/env python3
"""Unit tests for walk CI job-summary helper (no Godot)."""
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

from walk import ci_failure_summary as cis  # noqa: E402

PNG_1X1 = (
    b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01"
    b"\x08\x02\x00\x00\x00\x90wS\xde\x00\x00\x00\x0cIDATx\x9cc\xf8\x0f\x00"
    b"\x00\x01\x01\x00\x05\x18\xd8N\x00\x00\x00\x00IEND\xaeB`\x82"
)


class CiFailureSummary(unittest.TestCase):
    def _shot(self, root: Path, name: str = "1-N17-leftover-esc") -> Path:
        dest = root / name
        dest.mkdir()
        (dest / "before.png").write_bytes(PNG_1X1)
        (dest / "after.png").write_bytes(PNG_1X1)
        (dest / "meta.json").write_text(
            '{"walk": 1, "row": "N17", "short": "leftover-esc",'
            ' "source": "test", "verdict": "FAIL",'
            ' "expected": "Third Esc clears selection.",'
            ' "happened": "Status still Selected body.",'
            ' "cause": "Esc ladder leftover."}\n',
            encoding="utf-8",
        )
        (dest / "README.md").write_text(
            "# 1 N17 leftover-esc\n\n## Expected\n\nfrom readme\n\n"
            "## What happened\n\nhappened readme\n",
            encoding="utf-8",
        )
        return dest

    def test_summary_has_fail(self) -> None:
        self.assertTrue(cis._summary_has_fail("76 rows  FAIL 2  PASS 74  wall 12s"))
        self.assertTrue(cis._summary_has_fail("23 rows FAIL 10 PASS 13"))
        self.assertFalse(cis._summary_has_fail("76 rows  PASS 76  wall 12s"))
        self.assertFalse(cis._summary_has_fail("missing"))

    def test_confirm_rc_and_summary(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            confirm = Path(tmp)
            (confirm / "walk1.rc").write_text("1\n")
            (confirm / "kernel.rc").write_text("0\n")
            walk1 = confirm / "walk1"
            walk1.mkdir()
            (walk1 / "SUMMARY.txt").write_text(
                "76 rows  FAIL 2  PASS 74  wall 12.0s\nN17 FAIL: leftover\n"
            )
            fails = cis._confirm_failures(confirm)
            self.assertTrue(any(x.startswith("walk1.rc=") for x in fails))
            self.assertTrue(any(x.startswith("walk1:") for x in fails))
            self.assertFalse(any("kernel.rc" in x for x in fails))

    def test_markdown_and_html_and_check_only(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            shots = Path(tmp) / "shots"
            shots.mkdir()
            confirm = Path(tmp) / "confirm"
            confirm.mkdir()
            (confirm / "walk4.rc").write_text("1\n")
            dest = self._shot(shots, "4-A10-construction-source")
            md = cis.markdown_summary(
                shots, confirm_fails=["walk4.rc=1"], embed=False,
            )
            self.assertIn("Walk 1 N17", md)
            self.assertIn("Third Esc clears selection.", md)
            self.assertIn("Status still Selected body.", md)
            self.assertIn("walk4.rc=1", md)
            self.assertIn(dest.name, md)
            html = cis.html_report(shots)
            self.assertIn("4-A10-construction-source/before.png", html)
            self.assertIn("Expected", html)
            summary = Path(tmp) / "summary.md"
            rc = cis.main([
                "--shots", str(shots),
                "--confirm", str(confirm),
                "--summary", str(summary),
                "--no-embed",
            ])
            self.assertEqual(rc, 0)
            text = summary.read_text(encoding="utf-8")
            self.assertIn("Expected", text)
            self.assertTrue((shots / "report.html").is_file())
            check = cis.main([
                "--shots", str(shots),
                "--confirm", str(confirm),
                "--check-only",
            ])
            self.assertEqual(check, 1)

    def test_clean_confirm_is_zero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            shots = Path(tmp) / "shots"
            shots.mkdir()
            confirm = Path(tmp) / "confirm"
            confirm.mkdir()
            (confirm / "walk1.rc").write_text("0\n")
            rc = cis.main([
                "--shots", str(shots),
                "--confirm", str(confirm),
                "--check-only",
            ])
            self.assertEqual(rc, 0)


if __name__ == "__main__":
    unittest.main()
