"""Walk 16 / Rung-15: 1.5× bed sign, auto-split, colour bands, printable checklist."""
from __future__ import annotations

from pathlib import Path

from walk.registry import row


class Rows15:
    @row("p15_sign", chunk=1, on="rung15")
    def row_p15_sign(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size}")
        self.new_part()
        setup = self.result(self.run_cmd("print.setup", {"bed": [256, 256, 256], "min_wall": 1.2}))
        self.clause("bed", abs(float(setup.get("bed_x", 0)) - 256) < 0.1, str(setup)[:200])
        sign = self.result(self.run_cmd("print.place_sign", {}))
        self.clause("sign", bool(sign.get("ok", False)) and str(sign.get("body", "")), str(sign)[:240])
        body = str(sign.get("body", ""))
        txt = self.result(self.run_cmd("feature.text", {
            "text": "SX-15", "mode": "raise", "target": body,
            "height": 12.0, "depth": 0.8, "stroke_mm": 1.0,
            "origin": [20, 20, 12],
        }))
        self.clause("raise text", bool(txt.get("ok", True)), str(txt)[:200])
        flush = self.result(self.run_cmd("feature.text", {
            "text": "PRINT", "mode": "flush", "target": body,
            "height": 10.0, "depth": 0.8, "stroke_mm": 1.0,
            "origin": [80, 40, 12],
        }))
        self.clause("flush text", bool(flush.get("ok", True)), str(flush)[:200])

    @row("p15_checklist_before", chunk=1, on="rung15", expect={"blocker": "p15_sign"})
    def row_p15_checklist_before(self) -> None:
        r = self.result(self.run_cmd("print.make_printable_checklist", {}))
        steps = r.get("steps") or []
        bed = next((s for s in steps if str(s.get("id")) == "fits_bed"), {})
        self.clause("six steps", len(steps) == 6, str(steps)[:300])
        self.clause("fits_bed false", str(bed.get("status")) == "fail" or not bool(r.get("fits_bed", True)),
                    str(r)[:300])

    @row("p15_split", chunk=1, on="rung15", expect={"blocker": "p15_checklist_before"})
    def row_p15_split(self) -> None:
        r = self.result(self.run_cmd("print.auto_split_for_bed", {
            "connector": "dovetail", "clearance_fit": "snug", "margin_mm": 2.0,
        }))
        pieces = r.get("piece_ids") or r.get("ids") or []
        self.clause("split ok", bool(r.get("ok", False)), str(r)[:300])
        self.clause("two pieces", len(pieces) >= 2, str(pieces)[:200])
        cons = r.get("connectors") or []
        if cons:
            gap = float(cons[0].get("measured_gap_mm") or cons[0].get("clearance_mm") or 0)
            self.clause("dovetail clearance", abs(gap - 0.10) < 0.02, str(cons[0])[:200])
        else:
            self.clause("dovetail clearance", False, "no connectors")

    @row("p15_colour", chunk=2, on="rung15", expect={"blocker": "p15_split"})
    def row_p15_colour(self) -> None:
        r = self.result(self.run_cmd("print.split_colour_bands", {"bands": 3}))
        self.clause("colour ok", bool(r.get("ok", False)), str(r)[:300])
        self.clause("colour count", int(r.get("colour_count") or r.get("color_count") or 0) >= 3,
                    str(r)[:200])

    @row("p15_checklist_after", chunk=2, on="rung15", expect={"blocker": "p15_colour"})
    def row_p15_checklist_after(self) -> None:
        r = self.result(self.run_cmd("print.make_printable_checklist", {}))
        self.clause("fits_bed true", bool(r.get("fits_bed", False)), str(r)[:300])
        steps = r.get("steps") or []
        bed = next((s for s in steps if str(s.get("id")) == "fits_bed"), {})
        self.clause("fits_bed step", str(bed.get("status")) == "ok", str(bed))

    @row("p15_library", chunk=2, on="rung15", expect={"blocker": "p15_checklist_after"})
    def row_p15_library(self) -> None:
        lib = self.result(self.run_cmd("feature_lib.instantiate", {"id": "dovetail_connector"}))
        self.clause("instantiate", bool(lib.get("ok", False)) or str(lib.get("code", "")) != "macro.placeholder",
                    str(lib)[:300])

    @row("p15_workspace", chunk=3, on="rung15", expect={"blocker": "p15_library"})
    def row_p15_workspace(self) -> None:
        st = self.enter_print()
        chip = self.control("print:MakePrintable") or {}
        self.clause("print workspace", "Print" in st or "Form" in st or bool(chip),
                    f"{st} chip={chip.get('id')}")
        self.clause("make printable chip", bool(chip.get("id")), str(chip))
        try:
            self.view_key("7")
        except Exception:
            pass
        self.shot(Path("/opt/cursor/artifacts/r15-sign.png"))

    @row("p15_export", chunk=3, on="rung15", expect={"blocker": "p15_workspace"})
    def row_p15_export(self) -> None:
        step = self.export_fmt("step", "sign.step")
        stl = self.export_fmt("stl", "sign.stl")
        path = self.export_fmt("3mf", "sign.3mf")
        self.clause("step", Path(step).is_file() or Path(self.out / "sign.step").is_file(), step)
        self.clause("stl", Path(stl).is_file() or Path(self.out / "sign.stl").is_file(), stl)
        code, text = self.checker("print", "sign.3mf")
        self.clause("3mf check", code == 0, text[-400:] if text else path)
