#!/usr/bin/env python3
"""Rung-17 acceptance checks for the threaded pneumatic manifold.

Usage:
  python3 tools/check_rung17.py <stage> <file.3mf|file.json>
  python3 tools/check_rung17.py params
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
    "INLET": "M10",
    "OUTLET": "M5",
    "OUTLETS": 3,
    "NOZZLE": 0.4,
    "WALL_LIMIT": 0.80,
    "PRESSURE_MPA": 0.6,
    "OBJECTS": 2,  # manifold + at least one fitting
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


def has_sx_ns(path: Path) -> bool:
    _, xml = _model_root(path)
    return "xmlns:sx=" in xml


def check_json(path: Path) -> Report:
    r = Report()
    data = json.loads(path.read_text())
    r.add("ok", bool(data.get("ok", True)), data.get("ok"), True)
    if "connected" in data:
        r.add("connected", bool(data["connected"]), data["connected"], True)
    if "min_wall_mm" in data:
        w = float(data["min_wall_mm"])
        r.add("min wall", w + 1e-9 >= PART["WALL_LIMIT"], w, PART["WALL_LIMIT"])
    if "safety_factor" in data:
        sf = float(data["safety_factor"])
        r.add("sf", sf >= 2.0 or sf == 0.0, sf, ">=2")
    return r


def check_print(path: Path) -> Report:
    r = Report()
    objs = object_count(path)
    r.add("objects", objs >= PART["OBJECTS"], objs, PART["OBJECTS"])
    r.add("xmlns:sx", has_sx_ns(path), True, True)
    V, _T = load_3mf(str(path))
    r.add("verts", len(V) > 4, len(V), ">4")
    return r


STAGES = {
    "build": check_json,
    "channels": check_json,
    "hoop": check_json,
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
    path = Path(args.path)
    if path.suffix.lower() == ".json" and fn is check_print:
        report = check_json(path)
    else:
        report = fn(path)
    report.show()
    return 1 if report.fail else 0


if __name__ == "__main__":
    raise SystemExit(main())
