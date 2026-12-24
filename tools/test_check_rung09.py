#!/usr/bin/env python3
"""Unit tests for the rung-9 Tutor2 checker. No kernel, no app.

Run: python3 tools/test_check_rung09.py
"""
import io
import json
import subprocess
import sys
import unittest
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_rung09 as c
from implicit_part09 import ImplicitAsm09, ImplicitPart09


ROOT = Path(__file__).resolve().parents[1]
CHECK = ROOT / "tools" / "check_rung09.py"
PART_STAGES = ("t2_base", "t2_fillet", "t2_shell", "t2_rim_cut", "final")


def _rows(stage, solid):
    return c.check(stage, solid)


def _failed(rows):
    return [row.name for row in rows if not row.ok]


class ParamsTests(unittest.TestCase):
    def test_params_json_has_the_walk_keys(self):
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = c.main(["params"])
        self.assertEqual(rc, 0)
        data = json.loads(buf.getvalue())
        self.assertIn("PART", data)
        self.assertIn("VOLUMES", data)
        part = data["PART"]
        for key in ("SIDE", "H", "R", "WALL", "OFFSET", "CUT", "OPEN", "TOL"):
            self.assertIn(key, part)
        self.assertEqual(part["SIDE"], 120)
        self.assertEqual(part["H"], 90)
        self.assertEqual(part["R"], 5)
        self.assertEqual(part["WALL"], 4)
        self.assertEqual(part["OFFSET"], 2)
        self.assertEqual(part["CUT"], 20)
        self.assertEqual(part["OPEN"], "+Z")
        vols = data["VOLUMES"]
        self.assertEqual(vols["t2_base"], 1296000.0)
        self.assertAlmostEqual(vols["t2_fillet"], 1294068.6, places=1)

    def test_params_cli(self):
        proc = subprocess.run(
            [sys.executable, str(CHECK), "params"],
            check=False, capture_output=True, text=True)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(json.loads(proc.stdout), c.params_dict())


class StageTests(unittest.TestCase):
    def test_implicit_part_stages_pass(self):
        for stage in PART_STAGES:
            solid = ImplicitPart09.for_stage(stage)
            rows = _rows(stage, solid)
            self.assertEqual(
                _failed(rows), [],
                msg=f"{stage} {[(r.name, r.ok, r.got, r.want) for r in rows]}")

    def test_implicit_asm_stages_pass(self):
        for stage in ("asm_insert", "asm_mates"):
            solid = ImplicitAsm09.for_stage(stage)
            rows = _rows(stage, solid)
            self.assertEqual(
                _failed(rows), [],
                msg=f"{stage} {[(r.name, r.ok, r.got, r.want) for r in rows]}")


class MutationTests(unittest.TestCase):
    def _assert_named(self, stage, solid, needle):
        rows = _rows(stage, solid)
        failed = _failed(rows)
        self.assertTrue(
            any(needle in name for name in failed),
            msg=f"expected {needle!r} to fail, got {[(r.name, r.ok, r.got) for r in rows]}")
        return rows

    def test_base_depth_50(self):
        self._assert_named("t2_base", ImplicitPart09.for_stage("t2_base", h=50), "bbox")

    def test_rectangle_not_centred(self):
        self._assert_named(
            "t2_base", ImplicitPart09.for_stage("t2_base", shift=(10.0, 0.0)), "bbox")

    def test_fillet_r10(self):
        self._assert_named(
            "t2_fillet", ImplicitPart09.for_stage("t2_fillet", r_vert=10.0), "corner R5")

    def test_shell_back(self):
        self._assert_named(
            "t2_shell",
            ImplicitPart09.for_stage("t2_shell", open_plus_z=False),
            "open +Z")

    def test_wall_1(self):
        self._assert_named(
            "t2_shell", ImplicitPart09.for_stage("t2_shell", wall=1.0), "wall x")

    def test_offset_5(self):
        self._assert_named(
            "t2_rim_cut",
            ImplicitPart09.for_stage("t2_rim_cut", offset=5.0),
            "lip")

    def test_missing_tutor2(self):
        self._assert_named(
            "asm_insert", ImplicitAsm09.for_stage("asm_insert", n_t2=0), "counts")

    def test_boss_out(self):
        self._assert_named(
            "asm_mates",
            ImplicitAsm09.for_stage("asm_mates", bbox_max_z=145.0),
            "nested")


class VolumeToleranceTests(unittest.TestCase):
    def _volume_ok(self, stage, factor):
        want = c.VOLUMES["final" if stage == "t2_rim_cut" else stage]
        rows = c.Volume(stage).run(_VolumeStub(want * factor))
        return rows[0].ok

    def test_solid_band(self):
        for stage in PART_STAGES:
            self.assertTrue(self._volume_ok(stage, 1.004), stage)
            self.assertTrue(self._volume_ok(stage, 0.996), stage)
            self.assertFalse(self._volume_ok(stage, 1.007), stage)
            self.assertFalse(self._volume_ok(stage, 0.993), stage)


class _VolumeStub:
    def __init__(self, vol):
        self._vol = vol

    def volume(self):
        return self._vol


class CliTests(unittest.TestCase):
    def test_bad_stage(self):
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = c.main(["cube"])
        self.assertEqual(rc, 1)
        self.assertIn("FAIL", buf.getvalue())
        self.assertIn("usage", buf.getvalue())

    def test_missing_file(self):
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = c.main(["t2_base"])
        self.assertEqual(rc, 1)
        self.assertIn("usage", buf.getvalue())


if __name__ == "__main__":
    unittest.main()
