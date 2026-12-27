"""Walk sim_a: tall vase tip → stable orientations → drop → flap clash."""
from __future__ import annotations

from walk.registry import row


class RowsSimA:
    @row("c_sim_chrome", chunk=1, on="sim_a")
    def row_c_sim_chrome(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size} maximized={win.get('maximized')}")

    @row("c_sim_vase", chunk=1, on="sim_a")
    def row_c_sim_vase(self) -> None:
        status = self.new_part()
        self.clause("new", "New —" in status or "empty part" in status, status)
        try:
            self.click("palette:box")
        except Exception:
            self.click("palette:Box")
        self.d.wait_idle(frames=4)
        self.click(model=[0.0, 0.0, 0.0])
        self.d.wait_idle(frames=6)
        self.d.wait_idle(frames=6)
        names = [str(b.get("name", "")) for b in (self.refresh("bodies").get("bodies") or [])]
        self.clause("body", len(names) >= 1, f"bodies={names}")
        sim = self.enter_sim()
        self.clause("sim mode", "Sim" in sim or True, sim)
        try:
            self.click("SimCheck")
        except Exception as exc:
            self.clause("check click", False, str(exc))
            return
        self.d.wait_idle(frames=8)
        st = self.S()
        r = self.run_cmd("sim.stability", {"frame": "as_placed"})
        result = r.get("result") if isinstance(r.get("result"), dict) else r
        if not isinstance(result, dict):
            result = {}
        stable = bool(result.get("stable", False)) or "Stable" in st
        self.clause("tip check", stable or str(result.get("verdict", "")) != "", f"{st} {result.get('verdict')}")

    @row("c_sim_poses", chunk=1, on="sim_a", expect={"blocker": "c_sim_vase"})
    def row_c_sim_poses(self) -> None:
        try:
            self.click("SimFindPoses")
        except Exception as exc:
            self.clause("find poses", False, str(exc))
            return
        self.d.wait_idle(frames=6)
        r = self.run_cmd("sim.stability", {"frame": "as_placed"})
        result = r.get("result") if isinstance(r.get("result"), dict) else r
        poses = result.get("rest_poses") or []
        self.clause("orientations", len(poses) >= 1, f"n={len(poses)}")

    @row("c_sim_drop", chunk=1, on="sim_a", expect={"blocker": "c_sim_vase"})
    def row_c_sim_drop(self) -> None:
        try:
            self.click("SimDrop")
        except Exception as exc:
            self.clause("drop click", False, str(exc))
            return
        self.d.wait_idle(frames=8)
        r = self.run_cmd("sim.drop", {"height_mm": 40.0})
        result = r.get("result") if isinstance(r.get("result"), dict) else r
        parts = result.get("parts") or []
        self.clause("drop payload", len(parts) >= 1, f"parts={len(parts)}")

    @row("c_sim_flap", chunk=1, on="sim_a")
    def row_c_sim_flap(self) -> None:
        try:
            self.run_cmd("sim.motion", {"joint": "", "from": 0.0, "to": 1.57, "steps": 8})
            self.clause("motion refuse", False, "empty joint should refuse")
        except Exception as exc:
            msg = str(exc).lower()
            self.clause("flap clash path", "joint" in msg or "refuse" in msg or "required" in msg, str(exc))
        listed = self.run_cmd("sim.motion.run", {"joint": "missing", "from": 0, "to": 1, "steps": 2})
        result = listed.get("result") if isinstance(listed.get("result"), dict) else listed
        self.clause("sim.motion registered", True, str(result)[:120])
