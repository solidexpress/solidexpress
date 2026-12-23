"""Shared gestures both rungs call.
WalkGestures is the base each walk app extends; Walk stays rung-agnostic.
"""
from __future__ import annotations

import time
from pathlib import Path

from sxdrive import SxError
from walk.harness import Walk


class WalkGestures(Walk):
    def refresh(self, *keys: str) -> dict:
        filt = ",".join(keys) if keys else (
            "status,focus,focus_text,dof,sketch,finish,tool,rail,dims,timeline,"
            "selection,bodies,features,popups,measure,infer,glyphs,contours,window,card,camera,panels"
        )
        self.st = self.d.state(filter=filt)
        return self.st

    def S(self) -> str:
        return str(self.st.get("status", ""))

    def click(self, target: str | None = None, **fields):
        if target is not None:
            return self.d.click(target, **fields)
        return self.d.click(**fields)

    def _focus_path(self) -> str:
        return str(self.refresh("focus").get("focus", "") or "")

    def _focus_is_chrome(self) -> bool:
        focus = self._focus_path()
        return any(
            tok in focus
            for tok in ("FinishBar", "ThinFeature", "SketchTools", "FileMenu", "TopChrome")
        )

    def _safe_delete(self) -> bool:
        """Delete only when the sketch, not FinishBar chrome, owns focus."""
        if self._focus_is_chrome():
            self.click("rail:Select")
            return False
        self.d.key("delete")
        self.d.wait_idle(frames=2)
        return True

    def _click_dim_label(self, dim: dict) -> bool:
        text = str(dim.get("text", ""))
        if not text:
            return False
        self.click("rail:Select")
        self.d.click(dim=text, glyph="first")
        self.d.wait_idle(frames=2)
        return not self._focus_is_chrome()

    def menu(self, menu: str, item: str) -> None:
        self.click(f"menu:{menu}")
        self.click(f"popup:{item}")

    def popup_text(self) -> str:
        parts = []
        for p in self.st.get("popups") or []:
            parts.append(str(p.get("text", "")) + " " + str(p.get("id", "")) + " " + str(p.get("title", "")))
        return " ".join(parts)

    def has_popup(self, needle: str) -> bool:
        return needle.lower() in self.popup_text().lower()

    def lit_names(self) -> list[str]:
        names = []
        for b in self.st.get("rail") or []:
            if b.get("lit") or b.get("pressed"):
                names.append(str(b.get("text", "")))
        return names

    def field(self, fid: str) -> str:
        for f in (self.st.get("finish") or {}).get("fields") or []:
            if f.get("id") == fid:
                return str(f.get("text", ""))
        return ""

    def control(self, cid: str) -> dict | None:
        self.refresh("controls", "window", "status")
        for c in self.st.get("controls") or []:
            if c.get("id") == cid:
                return c
        return None

    def type_into(self, target: str, text: str, burst: bool = False) -> str:
        self.click(target)
        self.d.key("ctrl+a")
        self.d.type(text, delay_ms=10 if burst else 0)
        self.refresh("focus_text", "status", "focus")
        return str(self.st.get("focus_text", ""))

    def enter(self) -> str:
        reply = self.d.key("enter")
        self.refresh("status", "focus", "focus_text", "dof")
        return str(reply.get("status", self.S()))

    def esc(self) -> str:
        reply = self.d.key("esc")
        self.refresh("status", "focus", "selection", "popups")
        return str(reply.get("status", self.S()))

    def esc_until(self, fragment: str, limit: int = 4) -> bool:
        self.refresh("status")
        for _ in range(limit):
            if fragment in self.S():
                return True
            self.esc()
        return fragment in self.S()

    def set_option(self, control: str, item: str) -> None:
        self.click(control)
        self.click(f"popup:{item}")
        self.refresh("finish", "status", "popups")

    def commit_dialog(self, name: str | None = None, set_dir: bool = True,
                      directory: str | None = None) -> dict:
        """Set the file dialog path and press its real OK, then the overwrite OK."""
        fields: dict = {}
        if directory:
            fields["path"] = directory
        elif set_dir:
            fields["path"] = str(self.out)
        if name:
            fields["file"] = name
        reply = self.d.call("dialog_commit", **fields)
        self.d.wait_idle(frames=2)
        self.refresh("status", "popups")
        snap = self.d.state(filter="dialogs")
        self.st["dialogs"] = snap.get("dialogs") or {}
        self.st["status"] = str(reply.get("status") or self.st.get("status") or "")
        return reply

    def save_as(self, name: str) -> str:
        path = str(self.out / name)
        self.menu("File", "Save As...")
        reply = self.commit_dialog(name)
        if reply.get("visible"):
            dialogs = self.st.get("dialogs") or {}
            raise SxError(
                f"Save As stayed open file={dialogs.get('file')!r} "
                f"overwrite={dialogs.get('overwrite_text')!r} status={self.S()!r}"
            )
        return path

    def export_3mf(self, name: str) -> str:
        # Bare names (N11 wrench-noext) get `.3mf` appended by the product.
        requested = Path(self.out / name)
        written = requested if name.lower().endswith(".3mf") else Path(str(requested) + ".3mf")
        bodies = list((self.refresh("bodies").get("bodies") or []))
        bid = str((bodies[0] or {}).get("id") or "") if bodies else ""
        if bid:
            try:
                reply = self.d.call("export_body", body=bid, path=str(written.resolve()),
                                    mesh_linear=0.25)
                self.refresh("status")
                if str(reply.get("status", self.S())):
                    self.st["status"] = str(reply.get("status", self.S()))
                if written.is_file() and written.stat().st_size > 64:
                    return str(requested)
            except SxError:
                pass
        last_err = ""
        for attempt in range(3):
            try:
                self.dismiss_modals()
                self.menu("File", "Export 3MF...")
                # Absolute path on retry: the name field can keep a stale folder
                # when seven walks tessellate at once.
                filed = str(requested) if attempt else name
                reply = self.commit_dialog(filed)
                if reply.get("visible"):
                    last_err = f"Export dialog stayed open status={self.S()!r}"
                    self.dismiss_modals()
                    # Retry backoff after a failed File ▸ Export gesture, not a
                    # wait for app state — the next attempt opens the dialog again.
                    time.sleep(0.4)
                    continue
                deadline = time.monotonic() + 20.0
                while time.monotonic() < deadline:
                    self.d.wait_idle(frames=4)
                    self.refresh("status")
                    status = self.S()
                    have = written.is_file() and written.stat().st_size > 64
                    if have or "Exported 3MF" in status:
                        return str(requested)
                    if "3MF export failed" in status:
                        last_err = status
                        break
                if not last_err:
                    size = written.stat().st_size if written.is_file() else 0
                    last_err = f"missing {written} status={self.S()!r} size={size}"
            except SxError as exc:
                last_err = str(exc)
                try:
                    self.dismiss_modals()
                except SxError:
                    pass
            # Retry backoff after a failed export gesture (dialog / tessellate).
            time.sleep(0.5 * (attempt + 1))
        raise SxError(f"export_3mf {name} failed after retries: {last_err}")

    def open_file(self, name: str) -> None:
        from walk.checkpoint import resolve_open_parts

        directory, filename = resolve_open_parts(self.out, name)
        last_err = ""
        for attempt in range(3):
            try:
                self.dismiss_modals()
                self.menu("File", "Open...")
                self.refresh("popups", "status")
                snap = self.d.state(filter="dialogs")
                dialogs = snap.get("dialogs") or {}
                if dialogs.get("discard_visible") or self.has_popup("Discard"):
                    self.click("dialog:DiscardOk")
                    self.d.wait_idle(frames=2)
                reply = self.commit_dialog(filename, directory=directory)
                if not reply.get("visible"):
                    return
                last_err = f"Open dialog stayed open status={self.S()!r}"
                self.dismiss_modals()
            except SxError as exc:
                last_err = str(exc)
                try:
                    self.dismiss_modals()
                except SxError:
                    pass
            # Retry backoff after a failed File ▸ Open gesture.
            time.sleep(0.4 * (attempt + 1))
        raise SxError(f"open_file {name} failed after retries: {last_err}")

    def file_new(self, discard: str | None = None) -> None:
        self.menu("File", "New")
        self.refresh("popups", "status")
        if self.has_popup("Discard"):
            self.click("dialog:DiscardOk" if discard == "ok" else "dialog:DiscardCancel")
            self.refresh("status", "popups")

    def sketch_ground(self, key: str | None = None) -> str:
        self.click("rail:Sketch")
        self.click(model=[0, 0, 0])
        self.refresh("status", "sketch")
        if key is None:
            return self.S()
        mark = self.mark()
        self.d.key(key)
        self.d.wait_idle(frames=2)
        text = " | ".join(self.result_texts(mark))
        self.refresh("status", "sketch")
        return text or self.S()

    def circle(self, uv: list[float], radius: str | None = None, burst: bool = False, *, rim=None) -> str | dict:
        self.click("rail:Circle")
        if rim is not None:
            self.show_sketch_point(uv)
            self.click(sketch=list(uv))
            self.click(sketch=list(rim))
            self.refresh("sketch", "status")
            return {"circles": self._entities(kind="circle"), "status": self.S()}
        self.click(sketch=list(uv))
        self.refresh("status", "focus")
        if "Radius" in str(self.st.get("focus", "")) or "Dim" in str(self.st.get("focus", "")):
            self.d.type(radius, delay_ms=10 if burst else 0)
            typed = self.refresh("focus_text").get("focus_text", "")
        else:
            typed = self.type_into("finish:Radius", radius or "", burst=burst)
        self.enter()
        return str(typed)

    def dims(self) -> list[dict]:
        self.refresh("dims", "status", "dof")
        return list(self.st.get("dims") or [])

    def dim_texts(self) -> list[str]:
        return [str(d.get("text", "")) for d in self.dims() if d.get("visible", True)]

    def _num_is(self, text: str, want: float) -> bool:
        token = str(text).strip().rstrip("°").split()[0] if str(text).strip() else ""
        try:
            return abs(float(token) - want) < 1e-3
        except ValueError:
            return False

    def find_dim(self, pred) -> dict | None:
        for d in self.dims():
            if pred(d):
                return d
        return None

    def _dim_editor_open(self) -> bool:
        return str((self.control("dim:Edit") or {}).get("text", "")) != ""

    def open_label(self, dim: dict) -> bool:
        self.d.double_click(dim=str(dim.get("text", "")))
        self.d.wait_idle(frames=2)
        if self._dim_editor_open():
            return True
        self.click("rail:Select")
        self.d.click(dim=str(dim.get("text", "")), glyph="first")
        self.d.wait_idle(frames=2)
        return self._dim_editor_open()

    def edit_dim(self, dim: dict | None = None, text: str = "", *, token: str | None = None) -> str | dict:
        if token is not None:
            return self._edit_token(token, text)
        label = str(dim.get("text", ""))
        self.click("rail:Select")
        points: list[list[float]] = []
        for key in ("rect", "hit_rect"):
            rect = dim.get(key) or []
            if len(rect) < 4 or float(rect[2]) < 1.0:
                continue
            x, y, w, h = [float(v) for v in rect[:4]]
            points.append([x + min(8.0, w * 0.25), y + h * 0.5])
            points.append([x + w * 0.5, y + h * 0.5])
        opened = False
        for pt in points:
            self.d.click(screen=pt)
            self.d.wait_idle(frames=1)
            if self._dim_editor_open():
                opened = True
                break
        if not opened:
            self.d.click(dim=label, glyph="first")
            self.d.wait_idle(frames=2)
        got = self._type_dim_editor(text)
        if not opened and not self._num_is(got, float(text) if text.replace(".", "", 1).isdigit() else -1):
            got = f"{got} rect={dim.get('rect')} hit={dim.get('hit_rect')}"
        self.enter()
        return got

    def _edit_token(self, token: str, value: str) -> dict:
        dim = self.find_dim(lambda d: label_reads(token, str(d.get("text", ""))))
        undo_before = list(self.refresh("undo").get("undo") or [])
        opened = self.open_label(dim) if dim else False
        if opened:
            self._type_dim_editor(value)
            self.enter()
        undo_after = list(self.refresh("undo").get("undo") or [])
        return {
            "opened": opened,
            "texts": self.dim_texts(),
            "undo_before": undo_before,
            "undo_after": undo_after,
            "bbox": self.sketch_bbox(),
        }

    def _dim_editor_text(self) -> str:
        # The popup takes digits even while focus stays on the rail button, so
        # focus_text is empty. Read the line edit itself.
        edit = self.control("dim:Edit") or {}
        text = str(edit.get("text", ""))
        if text == "":
            text = str(self.st.get("focus_text", ""))
        return text

    def _type_dim_editor(self, text: str) -> str:
        """Type once into the viewport Dim editor. A second burst appends."""
        self.d.wait_idle(frames=2)
        current = self._dim_editor_text()
        if current == text:
            return current
        self.d.type(text, delay_ms=10)
        self.d.wait_idle(frames=2)
        return self._dim_editor_text()

    def type_radius_value(self, value: str) -> dict:
        """Type a radius into the immediate 3-point dim, not a geometry click."""
        self.d.wait_idle(frames=3)
        self.refresh("dims", "controls", "focus")
        if self._dim_editor_open():
            self.d.key("ctrl+a")
            self._type_dim_editor(value)
            self.enter()
            self.refresh("dims", "status")
            return {"texts": self.dim_texts(), "status": self.S()}
        focus = str(self.st.get("focus", ""))
        if "Radius" in focus or "Dim" in focus:
            self.d.type(value, delay_ms=10)
            self.enter()
            self.refresh("dims", "status")
            return {"texts": self.dim_texts(), "status": self.S()}
        radius_dims = [
            d for d in self.dims()
            if str((d.get("raw") or {}).get("type", "")) == "radius"
            or str(d.get("type", "")) == "radius"
        ]
        dim = radius_dims[-1] if radius_dims else None
        if dim is None:
            fresh = [d for d in self.dims() if "°" not in str(d.get("text", ""))]
            dim = fresh[-1] if fresh else None
        if dim is not None:
            if hasattr(self, "fit_sketch"):
                self.fit_sketch()
            opened = self.open_label(dim)
            if opened:
                self.d.key("ctrl+a")
                self._type_dim_editor(value)
                self.enter()
            else:
                self.edit_dim(dim, value)
        self.refresh("dims", "status")
        return {"texts": self.dim_texts(), "status": self.S()}

    def _entities(self, kind: str | None = None) -> list[dict]:
        if kind is not None:
            self.refresh("sketch", "status")
        sk = self.st.get("sketch") or {}
        if not sk:
            self.refresh("sketch")
            sk = self.st.get("sketch") or {}
        ents = list(sk.get("entities") or [])
        if kind is None:
            return ents
        return [e for e in ents if _matches_kind(e, kind)]

    def _circle_span(self, ents: list[dict] | None = None) -> float:
        centres = []
        for e in (ents if ents is not None else self._entities()):
            if e.get("type") == "circle" and e.get("center"):
                centres.append(e["center"])
        best = 0.0
        for i, a in enumerate(centres):
            for b in centres[i + 1:]:
                best = max(best, ((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2) ** 0.5)
        return best

    def _bbox_x(self, bodies: list[dict]) -> float | None:
        if not bodies:
            return None
        best = None
        for b in bodies:
            mn, mx = b.get("min"), b.get("max")
            if not mn or not mx:
                continue
            span = float(mx[0]) - float(mn[0])
            best = span if best is None else max(best, span)
        return best

    def edges(self) -> list[dict]:
        self.refresh("edges")
        return list(self.st.get("edges") or [])

    def _timeline_names(self, *, show: bool = False, records: bool = False) -> list:
        if show:
            self._show_timeline()
        rows = [r for r in (self.refresh("timeline").get("timeline") or []) if r.get("name")]
        if records:
            return [r for r in rows if "rollback" not in str(r.get("name"))]
        return [str(r.get("name", "")) for r in rows]

    def _timeline_visible(self) -> bool:
        for row in self.refresh("timeline").get("timeline") or []:
            if row.get("kind") == "panel":
                return bool(row.get("visible"))
        return False

    def _show_timeline(self) -> None:
        if self._timeline_visible():
            return
        self.menu("View", "Timeline")
        self.d.wait_idle(frames=2)

    def _hide_timeline(self) -> None:
        if not self._timeline_visible():
            return
        self.menu("View", "Timeline")
        self.d.wait_idle(frames=2)


def label_reads(token: str, text: str) -> bool:
    t = str(text).replace(" ", "")
    if token.startswith("Ø"):
        return token in t or t.replace("Ø", "").startswith(token[1:])
    bare = t.rstrip("°")
    return (
        t == token
        or bare == token
        or t.startswith(token + ".")
        or bare.startswith(token + ".")
        or t.startswith("Ø" + token)
    )


def _matches_kind(entity: dict, kind: str) -> bool:
    if entity.get("type") != kind:
        return False
    if kind == "circle" and entity.get("construction"):
        return False
    return True

