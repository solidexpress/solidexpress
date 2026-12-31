#!/usr/bin/env python3
"""Unit tests for tools/check_rung16.py (no Godot)."""
from __future__ import annotations

import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import check_rung16 as c  # noqa: E402


def _tiny_3mf(path: Path, n_obj: int = 5) -> None:
    objs = []
    items = []
    oid = 3
    for i in range(n_obj):
        name = f"gear{i}"
        objs.append(
            f'<object id="{oid}" type="model" name="{name}">'
            f"<mesh><vertices>"
            f'<vertex x="0" y="0" z="0"/><vertex x="20" y="0" z="0"/>'
            f'<vertex x="20" y="20" z="0"/><vertex x="0" y="20" z="12"/>'
            f"</vertices><triangles>"
            f'<triangle v1="0" v2="1" v3="2"/><triangle v1="0" v2="2" v3="3"/>'
            f"</triangles></mesh></object>"
        )
        items.append(f'<item objectid="{oid}" transform="1 0 0 0 1 0 0 0 1 0 0 0"/>')
        oid += 1
    xml = (
        '<?xml version="1.0"?>'
        '<model unit="millimeter" xml:lang="en-US" '
        'xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02" '
        'xmlns:sx="https://solid.express/3mf/2026">'
        "<resources>"
        + "".join(objs)
        + "</resources><build>"
        + "".join(items)
        + "</build></model>"
    )
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("3D/3dmodel.model", xml)


class CheckRung16Tests(unittest.TestCase):
    def test_params(self) -> None:
        p = c.params_dict()["PART"]
        self.assertEqual(p["Z_SUN"], 12)
        self.assertEqual(p["Z_RING"], 36)
        self.assertEqual(p["OBJECTS"], 5)

    def test_json_ratio(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "g.json"
            path.write_text(json.dumps({
                "ok": True, "z_ring": 36, "measured_ratio": 0.25, "backlash_mm": 0.30,
            }))
            r = c.check_json(path)
            self.assertFalse(r.fail)

    def test_3mf(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "g.3mf"
            _tiny_3mf(path)
            r = c.check_print(path)
            self.assertFalse(r.fail)


if __name__ == "__main__":
    raise SystemExit(unittest.main())
