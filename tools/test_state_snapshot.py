#!/usr/bin/env python3
"""Unit tests for tools/state_snapshot. No kernel, no app.

Run: python3 tools/test_state_snapshot.py
"""
from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

from state_snapshot.diff import diff_states, unexplained
from state_snapshot.dump import canonicalize
from state_snapshot.expected import EXPECTED


def _line(eid="e1", x0=0, y0=0, x1=10, y1=0, construction=False):
    return {
        "id": eid,
        "type": "line",
        "construction": construction,
        "start": [x0, y0],
        "end": [x1, y1],
    }


def _cons(cid="c1", typ="horizontal", refs=None, driving=True, weak=False, value=0.0):
    return {
        "id": cid,
        "type": typ,
        "driving": driving,
        "weak": weak,
        "value": value,
        "refs": refs or [{"entity": "e1", "role": "self"}],
    }


def _state(entities=None, constraints=None, **extra):
    sk = {
        "active": True,
        "entities": entities or [],
        "constraints": constraints or [],
        "entity_count": len(entities or []),
        "constraint_count": len(constraints or []),
    }
    data = {
        "kind": "part",
        "sketch_live": sk,
        "sketches": [{"name": "sketch 1", "fid": "f1", **sk}],
        "dims": [],
        "features": [{"id": "f1", "name": "sketch 1", "type": "sketch"}],
        "bodies": [],
        "selection": {"sketch": [], "constraint": ""},
        "scratch": {"sketch": {"selected": 0, "editing_fid": "f1"}},
        "undo": {"sketch": 0, "doc": 0},
        "tool": {"id": 1, "variant": ""},
        "status": "ok",
        "hover": {"uv": [1.0, 2.0]},
    }
    data.update(extra)
    return data


class CanonicalizeTests(unittest.TestCase):
    def test_same_geometry_different_ids_match(self):
        a = _state([_line("e1")], [_cons("c1")])
        b = _state([_line("e99")], [_cons("c99", refs=[{"entity": "e99", "role": "self"}])])
        self.assertEqual(canonicalize(a)["sketch_live"]["constraints"],
                         canonicalize(b)["sketch_live"]["constraints"])
        self.assertEqual(diff_states(canonicalize(a), canonicalize(b)), [])

    def test_extra_perpendicular_is_a_delta(self):
        a = _state([_line("e1")], [_cons("c1", "angle", value=0.2967)])
        b = _state(
            [_line("e1")],
            [
                _cons("c1", "angle", value=0.2967),
                _cons("c2", "perpendicular", refs=[{"entity": "e1", "role": "self"}]),
            ],
        )
        changes = diff_states(canonicalize(a), canonicalize(b))
        self.assertTrue(any("constraint" in c for c in changes), changes)


class DiffTests(unittest.TestCase):
    def test_unexplained_filters_expected_prefixes(self):
        changes = [
            "sketch_live.entities + {}",
            "scratch.sketch.c_head_armed False -> True",
            "input.last_accepted_code -1 -> 48",
        ]
        leftover = unexplained(changes, EXPECTED["line"])
        self.assertEqual(leftover, ["input.last_accepted_code -1 -> 48"])

    def test_esc_must_not_add_constraints(self):
        before = _state([_line("e1")], [_cons("c1", "angle", value=0.3)])
        after = _state(
            [_line("e1")],
            [
                _cons("c1", "angle", value=0.3),
                _cons("c2", "perpendicular"),
            ],
        )
        changes = diff_states(before, after)
        leftover = unexplained(changes, EXPECTED["esc"])
        self.assertTrue(leftover, leftover)

    def test_roundtrip_write(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "s.json"
            path.write_text(json.dumps(_state([_line()])))
            from state_snapshot.dump import load_dump, write_dump

            write_dump(path, load_dump(path), canonical=True)
            self.assertIn("line:P:", path.read_text())


class CliTests(unittest.TestCase):
    def test_module_help(self):
        import subprocess

        proc = subprocess.run(
            [sys.executable, "-m", "state_snapshot", "-h"],
            cwd=str(ROOT / "tools"),
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("boundary", proc.stdout)


if __name__ == "__main__":
    unittest.main()
