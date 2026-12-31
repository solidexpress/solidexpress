#!/usr/bin/env python3
"""Rung-16 acceptance checks for the print-in-place planetary gearbox.

Usage:
  python3 tools/check_rung16.py <stage> <file.3mf|file.json>
  python3 tools/check_rung16.py params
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
    "Z_SUN": 12,
    "Z_PLANET": 12,
    "Z_RING": 36,
    "PLANETS": 3,
    "MODULE": 2.0,
    "HEIGHT": 12.0,
    "BACKLASH": 0.30,
    "RATIO": 12.0 / 48.0,
    "OBJECTS": 5,  # sun + 3 planets + ring (carrier optional)
    "NOZZLE": 0.4,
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


def check_json(path: Path) -> Report:
    r = Report()
    data = json.loads(path.read_text())
    r.add("ok", bool(data.get("ok", True)), data.get("ok"), True)
    if "z_ring" in data:
        r.add("z_ring", int(data["z_ring"]) == PART["Z_RING"], data["z_ring"], PART["Z_RING"])
    if "carrier_sun_ratio" in data or "measured_ratio" in data:
        ratio = float(data.get("measured_ratio") or data.get("carrier_sun_ratio") or 0)
        r.add("ratio", abs(ratio - PART["RATIO"]) / PART["RATIO"] < 0.001, ratio, PART["RATIO"])
    if "backlash_mm" in data:
        b = float(data["backlash_mm"])
        r.add("backlash", abs(b - PART["BACKLASH"]) < 0.03, b, PART["BACKLASH"])
    return r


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
    "build": check_json,
    "ratio": check_json,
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
