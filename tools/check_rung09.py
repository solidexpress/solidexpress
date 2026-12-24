#!/usr/bin/env python3
"""Rung-9 acceptance checks for the Lesson 2 Tutor2 part and assembly.

Usage:
  python3 tools/check_rung09.py <stage> <file.3mf|file.json>
  python3 tools/check_rung09.py params

Stages: t2_base, t2_fillet, t2_shell, t2_rim_cut, final, asm_insert, asm_mates.
`params` prints PART and VOLUMES as JSON. The walk reads its numbers from there.
Tolerances: 0.2 mm; volume 0.5 % after the OCCT replica (1 % until pinned).
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np

from geom import Report, Row, Topology, load_3mf
from solid import Probe, TriMesh


TOL = 0.2
VOLUME_TOL = 0.005
WALL_TOL = 0.1
CORNER_TOL = 0.083  # 0.2 * (sqrt(2) - 1)
_SQRT2 = math.sqrt(2.0)
_FILLET = _SQRT2 - 1.0

PART = {
    "SIDE": 120.0,
    "H": 90.0,
    "R": 5.0,
    "WALL": 4.0,
    "OFFSET": 2.0,
    "CUT": 20.0,
    "OPEN": "+Z",
    "TOL": TOL,
    "VOLUME_TOL": VOLUME_TOL,
    "N_TUTOR1": 1,
    "N_TUTOR2": 1,
}

# t2_base / t2_fillet analytic. t2_shell / t2_rim_cut / final from OCCT 8.0.1
# replica in sxkernel/tests/test_rung09_part.cpp (band 0.5 %).
VOLUMES = {
    "t2_base": 1296000.0,
    "t2_fillet": 1294068.6,
    "t2_shell": 215285.0,
    "t2_rim_cut": 196680.0,
    "final": 196680.0,
}

STAGES_ORDER = (
    "t2_base", "t2_fillet", "t2_shell", "t2_rim_cut", "final",
    "asm_insert", "asm_mates",
)


def params_dict():
    return {"PART": dict(PART), "VOLUMES": dict(VOLUMES)}


def _fmt(value):
    if value is None:
        return "none"
    if isinstance(value, float):
        return round(value, 4)
    return value


def _unit(direction):
    d = np.asarray(direction, float)
    return d / np.linalg.norm(d)


def _clearance(solid, corner, direction, start):
    u = _unit(direction)
    origin = np.asarray(corner, float) + start * u
    hs = solid.hits(origin, -u)
    if not hs:
        return None
    return float(hs[0]) - start


def _axis_hits(solid, origin, direction, axis):
    d = _unit(direction)
    origin = np.asarray(origin, float)
    return [float(origin[axis] + t * d[axis]) for t in solid.hits(origin, d)]


class Bbox(Probe):
    def run(self, solid):
        mn, mx = solid.bbox()
        ext = np.asarray(mx, float) - np.asarray(mn, float)
        mn = np.asarray(mn, float)
        half = PART["SIDE"] / 2.0
        ok = (
            abs(ext[0] - PART["SIDE"]) <= TOL
            and abs(ext[1] - PART["SIDE"]) <= TOL
            and abs(ext[2] - PART["H"]) <= TOL
            and abs(mn[0] + half) <= TOL
            and abs(mn[1] + half) <= TOL
            and abs(mn[2]) <= TOL
        )
        got = f"{ext[0]:.3f}×{ext[1]:.3f}×{ext[2]:.3f} min ({mn[0]:.3f},{mn[1]:.3f},{mn[2]:.3f})"
        want = f"{PART['SIDE']:.0f}×{PART['SIDE']:.0f}×{PART['H']:.0f} min ({-half:.0f},{-half:.0f},0) ± {TOL}"
        return [Row("bbox", ok, got, want)]


class Volume(Probe):
    def __init__(self, stage):
        self.stage = stage

    def run(self, solid):
        got = float(solid.volume())
        key = "final" if self.stage == "t2_rim_cut" else self.stage
        want = VOLUMES[key]
        ok = abs(got - want) <= VOLUME_TOL * abs(want)
        return [Row("volume", ok, round(got, 1), f"{want:.1f} ± {VOLUME_TOL * 100:g}%")]


class Watertight(Probe):
    def run(self, solid):
        topo = solid.topology()
        ok = topo.open_edges == 0 and topo.nonmanifold_edges == 0 and topo.components == 1
        got = f"open {topo.open_edges} nonmanifold {topo.nonmanifold_edges} components {topo.components}"
        return [Row("watertight", ok, got, "closed, one component")]


class CornerVertical(Probe):
    def run(self, solid):
        half = PART["SIDE"] / 2.0
        z = PART["H"] / 2.0
        expect = PART["R"] * _FILLET
        rows = []
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                corner = (sx * half, sy * half, z)
                got = _clearance(solid, corner, (sx, sy, 0.0), 3.0)
                ok = got is not None and abs(got - expect) <= CORNER_TOL
                rows.append(Row(
                    "corner R5 vertical", ok,
                    _fmt(None if got is None else round(got, 3)),
                    f"{expect:.3f} ± {CORNER_TOL}"))
        return rows


class WallX(Probe):
    def __init__(self, z=None, outer=None):
        self.z = PART["H"] / 2.0 if z is None else float(z)
        self.outer = PART["SIDE"] / 2.0 if outer is None else float(outer)

    def run(self, solid):
        half = self.outer
        inner = PART["SIDE"] / 2.0 - PART["WALL"]
        z = self.z
        xs = [-half, -inner, inner, half]
        got = _axis_hits(solid, (-half - 10.0, 0.0, z), (1.0, 0.0, 0.0), 0)
        if len(got) < 4:
            return [Row("wall x", False, got, xs)]
        ok = all(abs(got[i] - xs[i]) <= WALL_TOL for i in range(4))
        thick_l = got[1] - got[0]
        thick_r = got[3] - got[2]
        want_w = half - inner
        ok = ok and abs(thick_l - want_w) <= WALL_TOL and abs(thick_r - want_w) <= WALL_TOL
        return [Row("wall x", ok, [round(t, 3) for t in got[:4]], f"{xs} ± {WALL_TOL}")]


class OpenFront(Probe):
    def run(self, solid):
        # Open +Z: from above the mouth, first hit is the inner floor at WALL.
        hs = solid.hits(np.array((0.0, 0.0, PART["H"] + 10.0)), np.array((0.0, 0.0, -1.0)))
        z_hit = None if not hs else PART["H"] + 10.0 - float(hs[0])
        ok = z_hit is not None and abs(z_hit - PART["WALL"]) <= TOL
        # Closed front would hit at H=90.
        closed = z_hit is not None and abs(z_hit - PART["H"]) <= TOL
        return [Row("open +Z", ok and not closed, _fmt(None if z_hit is None else round(z_hit, 3)),
                    f"floor z={PART['WALL']:.0f}")]


class Lip(Probe):
    def run(self, solid):
        z = PART["H"] - PART["CUT"] / 2.0  # 80, mid-rabbet
        outer = PART["SIDE"] / 2.0 - PART["OFFSET"]
        inner = PART["SIDE"] / 2.0 - PART["WALL"]
        # Open-end outer ~116: |x|=59 (outside 58) is empty; |x|=57 is wall.
        out_pt = (outer + 1.0, 0.0, z)
        in_pt = ((outer + inner) / 2.0, 0.0, z)
        lip_ok = (not solid.inside(out_pt)) and solid.inside(in_pt)
        # Below the cut the outer is still 120.
        z_low = PART["H"] - PART["CUT"] - 5.0
        base_ok = solid.inside((PART["SIDE"] / 2.0 - 0.5, 0.0, z_low))
        return [Row("lip 2×20", lip_ok and base_ok,
                    f"z80 outer empty={not solid.inside(out_pt)} wall={solid.inside(in_pt)}",
                    "open-end outer ~116, step at z=70")]


class Counts(Probe):
    def run(self, solid):
        fn = getattr(solid, "counts", None)
        got = fn() if callable(fn) else None
        if not isinstance(got, dict):
            return [Row("counts", False, got, "assembly dump with Tutor1+Tutor2")]
        want = {"tutor1": int(PART["N_TUTOR1"]), "tutor2": int(PART["N_TUTOR2"])}
        ok = all(int(got.get(k, -1)) == v for k, v in want.items())
        return [Row("counts", ok, got, want)]


class Nested(Probe):
    def run(self, solid):
        mn, mx = solid.bbox()
        ext = np.asarray(mx, float) - np.asarray(mn, float)
        ok = abs(ext[2] - PART["H"]) <= TOL
        return [Row("nested", ok, f"Z {ext[2]:.3f}", f"{PART['H']:.0f} (boss-out fails)")]


class Mates(Probe):
    def run(self, solid):
        fn = getattr(solid, "mate_count", None)
        got = int(fn()) if callable(fn) else None
        ok = got == 3
        return [Row("mates", ok, got, 3)]


class AssemblyDump:
    def __init__(self, data, root: Path):
        self.data = data
        self.root = root
        self.instances = list(data.get("instances") or [])
        self._meshes = {}
        meshes = data.get("meshes") or {}
        for source, path in meshes.items():
            p = Path(path)
            if not p.is_absolute():
                p = root / p
            if p.is_file():
                V, T = load_3mf(str(p))
                self._meshes[source] = TriMesh(V, T)
        self._points = None

    def _kind(self, inst):
        source = str(inst.get("source") or inst.get("name") or "").lower()
        if "tutor1" in source or source.endswith("t1"):
            return "tutor1"
        if "tutor2" in source or source.endswith("t2"):
            return "tutor2"
        return "other"

    def counts(self):
        out = {"tutor1": 0, "tutor2": 0}
        for inst in self.instances:
            k = self._kind(inst)
            if k in out:
                out[k] += 1
        return out

    def mate_count(self):
        mates = self.data.get("mates")
        if mates is not None:
            return len(mates)
        return int(self.data.get("mate_count", 0))

    def _transformed_points(self):
        if self._points is not None:
            return self._points
        pts = []
        for inst in self.instances:
            source = str(inst.get("source") or "")
            mesh = self._meshes.get(source)
            if mesh is None:
                continue
            t = np.array(inst.get("translation") or [0, 0, 0], float)
            for v in mesh.V:
                pts.append(np.asarray(v, float) + t)
        if not pts:
            bb = self.data.get("bbox")
            if bb and len(bb) == 2:
                return np.array(bb, float)
        self._points = np.array(pts, float) if pts else np.zeros((0, 3))
        return self._points

    def bbox(self):
        bb = self.data.get("bbox")
        if bb and len(bb) == 2:
            return np.array(bb[0], float), np.array(bb[1], float)
        pts = self._transformed_points()
        if len(pts) == 0:
            return np.zeros(3), np.zeros(3)
        return pts.min(0), pts.max(0)

    def volume(self):
        return float(self.data.get("volume", 0.0))

    def inside(self, point):
        return False

    def hits(self, origin, direction):
        return []

    def topology(self):
        return Topology(0, 0, max(1, len(self.instances)))


def _stage_probes(stage):
    if stage == "asm_insert":
        return [Counts()]
    if stage == "asm_mates":
        return [Bbox(), Counts(), Nested(), Mates()]
    probes = [Bbox()]
    if stage in ("t2_fillet", "t2_shell", "t2_rim_cut", "final"):
        probes.append(CornerVertical())
    if stage in ("t2_shell", "t2_rim_cut", "final"):
        probes.append(OpenFront())
        probes.append(WallX())
    if stage in ("t2_rim_cut", "final"):
        probes.append(Lip())
        probes.append(WallX(z=PART["H"] - PART["CUT"] / 2.0,
                            outer=PART["SIDE"] / 2.0 - PART["OFFSET"]))
    probes.extend((Volume(stage), Watertight()))
    return probes


STAGES = {stage: _stage_probes(stage) for stage in STAGES_ORDER}


def check(stage, solid):
    return [row for probe in STAGES[stage] for row in probe.run(solid)]


_FILE_WANT = "stage file.3mf|file.json"
_STAGE_WANT = "|".join(STAGES_ORDER)


class UsageParser(argparse.ArgumentParser):
    def fail_usage(self, got, want):
        self._usage = (got, want)
        self.error("usage-row")

    def error(self, message):
        got, want = getattr(self, "_usage", None) or _builtin_usage(message)
        report = Report()
        report.add("usage", False, got, want)
        report.show()
        raise SystemExit(1)

    def parse_args(self, args=None, namespace=None):
        args = list(sys.argv[1:] if args is None else args)
        if args and args[0].startswith("-"):
            self.fail_usage(args[0], _STAGE_WANT)
        return super().parse_args(args, namespace)


def _builtin_usage(message):
    if "expected one argument" in message:
        return "missing file", _FILE_WANT
    if message.startswith("unrecognized arguments:"):
        return message.split(":", 1)[1].strip().split()[0], _FILE_WANT
    if "invalid choice:" in message:
        return message.split("invalid choice: '", 1)[1].split("'", 1)[0], _STAGE_WANT
    return message, _FILE_WANT


def load_subject(path):
    p = Path(path)
    if p.suffix.lower() == ".json":
        data = json.loads(p.read_text())
        return AssemblyDump(data, p.parent)
    V, T = load_3mf(str(p))
    return TriMesh(V, T)


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 2
    if argv[0] == "params":
        json.dump(params_dict(), sys.stdout, indent=2)
        sys.stdout.write("\n")
        return 0
    parser = UsageParser(add_help=False)
    parser.add_argument("stage", choices=STAGES_ORDER + ("params",))
    parser.add_argument("file", nargs="?")
    try:
        args = parser.parse_args(argv)
        if args.file is None:
            parser.fail_usage("missing file", _FILE_WANT)
    except SystemExit as exc:
        return exc.code
    report = Report()
    report.extend(check(args.stage, load_subject(args.file)))
    report.show()
    return 1 if report.fail else 0


if __name__ == "__main__":
    sys.exit(main())
