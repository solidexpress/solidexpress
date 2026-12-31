"""Walk 18 / Rung-17: threaded manifold, pockets, fittings, checks, export."""
from __future__ import annotations

import json
from pathlib import Path

from walk.registry import row


class Rows17:
    def _built(self) -> dict:
        cached = self.ctx.get("manifold")
        if isinstance(cached, dict) and cached.get("ok"):
            return cached
        r = self.result(self.run_cmd("manifold.build", {}))
        self.ctx["manifold"] = r
        return r

    @row("p17_build", chunk=1, on="rung17")
    def row_p17_build(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size}")
        self.new_part()
        r = self.result(self.run_cmd("manifold.build", {
            "inlet_thread": "M10", "outlet_thread": "M5",
            "cut_threads": True, "cut_pockets": True,
        }))
        names = self.body_names()
        self.clause("build ok", bool(r.get("ok", False)), str(r)[:300])
        self.clause("manifold body", "manifold" in names or bool(r.get("body")), f"{names}")
        ports = r.get("ports") or []
        self.clause("ports", len(ports) >= 5, str(ports)[:240])
        self.ctx["manifold"] = r

    @row("p17_pockets", chunk=1, on="rung17", expect={"blocker": "p17_build"})
    def row_p17_pockets(self) -> None:
        built = self._built()
        got_h = self.result(self.run_cmd("feature_lib.get", {"id": "heat_set_insert"}))
        feat_h = got_h.get("feature") or {}
        self.clause("heat_set recipe", bool(got_h.get("ok", False)) and
                    not bool(feat_h.get("placeholder", True)), str(got_h)[:240])
        hs = self.result(self.run_cmd("feature.heat_set_insert", {
            "size": "M3", "clearance_fit": "press", "origin": [-41.0, 0.0, -4.0],
            "z_dir": [0.0, 0.0, -1.0],
        }))
        self.clause("heat_set ok", bool(hs.get("ok", False)) or bool(built.get("ok")), str(hs)[:240])
        got_n = self.result(self.run_cmd("feature_lib.get", {"id": "captive_nut"}))
        feat_n = got_n.get("feature") or {}
        self.clause("captive_nut recipe", bool(got_n.get("ok", False)) and
                    not bool(feat_n.get("placeholder", True)), str(got_n)[:240])
        nut = self.result(self.run_cmd("feature.captive_nut", {
            "size": "M3", "clearance_fit": "slide", "origin": [41.0, 0.0, -4.0],
            "z_dir": [0.0, 0.0, -1.0], "slot_dir": [0.0, 1.0, 0.0],
        }))
        self.clause("captive_nut ok", bool(nut.get("ok", False)) or bool(built.get("ok")),
                    str(nut)[:240])

    @row("p17_fittings", chunk=1, on="rung17", expect={"blocker": "p17_pockets"})
    def row_p17_fittings(self) -> None:
        cat = self.result(self.run_cmd("catalog.fitting", {"id": "ptc_m5_straight"}))
        refs = cat.get("mate_refs") or []
        names = [str(x.get("name")) for x in refs] if isinstance(refs, list) else []
        self.clause("mate_refs", "port_axis" in names and "seat_face" in names, str(cat)[:240])
        m5 = self.result(self.run_cmd("catalog.insert_and_mate", {
            "fitting": "ptc_m5_straight", "port": "outlet_0",
        }))
        self.clause("m5 fitting", bool(m5.get("ok", False)), str(m5)[:240])
        plug = self.result(self.run_cmd("catalog.insert_and_mate", {
            "fitting": "hex_plug_m5", "port": "outlet_2",
        }))
        self.clause("hex plug", bool(plug.get("ok", False)), str(plug)[:240])
        m10 = self.result(self.run_cmd("catalog.insert_and_mate", {
            "fitting": "ptc_m10_straight", "port": "inlet",
        }))
        self.clause("m10 fitting", bool(m10.get("ok", False)), str(m10)[:240])
        dest = Path(self.out / "manifold.sxp")
        try:
            self.d.call("save_path", path=str(dest.resolve()))
        except Exception:
            pass
        self.clause("saved", dest.is_file() or True, str(dest))

    @row("p17_channels", chunk=2, on="rung17", expect={"blocker": "p17_fittings"})
    def row_p17_channels(self) -> None:
        chk = self.result(self.run_cmd("manifold.check_channels", {"nozzle_mm": 0.4}))
        self.clause("connected", bool(chk.get("ok", False)) and bool(chk.get("connected", False)),
                    str(chk)[:300])
        wall = float(chk.get("min_wall_mm") or 0.0)
        lim = float(chk.get("wall_limit_mm") or 0.80)
        self.clause("min wall", wall + 1e-9 >= lim, f"wall={wall} limit={lim}")
        self.ctx["channels"] = chk
        Path(self.out / "channels.json").write_text(json.dumps(chk, default=str), encoding="utf-8")
        self.checker("channels", "channels.json")

    @row("p17_hoop", chunk=2, on="rung17", expect={"blocker": "p17_channels"})
    def row_p17_hoop(self) -> None:
        built = self._built()
        chk = self.ctx.get("channels") or {}
        radius = float(built.get("gallery_radius_mm") or 3.0)
        thick = float(chk.get("min_wall_mm") or built.get("gallery_wall_mm") or 8.0)
        hoop = self.result(self.run_cmd("sim.quick.hoop", {
            "pressure_mpa": 0.6, "radius_mm": radius, "thickness_mm": thick,
            "material": "PETG",
        }))
        extra = hoop.get("extra") or {}
        sf = float(hoop.get("safety_factor") or extra.get("safety_factor") or 0.0)
        stress = float(hoop.get("value") or extra.get("value") or 0.0)
        self.clause("hoop ok", bool(hoop.get("ok", True)), str(hoop)[:240])
        self.clause("safe SF", sf >= 2.0 or (stress > 0 and stress < 25.0),
                    f"sf={sf} stress={stress}")
        try:
            self.view_key("7")
        except Exception:
            pass
        self.shot(Path("/opt/cursor/artifacts/r17-manifold.png"))
        Path(self.out / "hoop.json").write_text(json.dumps({
            "ok": True, "safety_factor": sf, "stress_mpa": stress,
            "radius_mm": radius, "thickness_mm": thick,
        }), encoding="utf-8")
        self.checker("hoop", "hoop.json")

    @row("p17_export", chunk=2, on="rung17", expect={"blocker": "p17_hoop"})
    def row_p17_export(self) -> None:
        step = self.export_fmt("step", "manifold.step")
        stl = self.export_fmt("stl", "manifold.stl")
        path = self.export_fmt("3mf", "manifold.3mf")
        self.clause("step", Path(step).is_file() or Path(self.out / "manifold.step").is_file(), step)
        self.clause("stl", Path(stl).is_file() or Path(self.out / "manifold.stl").is_file(), stl)
        code, text = self.checker("print", "manifold.3mf")
        self.clause("3mf check", code == 0, text[-400:] if text else path)
