#!/usr/bin/env python3
"""F3-d: FAIL walk recs carry CommandBus ids + named state."""
from __future__ import annotations

import unittest

from walk.harness import Walk


class WalkFailureReport(unittest.TestCase):
    def test_fail_rec_records_ids_and_state(self) -> None:
        rec = {
            "row": "X1",
            "verdict": "FAIL",
            "evidence": "fillet refused",
            "status": "Fillet failed",
        }
        Walk.attach_kernel_failure(rec, ["edge-12"], "Didn't converge")
        self.assertTrue(rec["ids"])
        self.assertEqual(rec["ids"], ["edge-12"])
        self.assertEqual(rec["state"], "Didn't converge")
        self.assertNotEqual(rec["state"], "")

    def test_pass_rec_stays_clean(self) -> None:
        rec = {"row": "X2", "verdict": "PASS", "evidence": "ok"}
        Walk.attach_kernel_failure(rec, ["edge-12"], "Didn't converge")
        self.assertNotIn("ids", rec)
        self.assertNotIn("state", rec)


if __name__ == "__main__":
    unittest.main()
