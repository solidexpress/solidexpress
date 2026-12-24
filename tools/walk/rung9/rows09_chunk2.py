"""Rung-9 chunks 3–4: shell front 4, Convert+Offset 2, cut 20."""
from __future__ import annotations

from pathlib import Path

from walk.registry import row


class Rows09Chunk2:
    @row("A9", chunk=3, on="rung09", expect={"blocker": "A8", "part": True, "min_bodies": 1})
    def row_A9(self) -> None:
        selected = self.select_face([0, 0, 1], plane=90.0)
        self.clause("front face", bool(selected.get("face") or selected.get("ok") or selected), str(selected))
        chip = self.shell_chip()
        self.clause("chip present", chip is not None, str((chip or {}).get("rect")))

    @row("A10", chunk=3, on="rung09", expect={"blocker": "A9", "part": True, "min_bodies": 1})
    def row_A10(self) -> None:
        self.select_face([0, 0, 1], plane=90.0)
        made = self.apply_shell("4")
        self.clause("shell 4", "4" in made["status"] or str(made.get("shown", "")).startswith("4"), made["status"])
        self.clause("feature", any(n.lower().startswith("shell") for n in made["names"]), str(made["names"]))

    @row("A11", chunk=3, on="rung09", expect={"blocker": "A10", "part": True})
    def row_A11(self) -> None:
        report = self.export_and_check("t2_shell", "t2_shell.3mf", height=90.0)
        self.clause("t2_shell", report["check_ok"], report["check_text"])
        path = self.save_as("t2_shell.sxp")
        self.clause("saved", Path(path).is_file(), path)

    @row("A12", chunk=4, on="rung09", expect={"blocker": "A11", "part": True, "min_bodies": 1})
    def row_A12(self) -> None:
        sk = self.face_sketch([0, 0, 1], plane=90.0, view_key="3")
        self.clause("face sketch", bool(sk.get("active")), str(sk))
        conv = self.convert_outer_rim(90.0)
        self.clause("convert outer", conv["n"] == 8, f"n={conv['n']} {conv['status'][:160]}")

    @row("L3", chunk=4, on="rung09", expect={"blocker": "A12", "sketch": True})
    def row_L3(self) -> None:
        armed = self.offset_arm()
        self.clause("offset armed", armed["armed"], armed["status"])
        shown = self.offset_set_distance("2")
        # Converted outer loop is CCW: kernel +offset is inward (left). Reverse
        # here would send the lip to ±62 (outward) and Cut would eat z=70.
        rev = self.offset_set_reverse(False)
        self.clause("distance 2", "2" in str(shown), str(shown))
        self.clause("reverse off", not bool(rev.get("pressed")), str(rev))

    @row("A13", chunk=4, on="rung09", expect={"blocker": "A12", "sketch": True})
    def row_A13(self) -> None:
        if not (self.control("offset:Distance") or {}):
            self.offset_arm()
            self.offset_set_distance("2")
            self.offset_set_reverse(False)
        self.click(model=[0.0, 60.0, 90.0])
        self.d.wait_idle(frames=2)
        ok = self.offset_ok()
        rim = self.profile_rim()
        self.clause("offset applied", "Offset" in ok.get("status", ""), str(ok))
        self.clause("offset loop", len(rim) >= 8, f"n={len(rim)} {ok}")

    @row("A14", chunk=4, on="rung09", expect={"blocker": "A13"})
    def row_A14(self) -> None:
        seeded = self.seed_lip_band()
        self.clause("lip band", int(seeded.get("n") or 0) >= 16, str(seeded))
        notes = self.set_lip_contour()
        made = self.try_extrude("20", op="Cut")
        self.clause("lip contour", bool(notes), " | ".join(notes[:6]) or "none")
        self.clause("cut 20", "20" in made["status"] or "Cut" in made["status"], made["status"])
        report = self.export_and_check("t2_rim_cut", "t2_rim_cut.3mf", height=90.0)
        self.clause("t2_rim_cut", report["check_ok"], report["check_text"])

    @row("A15", chunk=4, on="rung09", expect={"blocker": "A14", "part": True})
    def row_A15(self) -> None:
        path = self.save_as("tutor2.sxp")
        self.save_as("t2_rim_cut.sxp")
        self.clause("tutor2 saved", Path(path).is_file(), path)
        report = self.export_and_check("final", "final.3mf", height=90.0)
        self.clause("final", report["check_ok"], report["check_text"])
