"""Jaw basis, wall screen samples, badge rectangles."""
from __future__ import annotations

from sxdrive import SxError

class WalkJaw:
    def jaw_basis(self) -> None:
        h = self.d.project(sketch=[200, 0])["screen"]
        ux = self.d.project(sketch=[201, 0])["screen"]
        uy = self.d.project(sketch=[200, 1])["screen"]
        self.ctx["H"] = h
        self.ctx["s"] = ((ux[0] - h[0]) ** 2 + (ux[1] - h[1]) ** 2) ** 0.5
        self.ctx["ux"] = [ux[0] - h[0], ux[1] - h[1]]
        self.ctx["uy"] = [uy[0] - h[0], uy[1] - h[1]]

    def _badge_rects(self) -> list[list[float]]:
        rects = []
        for g in self.st.get("glyphs") or []:
            r = g.get("rect") or []
            if len(r) >= 4 and float(r[2]) > 1.0 and float(r[3]) > 1.0:
                rects.append([float(v) for v in r[:4]])
        return rects

    def _label_rects(self) -> list[list[float]]:
        """Dimension label hit areas (45°, 20, 22.5 ...) as the app tests them.

        A click inside a label's padded rect opens that dimension's editor
        instead of picking the curve under it (sketch_mode._dimension_claims_click).
        The bridge reports that area as hit_rect; fall back to the text rect.
        """
        rects = []
        for d in self.st.get("dims") or []:
            r = d.get("hit_rect") or d.get("rect") or []
            if len(r) >= 4 and float(r[2]) > 1.0 and float(r[3]) > 1.0:
                rects.append([float(v) for v in r[:4]])
        return rects

    def _longest_wall(self):
        """(length, start, dx, dy, id) of the longest slanted profile line, or None."""
        best = None
        for e in self._entities():
            if str(e.get("type", "")) != "line" or e.get("construction"):
                continue
            a, b = e.get("start"), e.get("end")
            if not a or not b:
                continue
            dx = float(b[0]) - float(a[0])
            dy = float(b[1]) - float(a[1])
            length = (dx * dx + dy * dy) ** 0.5
            if length < 4.0 or abs(dy) < 0.5:
                continue
            if best is None or length > best[0]:
                best = (length, a, dx, dy, str(e.get("id", "")))
        return best

    def empty_canvas_screen(self) -> list[float]:
        """A visible empty canvas point after frame_wall zoom.

        Sketch mm (300, 80) projects off-window once the wall is framed
        (N21b README: clear-selection click at (1585, −477)). Use the
        chrome-free canvas instead so the click still lands on screen.
        Walk 1 is WalkUI, not WalkChrome — do not call window_size().
        """
        w, h = 1280.0, 800.0
        try:
            raw = ((self.refresh("window").get("window") or {}).get("size") or [])
            if len(raw) >= 2:
                w, h = float(raw[0]), float(raw[1])
        except (SxError, TypeError, ValueError, KeyError, IndexError, AttributeError):
            pass
        corners: list[list[float]] = []
        try:
            st = self.d.state(filter="panels")
            free = ((st or {}).get("panels") or {}).get("free") or []
            if len(free) >= 4 and float(free[2]) > 80.0 and float(free[3]) > 80.0:
                # 0.62,0.18 sat on the Ø45 head after frame_wall (N21b 0/9
                # "Selected 2"). Corners of the free rect stay on the grid.
                for fx, fy in ((0.92, 0.12), (0.92, 0.82), (0.12, 0.12), (0.12, 0.82)):
                    corners.append([
                        float(free[0]) + float(free[2]) * fx,
                        float(free[1]) + float(free[3]) * fy,
                    ])
        except SxError:
            pass
        if not corners:
            corners = [[max(220.0, w * 0.90), max(96.0, h * 0.12)]]
        avoid: list[list[float]] = []
        wall = self._longest_wall()
        if wall is not None:
            _length, a, dx, dy, _wid = wall
            for t in (0.0, 0.5, 1.0):
                try:
                    avoid.append(self.d.project(sketch=[
                        float(a[0]) + dx * t, float(a[1]) + dy * t,
                    ])["screen"])
                except (SxError, TypeError, KeyError, IndexError):
                    pass
        def _score(pt: list[float]) -> float:
            if self._panel_covers_screen(pt):
                return -1.0
            if not avoid:
                return 0.0
            return min((pt[0] - q[0]) ** 2 + (pt[1] - q[1]) ** 2 for q in avoid)
        return max(corners, key=_score)

    def frame_wall(self) -> str:
        """Zoom onto the longest jaw wall before picking it (test-design rule).

        Rung 1 has no fit_sketch, so N21b used whatever zoom earlier rows left.
        At the whole-part zoom (~2.4 px/mm) the 20 mm wall is ~49 px and the
        45° label covers most of it. Returns the wall's entity id.
        """
        self.refresh("sketch")
        wall = self._longest_wall()
        if wall is None:
            return ""
        length, a, dx, dy, wid = wall
        mid = [float(a[0]) + dx * 0.5, float(a[1]) + dy * 0.5]
        self.d.call("frame_target", sketch=mid, span=float(max(length * 2.4, 40.0)))
        # The bridge replies after the camera tween settles; a few more frames
        # so labels and glyph rects are laid out for the new pose.
        self.d.wait_idle(frames=3)
        return wid

    def wall_click_screen(self) -> list[float] | None:
        """N21b's working wall point, re-projected for the current camera."""
        uv = self.ctx.get("wall_click_uv")
        if not (isinstance(uv, list) and len(uv) >= 2):
            return None
        try:
            return self.d.project(sketch=[float(uv[0]), float(uv[1])])["screen"]
        except (SxError, TypeError, KeyError):
            return None

    def _panel_covers_screen(self, screen) -> bool:
        try:
            st = self.d.state(filter="panels")
        except SxError:
            return False
        panels = (st or {}).get("panels") or {}
        x, y = float(screen[0]), float(screen[1])
        for rec in panels.get("items") or []:
            r = rec.get("rect") or []
            if len(r) < 4:
                continue
            if r[0] <= x <= r[0] + r[2] and r[1] <= y <= r[1] + r[3]:
                return True
        return False

    def _in_badge(self, pt: list[float], rects: list[list[float]], pad: float = 2.0) -> bool:
        x, y = float(pt[0]), float(pt[1])
        for r in rects:
            if r[0] - pad <= x <= r[0] + r[2] + pad and r[1] - pad <= y <= r[1] + r[3] + pad:
                return True
        return False

    def wall_screen_points(self, count: int = 9) -> list[list[float]]:
        """Screen samples along the two longest slanted walls, outside badge rects."""
        self.refresh("sketch", "glyphs", "dims")
        badges = self._badge_rects()
        labels = self._label_rects()
        lines = []
        for e in self._entities():
            if str(e.get("type", "")) != "line" or e.get("construction"):
                continue
            a, b = e.get("start"), e.get("end")
            if not a or not b:
                continue
            dx = float(b[0]) - float(a[0])
            dy = float(b[1]) - float(a[1])
            length = (dx * dx + dy * dy) ** 0.5
            if length < 4.0 or abs(dy) < 0.5:
                continue
            lines.append((length, a, dx, dy))
        lines.sort(key=lambda row: row[0], reverse=True)
        # One wall. The other long edge's projection is not always pickable
        # after the checklist zoom, and the safe band is only a few pixels wide.
        lines = lines[:1]
        points: list[list[float]] = []
        # Sketch-plane mm of each returned point, same order. A screen point
        # goes stale when the camera moves; rows that reuse a sample later
        # re-project this instead (1-N21b: L12/N24b reused N21b's pixels).
        self._wall_uvs: list[list[float]] = []
        # Walk the wall and keep samples that are clear of badge rects.
        # A fixed 0.21–0.37 band sits under the perpendicular glyph at
        # 1280×800; the middle of the same wall is still a plain entity pick.
        frac = 0.12
        while frac <= 0.88:
            for _length, a, dx, dy in lines:
                uv = [float(a[0]) + dx * frac, float(a[1]) + dy * frac]
                try:
                    screen = self.d.project(sketch=uv)["screen"]
                except SxError:
                    continue
                # A point on the rect's edge still hits the glyph after the
                # click is reprojected. Keep a few pixels of clearance.
                if self._in_badge(screen, badges, pad=6.0):
                    continue
                # Dimension labels are badges too: a click there edits the
                # dimension, it does not pick the wall (1-N21b, "Dim: 45.0").
                # The app claims hit_rect plus an 8 px pad (DIM_LABEL_PAD_PX),
                # so keep 10 px off it.
                if self._in_badge(screen, labels, pad=10.0):
                    continue
                if self._panel_covers_screen(screen):
                    continue
                # Coincident marks are hidden until the pointer is near the
                # vertex. Hover and skip a sample that lands in the badge.
                # Pad 0: a 6 px pad covers the whole short wall at 1920×1200.
                try:
                    self.d.hover(screen=screen)
                    self.d.wait_idle(frames=1)
                    self.refresh("glyphs")
                except SxError:
                    pass
                if self._in_badge(screen, self._badge_rects(), pad=0.0):
                    continue
                # 2 px apart. The clear span beside a vertex badge is only
                # about 20 px, and a 3 px gap cannot fit 8 samples in it.
                if any((screen[0] - p[0]) ** 2 + (screen[1] - p[1]) ** 2 < 4.0 for p in points):
                    continue
                points.append(screen)
                self._wall_uvs.append(uv)
                if len(points) >= count:
                    return points
            frac += 0.02
        return points

    def _jaw_wall_screen(self, along: float) -> list[float]:
        pts = self.wall_screen_points(1)
        if pts:
            # Prefer the requested fraction when a wall projects cleanly.
            self.refresh("sketch", "glyphs")
            badges = self._badge_rects()
            for e in self._entities():
                if str(e.get("type", "")) != "line":
                    continue
                a, b = e.get("start"), e.get("end")
                if not a or not b:
                    continue
                dx = float(b[0]) - float(a[0])
                dy = float(b[1]) - float(a[1])
                if dx * dx + dy * dy < 25.0 or abs(dy) < 1.0:
                    continue
                screen = self.d.project(sketch=[float(a[0]) + dx * along, float(a[1]) + dy * along])["screen"]
                if not self._in_badge(screen, badges):
                    return screen
            return pts[0]
        if "H" not in self.ctx:
            self.jaw_basis()
        return self.jaw_px(10, -6)

    def jaw_px(self, du: float, dv: float) -> list[float]:
        if "H" not in self.ctx:
            self.jaw_basis()
        h = self.ctx["H"]
        ux = self.ctx["ux"]
        uy = self.ctx["uy"]
        return [h[0] + du * ux[0] + dv * uy[0], h[1] + du * ux[1] + dv * uy[1]]

    def pick_mouth(self) -> str:
        """Cut after the jaw is open. Through All is the region-pick default;
        the walk keeps Up To Surface + Opposite so thickness 10→14 stays
        through (sketch plane on the old top face)."""
        self.set_option("finish:Op", "Cut")
        self.set_option("finish:End", "Up To Surface")
        try:
            self.click("finish:OppositeFace")
        except SxError:
            pass
        self.refresh("status", "finish")
        return self.S()

    def head_px(self) -> float:
        a = self.d.project(sketch=[200 - 22.5, 0])["screen"]
        b = self.d.project(sketch=[200 + 22.5, 0])["screen"]
        return ((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2) ** 0.5
