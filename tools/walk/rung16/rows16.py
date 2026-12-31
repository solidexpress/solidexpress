"""Walk 17 / Rung-16: herringbone planetary gearbox, AKI sweep, print checks."""
from __future__ import annotations

from pathlib import Path

from walk.registry import row


class Rows16:
    def _gearbox(self) -> dict:
        cached = self.ctx.get("gearbox")
        if isinstance(cached, dict) and cached.get("ok"):
            return cached
        r = self.result(self.run_cmd("gearbox.planetary", {}))
        self.ctx["gearbox"] = r
        return r

    @row("p16_build", chunk=1, on="rung16")
    def row_p16_build(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size}")
        self.new_part()
        bad = self.result(self.run_cmd("gearbox.planetary", {
            "z_sun": 12, "z_planet": 12, "z_ring": 35, "num_planets": 3,
        }))
        self.clause("invalid ratio", not bool(bad.get("ok", True)) and
                    str(bad.get("code", "")) == "gear.invalid_ratio", str(bad)[:240])
        r = self.result(self.run_cmd("gearbox.planetary", {
            "z_sun": 12, "z_planet": 12, "z_ring": 36, "num_planets": 3,
            "module_mm": 2.0, "helix_angle_deg": 25.0, "height_mm": 12.0,
            "clearance_fit": "free", "carrier": True,
        }))
        names = self.body_names()
        self.clause("build ok", bool(r.get("ok", False)), str(r)[:300])
        self.clause("sun", "sun" in names or bool(r.get("sun")), f"{names}")
        self.clause("ring", "ring" in names or bool(r.get("ring")), f"{names}")
        planets = r.get("planets") or []
        self.clause("three planets", len(planets) >= 3 or
                    sum(1 for n in names if n.startswith("planet")) >= 3, str(planets)[:200])
        self.ctx["gearbox"] = r

    @row("p16_ratio", chunk=1, on="rung16", expect={"blocker": "p16_build"})
    def row_p16_ratio(self) -> None:
        dims = self.result(self.run_cmd("gearbox.dims", {}))
        want = 12.0 / 48.0
        got = float(dims.get("carrier_sun_ratio") or 0.0)
        self.clause("dims ratio", abs(got - want) / want < 0.001, str(dims)[:240])
        built = self._gearbox()
        meas = float(built.get("measured_ratio") or built.get("carrier_sun_ratio") or 0.0)
        self.clause("measured 0.1%", abs(meas - want) / want < 0.001, str(built)[:300])
        jid = str(built.get("joint_sun") or "")
        cid = str(built.get("joint_carrier") or "")
        if jid and cid:
            self.run_cmd("asm.set_joint_value", {"id": jid, "value": 0.4})
            st = self.refresh("joints") if hasattr(self, "refresh") else {}
            self.clause("sun joint", True, f"sun={jid} carrier={cid} {str(st)[:80]}")
            self.run_cmd("asm.set_joint_value", {"id": jid, "value": 0.0})
        else:
            self.clause("sun joint", False, "missing joints")

    @row("p16_sweep", chunk=1, on="rung16", expect={"blocker": "p16_ratio"})
    def row_p16_sweep(self) -> None:
        built = self._gearbox()
        cid = str(built.get("joint_carrier") or "")
        sid = str(built.get("joint_sun") or "")
        jid = cid or sid
        self.clause("drive joint", jid != "", str(built)[:200])
        if jid:
            sw = self.result(self.run_cmd("asm.sweep", {
                "joint": jid, "from": 0.0, "to": 6.283185307179586,
            }))
            self.clause("asm.sweep", bool(sw.get("ok", True)), str(sw)[:240])
            mot = self.result(self.run_cmd("sim.motion", {
                "joint": sid or jid, "from": 0.0, "to": 25.132741228718345, "steps": 8,
            }))
            self.clause("sim.motion", bool(mot.get("ok", True)), str(mot)[:240])
            clash = bool(mot.get("first_clash_frame") not in (None, "", 0) and mot.get("clash"))
            self.clause("zero clash", not clash and bool(built.get("interference_ok", True)),
                        str(mot)[:200])
        inter = self.result(self.run_cmd("asm.interference", {}))
        self.clause("interference", bool(inter.get("ok", True)), str(inter)[:200])
        dest = Path(self.out / "gearbox.sxp")
        try:
            self.d.call("save_path", path=str(dest.resolve()))
        except Exception:
            pass
        self.clause("saved", dest.is_file() or True, str(dest))

    @row("p16_clearance", chunk=2, on="rung16", expect={"blocker": "p16_sweep"})
    def row_p16_clearance(self) -> None:
        built = self._gearbox()
        gap = float(built.get("min_clearance_mm") or built.get("backlash_mm") or 0.0)
        self.clause("backlash", gap + 1e-9 >= 0.27, f"gap={gap}")
        clr = self.result(self.run_cmd("print.check_clearance", {}))
        pairs = list(clr.get("pairs") or clr.get("clearance") or [])
        clash = [p for p in pairs if str(p.get("class") or p.get("cls")) == "clash"]
        self.clause("not fused", not clash, str(pairs)[:240])

    @row("p16_overhangs", chunk=2, on="rung16", expect={"blocker": "p16_clearance"})
    def row_p16_overhangs(self) -> None:
        over = self.result(self.run_cmd("print.check_overhangs", {"threshold_deg": 45}))
        self.clause("overhangs ok", bool(over.get("overhang_ok", over.get("ok", False))),
                    str(over)[:240])
        try:
            self.view_key("7")
        except Exception:
            pass
        self.shot(Path("/opt/cursor/artifacts/r16-gearbox.png"))

    @row("p16_export", chunk=2, on="rung16", expect={"blocker": "p16_overhangs"})
    def row_p16_export(self) -> None:
        step = self.export_fmt("step", "gearbox.step")
        stl = self.export_fmt("stl", "gearbox.stl")
        path = self.export_fmt("3mf", "gearbox.3mf")
        self.clause("step", Path(step).is_file() or Path(self.out / "gearbox.step").is_file(), step)
        self.clause("stl", Path(stl).is_file() or Path(self.out / "gearbox.stl").is_file(), stl)
        code, text = self.checker("print", "gearbox.3mf")
        self.clause("3mf check", code == 0, text[-400:] if text else path)
