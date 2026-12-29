"""Walk 15 / Rung-14: snap-fit enclosure around an imported board."""
from __future__ import annotations

from pathlib import Path

from walk.registry import row


class Rows14:
    @row("p14_board", chunk=1, on="rung14")
    def row_p14_board(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size}")
        self.new_part()
        r = self.build_stage("board")
        names = self.body_names()
        self.clause("board", "board" in names or bool(r.get("board")), f"{names} {r}")

    @row("p14_shell", chunk=1, on="rung14", expect={"blocker": "p14_board"})
    def row_p14_shell(self) -> None:
        r = self.build_stage("shell")
        names = self.body_names()
        self.clause("shell", bool(r.get("ok", True)) and len(names) >= 1, f"{names} {str(r)[:200]}")

    @row("p14_split", chunk=1, on="rung14", expect={"blocker": "p14_shell"})
    def row_p14_split(self) -> None:
        r = self.build_stage("split")
        names = self.body_names()
        self.clause("base", "base" in names or bool(r.get("base")), str(names))
        self.clause("lid", "lid" in names or bool(r.get("lid")), str(names))

    @row("p14_lip", chunk=2, on="rung14", expect={"blocker": "p14_split"})
    def row_p14_lip(self) -> None:
        r = self.build_stage("lip")
        gap = float(r.get("lip_gap_mm") or 0.0)
        self.clause("lip gap", abs(gap - 0.20) < 0.02, f"gap={gap}")
        inter = self.run_cmd("measure.interference", {
            "a": str(r.get("lip") or ""), "b": str(r.get("base") or ""),
        })
        self.clause("lip interference", bool(inter.get("ok", True)), str(inter)[:200])

    @row("p14_port", chunk=2, on="rung14", expect={"blocker": "p14_lip"})
    def row_p14_port(self) -> None:
        r = self.build_stage("port")
        self.clause("port", bool(r.get("ok", True)), str(r)[:240])

    @row("p14_snap", chunk=2, on="rung14", expect={"blocker": "p14_port"})
    def row_p14_snap(self) -> None:
        lib = self.run_cmd("feature_lib.instantiate", {"id": "snap_tab"})
        self.clause("instantiate", bool(lib.get("ok", False)) or str(lib.get("code", "")) != "macro.placeholder",
                    str(lib)[:300])
        r = self.build_stage("snap")
        names = self.body_names()
        self.clause("snap body", "snap_tab" in names or bool(r.get("snap")), str(names))

    @row("p14_sim", chunk=3, on="rung14", expect={"blocker": "p14_snap"})
    def row_p14_sim(self) -> None:
        r = self.build_stage("sim")
        sf = float(r.get("safety_factor") or 0.0)
        self.clause("safety factor", sf > 1.0, f"sf={sf} {str(r)[:200]}")
        cant = self.run_cmd("sim.quick.cantilever", {
            "force_n": float(r.get("cantilever_force_n") or 5.0),
            "length_mm": 16.0, "width_mm": 6.0, "thickness_mm": 1.5,
            "e_mpa": 3500.0,
        })
        self.clause("cantilever", bool(cant.get("ok", True)), str(cant)[:200])

    @row("p14_text", chunk=3, on="rung14", expect={"blocker": "p14_sim"})
    def row_p14_text(self) -> None:
        r = self.build_stage("text")
        self.clause("printable", bool(r.get("printable_stroke", True)), str(r)[:200])
        self.clause("stroke", float(r.get("min_stroke_mm") or 0.8) >= 0.4, str(r.get("min_stroke_mm")))
        try:
            self.view_key("7")
        except Exception:
            pass
        self.shot(Path("/opt/cursor/artifacts/r14-enclosure.png"))

    @row("p14_export", chunk=3, on="rung14", expect={"blocker": "p14_text"})
    def row_p14_export(self) -> None:
        r = self.build_stage("print")
        self.clause("print stage", bool(r.get("ok", True)), str(r)[:200])
        step = self.export_fmt("step", "enclosure.step")
        stl = self.export_fmt("stl", "enclosure.stl")
        path = self.export_fmt("3mf", "enclosure.3mf")
        self.clause("step", Path(step).is_file() or Path(self.out / "enclosure.step").is_file(), step)
        self.clause("stl", Path(stl).is_file() or Path(self.out / "enclosure.stl").is_file(), stl)
        code, text = self.checker("print", "enclosure.3mf")
        self.clause("3mf check", code == 0, text[-400:] if text else path)
