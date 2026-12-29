#!/usr/bin/env python3
"""Rung-14 acceptance checks for the snap-fit enclosure.

Usage:
  python3 tools/check_rung14.py <stage> <file.3mf|file.json>
  python3 tools/check_rung14.py params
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
    "BOARD_W": 60.0,
    "BOARD_D": 40.0,
    "BOARD_T": 1.6,
    "WALL": 2.0,
    "LIP_GAP": 0.20,
    "USB_W": 9.0,
    "USB_D": 3.2,
    "USB_H": 3.2,
    "OBJECTS": 2,
    "NOZZLE": 0.4,
    "BBOX_TOL": 2.0,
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
    if "lip_gap_mm" in data:
        r.add("lip gap", abs(float(data["lip_gap_mm"]) - PART["LIP_GAP"]) < 0.02,
              data["lip_gap_mm"], PART["LIP_GAP"])
    if "printable_stroke" in data:
        r.add("printable", bool(data["printable_stroke"]), data["printable_stroke"], True)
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
    "board": check_json,
    "shell": check_json,
    "split": check_json,
    "lip": check_json,
    "port": check_json,
    "snap": check_json,
    "text": check_json,
    "sim": check_json,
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
