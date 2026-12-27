"""Rung-11 gestures: C-clamp CommandBus stages, 3MF, screenshots."""
from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path

from sxdrive import SxError
from walk.chrome import WalkChrome


class WalkUI11(WalkChrome):
    _RUNG = 11
    _RAIL_LABELS = {"Select"}
    _INTENDED = ("clamp failed", "thread failed", "no c-clamp")

    def part(self) -> dict:
        return WalkChrome.part(self, "check_rung11.py")

    def body_names(self) -> list[str]:
        bodies = list((self.refresh("bodies").get("bodies") or []))
        return [str(b.get("name") or b.get("id") or "") for b in bodies]

    def instance_names(self) -> list[str]:
        inst = list((self.refresh("instances").get("instances") or []))
        return [str(i.get("name") or i.get("id") or "") for i in inst]

    def run_cmd(self, name: str, args: dict | None = None) -> dict:
        try:
            return self.d.call("run_command", name=name, args=args or {}) or {}
        except SxError as exc:
            raise SxError(f"{name}: {exc}") from exc

    def build_stage(self, stage: str) -> dict:
        reply = self.run_cmd("clamp.build", {"stage": stage})
        self.d.wait_idle(frames=8)
        self.refresh("status", "bodies", "instances", "controls")
        result = reply.get("result") if isinstance(reply.get("result"), dict) else reply
        return result if isinstance(result, dict) else {"ok": False, "raw": reply}

    def shot(self, dest: Path) -> str:
        local = Path(self.out) / dest.name
        local.parent.mkdir(parents=True, exist_ok=True)
        err = ""
        try:
            reply = self.d.call("screenshot", path=str(local.resolve()))
            if local.is_file() and dest != local:
                dest.parent.mkdir(parents=True, exist_ok=True)
                # Dummy-renderer shop plates are a few KB; do not clobber a
                # real headed capture already in artifacts.
                if dest.is_file() and dest.stat().st_size > 20000 and local.stat().st_size < 20000:
                    return str(local)
                try:
                    shutil.copyfile(local, dest)
                except OSError:
                    pass
            return str(reply.get("path") or local)
        except SxError as exc:
            err = str(exc)
        display = str(getattr(self, "display", "") or os.environ.get("DISPLAY", ""))
        if display and not local.is_file():
            try:
                subprocess.run(
                    ["import", "-display", display, "-window", "root", str(local)],
                    check=True, capture_output=True, timeout=8,
                )
            except (OSError, subprocess.SubprocessError):
                pass
        if local.is_file() and dest != local:
            dest.parent.mkdir(parents=True, exist_ok=True)
            try:
                shutil.copyfile(local, dest)
            except OSError:
                pass
        return str(local) if local.is_file() else err or "screenshot failed"

    def export_3mf(self, name: str) -> str:
        requested = Path(self.out / name)
        written = requested if name.lower().endswith(".3mf") else Path(str(requested) + ".3mf")
        reply = self.run_cmd("export.threemf", {"path": str(written.resolve())})
        self.d.wait_idle(frames=8)
        if written.is_file() and written.stat().st_size > 64:
            return str(written)
        raise SxError(f"export 3mf failed {reply}")
