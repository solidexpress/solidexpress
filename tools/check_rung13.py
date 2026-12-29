#!/usr/bin/env python3
"""Rung-13 acceptance checks for the print-in-place hinge.

Usage:
  python3 tools/check_rung13.py <stage> <file.3mf|file.json>
  python3 tools/check_rung13.py params
"""
from __future__ import annotations

import argparse
import json
import sys
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

from geom import Report, load_3mf

PART = {
    "LEAF_L": 36.0,
    "LEAF_W": 28.0,
    "LEAF_T": 3.2,
    "KNUCKLES": 3,
    "CONE_DEG": 55.0,
    "LEAF_GAP": 0.30,
    "CONE_GAP": 0.20,
    "FILLET": 1.2,
    "BED_CHAMFER": 0.8,
    "OBJECTS": 2,
    "BBOX_TOL": 2.0,
    "KERNEL_TOL": 1e-6,
}


def params_dict():
    return {"PART": dict(PART)}


def _ns(root):
    if root.tag.startswith("{"):
        return root.tag.split("}")[0].strip("{")
    return ""


def _model_root(path: Path):
    with zipfile.ZipFile(path) as z:
        name = [n for n in z.namelist() if n.lower().endswith(".model")][0]
        xml = z.read(name)
    return ET.fromstring(xml), xml.decode("utf-8", errors="replace")


def object_count(path: Path) -> int:
    root, _ = _model_root(path)
    ns = _ns(root)
    tag = f"{{{ns}}}object" if ns else "object"
    return len(list(root.iter(tag)))


def item_count(path: Path) -> int:
    root, _ = _model_root(path)
    ns = _ns(root)
    tag = f"{{{ns}}}item" if ns else "item"
    return len(list(root.iter(tag)))


def has_sx_ns(path: Path) -> bool:
    _, xml = _model_root(path)
    return "xmlns:sx=" in xml


def check_leaves(path: Path) -> Report:
    r = Report()
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        r.add("leaf_a", bool(data.get("leaf_a")), data.get("leaf_a"), "id")
        r.add("leaf_b", bool(data.get("leaf_b")), data.get("leaf_b"), "id")
        return r
    return check_print(path)


def check_print(path: Path) -> Report:
    r = Report()
    objs = object_count(path)
    items = item_count(path)
    r.add("objects", objs >= PART["OBJECTS"], objs, PART["OBJECTS"])
    r.add("build items", items >= 1, items, ">=1")
    r.add("xmlns:sx", has_sx_ns(path), True, True)
    V, _T = load_3mf(str(path))
    r.add("verts", len(V) > 4, len(V), ">4")
    return r


STAGES = {
    "leaves": check_leaves,
    "cone": check_leaves,
    "clearance": check_leaves,
    "fillet": check_leaves,
    "bed_chamfer": check_leaves,
    "library": check_leaves,
    "joint": check_leaves,
    "sweep": check_leaves,
    "sim": check_leaves,
    "print": check_print,
    "export": check_print,
}


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser()
    p.add_argument("stage")
    p.add_argument("path", nargs="?")
    args = p.parse_args(argv)
    if args.stage == "params":
        print(json.dumps(params_dict()))
        return 0
    fn = STAGES.get(args.stage)
    if fn is None or not args.path:
        print("unknown stage or missing path", file=sys.stderr)
        return 2
    report = fn(Path(args.path))
    report.show()
    return 1 if report.fail else 0


if __name__ == "__main__":
    raise SystemExit(main())
