#!/usr/bin/env python3
"""SolidExpress local stdio MCP server.

Thin wrapper: every tool is CommandBus.run / run_commands / sx_query.
No TCP listener of its own. Talks to a Godot child via JSONL files
(SX_MCP_IN / SX_MCP_OUT) when SX_MCP=1.

Protocol: MCP JSON-RPC 2.0 on stdin/stdout (Content-Length framing or
newline JSON). Zero telemetry.

MCP tool names replace '.' with '_' (asm.sweep → asm_sweep). Routing uses
the live CommandBus registry map, never a prefix heuristic. Advertised MCP
names and dotted CommandBus names both resolve.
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

def mcp_name_for(bus_name: str) -> str:
    """CommandBus name → advertised MCP tool name."""
    return bus_name.replace(".", "_")


def build_cmd_map(commands: list[Any]) -> dict[str, str]:
    """Map advertised MCP names and dotted CommandBus names to the bus name."""
    out: dict[str, str] = {}
    for c in commands:
        if not isinstance(c, dict):
            continue
        name = str(c.get("name", "")).strip()
        if not name:
            continue
        out[name] = name
        out[mcp_name_for(name)] = name
    return out


def _occt_lib_dir() -> Path | None:
    prefix = os.environ.get("OCCT_PREFIX", "/opt/occt-8.0.1")
    lib = Path(prefix) / "lib"
    if lib.is_dir():
        return lib
    fallback = Path("/opt/occt-8.0.1/lib")
    if fallback.is_dir():
        return fallback
    return None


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
        self.cmd_map: dict[str, str] = {}
        self._stderr_path = self.dir / "godot.err"
        self._fail: str | None = None

    def start(self) -> None:
        if self.started:
            if self._fail:
                raise RuntimeError(self._fail)
            return
        godot = os.environ.get("GODOT_BIN", str(GODOT))
        if not Path(godot).is_file():
            self._fail = f"Godot binary not found: {godot}"
            raise RuntimeError(self._fail)
        env = os.environ.copy()
        env["SX_MCP"] = "1"
        env["SX_MCP_IN"] = str(self.inp)
        env["SX_MCP_OUT"] = str(self.outp)
        lib = _occt_lib_dir()
        if lib is not None:
            prev = env.get("LD_LIBRARY_PATH", "")
            env["LD_LIBRARY_PATH"] = str(lib) + ((":" + prev) if prev else "")
        cmd = [godot, "--path", str(ROOT / "game"), "--audio-driver", "Dummy"]
        if os.environ.get("SX_MCP_HEADLESS", "1") == "1":
            cmd.insert(1, "--headless")
        err_fh = self._stderr_path.open("wb")
        self.proc = subprocess.Popen(
            cmd,
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=err_fh,
        )
        self.started = True
        try:
            self._wait_ready(30.0)
        except Exception as exc:
            self._fail = str(exc)
            raise

    def _stderr_tail(self, n: int = 40) -> str:
        try:
            text = self._stderr_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            return ""
        lines = [ln for ln in text.splitlines() if ln.strip()]
        return "\n".join(lines[-n:])

    def _wait_ready(self, timeout: float) -> None:
        deadline = time.time() + timeout
        while time.time() < deadline:
            for rec in self._poll():
                if rec.get("event") == "ready" or rec.get("ok"):
                    return
            time.sleep(0.05)
            if self.proc and self.proc.poll() is not None:
                tail = self._stderr_tail()
                code = self.proc.returncode
                msg = f"godot exited before MCP ready (exit {code})"
                if tail:
                    msg += f": {tail[-800:]}"
                raise RuntimeError(msg)
        tail = self._stderr_tail()
        msg = "godot MCP ready timeout"
        if tail:
            msg += f": {tail[-800:]}"
        raise TimeoutError(msg)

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
            if self.proc and self.proc.poll() is not None:
                tail = self._stderr_tail()
                msg = f"godot exited during call (exit {self.proc.returncode})"
                if tail:
                    msg += f": {tail[-800:]}"
                raise RuntimeError(msg)
            time.sleep(0.02)
        return {"ok": False, "error": "timeout", "id": self._seq, "code": "timeout"}

    def list_commands(self, timeout: float = 45.0) -> list[dict[str, Any]]:
        rec = self.call({"op": "list"}, timeout=timeout)
        if not bool(rec.get("ok", False)):
            raise RuntimeError(str(rec.get("error") or rec.get("message") or "list failed"))
        cmds = rec.get("commands") or []
        if not isinstance(cmds, list) or not cmds:
            raise RuntimeError("CommandBus registry was empty")
        self.cmd_map = build_cmd_map(cmds)
        return [c for c in cmds if isinstance(c, dict)]

    def resolve(self, name: str) -> str | None:
        if not self.cmd_map:
            self.list_commands()
        if name in self.cmd_map:
            return self.cmd_map[name]
        return None

    def close(self) -> None:
        if self.proc and self.proc.poll() is None:
            try:
                self.call({"op": "quit"}, timeout=3.0)
            except Exception:
                pass
            try:
                self.proc.terminate()
            except Exception:
                pass


BACKEND = GodotBackend()


def tool_list() -> list[dict[str, Any]]:
    cmds = BACKEND.list_commands()
    tools: list[dict[str, Any]] = []
    for c in cmds:
        name = str(c.get("name", ""))
        if not name:
            continue
        tools.append({
            "name": mcp_name_for(name),
            "description": str(c.get("desc") or name),
            "inputSchema": {
                "type": "object",
                "properties": _schema_props(c.get("args_schema") or []),
            },
        })
    if not tools:
        raise RuntimeError("no CommandBus tools advertised")
    return tools


def _schema_props(fields: list[Any]) -> dict[str, Any]:
    props: dict[str, Any] = {}
    for f in fields:
        if not isinstance(f, dict):
            continue
        n = str(f.get("name", ""))
        if not n:
            continue
        kind = str(f.get("kind", "string"))
        t = "number" if kind in ("length", "angle", "int", "number") else "boolean" if kind == "bool" else "string"
        if kind in ("ids", "list", "point", "vector"):
            t = "array"
        props[n] = {"type": t}
        unit = str(f.get("unit", ""))
        if unit:
            props[n]["description"] = unit
    return props


def call_tool(name: str, arguments: dict[str, Any]) -> dict[str, Any]:
    if name in ("screenshot", "view_capture"):
        cmd = "view.capture"
    else:
        cmd = BACKEND.resolve(name)
        if cmd is None:
            return {
                "ok": False,
                "code": "unknown command",
                "message": f"unknown command {name}",
                "error": f"unknown command {name}",
                "state": "",
                "ids": [],
            }
    if name == "run_commands" or cmd == "run_commands":
        return BACKEND.call({"op": "run_commands", "commands": arguments.get("commands", [])})
    if cmd in ("describe", "snapshot") or name in ("describe", "snapshot"):
        payload: dict[str, Any] = {"op": cmd if cmd in ("describe", "snapshot") else name}
        payload.update({k: v for k, v in arguments.items() if k in ("mode", "compact")})
        return BACKEND.call(payload)
    if name == "verify" or cmd == "verify":
        return BACKEND.call({"op": "verify", "spec": arguments.get("spec", arguments)})
    return BACKEND.call({"op": "run", "name": cmd, "args": arguments})


def _rpc_error(mid: Any, message: str, code: int = -32000) -> dict[str, Any]:
    return {"jsonrpc": "2.0", "id": mid, "error": {"code": code, "message": message}}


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
        try:
            tools = tool_list()
        except Exception as exc:
            return _rpc_error(mid, f"SolidExpress MCP backend failed: {exc}")
        return {"jsonrpc": "2.0", "id": mid, "result": {"tools": tools}}
    if method == "tools/call":
        params = msg.get("params") or {}
        name = str(params.get("name", ""))
        args = params.get("arguments") or {}
        try:
            rec = call_tool(name, args if isinstance(args, dict) else {})
        except Exception as exc:
            rec = {"ok": False, "code": "backend", "message": str(exc), "error": str(exc)}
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
        try:
            print(json.dumps(tool_list(), indent=2))
            return 0
        except Exception as exc:
            print(json.dumps({"error": str(exc)}), file=sys.stderr)
            return 1
        finally:
            BACKEND.close()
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
