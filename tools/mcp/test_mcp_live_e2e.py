#!/usr/bin/env python3
"""Live stdio MCP end-to-end: launch sx_mcp.py as shipped, build a printable pair."""
from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SERVER = ROOT / "tools" / "mcp" / "sx_mcp.py"


def fail(msg: str) -> None:
    print("FAIL", msg)
    sys.exit(1)


class StdioMcp:
    def __init__(self) -> None:
        env = os.environ.copy()
        lib = Path(env.get("OCCT_PREFIX", "/opt/occt-8.0.1")) / "lib"
        if lib.is_dir():
            prev = env.get("LD_LIBRARY_PATH", "")
            env["LD_LIBRARY_PATH"] = str(lib) + ((":" + prev) if prev else "")
        self.proc = subprocess.Popen(
            [sys.executable, str(SERVER)],
            cwd=str(ROOT),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
        )
        self._id = 0

    def close(self) -> None:
        if self.proc.poll() is None:
            try:
                self.rpc("exit")
            except Exception:
                pass
            try:
                self.proc.terminate()
            except Exception:
                pass

    def rpc(self, method: str, params: dict | None = None, timeout: float = 90.0) -> dict:
        assert self.proc.stdin and self.proc.stdout
        self._id += 1
        msg = {"jsonrpc": "2.0", "id": self._id, "method": method}
        if params is not None:
            msg["params"] = params
        raw = json.dumps(msg, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
        self.proc.stdin.write(raw + b"\n")
        self.proc.stdin.flush()
        line = self.proc.stdout.readline()
        if not line:
            err = (self.proc.stderr.read() if self.proc.stderr else b"").decode("utf-8", "replace")
            fail(f"EOF from MCP server on {method}: {err[-800:]}")
        text = line.decode("utf-8")
        if re.search(rb"(?im)^content-(length|type)\s*:", line):
            fail(f"MCP response on {method} contains framing headers: {line[:200]!r}")
        if not text.endswith("\n"):
            fail(f"MCP response on {method} is not newline-terminated: {line[:200]!r}")
        body = text[:-1]
        if "\n" in body or "\r" in body:
            fail(f"MCP response on {method} contains embedded newlines: {line[:200]!r}")
        try:
            return json.loads(text)
        except json.JSONDecodeError:
            fail(f"MCP response on {method} is not a single JSON line: {line[:200]!r}")

    def call(self, name: str, arguments: dict | None = None) -> dict:
        rec = self.rpc("tools/call", {"name": name, "arguments": arguments or {}})
        if "error" in rec:
            fail(f"{name} json-rpc error: {rec['error']}")
        result = rec.get("result") or {}
        text = ""
        for c in result.get("content") or []:
            if isinstance(c, dict) and c.get("type") == "text":
                text = str(c.get("text", ""))
        try:
            payload = json.loads(text) if text else {}
        except json.JSONDecodeError:
            fail(f"{name} non-json payload: {text[:400]}")
        if not isinstance(payload, dict):
            fail(f"{name} payload not object")
        return payload


def _ok(rec: dict, what: str) -> dict:
    if not bool(rec.get("ok", False)):
        fail(f"{what}: {rec}")
    return rec


def _model(rec: dict) -> dict:
    if "model" in rec and isinstance(rec["model"], dict):
        return rec["model"]
    if "result" in rec and isinstance(rec["result"], dict) and "model" in rec["result"]:
        return rec["result"]["model"]
    return rec


def main() -> int:
    mcp = StdioMcp()
    try:
        init = mcp.rpc("initialize", {"protocolVersion": "2024-11-05", "capabilities": {},
                                      "clientInfo": {"name": "sx-e2e", "version": "0"}})
        if "error" in init:
            fail(f"initialize: {init['error']}")
        listed = mcp.rpc("tools/list")
        if "error" in listed:
            fail(f"tools/list error (no silent fallback): {listed['error']}")
        tools = ((listed.get("result") or {}).get("tools")) or []
        names = [str(t.get("name", "")) for t in tools if isinstance(t, dict)]
        if not names:
            fail("tools/list empty (fallback forbidden)")
        stub = {"new_document", "run_commands", "describe", "snapshot", "select", "export",
                "verify", "diagnose", "view_capture", "screenshot", "undo", "redo"}
        if set(names) == stub or len(names) <= 12:
            fail("tools/list looks like FALLBACK_TOOLS stub")
        required = ["asm_sweep", "clamp_build", "export_threemf", "history_list",
                    "feature_thread", "feature_extrude"]
        missing = [n for n in required if n not in names]
        if missing:
            fail(f"missing advertised tools {missing}")
        unknown = mcp.call("this_tool_does_not_exist")
        if bool(unknown.get("ok", True)) and "unknown" not in str(unknown).lower():
            fail(f"bogus tool should fail: {unknown}")

        tmp = Path(tempfile.mkdtemp(prefix="sx-mcp-e2e-"))
        nut = tmp / "nut.sxp"
        screw = tmp / "screw.sxp"
        out3mf = tmp / "pair.3mf"

        _ok(mcp.call("document_new", {"kind": "part"}), "document_new")
        _ok(mcp.call("run_commands", {"commands": [
            {"name": "sketch.start", "args": {"plane": "XY"}},
            {"name": "sketch.circle", "args": {"center": [0, 0], "diameter": 20.0}},
            {"name": "feature.extrude", "args": {"distance": 12.0, "op": "new"}},
        ]}), "nut extrude")
        desc = _model(_ok(mcp.call("describe", {"mode": "summary"}), "describe summary"))
        if desc.get("compact") is not True and desc.get("bodies"):
            faces = (desc["bodies"][0] or {}).get("faces") or []
            if faces:
                fail("summary describe still includes faces")
        full = _model(_ok(mcp.call("describe"), "describe full"))
        bodies = full.get("bodies") or []
        if not bodies:
            fail("no bodies after extrude")
        body = str(bodies[0].get("id", ""))
        faces = bodies[0].get("faces") or []
        if faces and isinstance(faces[0], dict):
            if "normal" not in faces[0] or "centroid" not in faces[0]:
                fail(f"face metadata missing: {faces[0].keys()}")
        prev = mcp.call("select_preview", {"selector": "+z faces"})
        ids = prev.get("ids") or []
        face = str(ids[0]) if ids else ""
        if face:
            started = mcp.call("sketch_start", {"plane": face})
            if not bool(started.get("ok", False)):
                fail(f"sketch.start on face: {started}")
            mcp.call("sketch_exit", {})
        thr = _ok(mcp.call("feature_thread", {
            "target": body, "designation": "Tr12x3", "internal": True, "turns": 3.0,
        }), "feature.thread")
        feats = _model(_ok(mcp.call("describe"), "describe after thread")).get("features") or []
        types = [str(f.get("type", "")) for f in feats if isinstance(f, dict)]
        if "thread" not in types:
            fail(f"thread not in history: {types}")
        extrude_id = next((str(f.get("id", "")) for f in feats if str(f.get("type")) == "extrude"), "")
        if extrude_id:
            mcp.call("feature_edit_params", {"feature": extrude_id, "params": {"distance": 14.0}})
        types2 = [str(f.get("type", "")) for f in
                  (_model(_ok(mcp.call("describe"), "describe after edit")).get("features") or [])
                  if isinstance(f, dict)]
        if "thread" not in types2:
            fail("thread vanished after edit_params")
        _ok(mcp.call("document_save", {"path": str(nut)}), "save nut")

        _ok(mcp.call("document_new", {"kind": "part"}), "new screw")
        _ok(mcp.call("run_commands", {"commands": [
            {"name": "sketch.start", "args": {"plane": "XZ"}},
            {"name": "sketch.rectangle", "args": {"p1": [3, 0], "p2": [6, 16]}},
            {"name": "feature.revolve", "args": {"angle": 360, "op": "new"}},
        ]}), "revolve 360")
        sdesc = _model(_ok(mcp.call("describe"), "screw describe"))
        sbodies = sdesc.get("bodies") or []
        if not sbodies:
            fail("no screw body")
        _ok(mcp.call("feature_thread", {
            "target": str(sbodies[0].get("id", "")),
            "designation": "Tr12x3",
            "internal": False,
            "turns": 3.0,
        }), "external thread")
        _ok(mcp.call("document_save", {"path": str(screw)}), "save screw")

        _ok(mcp.call("document_new", {"kind": "assembly"}), "new assembly")
        ins_a = _ok(mcp.call("assembly_insert", {"path": str(nut)}), "insert nut")
        ins_b = _ok(mcp.call("assembly_insert", {"path": str(screw)}), "insert screw")
        insts = (ins_a.get("instance_ids") or ins_a.get("ids") or [])
        insts_b = (ins_b.get("instance_ids") or ins_b.get("ids") or [])
        ia = str(insts[0]) if insts else ""
        ib = str(insts_b[0]) if insts_b else ""
        if ia:
            mcp.call("assembly_transform", {"id": ia, "translation": [0, 0, 0], "rotation_deg": [0, 0, 90]})
        adesc = _model(_ok(mcp.call("describe"), "asm describe"))
        asm_faces = []
        for b in adesc.get("bodies") or []:
            for f in (b.get("faces") or []) if isinstance(b, dict) else []:
                if isinstance(f, dict):
                    asm_faces.append(str(f.get("id") or f.get("ref") or ""))
        if ia and ib and len(asm_faces) >= 2:
            mcp.call("asm_add_joint", {
                "type": "revolute",
                "instance_a": ia, "face_a": asm_faces[0],
                "instance_b": ib, "face_b": asm_faces[1],
            })
            mcp.call("asm_set_joint_value", {"id": "", "value": 0.2})
        if ia and ib:
            inter = mcp.call("measure_interference", {"a": ia, "b": ib})
            if float(inter.get("volume", -2)) < 0:
                fail(f"interference returned negative: {inter}")
        mass = mcp.call("measure_mass", {})
        if not bool(mass.get("ok", False)):
            fail(f"measure.mass default: {mass}")
        walls = _ok(mcp.call("print_check_min_wall", {"min_wall_mm": 1.2}), "min wall")
        digest = str(walls.get("digest", ""))
        mw = float(walls.get("min_wall", 0.0))
        if digest and f"{mw:.2f}" not in digest and "min wall" in digest:
            fail(f"digest mismatch min_wall={mw} digest={digest}")
        _ok(mcp.call("export_threemf", {"path": str(out3mf)}), "export.threemf")
        if not out3mf.is_file() or out3mf.stat().st_size < 64:
            fail("3mf missing")
        with zipfile.ZipFile(out3mf) as zf:
            xml = zf.read("3D/3dmodel.model").decode("utf-8", "replace")
        if xml.count("<object") < 1:
            fail("3mf has no objects")
        print("ok mcp live e2e tools=%d 3mf=%d" % (len(names), out3mf.stat().st_size))
        return 0
    finally:
        mcp.close()


if __name__ == "__main__":
    raise SystemExit(main())
