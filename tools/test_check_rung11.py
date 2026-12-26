#!/usr/bin/env python3
"""Unit tests for tools/check_rung11.py (no Godot)."""
from __future__ import annotations

import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import check_rung11 as c  # noqa: E402


def _tiny_3mf(path: Path, n_obj: int = 6, n_mat: int = 3) -> None:
    mats = ["Cast Iron Grey", "Steel", "Rubber Black"]
    names = ["clamp", "screw", "tommy_bar", "bush", "cap_1", "cap_2"]
    bases = "".join(f'<base name="{mats[i % 3]}" displaycolor="#888888"/>' for i in range(n_mat))
    objs = []
    items = []
    oid = 3
    for i in range(n_obj):
        name = names[i] if i < len(names) else f"p{i}"
        objs.append(
            f'<object id="{oid}" type="model" name="{name}" pid="1" pindex="{i % n_mat}">'
            f"<mesh><vertices>"
            f'<vertex x="0" y="0" z="0"/><vertex x="56" y="0" z="0"/>'
            f'<vertex x="56" y="98" z="0"/><vertex x="0" y="98" z="32"/>'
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
        f'<basematerials id="1">{bases}</basematerials>'
        + "".join(objs)
        + "</resources><build>"
        + "".join(items)
        + "</build></model>"
    )
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("3D/3dmodel.model", xml)


class CheckRung11Tests(unittest.TestCase):
    def test_params(self) -> None:
        p = c.params_dict()["PART"]
        self.assertEqual(p["D"], 12.0)
        self.assertEqual(p["D4"], 12.5)
        self.assertEqual(p["OBJECTS"], 6)

    def test_print_3mf(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "c.3mf"
            _tiny_3mf(path)
            r = c.check_print(path)
            self.assertFalse(r.fail, str(r))

    def test_json_assembly(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "a.json"
            path.write_text(json.dumps({
                "ok": True, "stage": "asm_mates", "coupler": "x",
                "inst_clamp": "a", "instances": 6,
            }))
            r = c.check_assembly(path)
            self.assertFalse(r.fail, str(r))


if __name__ == "__main__":
    raise SystemExit(unittest.main())
