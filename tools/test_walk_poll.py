#!/usr/bin/env python3
"""Unit tests for walk.poll.eventually."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

from walk.poll import eventually, mtime_can_advance  # noqa: E402


class EventuallyTests(unittest.TestCase):
    def test_true_on_first_call(self) -> None:
        self.assertTrue(eventually(lambda: True, timeout_s=0.2, interval_s=0.01))

    def test_false_when_never(self) -> None:
        self.assertFalse(eventually(lambda: False, timeout_s=0.12, interval_s=0.03))

    def test_becomes_true(self) -> None:
        n = {"i": 0}

        def pred() -> bool:
            n["i"] += 1
            return n["i"] >= 3

        self.assertTrue(eventually(pred, timeout_s=1.0, interval_s=0.01))
        self.assertGreaterEqual(n["i"], 3)

    def test_mtime_can_advance_when_already_old(self) -> None:
        self.assertTrue(mtime_can_advance(0.0, timeout_s=0.2))


if __name__ == "__main__":
    unittest.main()
