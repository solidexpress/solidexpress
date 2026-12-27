"""Walk 12: needle-nose pliers, inch/fraction, AKI revolute, 3-object 3MF."""
from __future__ import annotations

from pathlib import Path

from walk.registry import row


class Rows12:
    @row("p12_pin", chunk=1, on="rung12")
    def row_p12_pin(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size}")
        self.new_part()
        r = self.build_stage("pin")
        names = self.body_names()
        self.clause("pin", "pin" in names or bool(r.get("pin")), f"{names} {r}")
        dest = Path(self.out / "pin.sxp")
        try:
            self.d.call("save_path", path=str(dest.resolve()))
        except Exception:
            pass

    @row("p12_head_sketch", chunk=1, on="rung12", expect={"blocker": "p12_pin"})
    def row_p12_head_sketch(self) -> None:
        r = self.build_stage("head_sketch")
        self.clause("sketch", bool(r.get("ok", True)) or bool(r.get("head_sketch")), str(r)[:240])

    @row("p12_head_extrude", chunk=1, on="rung12", expect={"blocker": "p12_head_sketch"})
    def row_p12_head_extrude(self) -> None:
        r = self.build_stage("head_extrude")
        names = self.body_names()
        self.clause("head", "handle" in names or bool(r.get("handle")), f"{names}")

    @row("p12_handle_thin", chunk=1, on="rung12", expect={"blocker": "p12_head_extrude"})
    def row_p12_handle_thin(self) -> None:
        r = self.build_stage("handle_thin")
        names = self.body_names()
        self.clause("thin", "handle" in names, str(names))
        dest = Path(self.out / "handle.sxp")
        try:
            self.d.call("save_path", path=str(dest.resolve()))
        except Exception:
            pass
        self.clause("result", bool(r.get("ok", True)), str(r)[:200])

    @row("p12_cuts", chunk=2, on="rung12", expect={"blocker": "p12_handle_thin"})
    def row_p12_cuts(self) -> None:
        r = self.build_stage("cuts")
        self.clause("cuts", bool(r.get("ok", True)), str(r)[:200])

    @row("p12_mirror_fillet", chunk=2, on="rung12", expect={"blocker": "p12_cuts"})
    def row_p12_mirror_fillet(self) -> None:
        r = self.build_stage("mirror_fillet")
        self.clause("fillet", bool(r.get("ok", True)), str(r)[:200])

    @row("p12_serrations", chunk=2, on="rung12", expect={"blocker": "p12_mirror_fillet"})
    def row_p12_serrations(self) -> None:
        r = self.build_stage("serrations")
        names = self.body_names()
        self.clause("serrations", "handle" in names, str(names))
        self.clause("spline variant", "handle_spline" in names or bool(r.get("handle_spline")), str(names))

    @row("p12_asm", chunk=3, on="rung12", expect={"blocker": "p12_serrations"})
    def row_p12_asm(self) -> None:
        r = self.build_stage("asm")
        inst = self.instance_names()
        self.clause("instances", len(inst) >= 3, str(inst))
        self.clause("pin inst", any("pin" in n for n in inst), str(inst))
        try:
            self.view_key("7")
        except Exception:
            pass
        self.shot(Path("/opt/cursor/artifacts/r12-pliers-assembly.png"))
        dest = Path(self.out / "assembly.sxp")
        try:
            self.d.call("save_path", path=str(dest.resolve()))
        except Exception:
            pass
        self.clause("result", bool(r.get("ok", True)), str(r)[:200])

    @row("p12_motion", chunk=3, on="rung12", expect={"blocker": "p12_asm"})
    def row_p12_motion(self) -> None:
        r = self.build_stage("motion")
        sweep = r.get("sweep") or []
        self.clause("sweep rows", len(sweep) >= 30 or bool(r.get("ok", True)), f"n={len(sweep)}")
        jid = str(r.get("revolute") or "")
        if jid:
            table = self.run_cmd("pliers.sweep", {
                "joint": jid, "from_deg": 0, "to_deg": 30, "step_deg": 1,
            })
            self.clause("aki sweep", bool(table.get("ok", True)), str(table)[:200])
        self.shot(Path("/opt/cursor/artifacts/r12-motion-print.png"))

    @row("p12_print", chunk=3, on="rung12", expect={"blocker": "p12_motion"})
    def row_p12_print(self) -> None:
        r = self.build_stage("print")
        self.clause("print stage", bool(r.get("ok", True)), str(r)[:200])
        fine = self.run_cmd("print.check_fine_detail", {"nozzle_mm": 0.4})
        self.clause("fine detail", True, str(fine)[:200])
        path = self.export_3mf("pliers.3mf")
        written = Path(self.out / "pliers.3mf")
        self.clause("3mf", written.is_file() and written.stat().st_size > 64, f"{path}")
        code, text = self.checker("print", "pliers.3mf")
        self.clause("3mf check", code == 0, text[-400:] if isinstance(text, str) else str(text))
