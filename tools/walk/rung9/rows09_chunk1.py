"""Rung-9 chunks 1–2: 120×120×90 base and R5 vertical fillets."""
from __future__ import annotations

from pathlib import Path

from walk.registry import row


class Rows09Chunk1:
    @row("N1", chunk=1, on="rung09")
    def row_N1(self) -> None:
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

    @row("A1", chunk=1, on="rung09")
    def row_A1(self) -> None:
        status = self.new_part()
        self.clause("new", "New —" in status or "empty part" in status, status)
        view = self.sketch_ground("3")
        active = bool((self.st.get("sketch") or {}).get("active"))
        self.clause("sketch", active and ("Sketch" in self.S() or "Top" in view or "Front" in view), f"{self.S()} | {view}")

    @row("A2", chunk=1, on="rung09", expect={"blocker": "A1", "sketch": True})
    def row_A2(self) -> None:
        drawn = self.centre_rect((0, 0), (60, 60))
        self.clause("rect armed", drawn["armed"]["ok"], f"{drawn['armed']['status']} lit={drawn['armed']['lit']}")
        self.clause("four lines", len(drawn["lines"]) == 4, f"lines={len(drawn['lines'])}")
        box = drawn["bbox"] or {}
        span = None
        if box:
            span = (box["max"][0] - box["min"][0], box["max"][1] - box["min"][1])
        ok = span is not None and abs(span[0] - 120) <= 0.2 and abs(span[1] - 120) <= 0.2
        self.clause("bbox sketch 120 × 120", ok, f"span={span}")

    @row("L1", chunk=1, on="rung09", expect={"blocker": "A1", "sketch": True})
    def row_L1(self) -> None:
        size = (self.refresh("window").get("window") or {}).get("size") or [1280, 800]
        nodes = self.rail_label_nodes()
        texts = {str(n.get("text", "")) for n in nodes}
        clipped = [n.get("text") for n in nodes if not self.node_inside(n, size)]
        want = {"Rect", "Smart Dim", "Circle", "Convert", "Offset", "Select"}
        self.clause("labels", want <= texts and not clipped, f"have={sorted(texts)} clipped={clipped}")

    @row("A3", chunk=1, on="rung09", expect={"blocker": "A2", "sketch": True, "min_lines": 4})
    def row_A3(self) -> None:
        self.dimension_line(self.top_line(), "120")
        self.dimension_line(self.right_line(), "120")
        texts = self.dim_texts()
        count120 = sum(1 for t in texts if self._reads("120", t))
        self.clause("label 120", count120 >= 2, f"{texts}")
        width = self.line_length(self.top_line())
        height = self.line_length(self.right_line())
        ok = width is not None and height is not None and abs(width - 120) <= 0.2 and abs(height - 120) <= 0.2
        self.clause("lines length", ok, f"top={width} right={height}")

    @row("N2", chunk=1, on="rung09", expect={"blocker": "A3", "sketch": True, "dim_has": "120"})
    def row_N2(self) -> None:
        zero = self.refuse_dim("120", "0")
        self.clause("zero refused", "positive number" in zero["results"], zero["results"])
        self.clause("unchanged", self.label_has("120"), f"{zero['after']}")

    @row("A4", chunk=1, on="rung09", expect={"blocker": "A3", "sketch": True, "min_lines": 4})
    def row_A4(self) -> None:
        made = self.try_extrude("90", op="New")
        self.clause("extrude", "Extrude Blind 90" in made["status"] or "90.0000" in made["status"], made["status"])
        self.clause("one body", len(made["bodies"]) == 1, str(made["bodies"]))
        self.ctx["height"] = 90.0
        report = self.export_and_check("t2_base", "t2_base.3mf", height=90.0)
        self.clause("S0", report["s0"], report["s0_evidence"], kind="" if report["s0"] else "runner-gap")
        self.clause("exported", report["exported"], "t2_base.3mf")
        self.clause("t2_base", report["check_ok"], report["check_text"])

    @row("A5", chunk=1, on="rung09", expect={"blocker": "A4", "part": True, "min_bodies": 1})
    def row_A5(self) -> None:
        path = self.save_as("t2_base.sxp")
        self.refresh("status")
        self.clause("saved", Path(path).is_file(), path)

    @row("A6", chunk=2, on="rung09", expect={"blocker": "A5", "part": True, "min_bodies": 1})
    def row_A6(self) -> None:
        armed = self.arm_fillet("5")
        self.clause("armed", armed["status"].startswith("Fillet") or "Fillet" in armed["status"], armed["status"])
        rest = self.pick_corner_edges()
        self.clause("four corners", len(rest) == 4 and all(p.get("ok") for p in rest), str([p["status"][:50] for p in rest]))

    @row("L2", chunk=2, on="rung09", expect={"blocker": "A6", "part": True})
    def row_L2(self) -> None:
        chip = self.control("chip:Fillet") or {}
        size = self.window_size()
        self.clause("chip inside", self.node_inside(chip, size) if chip else True, str(chip.get("rect")))

    @row("A7", chunk=2, on="rung09", expect={"blocker": "A6", "part": True, "min_bodies": 1})
    def row_A7(self) -> None:
        self.enter()
        self.d.wait_idle(frames=6)
        self.refresh("features", "status", "bodies")
        names = self.feature_names()
        self.clause("fillet feature", any("illet" in n.lower() for n in names), str(names))
        report = self.export_and_check("t2_fillet", "t2_fillet.3mf", height=90.0)
        self.clause("t2_fillet", report["check_ok"], report["check_text"])

    @row("A8", chunk=2, on="rung09", expect={"blocker": "A7", "part": True})
    def row_A8(self) -> None:
        path = self.save_as("t2_fillet.sxp")
        self.clause("saved", Path(path).is_file(), path)
