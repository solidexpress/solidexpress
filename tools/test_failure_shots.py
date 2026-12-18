#!/usr/bin/env python3
"""Unit tests for walk failure-shot folders (no Godot)."""
from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

from walk import failure_shots  # noqa: E402


class FailureShots(unittest.TestCase):
    def test_folder_and_short(self) -> None:
        self.assertEqual(failure_shots.short_for(1, "N17"), "leftover-esc")
        self.assertEqual(failure_shots.folder_name(1, "N17", "leftover-esc"), "1-N17-leftover-esc")
        rec = {"clauses": [{"name": "both construction", "ok": False}]}
        self.assertEqual(failure_shots.short_for(99, "X1", rec), "both-construction")

    def test_floor_rows(self) -> None:
        self.assertTrue(failure_shots.is_floor_row(1, "A15"))
        self.assertTrue(failure_shots.is_floor_row(7, "A37"))
        self.assertFalse(failure_shots.is_floor_row(1, "N17"))

    def test_index_from_meta(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            os.environ["SX_FAILURE_SHOTS_DIR"] = tmp
            try:
                dest = Path(tmp) / "1-N17-leftover-esc"
                dest.mkdir()
                failure_shots.write_readme(
                    dest,
                    {
                        "walk": 1,
                        "row": "N17",
                        "short": "leftover-esc",
                        "source": "test",
                        "verdict": "FAIL",
                    },
                    diff="status: Selected body",
                    evidence="third esc=FAIL",
                )
                index = failure_shots.write_index(ROOT)
                text = index.read_text(encoding="utf-8")
                self.assertIn("1-N17-leftover-esc", text)
                self.assertIn("leftover-esc", text)
                self.assertTrue((dest / "README.md").is_file())
            finally:
                os.environ.pop("SX_FAILURE_SHOTS_DIR", None)

    def test_slug(self) -> None:
        self.assertEqual(failure_shots.slug("Third Esc!!"), "third-esc")

    def test_frame_span_covers_path_legs(self) -> None:
        pts = failure_shots.entity_uvs([
            {"type": "line", "start": [0, 0], "end": [37, 0], "construction": False},
            {"type": "line", "start": [37, 0], "end": [37, 94], "construction": False},
        ])
        boxed = failure_shots.frame_span(pts)
        self.assertIsNotNone(boxed)
        cx, cy, span, half_x, half_y = boxed
        self.assertGreater(span, 90.0)
        self.assertGreater(half_y, half_x)
        self.assertAlmostEqual(cx, 18.5, places=1)
        self.assertAlmostEqual(cy, 47.0, places=1)


if __name__ == "__main__":
    unittest.main()
