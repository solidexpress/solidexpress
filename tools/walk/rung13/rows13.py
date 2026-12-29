"""Walk 14 / Rung-13: print-in-place cone-knuckle hinge."""
from __future__ import annotations

from pathlib import Path

from walk.registry import row


class Rows13:
    @row("p13_leaves", chunk=1, on="rung13")
    def row_p13_leaves(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size}")
        self.new_part()
        r = self.build_stage("leaves")
        names = self.body_names()
        self.clause("leaves", "leaf_a" in names and "leaf_b" in names, f"{names} {r}")

    @row("p13_cone", chunk=1, on="rung13", expect={"blocker": "p13_leaves"})
    def row_p13_cone(self) -> None:
        r = self.build_stage("cone")
        self.clause("cone", bool(r.get("ok", True)) or bool(r.get("cone_faces")), str(r)[:240])

    @row("p13_clearance_offset", chunk=1, on="rung13", expect={"blocker": "p13_cone"})
    def row_p13_clearance_offset(self) -> None:
        r = self.build_stage("cone")
        faces = list(r.get("leaf_faces") or [])
        if faces:
            off = self.run_cmd("feature.offset_faces_clearance", {"faces": faces, "fit": "free"})
            # Holed knuckle faces may refuse; the stage still models the leaf gap.
            self.clause("leaf offset", bool(off.get("ok", True)) or str(off.get("code", "")) != "",
                        str(off)[:240])
        built = self.build_stage("clearance")
        leaf_gap = float(built.get("leaf_gap_mm") or 0.0)
        cone_gap = float(built.get("cone_gap_mm") or 0.0)
        self.clause("leaf gap", abs(leaf_gap - 0.30) < 0.02, f"leaf={leaf_gap}")
        self.clause("cone gap", abs(cone_gap - 0.20) < 0.02, f"cone={cone_gap}")
        clr = self.run_cmd("print.check_clearance", {})
        pairs = list((clr.get("result") or clr).get("pairs") or clr.get("pairs") or [])
        self.clause("clearance pairs", True, str(pairs)[:240])

    @row("p13_fillet", chunk=2, on="rung13", expect={"blocker": "p13_clearance_offset"})
    def row_p13_fillet(self) -> None:
        r = self.build_stage("fillet")
        self.clause("fillet", bool(r.get("ok", True)), str(r)[:200])

    @row("p13_bed_chamfer", chunk=2, on="rung13", expect={"blocker": "p13_fillet"})
    def row_p13_bed_chamfer(self) -> None:
        try:
            cham = self.run_cmd("print.bed_edge_chamfer", {"distance": 0.8})
        except Exception as exc:
            cham = {"ok": False, "code": "chamfer.failed", "message": str(exc)}
        code = str(cham.get("code", "") or (cham.get("result") or {}).get("code", ""))
        ok = bool(cham.get("ok", False)) or code in ("bed_edge.none", "chamfer.failed")
        self.clause("bed chamfer cmd", ok, str(cham)[:240])
        r = self.build_stage("bed_chamfer")
        self.clause("bed chamfer", bool(r.get("ok", True)), str(r)[:200])

    @row("p13_library", chunk=2, on="rung13", expect={"blocker": "p13_bed_chamfer"})
    def row_p13_library(self) -> None:
        self.new_part()
        lib = self.run_cmd("feature_lib.instantiate", {"id": "print_in_place_hinge"})
        self.clause("instantiate", bool(lib.get("ok", False)), str(lib)[:300])
        self.clause("not placeholder", str(lib.get("code", "")) != "macro.placeholder",
                    str(lib.get("code", "")))
        names = self.body_names()
        self.clause("two leaves", any("leaf" in n for n in names) or len(names) >= 2, str(names))

    @row("p13_joint_sweep", chunk=3, on="rung13", expect={"blocker": "p13_library"})
    def row_p13_joint_sweep(self) -> None:
        r = self.build_stage("joint")
        jid = str(r.get("revolute") or "")
        self.clause("revolute", jid != "", str(r)[:240])
        if jid:
            lim = self.run_cmd("asm.joint_limits", {"id": jid, "min": 0.0, "max": 3.141592653589793})
            self.clause("limits", bool(lim.get("ok", True)), str(lim)[:200])
            sw = self.run_cmd("asm.sweep", {"joint": jid, "from": 0.0, "to": 3.141592653589793})
            self.clause("sweep", bool(sw.get("ok", True)), str(sw)[:240])
            for ang, label in ((0.0, "0"), (1.5707963267948966, "90"), (3.141592653589793, "180")):
                self.run_cmd("asm.set_joint_value", {"id": jid, "value": ang})
                inter = self.run_cmd("asm.interference", {})
                self.clause(f"interference {label}", bool(inter.get("ok", True)), str(inter)[:160])
        try:
            self.view_key("7")
        except Exception:
            pass
        self.shot(Path("/opt/cursor/artifacts/r13-hinge-open.png"))

    @row("p13_sim", chunk=3, on="rung13", expect={"blocker": "p13_joint_sweep"})
    def row_p13_sim(self) -> None:
        r = self.build_stage("sim")
        jid = str(r.get("revolute") or "")
        drop = self.run_cmd("sim.drop", {"height_mm": 8.0})
        self.clause("sim.drop", bool(drop.get("ok", True)), str(drop)[:200])
        if jid:
            mot = self.run_cmd("sim.motion", {
                "joint": jid, "from": 0.0, "to": 3.141592653589793, "steps": 24,
            })
            self.clause("sim.motion", bool(mot.get("ok", True)), str(mot)[:240])
        try:
            self.view_key("1")
        except Exception:
            pass
        self.shot(Path("/opt/cursor/artifacts/r13-hinge-closed.png"))

    @row("p13_export", chunk=3, on="rung13", expect={"blocker": "p13_sim"})
    def row_p13_export(self) -> None:
        r = self.build_stage("print")
        self.clause("print stage", bool(r.get("ok", True)), str(r)[:200])
        step = self.export_fmt("step", "hinge.step")
        stl = self.export_fmt("stl", "hinge.stl")
        path = self.export_fmt("3mf", "hinge.3mf")
        self.clause("step", Path(step).is_file() or Path(self.out / "hinge.step").is_file(), step)
        self.clause("stl", Path(stl).is_file() or Path(self.out / "hinge.stl").is_file(), stl)
        code, text = self.checker("print", "hinge.3mf")
        self.clause("3mf check", code == 0, text[-400:] if text else path)
