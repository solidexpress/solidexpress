#!/usr/bin/env python3
"""Release-mode MCP: discovery, launch argv, version, instructions, stdio hygiene."""
from __future__ import annotations

import json
import os
import queue
import re
import stat
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "mcp"))

from sx_mcp import (  # noqa: E402
    EXPORT_SXP_HINT,
    MCP_INSTRUCTIONS,
    discover_launch,
    handle,
    server_version,
)


def fail(msg: str) -> None:
    print("FAIL", msg)
    sys.exit(1)


def _touch_exec(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"fake")
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


def test_discovery_order() -> None:
    with tempfile.TemporaryDirectory() as raw:
        td = Path(raw)
        script = td / "bundle" / "tools" / "mcp" / "sx_mcp.py"
        script.parent.mkdir(parents=True)
        script.write_text("#\n", encoding="utf-8")
        env_app = td / "from-env" / "SolidExpress.x86_64"
        _touch_exec(env_app)
        beside = td / "beside" / "SolidExpress.x86_64"
        _touch_exec(beside)
        beside_script = td / "beside" / "sx_mcp.py"
        beside_script.write_text("#\n", encoding="utf-8")
        install = td / "opt" / "SolidExpress"
        _touch_exec(install / "SolidExpress.x86_64")
        bundle_app = td / "bundle" / "SolidExpress.x86_64"
        _touch_exec(bundle_app)

        # 1. SX_APP_BIN wins over beside-script / bundle root / install dir.
        p = discover_launch(
            env={"SX_APP_BIN": str(env_app)},
            script_file=script,
            platform="linux",
            install_dirs=[install],
        )
        if p.mode != "release" or p.binary.resolve() != env_app.resolve():
            fail(f"SX_APP_BIN should win, got {p}")
        if "--path" in p.argv:
            fail("release mode must not pass --path")
        if "--headless" not in p.argv:
            fail("release mode must pass --headless")
        if p.add_occt_libpath:
            fail("release mode must not add host OCCT lib path")

        # 2. Beside the script.
        p = discover_launch(
            env={},
            script_file=beside_script,
            platform="linux",
            install_dirs=[install],
        )
        if p.binary.resolve() != beside.resolve():
            fail(f"beside script expected {beside}, got {p.binary}")

        # 3. Bundle root (walk up from tools/mcp/sx_mcp.py).
        p = discover_launch(
            env={},
            script_file=script,
            platform="linux",
            install_dirs=[],
        )
        if p.binary.resolve() != bundle_app.resolve():
            fail(f"bundle root expected {bundle_app}, got {p.binary}")

        # 4. Install dir when nothing beside the script.
        empty = td / "empty"
        empty.mkdir()
        empty_script = empty / "sx_mcp.py"
        empty_script.write_text("#\n", encoding="utf-8")
        p = discover_launch(
            env={},
            script_file=empty_script,
            platform="linux",
            install_dirs=[install],
        )
        if p.binary.resolve() != (install / "SolidExpress.x86_64").resolve():
            fail(f"install dir expected, got {p.binary}")

        # Windows / macOS names.
        wdir = td / "win"
        wexe = wdir / "SolidExpress.exe"
        _touch_exec(wexe)
        wscript = wdir / "sx_mcp.py"
        wscript.write_text("#\n", encoding="utf-8")
        p = discover_launch(env={}, script_file=wscript, platform="win32", install_dirs=[])
        if p.binary.name != "SolidExpress.exe":
            fail(f"windows name {p.binary}")

        mdir = td / "mac"
        inner = mdir / "SolidExpress.app" / "Contents" / "MacOS" / "SolidExpress"
        _touch_exec(inner)
        mscript = mdir / "sx_mcp.py"
        mscript.write_text("#\n", encoding="utf-8")
        p = discover_launch(env={}, script_file=mscript, platform="darwin", install_dirs=[])
        if p.binary.resolve() != inner.resolve():
            fail(f"macos inner expected {inner}, got {p.binary}")


def test_checkout_fallback() -> None:
    p = discover_launch(script_file=ROOT / "tools" / "mcp" / "sx_mcp.py", env={})
    if p.mode != "checkout":
        fail(f"expected checkout fallback in this repo, got {p.mode}")
    if "--path" not in p.argv:
        fail("checkout must pass --path")
    if "--headless" not in p.argv:
        fail("checkout default is headless")
    if not p.add_occt_libpath:
        fail("checkout must add OCCT lib path")
    game = Path(p.argv[p.argv.index("--path") + 1])
    if not (game / "project.godot").is_file():
        fail(f"checkout --path is not game/: {game}")
    override = "/tmp/custom-godot-bin-for-test"
    p = discover_launch(
        script_file=ROOT / "tools" / "mcp" / "sx_mcp.py",
        env={"GODOT_BIN": override},
    )
    if p.argv[0] != override:
        fail(f"GODOT_BIN should override checkout godot, got {p.argv[0]}")


def test_version_and_initialize() -> None:
    if server_version(env={"SX_VERSION": "8.8.8"}) != "8.8.8":
        fail("SX_VERSION env")
    with tempfile.TemporaryDirectory() as raw:
        td = Path(raw)
        script = td / "sx_mcp.py"
        script.write_text("#\n", encoding="utf-8")
        (td / "VERSION").write_text("2.3.4\n", encoding="utf-8")
        if server_version(env={}, script_file=script) != "2.3.4":
            fail("VERSION file next to script")
    if server_version(env={}, script_file=ROOT / "tools" / "mcp" / "sx_mcp.py") == "unknown":
        fail("repo VERSION should be found")
    if server_version(env={}, script_file=ROOT / "tools" / "mcp" / "sx_mcp.py") == "0.1.0" and (
        ROOT / "VERSION"
    ).read_text(encoding="utf-8").strip() != "0.1.0":
        fail("must not hardcode 0.1.0")
    rec = handle({"jsonrpc": "2.0", "id": 1, "method": "initialize"})
    result = rec.get("result") or {}
    ver = (result.get("serverInfo") or {}).get("version")
    if not ver or ver == "0.1.0" and server_version() != "0.1.0":
        fail(f"initialize version {ver!r}")
    instr = str(result.get("instructions") or "")
    for needle in (".sxp", "https://solid.express", "--customize"):
        if needle not in instr:
            fail(f"initialize instructions missing {needle!r}")
    for needle in (".sxp", "https://solid.express", "--customize"):
        if needle not in MCP_INSTRUCTIONS or needle not in EXPORT_SXP_HINT:
            fail(f"hint constants missing {needle!r}")


def test_export_descriptions() -> None:
    text = (ROOT / "game" / "scripts" / "command_mcp.gd").read_text(encoding="utf-8")
    for verb in ('"export"', '"export.threemf"'):
        if verb not in text:
            fail(f"missing {verb}")
    # Descriptions live on the _r(...) calls for those verbs.
    for needle in (".sxp", "https://solid.express", "--customize", "document.save"):
        if text.count(needle) < 2:
            fail(f"export descriptions should mention {needle!r} on both export verbs")


def _encode_rpc(msg: dict) -> bytes:
    return json.dumps(msg, separators=(",", ":"), ensure_ascii=False).encode("utf-8") + b"\n"


def _parse_rpc_stdout(raw: bytes) -> list[dict]:
    if re.search(rb"(?im)^content-(length|type)\s*:", raw) or b"content-length" in raw.lower():
        fail(f"stdout contains Content-Length framing headers: {raw[:300]!r}")
    if raw and not raw.endswith(b"\n"):
        fail(f"stdout is not newline-terminated: {raw[-200:]!r}")
    msgs: list[dict] = []
    parts = raw.split(b"\n")
    for chunk in parts[:-1]:
        line = (chunk + b"\n").decode("utf-8")
        body = line[:-1]
        if not body or "\n" in body or "\r" in body:
            fail(f"stdout message must be a single JSON line: {line[:300]!r}")
        try:
            msg = json.loads(line)
        except json.JSONDecodeError:
            fail(f"stdout line is not standalone JSON: {line[:300]!r}")
        if not isinstance(msg, dict) or msg.get("jsonrpc") != "2.0":
            fail(f"stdout line is not a JSON-RPC message: {line[:300]!r}")
        msgs.append(msg)
    return msgs


def test_stdio_hygiene() -> None:
    payload = {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "t", "version": "0"}},
    }
    framed = _encode_rpc(payload)
    env = os.environ.copy()
    env["SX_VERSION"] = "9.9.9"
    env.pop("SX_APP_BIN", None)
    env.pop("DISPLAY", None)
    env.pop("WAYLAND_DISPLAY", None)
    proc = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "mcp" / "sx_mcp.py")],
        input=framed,
        capture_output=True,
        env=env,
        cwd=str(ROOT),
        timeout=30,
    )
    if proc.returncode != 0:
        fail(f"sx_mcp.py exit {proc.returncode} stderr={proc.stderr[-400:]!r}")
    msgs = _parse_rpc_stdout(proc.stdout)
    if len(msgs) != 1:
        fail(f"expected one JSON-RPC message on stdout, got {len(msgs)} stdout={proc.stdout[:300]!r}")
    result = msgs[0].get("result") or {}
    if (result.get("serverInfo") or {}).get("version") != "9.9.9":
        fail(f"scripted initialize version {result.get('serverInfo')}")
    instr = str(result.get("instructions") or "")
    if ".sxp" not in instr:
        fail("scripted initialize missing instructions")
    # Diagnostics, if any, stay on stderr. stdout must not contain 'Godot' logs.
    if b"Godot" in proc.stdout or b"WARNING" in proc.stdout:
        fail("Godot/warning leaked onto stdout")
    try:
        json.dumps(msgs[0])
    except TypeError:
        fail("stdout message is not JSON")


def test_stdio_newline_delimited_json() -> None:
    tricky = "first\nsecond\r\nthird\u2028caf\u00e9"
    init = {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {"protocolVersion": "2024-11-05", "capabilities": {},
                   "clientInfo": {"name": "stock-client", "version": "0"}},
    }
    requests = [
        init,
        {"jsonrpc": "2.0", "method": "notifications/initialized"},
        {"jsonrpc": "2.0", "id": 2, "method": tricky},
        {"jsonrpc": "2.0", "id": 3, "method": "shutdown"},
    ]
    env = os.environ.copy()
    env.pop("SX_APP_BIN", None)
    proc = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "mcp" / "sx_mcp.py")],
        input=(b"\n" + _encode_rpc(requests[0]) + b"\r\n   \t\n"
               + _encode_rpc(requests[1])[:-1] + b"\r\n"
               + _encode_rpc(requests[2]) + _encode_rpc(requests[3]) + b"\n"),
        capture_output=True,
        env=env,
        cwd=str(ROOT),
        timeout=30,
    )
    if proc.returncode != 0:
        fail(f"sx_mcp.py exit {proc.returncode} stderr={proc.stderr[-400:]!r}")
    msgs = _parse_rpc_stdout(proc.stdout)
    if [m.get("id") for m in msgs] != [1, 2, 3]:
        fail(f"expected responses 1, 2, 3 and none for notification: {proc.stdout!r}")
    if proc.stdout.count(b"\n") != 3 or b"\r" in proc.stdout:
        fail(f"expected exactly three LF-terminated responses: {proc.stdout!r}")
    if (msgs[0].get("result") or {}).get("protocolVersion") != "2024-11-05":
        fail(f"initialize failed: {msgs[0]}")
    err = msgs[1].get("error") or {}
    if err.get("code") != -32601 or err.get("message") != f"unknown method {tricky}":
        fail(f"multiline/unicode content was not preserved: {msgs[1]}")

    # A stock client keeps stdin open and waits for each response: the server
    # must flush every message immediately.
    live = subprocess.Popen(
        [sys.executable, str(ROOT / "tools" / "mcp" / "sx_mcp.py")],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        env=env,
        cwd=str(ROOT),
    )
    try:
        assert live.stdin and live.stdout
        for req in (requests[0], requests[2]):
            live.stdin.write(_encode_rpc(req))
            live.stdin.flush()
            lines: queue.Queue[bytes] = queue.Queue()
            threading.Thread(target=lambda: lines.put(live.stdout.readline()), daemon=True).start()
            try:
                line = lines.get(timeout=15)
            except queue.Empty:
                fail("MCP server did not flush its response while stdin remained open")
            parsed = _parse_rpc_stdout(line)
            if len(parsed) != 1 or parsed[0].get("id") != req["id"]:
                fail(f"unexpected live response: {line[:300]!r}")
        live.stdin.close()
        remaining = live.stdout.read()
        if remaining:
            fail(f"unexpected extra stdout: {remaining[:300]!r}")
        if live.wait(timeout=15) != 0:
            fail("MCP server exited with an error after stdin EOF")
    finally:
        if live.poll() is None:
            live.kill()
            live.wait()
        for stream in (live.stdin, live.stdout, live.stderr):
            if stream and not stream.closed:
                stream.close()

    # Blank input alone must end cleanly without any output.
    empty = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "mcp" / "sx_mcp.py")],
        input=b"\n\r\n  \n",
        capture_output=True,
        env=env,
        cwd=str(ROOT),
        timeout=30,
    )
    if empty.returncode != 0 or empty.stdout:
        fail(f"blank input should produce no output: {empty.returncode} {empty.stdout!r} {empty.stderr[-400:]!r}")


def main() -> int:
    test_discovery_order()
    test_checkout_fallback()
    test_version_and_initialize()
    test_export_descriptions()
    test_stdio_hygiene()
    test_stdio_newline_delimited_json()
    print("ok mcp release-mode")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
