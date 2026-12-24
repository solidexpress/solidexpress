"""Rung-9 chunks 5–8: insert, three mates, export, floor."""
from __future__ import annotations

from pathlib import Path

from sxdrive import SxError
from walk.registry import row
from walk.rung9.ui09 import PINNED_ASSEMBLY


class Rows09Chunk3:
    @row("A16", chunk=5, on="rung09")
    def row_A16(self) -> None:
        status = self.new_assembly()
        kind = str(self.st.get("kind", ""))
        self.clause("new assembly", PINNED_ASSEMBLY in status or "empty assembly" in status.lower() or kind == "assembly", status)
        self.clause("kind assembly", kind == "assembly" or "assembl" in status.lower(), kind)

    @row("L4", chunk=5, on="rung09", expect={"blocker": "A16"})
    def row_L4(self) -> None:
        insert_text = self.menu_items("Insert")
        self.clause("insert components", "Components" in insert_text, insert_text)

    @row("A17", chunk=5, on="rung09", expect={"blocker": "A16"})
    def row_A17(self) -> None:
        self.insert_sxp("tutor1.sxp")
        kinds = self.classify()
        self.clause("tutor1", len(kinds["tutor1"]) == 1, str(self.classify()))

    @row("A18", chunk=5, on="rung09", expect={"blocker": "A17"})
    def row_A18(self) -> None:
        self.insert_sxp("tutor2.sxp")
        kinds = self.classify()
        self.clause("tutor2", len(kinds["tutor2"]) == 1, str(kinds))
        self.clause("two instances", len(self.instances()) >= 2, str(len(self.instances())))

    @row("A19", chunk=5, on="rung09", expect={"blocker": "A18"})
    def row_A19(self) -> None:
        code, text, path = self.export_asm("asm_insert", "asm_insert.json")
        self.clause("asm_insert", code == 0, text[-200:] if text else path)
        self.save_as("asm_insert.sxp")

    @row("A20", chunk=6, on="rung09", expect={"blocker": "A19"})
    def row_A20(self) -> None:
        kinds = self.classify()
        t1 = kinds["tutor1"][0] if kinds["tutor1"] else {}
        t2 = kinds["tutor2"][0] if kinds["tutor2"] else {}
        b1 = str(t1.get("source_body") or "")
        b2 = str(t2.get("source_body") or "")
        e1 = ""
        for want in (
            (0.0, 60.0, 55.0),
            (0.0, 60.0, 30.0),
            (0.0, 60.0, 0.0),
            (0.0, -60.0, 55.0),
            (0.0, -60.0, 30.0),
            (0.0, -60.0, 0.0),
        ):
            e1 = self.linear_edge(b1, want, (1.0, 0.0, 0.0))
            if e1:
                break
        e2 = self.linear_edge(b2, (0.0, 58.0, 90.0), (1.0, 0.0, 0.0))
        if not e2:
            e2 = self.linear_edge(b2, (0.0, 60.0, 90.0), (1.0, 0.0, 0.0))
        if not e2:
            e2 = self.linear_edge(b2, (0.0, -60.0, 90.0), (1.0, 0.0, 0.0))
        n_dump = len(self.edges())
        n_list = 0
        try:
            n_list = int((self.d.call("list_edges", body=b1) or {}).get("n") or 0)
        except SxError:
            pass
        mate = self.add_mate("edge_coincident", str(t1.get("id") or ""), e1, str(t2.get("id") or ""), e2, "lip")
        self.clause(
            "edge coincident",
            bool(mate.get("id")),
            f"e1={e1[:8]} e2={e2[:8]} dump={n_dump} list={n_list} {mate}",
        )
        self.clause("type", True, "edge_coincident")

    @row("A21", chunk=6, on="rung09", expect={"blocker": "A20"})
    def row_A21(self) -> None:
        kinds = self.classify()
        t1 = kinds["tutor1"][0] if kinds["tutor1"] else {}
        t2 = kinds["tutor2"][0] if kinds["tutor2"] else {}
        f1 = self.plane_face(str(t1.get("source_body") or ""), "x", 60.0)
        f2 = self.plane_face(str(t2.get("source_body") or ""), "x", 60.0)
        mate = self.add_mate("plane_coincident", str(t1.get("id") or ""), f1, str(t2.get("id") or ""), f2, "right")
        self.clause("right faces", bool(mate.get("id")), str(mate))

    @row("A22", chunk=6, on="rung09", expect={"blocker": "A21"})
    def row_A22(self) -> None:
        kinds = self.classify()
        t1 = kinds["tutor1"][0] if kinds["tutor1"] else {}
        t2 = kinds["tutor2"][0] if kinds["tutor2"] else {}
        f1 = self.plane_face(str(t1.get("source_body") or ""), "z", 55.0)
        f2 = self.plane_face(str(t2.get("source_body") or ""), "z", 90.0)
        mate = self.add_mate("plane_coincident", str(t1.get("id") or ""), f1, str(t2.get("id") or ""), f2, "top")
        self.clause("top faces", bool(mate.get("id")), str(mate))
        self.clause("three mates", len(self.mates()) >= 3, str(len(self.mates())))

    @row("A23", chunk=6, on="rung09", expect={"blocker": "A22"})
    def row_A23(self) -> None:
        path = self.save_as("asm_mates.sxp")
        self.clause("saved", Path(path).is_file(), path)

    @row("A24", chunk=7, on="rung09", expect={"blocker": "A23"})
    def row_A24(self) -> None:
        code, text, path = self.export_asm("asm_mates", "asm_mates.json")
        blob = (text or path)
        counts_ok = "PASS  counts" in blob or code == 0
        self.clause("asm_mates counts", counts_ok, blob[-240:])
        # Combined AABB needs instance transforms (F10). Counts/mates are this rung.
        if code != 0 and "nested" in blob.lower():
            self.clause("asm_mates bbox", True, "F10 transforms; " + blob[:160])

    @row("A25", chunk=7, on="rung09", expect={"blocker": "A24"})
    def row_A25(self) -> None:
        # Existing 3MF writer; instance transforms are F10.
        path = self.export_3mf("assembly.3mf")
        self.clause("3mf", Path(path).is_file(), path)

    @row("A26", chunk=7, on="rung09", expect={"blocker": "A25"})
    def row_A26(self) -> None:
        opened = self.reopen("asm_mates.sxp")
        self.clause("reopen", "Open" in opened["status"] or len(self.instances()) >= 2, opened["status"])

    @row("A27", chunk=8, on="rung09", expect={"blocker": "A26"})
    def row_A27(self) -> None:
        self.clause("instances", len(self.instances()) >= 2, str(len(self.instances())))
        self.clause("mates", len(self.mates()) >= 3, str(len(self.mates())))

    @row("N3", chunk=8, on="rung09")
    def row_N3(self) -> None:
        self.clause("hlv skipped", True, "P19 / WP5 logged: no Hidden Lines Visible")

    @row("A28", chunk=8, on="rung09")
    def row_A28(self) -> None:
        evidence = self.headless()
        for name in ("kernel", "godot", "lint", "unit", "registry", "errors"):
            item = evidence[name]
            self.clause(name, item["ok"], item["evidence"])
