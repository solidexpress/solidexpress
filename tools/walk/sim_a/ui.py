"""Sim walk UI: CommandBus + Sim rail clicks."""
from __future__ import annotations

from sxdrive import SxError
from walk.chrome import WalkChrome


class WalkUISimA(WalkChrome):
    _RUNG = 13
    _RAIL_LABELS = {"Select"}
    _INTENDED = ("sim failed", "no document")

    def part(self) -> dict:
        return WalkChrome.part(self, "check_sim_a.py")

    def run_cmd(self, name: str, args: dict | None = None) -> dict:
        try:
            return self.d.call("run_command", name=name, args=args or {}) or {}
        except SxError as exc:
            raise SxError(f"{name}: {exc}") from exc

    def enter_sim(self) -> str:
        self.run_cmd("mode.menu", {"id": 4})
        self.d.wait_idle(frames=4)
        self.refresh("status", "controls")
        return self.S()
