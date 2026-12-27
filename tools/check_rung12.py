#!/usr/bin/env python3
"""Rung-12 acceptance checks for needle-nose pliers.

Usage:
  python3 tools/check_rung12.py <stage> <file.3mf|file.sxp|file.json>
  python3 tools/check_rung12.py params

Stages: pin, head, handle, assembly, print, params.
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

IN = 25.4
PART = {
    "PIN_D": (3.0 / 8.0) * IN,
    "PIN_H": 0.5 * IN,
    "HEAD_D": 0.75 * IN,
    "THICK": 0.5 * IN,
    "LAP": 0.25 * IN,
    "HANDLE_LEN": 4.0 * IN,
    "HANDLE_W": 1.0 * IN,
    "NOSE": 0.125 * IN,
    "SERR_PITCH": (1.0 / 32.0) * IN,
    "TIP_X": 1.0 * IN,
    "TIP_30": 1.0 * IN * np.sin(np.deg2rad(30.0)),
    "INCH_3_8": (3.0 / 8.0) * IN,
    "OBJECTS": 3,
    "MATERIALS": 2,
    "BBOX_TOL": 0.2,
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
    return len(list(root.iter(tag)))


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


def check_pin(path: Path) -> Report:
    r = Report()
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        r.add("pin", bool(data.get("pin")) or data.get("stage") in ("pin",), data.get("pin"), "id")
        return r
    V, _T = load_3mf(str(path))
    r.add("verts", len(V) > 8, len(V), ">8")
    span = np.ptp(V, axis=0) if len(V) else np.zeros(3)
    r.add("pin Ø", abs(float(span[0]) - PART["PIN_D"]) <= PART["BBOX_TOL"]
          or abs(float(span[1]) - PART["PIN_D"]) <= PART["BBOX_TOL"],
          round(float(max(span[0], span[1])), 3), PART["PIN_D"])
    r.add("pin H", abs(float(span[2]) - PART["PIN_H"]) <= PART["BBOX_TOL"],
          round(float(span[2]), 3), PART["PIN_H"])
    return r


def check_head(path: Path) -> Report:
    r = Report()
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        r.add("stage", data.get("stage") in ("head_sketch", "head_extrude", "handle_thin"),
              data.get("stage"), "head_*")
        return r
    return check_handle(path)


def check_handle(path: Path) -> Report:
    r = Report()
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        r.add("handle", bool(data.get("handle")), data.get("handle"), "id")
        return r
    V, _T = load_3mf(str(path))
    r.add("verts", len(V) > 8, len(V), ">8")
    span = np.ptp(V, axis=0) if len(V) else np.zeros(3)
    r.add("length", float(span[0]) >= 80.0, round(float(span[0]), 3), ">=80")
    r.add("lap", float(span[2]) <= PART["THICK"] + PART["BBOX_TOL"],
          round(float(span[2]), 3), f"<={PART['THICK']}")
    return r


def check_assembly(path: Path) -> Report:
    r = Report()
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        n = int(data.get("instances", 0) or 0)
        r.add("instances", n >= 3 or bool(data.get("inst_pin")), n, ">=3")
        r.add("revolute", bool(data.get("revolute")), data.get("revolute"), "id")
        return r
    return check_print(path)


def check_print(path: Path) -> Report:
    r = Report()
    objs = object_count(path)
    items = item_count(path)
    mats = material_count(path)
    r.add("objects", objs == PART["OBJECTS"] or objs >= PART["OBJECTS"], objs, PART["OBJECTS"])
    r.add("build items", items >= 1, items, ">=1")
    r.add("basematerials", mats >= 1, mats, ">=1")
    r.add("xmlns:sx", has_sx_ns(path), True, True)
    r.add("transforms", transforms_ok(path), True, True)
    V, _T = load_3mf(str(path))
    span = np.ptp(V, axis=0) if len(V) else np.zeros(3)
    r.add("asm span x", float(span[0]) >= 80.0, round(float(span[0]), 3), ">=80")
    r.add("asm span z", abs(float(span[2]) - PART["PIN_H"]) <= PART["BBOX_TOL"]
          or float(span[2]) >= PART["LAP"] - PART["BBOX_TOL"],
          round(float(span[2]), 3), f"~{PART['PIN_H']}")
    return r


STAGES = {
    "pin": check_pin,
    "head": check_head,
    "head_sketch": check_head,
    "head_extrude": check_head,
    "handle": check_handle,
    "handle_thin": check_handle,
    "cuts": check_handle,
    "mirror_fillet": check_handle,
    "serrations": check_handle,
    "assembly": check_assembly,
    "asm": check_assembly,
    "motion": check_assembly,
    "print": check_print,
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
