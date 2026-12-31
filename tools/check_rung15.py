#!/usr/bin/env python3
"""Rung-15 acceptance checks for the multicolour split sign.

Usage:
  python3 tools/check_rung15.py <stage> <file.3mf|file.json>
  python3 tools/check_rung15.py params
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
    "BED": 256.0,
    "SIGN_L": 384.0,
    "SIGN_W": 90.0,
    "SIGN_H": 12.0,
    "OBJECTS": 3,
    "COLOURS": 3,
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


def colour_count(path: Path) -> int:
    root, xml = _model_root(path)
    n_base = xml.count("<base ")
    n_col = xml.count("<m:color ")
    return max(n_base, n_col)


def check_json(path: Path) -> Report:
    r = Report()
    data = json.loads(path.read_text())
    r.add("ok", bool(data.get("ok", True)), data.get("ok"), True)
    if "fits_bed" in data:
        r.add("fits_bed", bool(data["fits_bed"]), data["fits_bed"], True)
    if "colour_count" in data or "color_count" in data:
        n = int(data.get("colour_count") or data.get("color_count") or 0)
        r.add("colours", n >= PART["COLOURS"], n, PART["COLOURS"])
    return r


def check_print(path: Path) -> Report:
    r = Report()
    objs = object_count(path)
    items = item_count(path)
    cols = colour_count(path)
    r.add("objects", objs >= PART["OBJECTS"], objs, PART["OBJECTS"])
    r.add("build items", items >= 1, items, ">=1")
    r.add("colours", cols >= PART["COLOURS"], cols, PART["COLOURS"])
    r.add("xmlns:sx", has_sx_ns(path), True, True)
    V, _T = load_3mf(str(path))
    r.add("verts", len(V) > 4, len(V), ">4")
    return r


STAGES = {
    "sign": check_json,
    "split": check_json,
    "colour": check_json,
    "checklist": check_json,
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
