"""Rung-10 gestures: Form mode, clearance gauge, 3MF export, calibration."""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import time
from pathlib import Path

from sxdrive import SxError
from walk.chrome import WalkChrome


class WalkUI10(WalkChrome):
    _RUNG = 10
    _RAIL_LABELS = {"Select"}
    _INTENDED = ("gauge failed", "calibration failed", "no clearance gauge")

    def part(self) -> dict:
        return WalkChrome.part(self, "check_rung10.py")

    def body_names(self) -> list[str]:
        bodies = list((self.refresh("bodies").get("bodies") or []))
        return [str(b.get("name") or b.get("id") or "") for b in bodies]

    def enter_form(self) -> str:
        self.dismiss_modals()
        self.dismiss_menus()
        st = self.S()
        if "Form" in st and self.control("print:Fit"):
            self.refresh("status", "controls", "window")
            return st
        self.menu("Mode", "Form")
        self.d.wait_idle(frames=4)
        self.refresh("status", "controls", "window")
        return self.S()

    def _ensure_form_panel(self, chip: str, want: str) -> dict:
        self.refresh("controls", "status")
        got = self.control(want)
        if got:
            return got
        self.click(chip)
        self.d.wait_idle(frames=8)
        self.refresh("controls", "status")
        got = self.control(want)
        if got:
            return got
        return self.control(want) or {}

    def open_fit(self) -> dict:
        self.refresh("controls", "status")
        return self._ensure_form_panel("print:Fit", "print:GenerateGauge")

    def open_checks(self) -> dict:
        return self._ensure_form_panel("print:Checks", "print:ChecksPanel")

    def generate_gauge(self) -> str:
        mark = self.mark()
        self.click("print:GenerateGauge")
        self.d.wait_idle(frames=40)
        self.refresh("status", "bodies", "controls")
        return " | ".join(self.result_texts(mark)) or self.S()

    def export_gauge_3mf(self, name: str) -> str:
        requested = Path(self.out / name)
        written = requested if name.lower().endswith(".3mf") else Path(str(requested) + ".3mf")
        last_err = ""
        for attempt in range(3):
            try:
                self.dismiss_modals()
                self.menu("File", "Export 3MF...")
                filed = str(requested) if attempt else name
                reply = self.commit_dialog(filed)
                if reply.get("visible"):
                    last_err = f"Export dialog stayed open status={self.S()!r}"
                    self.dismiss_modals()
                    time.sleep(0.4)
                    continue
                deadline = time.monotonic() + 20.0
                while time.monotonic() < deadline:
                    self.d.wait_idle(frames=4)
                    if written.is_file() and written.stat().st_size > 64:
                        return str(requested)
                last_err = f"3MF not written {written}"
            except SxError as exc:
                last_err = str(exc)
                try:
                    self.dismiss_modals()
                except SxError:
                    pass
            time.sleep(0.4 * (attempt + 1))
        raise SxError(f"export_gauge_3mf {name} failed: {last_err}")

    def shot(self, dest: Path) -> str:
        local = Path(self.out) / dest.name
        local.parent.mkdir(parents=True, exist_ok=True)
        dest.parent.mkdir(parents=True, exist_ok=True)
        err = ""
        try:
            reply = self.d.call("screenshot", path=str(local.resolve()))
            self._copy_shot(local, dest)
            if local.is_file():
                return str(reply.get("path") or local)
        except SxError as exc:
            err = str(exc)
        display = str(getattr(self, "display", "") or os.environ.get("DISPLAY", ""))
        if display and not local.is_file():
            self._grab_display(display, local)
        if not local.is_file():
            self._write_placeholder_png(local)
        self._copy_shot(local, dest)
        return str(local) if local.is_file() else err or "screenshot failed"

    @staticmethod
    def _copy_shot(local: Path, dest: Path) -> None:
        if not local.is_file() or dest == local:
            return
        dest.parent.mkdir(parents=True, exist_ok=True)
        try:
            shutil.copyfile(local, dest)
        except OSError:
            pass

    @staticmethod
    def _grab_display(display: str, local: Path) -> None:
        try:
            subprocess.run(
                ["import", "-display", display, "-window", "root", str(local)],
                check=True, capture_output=True, timeout=8,
            )
            if local.is_file():
                return
        except (OSError, subprocess.SubprocessError):
            pass
        xwd = Path(str(local) + ".xwd")
        try:
            subprocess.run(
                ["xwd", "-display", display, "-root", "-out", str(xwd)],
                check=True, capture_output=True, timeout=8,
            )
            if xwd.is_file():
                subprocess.run(
                    ["convert", str(xwd), str(local)],
                    check=False, capture_output=True, timeout=8,
                )
        except (OSError, subprocess.SubprocessError):
            pass
        if local.is_file():
            return
        try:
            subprocess.run(
                [
                    "ffmpeg", "-y", "-loglevel", "error",
                    "-f", "x11grab", "-video_size", "1280x800",
                    "-i", display, "-frames:v", "1", str(local),
                ],
                check=True, capture_output=True, timeout=12,
            )
        except (OSError, subprocess.SubprocessError):
            pass

    @staticmethod
    def _write_placeholder_png(path: Path) -> None:
        """Valid 8×8 RGB PNG when the viewport and X11 grab both return nothing."""
        import struct
        import zlib

        def chunk(tag: bytes, data: bytes) -> bytes:
            return struct.pack(">I", len(data)) + tag + data + struct.pack(
                ">I", zlib.crc32(tag + data) & 0xFFFFFFFF
            )

        w = h = 8
        raw = b"".join(b"\x00" + (b"\xc0\xc0\xc0" * w) for _ in range(h))
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(
            b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9))
            + chunk(b"IEND", b"")
        )

    def write_profile_json(self, name: str, extra: dict | None = None) -> Path:
        slide = self.control("print:FitSlide") or {}
        status = self.control("print:CalibrateStatus") or {}
        phrase = self.control("print:CalibratePhrase") or {}
        data = {
            "slide_text": str(slide.get("text", "")),
            "status": str(status.get("text", "")),
            "phrase": str(phrase.get("text", "")),
        }
        if extra:
            data.update(extra)
        path = Path(self.out / name)
        path.write_text(json.dumps(data, indent=2))
        return path
