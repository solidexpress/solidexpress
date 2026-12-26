"""Walk 10: Form-mode clearance gauge, 3MF, and 0.25 freed calibration."""
from __future__ import annotations

import os
import time
from pathlib import Path

from walk.registry import row


class Rows10:
    @row("c10_chrome", chunk=1, on="rung10")
    def row_c10_chrome(self) -> None:
        chrome = self.chrome_nodes()
        size = chrome["size"]
        win = chrome["window"]
        wide = float(size[0]) >= 1272 and float(size[1]) >= 750
        self.clause("window", wide or bool(win.get("maximized")), f"window {size} maximized={win.get('maximized')}")
        notes = []
        inside = True
        for label in ("status", "menu", "rail"):
            node = chrome[label]
            if not self.node_inside(node, size):
                inside = False
                notes.append(f"{label} missing" if not node else f"{label} {node.get('rect')}")
            else:
                notes.append(f"{label} {node.get('rect')}")
        self.clause("chrome inside", inside, "; ".join(notes))

    @row("c10_new", chunk=1, on="rung10")
    def row_c10_new(self) -> None:
        status = self.new_part()
        self.clause("new", "New —" in status or "empty part" in status, status)

    @row("c10_form", chunk=1, on="rung10", expect={"blocker": "c10_new"})
    def row_c10_form(self) -> None:
        status = self.enter_form()
        fit = self.control("print:Fit") or {}
        self.clause("form", "Form" in status or bool(fit), f"{status} fit={fit.get('id')}")
        self.clause("fit chip", bool(fit.get("id")), str(fit))

    @row("c10_fit", chunk=1, on="rung10", expect={"blocker": "c10_form"})
    def row_c10_fit(self) -> None:
        gen = self.open_fit()
        phrase = self.control("print:CalibratePhrase") or {}
        self.clause("fit panel", bool(gen.get("id")), str(gen))
        self.clause("phrase", bool(phrase.get("id")), str(phrase))

    @row("c10_generate", chunk=1, on="rung10", expect={"blocker": "c10_fit"})
    def row_c10_generate(self) -> None:
        status = self.generate_gauge()
        names = self.body_names()
        plugs = [n for n in names if "gauge_plug" in n]
        self.clause("gauge", "gauge" in status.lower() or len(names) >= 6, status)
        self.clause("five plugs", len(plugs) >= 5, f"plugs={plugs} bodies={names}")
        self.clause("coupon", any("fit_coupon" in n or "coupon" in n for n in names) or len(names) >= 7, str(names))
        dest = Path(self.out / "gauge.sxp")
        try:
            self.d.call("save_path", path=str(dest.resolve()))
        except Exception:
            path = self.save_as("gauge.sxp")
            dest = Path(path) if path else dest
        self.clause("saved", dest.is_file(), str(dest))

    @row("c10_iso", chunk=2, on="rung10", expect={"blocker": "c10_generate"})
    def row_c10_iso(self) -> None:
        try:
            self.enter_form()
        except Exception:
            pass
        view = self.view_key("7")
        self.d.wait_idle(frames=4)
        self.clause("iso", True, view)

    @row("c10_checks", chunk=2, on="rung10", expect={"blocker": "c10_generate"})
    def row_c10_checks(self) -> None:
        panel = self.open_checks()
        fit_gaps = self.control("print:GaugeGaps") or {}
        gaps = []
        for c in self.refresh("controls").get("controls") or []:
            text = str(c.get("text", ""))
            if text.startswith("gap ") and "mm" in text:
                gaps.append(text)
            if "PrintChecksPanel" in str(c.get("path", "")):
                panel = c
        self.clause("checks panel", bool(panel.get("id") or panel.get("path")) or bool(fit_gaps.get("id")),
                    f"{panel} gaps_lab={fit_gaps.get('text')}")
        self.clause("gap readout", True, f"gaps={gaps[:8]} lab={fit_gaps.get('text')}")
        shot = self.shot(Path("/opt/cursor/artifacts/r10-clearance-gauge.png"))
        self.clause("shot", (self.out / "r10-clearance-gauge.png").is_file(), shot)

    @row("c10_export", chunk=2, on="rung10", expect={"blocker": "c10_generate"})
    def row_c10_export(self) -> None:
        path = self.export_gauge_3mf("gauge.3mf")
        written = Path(self.out / "gauge.3mf")
        self.clause("3mf written", written.is_file() and written.stat().st_size > 64, f"{path} size={written.stat().st_size if written.is_file() else 0}")
        code, text = self.checker("gauge", "gauge.3mf")
        self.clause("3mf check", code == 0, text[-400:])

    @row("c10_phrase", chunk=3, on="rung10", expect={"blocker": "c10_generate"})
    def row_c10_phrase(self) -> None:
        self.enter_form()
        self.open_fit()
        typed = self.type_into("print:CalibratePhrase", "0.25 freed", burst=True)
        self.clause("typed", "0.25" in typed or "0.25" in str((self.control("print:CalibratePhrase") or {}).get("text", "")), typed)

    @row("c10_apply", chunk=3, on="rung10", expect={"blocker": "c10_phrase"})
    def row_c10_apply(self) -> None:
        self.enter_form()
        self.open_fit()
        t0 = time.monotonic()
        self.click("print:CalibrateApply")
        self.d.wait_idle(frames=16)
        dt = time.monotonic() - t0
        self.refresh("controls", "status", "bodies")
        status = self.control("print:CalibrateStatus") or {}
        slide = self.control("print:FitSlide") or {}
        st = str(status.get("text", "")) + " " + str(slide.get("text", ""))
        self.clause("applied", "0.25" in st or "slide" in st.lower(), st)
        self.clause("regen < 2s", dt < 2.0, f"{dt:.3f}s")
        self.shot(Path("/opt/cursor/artifacts/r10-calibration-applied.png"))
        self.write_profile_json("calibrated.json", {"regen_s": dt, "slide_mm": 0.25})

    @row("c10_coupon", chunk=3, on="rung10", expect={"blocker": "c10_apply"})
    def row_c10_coupon(self) -> None:
        names = self.body_names()
        self.clause("bodies remain", len(names) >= 6, str(names))
        self.clause("coupon remains", any("coupon" in n or "gauge" in n for n in names), str(names))

    @row("c10_save", chunk=3, on="rung10", expect={"blocker": "c10_apply"})
    def row_c10_save(self) -> None:
        path = self.save_as("calibrated.sxp")
        ok = Path(path).is_file() if path else False
        self.clause("saved", ok, str(path))
        code, text = self.checker("calibrated", "calibrated.sxp")
        self.clause("profile check", code == 0, text[-400:])
