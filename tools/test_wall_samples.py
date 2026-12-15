#!/usr/bin/env python3
"""Walk 1 N21b: wall samples must stay off dimension labels (1-N21b repro).

At the whole-part zoom the "45°" angle label sits on the 20 mm jaw wall. A
click inside a label's padded hit rect opens the "Dim: 45.0" editor instead
of selecting the wall, so every sample under it read "No sketch entities"
(0/9 on the box, docs/loop/repro/walk1-N21b). The sampler only skipped
constraint glyph rects. These tests pin:

1. no sample lands inside a dimension label's click area (hit rect + 8 px);
2. sampling only reads and hovers: it never clicks, so selection is unchanged
   (exact-change: the fake app's selection and click log stay empty);
3. frame_wall asks the bridge to frame the wall midpoint before sampling.
"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

from walk.rung1.jaw_geometry import WalkJaw  # noqa: E402

# Geometry and rects copied from the box repro (1280x800, ortho size 327.5).
WALL = {"id": "wall", "type": "line", "construction": False,
        "start": [207.07, -7.07], "end": [221.32, 7.18]}
WALL_SCREEN = ([872.03, 419.77], [906.84, 384.96])
DIM_45 = {"text": "45°", "rect": [892.9, 386.0, 29.0, 18.0], "hit_rect": [884.2, 374.2, 46.4, 41.6]}
DIM_20 = {"text": "20", "rect": [837.4, 400.4, 21.0, 18.0], "hit_rect": [831.1, 388.6, 33.6, 41.6]}


class FakeDriver:
    def __init__(self, app, zoom=1.0):
        self.app = app
        self.zoom = zoom
        self.calls: list[tuple] = []

    def project(self, sketch):
        # zoom > 1 scales the wall about its own midpoint (what frame_wall
        # does); label rects keep their pixel size, as Label3D text does.
        (a, b) = WALL_SCREEN
        mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        a = [mx + (a[0] - mx) * self.zoom, my + (a[1] - my) * self.zoom]
        b = [mx + (b[0] - mx) * self.zoom, my + (b[1] - my) * self.zoom]
        u0, v0 = WALL["start"]
        u1, v1 = WALL["end"]
        t = ((sketch[0] - u0) * (u1 - u0) + (sketch[1] - v0) * (v1 - v0)) / ((u1 - u0) ** 2 + (v1 - v0) ** 2)
        return {"screen": [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]}

    def hover(self, **kw):
        self.calls.append(("hover", kw))
        return {}

    def click(self, *a, **kw):  # sampling must never get here
        self.calls.append(("click", kw))
        self.app.selection.append("clicked")
        return {}

    def wait_idle(self, frames=2):
        return {}

    def state(self, filter=""):
        return {"panels": {"free": [200.0, 80.0, 900.0, 600.0], "items": []}}

    def call(self, cmd, **kw):
        self.calls.append((cmd, kw))
        return {"framed": True}


class FakeWalk(WalkJaw):
    def __init__(self, dims, zoom=1.0):
        self.selection: list[str] = []
        self.d = FakeDriver(self, zoom)
        self.dims = dims
        self.st: dict = {}
        self.ctx: dict = {}

    def refresh(self, *keys):
        self.st.update({
            "sketch": {"entities": [WALL]},
            "glyphs": [],
            "dims": self.dims,
            "selection": {"sketch": list(self.selection)},
            "window": {"size": [1280, 800]},
        })
        return self.st

    def _entities(self, kind=None):
        return [WALL]


def inside(pt, r, pad=0.0):
    return r[0] - pad <= pt[0] <= r[0] + r[2] + pad and r[1] - pad <= pt[1] <= r[1] + r[3] + pad


class WallSamples(unittest.TestCase):
    def test_unframed_wall_has_no_clickable_samples(self):
        # The repro pose: the 49 px wall is entirely inside the 20 and 45°
        # click areas. Before the fix the sampler returned 9 points there.
        w = FakeWalk([DIM_45, DIM_20])
        self.assertEqual(w.wall_screen_points(9), [])

    def test_samples_avoid_dimension_labels(self):
        w = FakeWalk([DIM_45, DIM_20], zoom=5.0)
        pts = w.wall_screen_points(9)
        self.assertEqual(len(pts), 9, "a framed wall has 9 clear samples")
        for p in pts:
            # The app claims hit_rect + 8 px (DIM_LABEL_PAD_PX) for the editor.
            self.assertFalse(inside(p, DIM_45["hit_rect"], 8.0), f"{p} in 45° label click area")
            self.assertFalse(inside(p, DIM_20["hit_rect"], 8.0), f"{p} in 20 label click area")

    def test_sampling_changes_no_selection(self):
        w = FakeWalk([DIM_45, DIM_20])
        before = list(w.selection)
        w.wall_screen_points(9)
        self.assertEqual(w.selection, before)
        self.assertEqual([c for c in w.d.calls if c[0] == "click"], [])

    def test_empty_canvas_click_stays_on_window(self):
        w = FakeWalk([DIM_45, DIM_20], zoom=5.0)
        self.assertFalse(hasattr(w, "window_size"))
        pt = w.empty_canvas_screen()
        self.assertGreaterEqual(pt[0], 0.0)
        self.assertGreaterEqual(pt[1], 0.0)
        self.assertLess(pt[0], 1280.0)
        self.assertLess(pt[1], 800.0)
        # Inside the chrome-free rect from FakeDriver.state, and not on the
        # framed wall (0.62,0.18 sat on the Ø45 head → Selected 2).
        self.assertGreaterEqual(pt[0], 200.0)
        self.assertLess(pt[0], 1100.0)
        wall_box = (min(WALL_SCREEN[0][0], WALL_SCREEN[1][0]) - 20,
                    min(WALL_SCREEN[0][1], WALL_SCREEN[1][1]) - 20,
                    max(WALL_SCREEN[0][0], WALL_SCREEN[1][0]) + 20,
                    max(WALL_SCREEN[0][1], WALL_SCREEN[1][1]) + 20)
        self.assertFalse(wall_box[0] <= pt[0] <= wall_box[2] and wall_box[1] <= pt[1] <= wall_box[3],
                         f"empty {pt} sits on the wall {WALL_SCREEN}")

    def test_frame_wall_targets_midpoint(self):
        w = FakeWalk([DIM_45])
        wid = w.frame_wall()
        self.assertEqual(wid, "wall")
        framed = [c for c in w.d.calls if c[0] == "frame_target"]
        self.assertEqual(len(framed), 1)
        mid = framed[0][1]["sketch"]
        self.assertAlmostEqual(mid[0], (207.07 + 221.32) / 2, places=3)
        self.assertAlmostEqual(mid[1], (-7.07 + 7.18) / 2, places=3)
        self.assertGreaterEqual(framed[0][1]["span"], 40.0)


if __name__ == "__main__":
    unittest.main()
