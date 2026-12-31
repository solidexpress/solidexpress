#!/usr/bin/env python3
"""Unit tests for tools/check_rung15.py (no Godot)."""
from __future__ import annotations

import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import check_rung15 as c  # noqa: E402


def _tiny_3mf(path: Path, n_obj: int = 3) -> None:
    objs = []
    items = []
    bases = []
    colors = []
    oid = 3
    for i in range(n_obj):
        name = f"band{i}"
        objs.append(
            f'<object id="{oid}" type="model" name="{name}" pid="1" pindex="{i}">'
            f"<mesh><vertices>"
            f'<vertex x="0" y="0" z="0"/><vertex x="68" y="0" z="0"/>'
            f'<vertex x="68" y="50" z="0"/><vertex x="0" y="50" z="16"/>'
            f"</vertices><triangles>"
            f'<triangle v1="0" v2="1" v3="2"/><triangle v1="0" v2="2" v3="3"/>'
            f"</triangles></mesh></object>"
        )
        items.append(f'<item objectid="{oid}" transform="1 0 0 0 1 0 0 0 1 0 0 0"/>')
        bases.append(f'<base name="M{i}" displaycolor="#ff0000"/>')
        colors.append('<m:color color="#ff0000"/>')
        oid += 1
    xml = (
        '<?xml version="1.0"?>'
        '<model unit="millimeter" xml:lang="en-US" '
        'xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02" '
        'xmlns:m="http://schemas.microsoft.com/3dmanufacturing/material/2015/02" '
        'xmlns:sx="https://solid.express/3mf/2026">'
        "<resources>"
        f'<basematerials id="1">{"".join(bases)}</basematerials>'
        f'<m:colorgroup id="2">{"".join(colors)}</m:colorgroup>'
        + "".join(objs)
        + "</resources><build>"
        + "".join(items)
        + "</build></model>"
    )
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("3D/3dmodel.model", xml)


class CheckRung15Tests(unittest.TestCase):
    def test_params(self) -> None:
        p = c.params_dict()["PART"]
        self.assertEqual(p["BED"], 256.0)
        self.assertEqual(p["SIGN_L"], 384.0)
        self.assertEqual(p["OBJECTS"], 3)

    def test_print_3mf(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "s.3mf"
            _tiny_3mf(path)
            r = c.check_print(path)
            self.assertFalse(r.fail, str(r))

    def test_json_checklist(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "a.json"
            path.write_text(json.dumps({"ok": True, "fits_bed": True, "colour_count": 3}))
            r = c.check_json(path)
            self.assertFalse(r.fail, str(r))


if __name__ == "__main__":
    unittest.main()
