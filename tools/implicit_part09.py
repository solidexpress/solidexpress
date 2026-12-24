"""Analytic Tutor2 solid used only by the checker unit tests.

The CLI checker does not import this module. `volume` is the stage value
from the checker's table; the probes measure `inside` and `hits`.
"""
from dataclasses import dataclass

import numpy as np

from check_rung09 import PART, VOLUMES
from geom import Topology


_STEP = 0.01


def _rounded_xy(x, y, half, radius):
    if radius <= 1e-12:
        return abs(x) <= half + 1e-9 and abs(y) <= half + 1e-9
    core = half - radius
    cx = min(max(x, -core), core)
    cy = min(max(y, -core), core)
    return (x - cx) ** 2 + (y - cy) ** 2 <= radius * radius + 1e-8


@dataclass
class ImplicitPart09:
    stage: str
    side: float = PART["SIDE"]
    h: float = PART["H"]
    r_vert: float = 0.0
    wall: float = 0.0
    offset: float = 0.0
    cut: float = 0.0
    open_plus_z: bool = True
    shift: tuple = (0.0, 0.0)

    @staticmethod
    def for_stage(stage, **overrides):
        shaped = {
            "t2_base": dict(),
            "t2_fillet": dict(r_vert=PART["R"]),
            "t2_shell": dict(r_vert=PART["R"], wall=PART["WALL"]),
            "t2_rim_cut": dict(
                r_vert=PART["R"], wall=PART["WALL"],
                offset=PART["OFFSET"], cut=PART["CUT"]),
            "final": dict(
                r_vert=PART["R"], wall=PART["WALL"],
                offset=PART["OFFSET"], cut=PART["CUT"]),
        }[stage]
        data = dict(shaped)
        data.update(overrides)
        return ImplicitPart09(stage=stage, **data)

    @property
    def half(self):
        return self.side / 2.0

    def bbox(self):
        sx, sy = self.shift
        return (
            np.array((-self.half + sx, -self.half + sy, 0.0)),
            np.array((self.half + sx, self.half + sy, self.h)),
        )

    def volume(self):
        key = "final" if self.stage == "t2_rim_cut" else self.stage
        return float(VOLUMES[key])

    def topology(self):
        return Topology(0, 0, 1)

    def inside(self, point):
        x = float(point[0]) - self.shift[0]
        y = float(point[1]) - self.shift[1]
        z = float(point[2])
        if not self._in_outer(x, y, z):
            return False
        return not self._in_cavity(x, y, z)

    def hits(self, origin, direction):
        o = np.asarray(origin, float)
        d = np.asarray(direction, float)
        nrm = float(np.linalg.norm(d))
        if nrm == 0.0:
            return []
        d = d / nrm
        t_end = self._ray_limit(o, d)
        if t_end <= _STEP:
            return []
        prev = self.inside(o)
        ts = []
        t = _STEP
        while t <= t_end + 1e-12:
            cur = self.inside(o + d * t)
            if cur != prev:
                ts.append(self._bisect(o, d, t - _STEP, t, prev))
                prev = cur
            t += _STEP
        out = []
        for value in ts:
            if value > 1e-6 and (not out or value - out[-1] > 1e-4):
                out.append(value)
        return out

    def _bisect(self, o, d, lo, hi, lo_inside):
        for _ in range(40):
            mid = 0.5 * (lo + hi)
            if self.inside(o + d * mid) == lo_inside:
                lo = mid
            else:
                hi = mid
        return 0.5 * (lo + hi)

    def _ray_limit(self, o, d):
        mn, mx = self.bbox()
        mn = np.asarray(mn, float) - 20.0
        mx = np.asarray(mx, float) + 20.0
        t0, t1 = 0.0, 1e6
        for i in range(3):
            if abs(d[i]) < 1e-15:
                if o[i] < mn[i] or o[i] > mx[i]:
                    return 0.0
                continue
            inv = 1.0 / d[i]
            a = (mn[i] - o[i]) * inv
            b = (mx[i] - o[i]) * inv
            if a > b:
                a, b = b, a
            t0 = max(t0, a)
            t1 = min(t1, b)
        if t1 < t0:
            return 0.0
        return float(t1)

    def _outer_half_r(self, z):
        half = self.half
        radius = self.r_vert
        if self.offset > 0.0 and self.cut > 0.0 and z >= self.h - self.cut - 1e-9:
            half = self.half - self.offset
            radius = max(0.0, self.r_vert - self.offset)
        return half, radius

    def _in_outer(self, x, y, z):
        if z < -1e-9 or z > self.h + 1e-9:
            return False
        half, radius = self._outer_half_r(z)
        return _rounded_xy(x, y, half, radius)

    def _in_cavity(self, x, y, z):
        if self.wall <= 0.0:
            return False
        z0 = 0.0 if not self.open_plus_z else self.wall
        z1 = self.h if self.open_plus_z else self.h - self.wall
        if z < z0 - 1e-9 or z > z1 + 1e-9:
            return False
        inner_h = self.half - self.wall
        inner_r = max(0.0, self.r_vert - self.wall)
        return _rounded_xy(x, y, inner_h, inner_r)


@dataclass
class ImplicitAsm09:
    stage: str
    n_t1: int = 1
    n_t2: int = 1
    mate_n: int = 0
    bbox_max_z: float = PART["H"]
    shift_z: float = 0.0

    @staticmethod
    def for_stage(stage, **overrides):
        data = {"asm_insert": dict(mate_n=0), "asm_mates": dict(mate_n=3)}[stage]
        data.update(overrides)
        return ImplicitAsm09(stage=stage, **data)

    def counts(self):
        return {"tutor1": self.n_t1, "tutor2": self.n_t2}

    def mate_count(self):
        return self.mate_n

    def bbox(self):
        half = PART["SIDE"] / 2.0
        return (
            np.array((-half, -half, 0.0 + self.shift_z)),
            np.array((half, half, self.bbox_max_z + self.shift_z)),
        )

    def volume(self):
        return 0.0

    def topology(self):
        return Topology(0, 0, 2)

    def inside(self, point):
        return False

    def hits(self, origin, direction):
        return []
