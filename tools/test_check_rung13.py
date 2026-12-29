#!/usr/bin/env python3
"""Unit tests for tools/check_rung13.py (no Godot)."""
from __future__ import annotations

import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import check_rung13 as c  # noqa: E402


def _tiny_3mf(path: Path, n_obj: int = 2) -> None:
    objs = []
    items = []
    oid = 3
    for i in range(n_obj):
        objs.append(
            f'<object id="{oid}" type="model" name="leaf_{i}" pid="1" pindex="0">'
            f"<mesh><vertices>"
            f'<vertex x="0" y="0" z="0"/><vertex x="72" y="0" z="0"/>'
            f'<vertex x="72" y="28" z="0"/><vertex x="0" y="28" z="8"/>'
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
        '<basematerials id="1"><base name="PLA" displaycolor="#888888"/></basematerials>'
        + "".join(objs)
        + "</resources><build>"
        + "".join(items)
        + "</build></model>"
    )
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("3D/3dmodel.model", xml)


class CheckRung13Tests(unittest.TestCase):
    def test_params(self) -> None:
        p = c.params_dict()["PART"]
        self.assertEqual(p["LEAF_L"], 36.0)
        self.assertEqual(p["OBJECTS"], 2)
        self.assertEqual(p["LEAF_GAP"], 0.30)
        self.assertEqual(p["CONE_GAP"], 0.20)

    def test_print_3mf(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "h.3mf"
            _tiny_3mf(path)
            r = c.check_print(path)
            self.assertFalse(r.fail, str(r))

    def test_json_leaves(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "a.json"
            path.write_text(json.dumps({"ok": True, "leaf_a": "a", "leaf_b": "b"}))
            r = c.check_leaves(path)
            self.assertFalse(r.fail, str(r))


if __name__ == "__main__":
    unittest.main()
