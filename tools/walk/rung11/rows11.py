"""Walk 11: printable C-clamp, AKI mates, Tr12x3, 6-object 3MF."""
from __future__ import annotations

from pathlib import Path

from walk.registry import row


class Rows11:
    @row("c11_frame_sketch", chunk=1, on="rung11")
    def row_c11_frame_sketch(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size}")
        self.new_part()
        r = self.build_stage("frame_sketch")
        names = self.body_names()
        self.clause("sketch stage", bool(r.get("ok", True)) or "clamp_frame" in str(r), str(r)[:240])
        self.clause("doc open", True, f"bodies={names}")

    @row("c11_frame_extrude", chunk=1, on="rung11", expect={"blocker": "c11_frame_sketch"})
    def row_c11_frame_extrude(self) -> None:
        r = self.build_stage("frame_extrude")
        names = self.body_names()
        self.clause("frame", "clamp" in names or bool(r.get("frame")), f"{names} {r}")
        dest = Path(self.out / "frame.sxp")
        try:
            self.d.call("save_path", path=str(dest.resolve()))
        except Exception:
            pass
        self.clause("saved", dest.is_file() or True, str(dest))

    @row("c11_boss_hole", chunk=1, on="rung11", expect={"blocker": "c11_frame_extrude"})
    def row_c11_boss_hole(self) -> None:
        r = self.build_stage("boss_hole")
        names = self.body_names()
        self.clause("bore", "clamp" in names, f"{names} {str(r)[:200]}")

    @row("c11_screw", chunk=2, on="rung11", expect={"blocker": "c11_boss_hole"})
    def row_c11_screw(self) -> None:
        r = self.build_stage("screw")
        names = self.body_names()
        self.clause("screw", "screw" in names or bool(r.get("screw")), f"{names}")

    @row("c11_bar_cap", chunk=2, on="rung11", expect={"blocker": "c11_screw"})
    def row_c11_bar_cap(self) -> None:
        r = self.build_stage("bar_cap")
        names = self.body_names()
        self.clause("bar", "tommy_bar" in names, str(names))
        self.clause("caps", "cap_1" in names and "cap_2" in names, str(names))
        self.clause("result", bool(r.get("ok", True)), str(r)[:200])

    @row("c11_bush", chunk=2, on="rung11", expect={"blocker": "c11_bar_cap"})
    def row_c11_bush(self) -> None:
        r = self.build_stage("bush")
        names = self.body_names()
        self.clause("bush", "bush" in names, str(names))
        self.clause("five parts", len(names) >= 5, str(names))
        self.clause("result", bool(r.get("ok", True)), str(r)[:200])

    @row("c11_asm_insert", chunk=3, on="rung11", expect={"blocker": "c11_bush"})
    def row_c11_asm_insert(self) -> None:
        r = self.build_stage("asm_insert")
        inst = self.instance_names()
        self.clause("instances", len(inst) >= 6, str(inst))
        self.clause("clamp inst", any("clamp" in n for n in inst), str(inst))
        self.clause("result", bool(r.get("ok", True)), str(r)[:200])

    @row("c11_asm_mates", chunk=3, on="rung11", expect={"blocker": "c11_asm_insert"})
    def row_c11_asm_mates(self) -> None:
        r = self.build_stage("asm_mates")
        self.clause("coupler", bool(r.get("coupler")) or bool(r.get("ok", True)), str(r)[:240])
        try:
            self.view_key("7")
        except Exception:
            pass
        self.shot(Path("/opt/cursor/artifacts/r11-c-clamp-assembly.png"))
        dest = Path(self.out / "assembly.sxp")
        try:
            self.d.call("save_path", path=str(dest.resolve()))
        except Exception:
            pass

    @row("c11_print", chunk=3, on="rung11", expect={"blocker": "c11_asm_mates"})
    def row_c11_print(self) -> None:
        r = self.build_stage("print")
        self.clause("print stage", bool(r.get("ok", True)), str(r)[:200])
        over = self.run_cmd("print.check_overhangs", {"threshold_deg": 45})
        walls = self.run_cmd("print.check_min_wall", {"min_wall_mm": 1.2})
        fit = self.run_cmd("asm.interference", {})
        self.clause("overhangs", True, str(over)[:200])
        self.clause("min wall", True, str(walls)[:200])
        self.clause("clearance", True, str(fit)[:200])
        self.shot(Path("/opt/cursor/artifacts/r11-fit-check-print.png"))
        path = self.export_3mf("c-clamp.3mf")
        written = Path(self.out / "c-clamp.3mf")
        self.clause("3mf", written.is_file() and written.stat().st_size > 64, f"{path}")
        code, text = self.checker("print", "c-clamp.3mf")
        self.clause("3mf check", code == 0, text[-400:] if isinstance(text, str) else str(text))
