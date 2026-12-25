#!/usr/bin/env python3
"""SolidExpress local stdio MCP server.

Thin wrapper: every tool is CommandBus.run / run_commands / sx_query.
No TCP listener of its own. Talks to a Godot child via JSONL files
(SX_MCP_IN / SX_MCP_OUT) when SX_MCP=1.

Protocol: MCP JSON-RPC 2.0 on stdin/stdout (Content-Length framing or
newline JSON). Zero telemetry.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
GODOT = ROOT / "tools" / "godot" / "godot"


def _read_rpc() -> dict[str, Any] | None:
    """Read one JSON-RPC message: Content-Length framing or a JSON line."""
    header = b""
    while True:
        ch = sys.stdin.buffer.read(1)
        if not ch:
            return None
        header += ch
        if header.endswith(b"\r\n\r\n") or header.endswith(b"\n\n"):
            break
        if header.startswith(b"{") or header.startswith(b"["):
            rest = header.decode("utf-8")
            while "\n" not in rest:
                more = sys.stdin.buffer.readline()
                if not more:
                    break
                rest += more.decode("utf-8")
            line = rest.split("\n", 1)[0].strip()
            return json.loads(line) if line else None
    text = header.decode("utf-8", "replace")
    length = 0
    for raw in text.splitlines():
        if raw.lower().startswith("content-length:"):
            length = int(raw.split(":", 1)[1].strip())
    body = sys.stdin.buffer.read(length) if length else b""
    if not body:
        return None
    return json.loads(body.decode("utf-8"))


def _write_rpc(msg: dict[str, Any]) -> None:
    raw = json.dumps(msg, separators=(",", ":")).encode("utf-8")
    sys.stdout.buffer.write(f"Content-Length: {len(raw)}\r\n\r\n".encode("ascii") + raw)
    sys.stdout.buffer.flush()


class GodotBackend:
    def __init__(self) -> None:
        self.dir = Path(tempfile.mkdtemp(prefix="sx-mcp-"))
        self.inp = self.dir / "in.jsonl"
        self.outp = self.dir / "out.jsonl"
        self.inp.write_text("", encoding="utf-8")
        self.outp.write_text("", encoding="utf-8")
        self._out_off = 0
        self.proc: subprocess.Popen[bytes] | None = None
        self._seq = 0
        self.started = False

    def start(self) -> None:
        if self.started:
            return
        godot = os.environ.get("GODOT_BIN", str(GODOT))
        env = os.environ.copy()
        env["SX_MCP"] = "1"
        env["SX_MCP_IN"] = str(self.inp)
        env["SX_MCP_OUT"] = str(self.outp)
        occt = env.get("OCCT_PREFIX", "/opt/occt-8.0.1")
        lib = str(Path(occt) / "lib")
        env["LD_LIBRARY_PATH"] = lib + ((":" + env["LD_LIBRARY_PATH"]) if env.get("LD_LIBRARY_PATH") else "")
        display = env.get("DISPLAY", ":1")
        cmd = [godot, "--path", str(ROOT / "game"), "--display-driver", "dummy", "--audio-driver", "Dummy"]
        if os.environ.get("SX_MCP_HEADLESS", "1") == "1":
            cmd.insert(1, "--headless")
        self.proc = subprocess.Popen(
            cmd,
            env={**env, "DISPLAY": display},
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        self.started = True
        self._wait_ready(30.0)

    def _wait_ready(self, timeout: float) -> None:
        deadline = time.time() + timeout
        while time.time() < deadline:
            for rec in self._poll():
                if rec.get("event") == "ready" or rec.get("ok"):
                    return
            time.sleep(0.05)
            if self.proc and self.proc.poll() is not None:
                raise RuntimeError("godot exited before MCP ready")
        raise TimeoutError("godot MCP ready timeout")

    def _poll(self) -> list[dict[str, Any]]:
        data = self.outp.read_text(encoding="utf-8")
        if len(data) <= self._out_off:
            return []
        chunk = data[self._out_off :]
        self._out_off = len(data)
        out: list[dict[str, Any]] = []
        for line in chunk.splitlines():
            line = line.strip()
            if not line:
                continue
            try:
                out.append(json.loads(line))
            except json.JSONDecodeError:
                continue
        return out

    def call(self, payload: dict[str, Any], timeout: float = 60.0) -> dict[str, Any]:
        self.start()
        self._seq += 1
        payload = dict(payload)
        payload["id"] = self._seq
        with self.inp.open("a", encoding="utf-8") as fh:
            fh.write(json.dumps(payload) + "\n")
            fh.flush()
        deadline = time.time() + timeout
        while time.time() < deadline:
            for rec in self._poll():
                if rec.get("id") == self._seq:
                    return rec
            time.sleep(0.02)
        return {"ok": False, "error": "timeout", "id": self._seq}

    def close(self) -> None:
        if self.proc and self.proc.poll() is None:
            try:
                self.call({"op": "quit"}, timeout=3.0)
            except Exception:
                pass
            self.proc.terminate()


BACKEND = GodotBackend()

FALLBACK_TOOLS = [
    "new_document",
    "run_commands",
    "describe",
    "snapshot",
    "select",
    "export",
    "verify",
    "diagnose",
    "view_capture",
    "screenshot",
    "undo",
    "redo",
]


def tool_list() -> list[dict[str, Any]]:
    try:
        rec = BACKEND.call({"op": "list"}, timeout=45.0)
        cmds = rec.get("commands") or []
        tools = []
        for c in cmds:
            name = str(c.get("name", ""))
            if not name:
                continue
            tools.append({
                "name": name.replace(".", "_"),
                "description": str(c.get("desc") or name),
                "inputSchema": {
                    "type": "object",
                    "properties": _schema_props(c.get("args_schema") or []),
                },
            })
        if tools:
            return tools
    except Exception:
        pass
    return [{
        "name": n,
        "description": n,
        "inputSchema": {"type": "object", "properties": {}},
    } for n in FALLBACK_TOOLS]


def _schema_props(fields: list[Any]) -> dict[str, Any]:
    props: dict[str, Any] = {}
    for f in fields:
        if not isinstance(f, dict):
            continue
        n = str(f.get("name", ""))
        if not n:
            continue
        kind = str(f.get("kind", "string"))
        t = "number" if kind in ("length", "angle", "int") else "boolean" if kind == "bool" else "string"
        if kind in ("ids", "list", "point"):
            t = "array"
        props[n] = {"type": t}
    return props


def call_tool(name: str, arguments: dict[str, Any]) -> dict[str, Any]:
    mapped = name.replace("_", ".", 1) if name.startswith(("sketch_", "feature_", "document_", "assembly_", "measure_", "print_", "view_")) else name
    aliases = {
        "new_document": "document.new",
        "view_capture": "view.capture",
        "screenshot": "view.capture",
        "run_commands": "run_commands",
        "describe": "describe",
        "snapshot": "snapshot",
        "verify": "verify",
        "select": "select",
        "diagnose": "diagnose",
        "export": "export",
        "undo": "undo",
        "redo": "redo",
    }
    cmd = aliases.get(name, mapped)
    if name == "run_commands" or cmd == "run_commands":
        return BACKEND.call({"op": "run_commands", "commands": arguments.get("commands", [])})
    if name in ("describe", "snapshot"):
        return BACKEND.call({"op": name})
    if name == "verify":
        return BACKEND.call({"op": "verify", "spec": arguments.get("spec", arguments)})
    return BACKEND.call({"op": "run", "name": cmd, "args": arguments})


def handle(msg: dict[str, Any]) -> dict[str, Any] | None:
    mid = msg.get("id")
    method = str(msg.get("method", ""))
    if method == "initialize":
        return {
            "jsonrpc": "2.0",
            "id": mid,
            "result": {
                "protocolVersion": "2024-11-05",
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "solidexpress", "version": "0.1.0"},
            },
        }
    if method == "notifications/initialized":
        return None
    if method == "tools/list":
        return {"jsonrpc": "2.0", "id": mid, "result": {"tools": tool_list()}}
    if method == "tools/call":
        params = msg.get("params") or {}
        name = str(params.get("name", ""))
        args = params.get("arguments") or {}
        rec = call_tool(name, args if isinstance(args, dict) else {})
        text = json.dumps(rec)
        is_err = not bool(rec.get("ok", True))
        return {
            "jsonrpc": "2.0",
            "id": mid,
            "result": {
                "content": [{"type": "text", "text": text}],
                "isError": is_err,
            },
        }
    if method in ("shutdown", "exit"):
        BACKEND.close()
        return {"jsonrpc": "2.0", "id": mid, "result": {}} if mid is not None else None
    return {
        "jsonrpc": "2.0",
        "id": mid,
        "error": {"code": -32601, "message": f"unknown method {method}"},
    }


def main() -> int:
    if "--print-tools" in sys.argv:
        print(json.dumps(tool_list(), indent=2))
        BACKEND.close()
        return 0
    try:
        while True:
            msg = _read_rpc()
            if msg is None:
                break
            if "method" not in msg:
                continue
            reply = handle(msg)
            if reply is not None:
                _write_rpc(reply)
            if str(msg.get("method")) == "exit":
                break
    finally:
        BACKEND.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
