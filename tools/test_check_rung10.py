#!/usr/bin/env python3
"""Unit tests for the rung-10 clearance-gauge checker. No kernel, no app.

Run: python3 tools/test_check_rung10.py
"""
from __future__ import annotations

import io
import json
import zipfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory

import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_rung10 as c


ROOT = Path(__file__).resolve().parents[1]


def _cube_xml(n: int) -> bytes:
    objs = []
    items = []
    for i in range(1, n + 1):
        x = 20.0 * (i - 1)
        objs.append(
            f'<object id="{i}" type="model"><mesh>'
            f"<vertices>"
            f'<vertex x="{x}" y="0" z="0"/>'
            f'<vertex x="{x + 10}" y="0" z="0"/>'
            f'<vertex x="{x + 10}" y="10" z="0"/>'
            f'<vertex x="{x}" y="10" z="0"/>'
            f'<vertex x="{x}" y="0" z="6"/>'
            f'<vertex x="{x + 10}" y="0" z="6"/>'
            f'<vertex x="{x + 10}" y="10" z="6"/>'
            f'<vertex x="{x}" y="10" z="6"/>'
            f"</vertices><triangles>"
            f'<triangle v1="0" v2="1" v3="2"/>'
            f'<triangle v1="0" v2="2" v3="3"/>'
            f'<triangle v1="4" v2="6" v3="5"/>'
            f'<triangle v1="4" v2="7" v3="6"/>'
            f'<triangle v1="0" v2="4" v3="5"/>'
            f'<triangle v1="0" v2="5" v3="1"/>'
            f'<triangle v1="1" v2="5" v3="6"/>'
            f'<triangle v1="1" v2="6" v3="2"/>'
            f'<triangle v1="2" v2="6" v3="7"/>'
            f'<triangle v1="2" v2="7" v3="3"/>'
            f'<triangle v1="3" v2="7" v3="4"/>'
            f'<triangle v1="3" v2="4" v3="0"/>'
            f"</triangles></mesh></object>"
        )
        items.append(f'<item objectid="{i}"/>')
    xml = (
        '<?xml version="1.0"?>'
        '<model unit="millimeter" '
        'xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">'
        f"<resources>{''.join(objs)}</resources>"
        f"<build>{''.join(items)}</build></model>"
    )
    return xml.encode("utf-8")


def _write_3mf(path: Path, n: int) -> None:
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("[Content_Types].xml", "<Types></Types>")
        z.writestr("3D/3dmodel.model", _cube_xml(n))


class ParamsTests(unittest.TestCase):
    def test_params_json(self) -> None:
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = c.main(["params"])
        self.assertEqual(rc, 0)
        data = json.loads(buf.getvalue())
        self.assertEqual(data["PART"]["GAPS"], [0.50, 0.40, 0.30, 0.20, 0.15])
        self.assertEqual(data["PART"]["SLIDE"], 0.25)


class GaugeTests(unittest.TestCase):
    def test_six_objects_pass(self) -> None:
        with TemporaryDirectory() as tmp:
            path = Path(tmp) / "gauge.3mf"
            _write_3mf(path, 6)
            report = c.check_gauge(path)
            failed = [n for n, s, _g, _w in report.rows if s == "FAIL"]
            self.assertEqual(failed, [], report.rows)

    def test_too_few_objects_fail(self) -> None:
        with TemporaryDirectory() as tmp:
            path = Path(tmp) / "gauge.3mf"
            _write_3mf(path, 2)
            report = c.check_gauge(path)
            self.assertGreater(report.fail, 0)


class CalibratedTests(unittest.TestCase):
    def test_sxp_profile(self) -> None:
        with TemporaryDirectory() as tmp:
            path = Path(tmp) / "calibrated.sxp"
            profiles = {
                "active": "bambu_p1s:pla",
                "profiles": [{
                    "id": "bambu_p1s:pla",
                    "press_mm": 0.05,
                    "snug_mm": 0.15,
                    "slide_mm": 0.25,
                    "free_mm": 0.35,
                    "hole_compensation_mm": 0.10,
                }],
            }
            with zipfile.ZipFile(path, "w") as z:
                z.writestr("print_profiles.json", json.dumps(profiles))
            report = c.check_calibrated(path)
            failed = [n for n, s, _g, _w in report.rows if s == "FAIL"]
            self.assertEqual(failed, [], report.rows)


if __name__ == "__main__":
    unittest.main()
