"""Rung-9 gestures: Tutor2 (120×120×90, R5, shell 4, lip 2×20) then assembly."""
from __future__ import annotations

import json
import os
from pathlib import Path

from sxdrive import SxError
from walk import proc
from walk.chrome import WalkChrome
from walk.rung3.ui03 import CORNERS, WalkUI03
from walk.harness import Walk

PINNED_NEW = "New — empty part, Top plane (XY). View ▸ Timeline to edit features"
PINNED_ASSEMBLY = "New — empty assembly, origin planes, mmgs"


class WalkUI09(WalkUI03):
    _RUNG = 9
    _RAIL_LABELS = {"Rect", "Smart Dim", "Circle", "Convert", "Offset", "Select"}
    _INTENDED = WalkUI03._INTENDED + (
        "mate:Add rejected",
        "Insert failed: no file",
    )

    def part(self) -> dict:
        return WalkChrome.part(self, "check_rung09.py")

    def height(self) -> float:
        part = self.part()["PART"]
        return float(self.ctx.get("height", part["H"]))

    def launch(self) -> None:
        self.write_fixtures()
        Walk.launch(self)

    def write_fixtures(self) -> None:
        tutor1 = self.out / "tutor1.sxp"
        if tutor1.is_file():
            return
        env = os.environ.copy()
        env["SX_RUNG09_FIXTURE_DIR"] = str(self.out)
        prefix = os.environ.get("OCCT_PREFIX", "/opt/occt-8.0.1")
        lib = str(Path(prefix) / "lib")
        if Path(lib).is_dir():
            env["LD_LIBRARY_PATH"] = lib + (":" + env["LD_LIBRARY_PATH"] if env.get("LD_LIBRARY_PATH") else "")
        result = proc.run(
            [str(self.godot), "--headless", "--path", str(self.repo / "game"),
             "--script", "res://write_rung09_fixtures.gd"],
            cwd=self.repo,
            env=env,
        )
        if result.returncode != 0:
            raise SxError(
                "rung09 fixtures failed: "
                + ((result.stdout or "") + (result.stderr or ""))[-400:]
            )

    def pick_corner_edges(self) -> list[dict]:
        picked = []
        for x, y, view in CORNERS:
            self._release_numeric_focus()
            self.d.key(view)
            self.d.wait_idle(frames=8)
            edge = self._z_edge_at(x, y)
            if edge is None:
                picked.append({"ok": False, "status": f"no edge at {(x, y)}", "id": "", "view": view})
                continue
            mark = self.mark()
            reply = self.d.click(edge=edge["id"], along=0.5)
            status = " | ".join(self.result_texts(mark)) or str(reply.get("status", self.S()))
            vertical = "90" in status and "vertical" in status.lower()
            picked.append({
                "ok": True,
                "status": status,
                "id": edge["id"],
                "view": view,
                "vertical": vertical,
            })
        self.ctx["corner_edges"] = picked
        return picked

    def convert_outer_rim(self, z: float = 90.0) -> dict:
        self.click("rail:Convert")
        self.d.wait_idle(frames=2)
        notes = []
        self.refresh("edges")
        seen = set()
        for edge in self.edges():
            mid = edge.get("mid") or list(self._edge_centre(edge))
            if len(mid) < 3 or abs(float(mid[2]) - z) > 0.6:
                continue
            eid = str(edge.get("id") or "")
            if not eid or eid in seen:
                continue
            x, y = abs(float(mid[0])), abs(float(mid[1]))
            if max(x, y) < 54.0:
                continue
            seen.add(eid)
            mark = self.mark()
            self.d.click(edge=eid, along=0.5)
            notes.append(" | ".join(self.result_texts(mark)))
        self.refresh("sketch", "status")
        return {"status": " | ".join(notes), "n": len(seen), "ids": sorted(seen)}

    def new_assembly(self) -> str:
        self.click("file:NewAssembly")
        self.d.wait_idle(frames=4)
        self.refresh("status", "units", "kind", "datums", "bodies", "instances")
        return self.S()

    def insert_sxp(self, name: str) -> dict:
        path = str(self.out / name)
        self.click("insert:Components")
        self.d.wait_idle(frames=2)
        reply = self.d.call("dialog_commit", files=[path])
        self.d.wait_idle(frames=4)
        self.refresh("status", "instances", "bodies", "hidden_bodies")
        return {"reply": reply, "status": self.S(), "instances": self.instances()}

    def instances(self) -> list[dict]:
        return list(self.refresh("instances").get("instances") or [])

    def mates(self) -> list[dict]:
        return list(self.refresh("mates").get("mates") or [])

    def classify(self) -> dict[str, list[dict]]:
        out = {"tutor1": [], "tutor2": []}
        for inst in self.instances():
            path = str(inst.get("source_path") or "").lower()
            name = str(inst.get("name") or "").lower()
            if "tutor1" in path or "tutor1" in name or path.endswith("t1.sxp"):
                out["tutor1"].append(inst)
            elif "tutor2" in path or "tutor2" in name:
                out["tutor2"].append(inst)
        return out

    def add_mate(self, mtype: str, ia: str, fa: str, ib: str, fb: str, name: str,
                 flip: bool = False) -> dict:
        if not fa or not fb:
            return {"id": "", "solved": False, "status": "missing geom", "added": False}
        try:
            reply = self.click(
                "mate:Add",
                type=mtype,
                instance_a=ia,
                face_a=fa,
                instance_b=ib,
                face_b=fb,
                offset=0.0,
                flip=flip,
                name=name,
            )
        except SxError as exc:
            reply = {"error": str(exc), "id": ""}
        self.d.wait_idle(frames=2)
        self.refresh("mates", "instances", "status")
        mid = str(reply.get("mate_id") or reply.get("id") or "")
        return {"id": mid, "solved": bool(reply.get("solved")), "reply": reply, "status": self.S()}

    def faces(self) -> list[dict]:
        return list(self.refresh("faces").get("faces") or [])

    def linear_edge(self, body: str, want, direction, ztol: float = 1.5) -> str:
        wx, wy, wz = (float(want[0]), float(want[1]), float(want[2]))
        dx, dy, dz = (float(direction[0]), float(direction[1]), float(direction[2]))
        best, best_d = "", 8.0
        for edge in self.edges():
            d = edge.get("dir") or [0, 0, 0]
            if abs(abs(float(d[0]) * dx + float(d[1]) * dy + float(d[2]) * dz) - 1.0) > 0.05:
                continue
            c = self._edge_centre(edge)
            dist = ((c[0] - wx) ** 2 + (c[1] - wy) ** 2 + (c[2] - wz) ** 2) ** 0.5
            if dist < best_d:
                best, best_d = str(edge.get("id") or ""), dist
        return best

    def plane_face(self, body: str, axis: str, value: float) -> str:
        idx = {"x": 0, "y": 1, "z": 2}[axis]
        best, best_d = "", 4.0
        for face in self.faces():
            if body and str(face.get("body") or "") not in ("", body):
                continue
            origin = face.get("origin") or face.get("centre") or [0, 0, 0]
            dist = abs(float(origin[idx]) - value)
            if dist < best_d:
                best, best_d = str(face.get("id") or ""), dist
        return best

    def write_asm_json(self, name: str) -> Path:
        kinds = self.classify()
        data = {
            "instances": [],
            "mates": [{"id": str(m.get("id")), "type": str(m.get("type"))} for m in self.mates()],
            "mate_count": len(self.mates()),
        }
        bbox = self.refresh("bbox").get("bbox")
        if bbox:
            data["bbox"] = bbox if isinstance(bbox, list) else [
                list((bbox.get("min") or [0, 0, 0])),
                list((bbox.get("max") or [0, 0, 0])),
            ]
        for key in ("tutor1", "tutor2"):
            for inst in kinds[key]:
                data["instances"].append({
                    "source": key,
                    "name": str(inst.get("name") or key),
                    "translation": list(inst.get("translation") or [0, 0, 0]),
                })
        path = Path(str(self.out / name)).with_suffix(".json")
        path.write_text(json.dumps(data))
        return path

    def export_asm(self, stage: str, name: str) -> tuple[int, str, str]:
        json_path = self.write_asm_json(name)
        code, text = self.checker(stage, json_path.name)
        return code, text, str(json_path)
