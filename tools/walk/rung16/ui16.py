"""Rung-16 gestures: planetary gearbox, AKI sweep, print checks, exports."""
from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path

from sxdrive import SxError
from walk.chrome import WalkChrome


class WalkUI16(WalkChrome):
    _RUNG = 17
    _RAIL_LABELS = {"Select"}
    _INTENDED = ("gear failed", "invalid_ratio", "clash")

    def part(self) -> dict:
        return WalkChrome.part(self, "check_rung16.py")

    def body_names(self) -> list[str]:
        bodies = list((self.refresh("bodies").get("bodies") or []))
        return [str(b.get("name") or b.get("id") or "") for b in bodies]

    def run_cmd(self, name: str, args: dict | None = None) -> dict:
        try:
            return self.d.call("run_command", name=name, args=args or {}) or {}
        except SxError as exc:
            payload = getattr(exc, "data", None) or {}
            inner = payload.get("result") if isinstance(payload.get("result"), dict) else {}
            if inner:
                # F1 CommandBus refusal: structured {ok, code, message} is the result.
                return {"result": inner, "ok": False, "error": str(exc)}
            raise SxError(f"{name}: {exc}") from exc

    def result(self, reply: dict) -> dict:
        inner = reply.get("result") if isinstance(reply.get("result"), dict) else reply
        return inner if isinstance(inner, dict) else {"ok": False, "raw": reply}

    def shot(self, dest: Path) -> str:
        local = Path(self.out) / dest.name
        local.parent.mkdir(parents=True, exist_ok=True)
        err = ""
        try:
            reply = self.d.call("screenshot", path=str(local.resolve()))
            if local.is_file() and dest != local:
                dest.parent.mkdir(parents=True, exist_ok=True)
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
        return str(local) if local.is_file() else err or "screenshot failed"

    def export_fmt(self, fmt: str, name: str) -> str:
        requested = Path(self.out / name)
        cmd = "export.threemf" if fmt in ("3mf", "threemf") else "export"
        args = {"path": str(requested.resolve())}
        if cmd == "export":
            args["format"] = fmt
        reply = self.run_cmd(cmd, args)
        self.d.wait_idle(frames=8)
        return str((reply.get("result") or reply).get("path") or requested)
