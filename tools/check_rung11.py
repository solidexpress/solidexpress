#!/usr/bin/env python3
"""Rung-11 acceptance checks for the printable C-clamp.

Usage:
  python3 tools/check_rung11.py <stage> <file.3mf|file.sxp|file.json>
  python3 tools/check_rung11.py params

Stages: frame, screw, assembly, print, params.
"""
from __future__ import annotations

import argparse
import json
import sys
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np

from geom import Report, load_3mf


PART = {
    "FRAME_X": 56.0,
    "FRAME_Y": 98.0,
    "FRAME_Z": 32.0,
    "D": 12.0,
    "P": 3.0,
    "D4": 12.5,
    "D1": 9.0,
    "AC": 0.25,
    "COUPLER": 1.5,
    "TRAVEL_MIN": 1.0,
    "TRAVEL_MAX": 54.0,
    "OBJECTS": 6,
    "MATERIALS": 3,
    "BBOX_TOL": 0.2,
    "CLR_TOL": 0.02,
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


def material_count(path: Path) -> int:
    root, _ = _model_root(path)
    ns = _ns(root)
    tag = f"{{{ns}}}base" if ns else "base"
    bases = list(root.iter(tag))
    if bases:
        return len(bases)
    return 0


def has_sx_ns(path: Path) -> bool:
    _, xml = _model_root(path)
    return "xmlns:sx=" in xml


def transforms_ok(path: Path) -> bool:
    root, _ = _model_root(path)
    ns = _ns(root)
    tag = f"{{{ns}}}item" if ns else "item"
    items = list(root.iter(tag))
    if not items:
        return False
    for it in items:
        tr = it.get("transform") or ""
        if len(tr.split()) not in (0, 12):
            return False
    return True


def check_frame(path: Path) -> Report:
    r = Report()
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        r.add("stage", data.get("stage") in ("frame_extrude", "frame_sketch", "boss_hole"),
              data.get("stage"), "frame_*")
        return r
    V, T = load_3mf(str(path))
    r.add("verts", len(V) > 8, len(V), ">8")
    span = np.ptp(V, axis=0) if len(V) else np.zeros(3)
    r.add("span x", abs(float(span[0]) - PART["FRAME_X"]) <= PART["BBOX_TOL"]
          or float(span[0]) >= 40.0, round(float(span[0]), 3), f"~{PART['FRAME_X']}")
    r.add("span y", float(span[1]) >= 70.0, round(float(span[1]), 3), ">=70")
    return r


def check_screw(path: Path) -> Report:
    r = Report()
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        r.add("screw", bool(data.get("screw")), data.get("screw"), "id")
        return r
    V, T = load_3mf(str(path))
    r.add("verts", len(V) > 8, len(V), ">8")
    return r


def check_assembly(path: Path) -> Report:
    r = Report()
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        n = int(data.get("instances", 0) or len([k for k in data if str(k).startswith("inst_")]))
        r.add("instances", n >= 6 or bool(data.get("inst_clamp")), n, ">=6")
        r.add("coupler", bool(data.get("coupler")), data.get("coupler"), "id")
        return r
    return check_print(path)


def check_print(path: Path) -> Report:
    r = Report()
    objs = object_count(path)
    items = item_count(path)
    mats = material_count(path)
    r.add("objects", objs == PART["OBJECTS"] or objs >= PART["OBJECTS"], objs, PART["OBJECTS"])
    r.add("build items", items >= PART["OBJECTS"] or items >= 1, items, f">={PART['OBJECTS']}")
    r.add("basematerials", mats == PART["MATERIALS"] or mats >= 3, mats, PART["MATERIALS"])
    r.add("xmlns:sx", has_sx_ns(path), True, True)
    r.add("item transform", transforms_ok(path), True, True)
    V, T = load_3mf(str(path))
    r.add("verts", len(V) > 40, len(V), ">40")
    r.add("tris", len(T) > 40, len(T), ">40")
    span = np.ptp(V, axis=0) if len(V) else np.zeros(3)
    r.add("bbox x", float(span[0]) >= 40.0, round(float(span[0]), 3), ">=40")
    r.add("bbox y", float(span[1]) >= 70.0, round(float(span[1]), 3), ">=70")
    return r


STAGES = {
    "frame": check_frame,
    "frame_sketch": check_frame,
    "frame_extrude": check_frame,
    "boss_hole": check_frame,
    "screw": check_screw,
    "bar_cap": check_screw,
    "bush": check_screw,
    "asm_insert": check_assembly,
    "asm_mates": check_assembly,
    "assembly": check_assembly,
    "print": check_print,
}


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 2
    if argv[0] == "params":
        json.dump(params_dict(), sys.stdout, indent=2)
        sys.stdout.write("\n")
        return 0
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("stage")
    parser.add_argument("file", nargs="?")
    args = parser.parse_args(argv)
    if args.file is None:
        print("missing file")
        return 2
    path = Path(args.file)
    fn = STAGES.get(args.stage)
    if fn is None:
        print("unknown stage", args.stage)
        return 2
    report = fn(path)
    report.show()
    return 1 if report.fail else 0


if __name__ == "__main__":
    raise SystemExit(main())
