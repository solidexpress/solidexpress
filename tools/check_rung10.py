#!/usr/bin/env python3
"""Rung-10 acceptance checks for the clearance gauge and calibrated profile.

Usage:
  python3 tools/check_rung10.py <stage> <file.3mf|file.sxp|file.json>
  python3 tools/check_rung10.py params

Stages: gauge, calibrated.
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


GAPS = (0.50, 0.40, 0.30, 0.20, 0.15)
PART = {
    "GAPS": list(GAPS),
    "GAP_TOL": 0.005,
    "OBJECTS_MIN": 6,
    "SLIDE": 0.25,
    "SNUG": 0.15,
    "PRESS": 0.05,
    "FREE": 0.35,
    "HOLE_COMP": 0.10,
}


def params_dict():
    return {"PART": dict(PART)}


def _ns(root):
    if root.tag.startswith("{"):
        return root.tag.split("}")[0].strip("{")
    return ""


def object_count(path: Path) -> int:
    with zipfile.ZipFile(path) as z:
        name = [n for n in z.namelist() if n.lower().endswith(".model")][0]
        root = ET.fromstring(z.read(name))
    ns = _ns(root)
    tag = f"{{{ns}}}object" if ns else "object"
    return len(list(root.iter(tag)))


def item_count(path: Path) -> int:
    with zipfile.ZipFile(path) as z:
        name = [n for n in z.namelist() if n.lower().endswith(".model")][0]
        root = ET.fromstring(z.read(name))
    ns = _ns(root)
    tag = f"{{{ns}}}item" if ns else "item"
    return len(list(root.iter(tag)))


def has_millimeter(path: Path) -> bool:
    with zipfile.ZipFile(path) as z:
        name = [n for n in z.namelist() if n.lower().endswith(".model")][0]
        xml = z.read(name).decode("utf-8", errors="replace")
    return 'unit="millimeter"' in xml or "unit='millimeter'" in xml


def load_profiles(path: Path) -> dict:
    if path.suffix.lower() == ".json":
        return json.loads(path.read_text())
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        if "print_profiles.json" in names:
            data = json.loads(z.read("print_profiles.json"))
            profiles = data.get("profiles") or []
            active = data.get("active", "")
            for p in profiles:
                if str(p.get("id", "")) == str(active) or not active:
                    return p
            return profiles[0] if profiles else {}
        if "calibrated.json" in names:
            return json.loads(z.read("calibrated.json"))
    return json.loads(path.read_text())


def check_gauge(path: Path) -> Report:
    r = Report()
    objs = object_count(path)
    items = item_count(path)
    r.add("objects", objs >= PART["OBJECTS_MIN"], objs, f">={PART['OBJECTS_MIN']}")
    r.add("build items", items >= 1, items, ">=1")
    r.add("unit mm", has_millimeter(path), True, True)
    V, T = load_3mf(str(path))
    r.add("verts", len(V) > 20, len(V), ">20")
    r.add("tris", len(T) > 20, len(T), ">20")
    zmin = float(V[:, 2].min()) if len(V) else 99.0
    r.add("on bed", -0.6 <= zmin <= 0.6, round(zmin, 4), "zmin≈0")
    span_x = float(V[:, 0].max() - V[:, 0].min()) if len(V) else 0.0
    r.add("span x", span_x >= 70.0, round(span_x, 3), ">=70")
    return r


def check_calibrated(path: Path) -> Report:
    r = Report()
    data = load_profiles(path)
    slide = data.get("slide_mm", data.get("slide_text", data.get("status", "")))
    text = json.dumps(data)
    r.add("0.25 present", "0.25" in text, text[:180], "0.25")
    if isinstance(slide, (int, float)):
        r.add("slide_mm", abs(float(slide) - PART["SLIDE"]) < 1e-6, slide, PART["SLIDE"])
        r.add("snug_mm", abs(float(data.get("snug_mm", PART["SNUG"])) - PART["SNUG"]) < 1e-6,
              data.get("snug_mm"), PART["SNUG"])
        r.add("press_mm", abs(float(data.get("press_mm", PART["PRESS"])) - PART["PRESS"]) < 1e-6,
              data.get("press_mm"), PART["PRESS"])
        r.add("free_mm", abs(float(data.get("free_mm", PART["FREE"])) - PART["FREE"]) < 1e-6,
              data.get("free_mm"), PART["FREE"])
    else:
        r.add("slide text", "0.25" in str(slide) or "0.25" in text, str(slide), "0.25")
    return r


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
    parser.add_argument("stage", choices=("gauge", "calibrated", "params"))
    parser.add_argument("file", nargs="?")
    args = parser.parse_args(argv)
    if args.file is None:
        print("missing file")
        return 2
    path = Path(args.file)
    if args.stage == "gauge":
        report = check_gauge(path)
    else:
        report = check_calibrated(path)
    report.show()
    return 1 if report.fail else 0


if __name__ == "__main__":
    raise SystemExit(main())
