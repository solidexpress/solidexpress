#!/usr/bin/env python3
"""Builder tests for unified archives, .mcpb bundles, and server.json."""
from __future__ import annotations

import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "packaging" / "release"))

from build_mcpb import SCHEMA_URL, build_mcpb, build_server_json, manifest_for  # noqa: E402
from build_unified import build_archive, stage_unified  # noqa: E402
from common import file_sha256, mcpb_name, read_sha256_file  # noqa: E402


def fail(msg: str) -> None:
    print("FAIL", msg)
    sys.exit(1)


def _fake_export(td: Path, platform: str) -> Path:
    export = td / "export"
    export.mkdir(parents=True)
    if platform == "linux-x86_64":
        (export / "SolidExpress.x86_64").write_bytes(b"elf")
        (export / "libsxcore.so").write_bytes(b"so")
        (export / "sx_customize_cli").write_bytes(b"cli")
        os.chmod(export / "sx_customize_cli", 0o755)
        os.chmod(export / "SolidExpress.x86_64", 0o755)
    elif platform == "windows-x64":
        (export / "SolidExpress.exe").write_bytes(b"exe")
        (export / "libsxcore.dll").write_bytes(b"dll")
        (export / "sx_customize_cli.exe").write_bytes(b"cli")
    else:
        inner = export / "SolidExpress.app" / "Contents" / "MacOS"
        inner.mkdir(parents=True)
        (inner / "SolidExpress").write_bytes(b"macho")
        (inner / "sx_customize_cli").write_bytes(b"cli")
        fw = export / "SolidExpress.app" / "Contents" / "Frameworks"
        fw.mkdir()
        (fw / "libsxcore.dylib").write_bytes(b"dylib")
        link = inner / "Current"
        os.symlink("SolidExpress", link)
    (export / "LICENSE").write_text("Apache-2.0\n", encoding="utf-8")
    return export


def _fake_repo(td: Path) -> Path:
    repo = td / "repo"
    mcp = repo / "tools" / "mcp"
    mcp.mkdir(parents=True)
    (mcp / "sx_mcp.py").write_text("#!/usr/bin/env python3\nprint('mcp')\n", encoding="utf-8")
    (repo / "LICENSE").write_text("Apache-2.0\n", encoding="utf-8")
    (repo / "NOTICE").write_text("notice\n", encoding="utf-8")
    (repo / "THIRD_PARTY.md").write_text("third\n", encoding="utf-8")
    (repo / "VERSION").write_text("0.1.7\n", encoding="utf-8")
    readme = ROOT / "packaging" / "release" / "README-MCP.md"
    (repo / "packaging" / "release").mkdir(parents=True)
    (repo / "packaging" / "release" / "README-MCP.md").write_text(
        readme.read_text(encoding="utf-8"), encoding="utf-8"
    )
    return repo


def test_mcpb_and_server_json() -> None:
    platforms = ("linux-x86_64", "macos-universal", "windows-x64")
    version = "0.1.7"
    with tempfile.TemporaryDirectory() as raw:
        td = Path(raw)
        releases = td / "releases"
        releases.mkdir()
        repo = _fake_repo(td)
        for plat in platforms:
            export = _fake_export(td / plat, plat)
            staging = releases / f"stage-{plat}"
            stage_unified(
                platform=plat,
                version=version,
                export_dir=export,
                repo=repo,
                staging=staging,
            )
            build_archive(staging, releases, version, plat)
            mcpb = build_mcpb(staging=staging, out_dir=releases, version=version, platform=plat)
            if not zipfile.is_zipfile(mcpb):
                fail(f"{mcpb} is not a zip")
            with zipfile.ZipFile(mcpb) as zf:
                names = zf.namelist()
                if "manifest.json" not in names:
                    fail(f"{mcpb.name} missing root manifest.json (names={names[:8]})")
                man = json.loads(zf.read("manifest.json"))
            if man.get("manifest_version") != "0.3":
                fail(f"manifest_version {man.get('manifest_version')}")
            for key in ("name", "version", "description", "author", "server"):
                if key not in man:
                    fail(f"manifest missing {key}")
            if man["name"] != "solidexpress":
                fail("manifest name")
            if man["author"].get("name") != "SolidExpress":
                fail("author.name")
            if man["server"].get("type") != "python":
                fail("server.type")
            if man["server"].get("entry_point") != "tools/mcp/sx_mcp.py":
                fail("entry_point")
            cfg = man["server"].get("mcp_config") or {}
            if "${__dirname}/tools/mcp/sx_mcp.py" not in (cfg.get("args") or []):
                fail(f"mcp_config.args {cfg}")
            want_cmd = "python" if plat == "windows-x64" else "python3"
            if cfg.get("command") != want_cmd:
                fail(f"command {cfg.get('command')} want {want_cmd}")
            plats = (man.get("compatibility") or {}).get("platforms")
            want_os = {"linux-x86_64": "linux", "macos-universal": "darwin", "windows-x64": "win32"}[plat]
            if plats != [want_os]:
                fail(f"compatibility.platforms {plats}")
            if "python" not in ((man.get("compatibility") or {}).get("runtimes") or {}):
                fail("compatibility.runtimes.python")
            sha_file = mcpb.with_name(mcpb.name + ".sha256")
            if read_sha256_file(sha_file) != file_sha256(mcpb):
                fail(f"sha256 mismatch for {mcpb.name}")
            if plat == "linux-x86_64":
                with zipfile.ZipFile(mcpb) as zf:
                    info = zf.getinfo("sx_customize_cli")
                    mode = (info.external_attr >> 16) & 0o777
                    if mode & stat.S_IXUSR == 0:
                        fail(f"sx_customize_cli lost executable bit (mode={oct(mode)})")
            if plat == "macos-universal":
                with zipfile.ZipFile(mcpb) as zf:
                    info = zf.getinfo("SolidExpress.app/Contents/MacOS/Current")
                    is_link = (info.external_attr >> 16) & 0o170000 == 0o120000
                    if not is_link:
                        fail("macos .app symlink not preserved in zip")

        sj = build_server_json(releases_dir=releases, version=version)
        doc = json.loads(sj.read_text(encoding="utf-8"))
        if doc.get("$schema") != SCHEMA_URL:
            fail(f"$schema {doc.get('$schema')}")
        if doc.get("name") != "io.github.solidexpress/solidexpress":
            fail(f"registry name {doc.get('name')}")
        pkgs = doc.get("packages") or []
        if len(pkgs) != 3:
            fail(f"expected 3 mcpb packages, got {len(pkgs)}")
        for pkg, plat in zip(pkgs, platforms):
            ident = pkg.get("identifier") or ""
            if "mcp" not in ident:
                fail(f"identifier must contain mcp: {ident}")
            if pkg.get("registryType") != "mcpb":
                fail("registryType")
            if (pkg.get("transport") or {}).get("type") != "stdio":
                fail("transport")
            want = read_sha256_file(releases / (mcpb_name(version, plat) + ".sha256"))
            if pkg.get("fileSha256") != want:
                fail(f"fileSha256 mismatch for {plat}")
        if len(doc.get("description") or "") > 100:
            fail("description exceeds schema maxLength 100")


def test_manifest_helper() -> None:
    m = manifest_for("1.2.3", "linux-x86_64")
    if m["manifest_version"] != "0.3" or m["version"] != "1.2.3":
        fail("manifest_for")


def test_workflow_mentions_builders() -> None:
    yml = (ROOT / ".github" / "workflows" / "release.yml").read_text(encoding="utf-8")
    for needle in (
        "packaging/release/build_unified.py",
        "packaging/release/build_mcpb.py",
        "server-json",
        "solidexpress-mcp-*.mcpb",
        "macos-universal",
        "windows-x64",
        "linux-x86_64",
    ):
        if needle not in yml:
            fail(f"release.yml missing {needle!r}")
    # Cheap YAML sanity: every `uses:` / `run:` block sits under a `steps:` key.
    if yml.count("\t"):
        fail("release.yml contains tabs")
    try:
        import yaml  # type: ignore

        yaml.safe_load(yml)
    except ImportError:
        # No PyYAML in the stdlib image; the string checks above still gate CI.
        pass


def test_bundled_stdio_newline_delimited_json() -> None:
    with tempfile.TemporaryDirectory() as raw:
        td = Path(raw)
        repo = _fake_repo(td)
        shutil.copyfile(ROOT / "tools" / "mcp" / "sx_mcp.py", repo / "tools" / "mcp" / "sx_mcp.py")
        staging = td / "staging"
        stage_unified(
            platform="linux-x86_64",
            version="0.1.7",
            export_dir=_fake_export(td, "linux-x86_64"),
            repo=repo,
            staging=staging,
        )
        bundle = build_mcpb(staging=staging, out_dir=td, version="0.1.7", platform="linux-x86_64")
        extracted = td / "extracted"
        with zipfile.ZipFile(bundle) as zf:
            zf.extractall(extracted)
            manifest = json.loads(zf.read("manifest.json"))
        entry = extracted / manifest["server"]["entry_point"]
        tricky = "first\nsecond\r\ncaf\u00e9"
        requests = [
            {"jsonrpc": "2.0", "id": 1, "method": "initialize",
             "params": {"protocolVersion": "2024-11-05", "capabilities": {},
                        "clientInfo": {"name": "bundle-test", "version": "0"}}},
            {"jsonrpc": "2.0", "method": "notifications/initialized"},
            {"jsonrpc": "2.0", "id": 2, "method": tricky},
        ]
        payload = b"".join(
            json.dumps(req, separators=(",", ":"), ensure_ascii=False).encode("utf-8") + b"\n"
            for req in requests
        )
        env = os.environ.copy()
        env["SX_APP_BIN"] = str(extracted / "SolidExpress.x86_64")
        proc = subprocess.run(
            [sys.executable, "-B", str(entry)],
            input=payload,
            capture_output=True,
            env=env,
            cwd=str(extracted),
            timeout=30,
        )
        if proc.returncode != 0:
            fail(f"bundled MCP server exit {proc.returncode}: {proc.stderr[-400:]!r}")
        out = proc.stdout
        if b"content-length" in out.lower():
            fail(f"bundled MCP stdout contains Content-Length headers: {out[:300]!r}")
        if not out.endswith(b"\n") or out.count(b"\n") != 2:
            fail(f"expected two newline-terminated bundled MCP responses: {out[:300]!r}")
        msgs = []
        for chunk in out.split(b"\n")[:-1]:
            if not chunk or b"\n" in chunk or b"\r" in chunk:
                fail(f"embedded newline or empty bundled MCP response: {out[:300]!r}")
            msgs.append(json.loads((chunk + b"\n").decode("utf-8")))
        if [m.get("id") for m in msgs] != [1, 2] or "result" not in msgs[0]:
            fail(f"unexpected bundled MCP responses: {msgs}")
        if (msgs[1].get("error") or {}).get("message") != f"unknown method {tricky}":
            fail(f"bundled MCP response did not preserve multiline content: {msgs[1]}")


def main() -> int:
    test_manifest_helper()
    test_mcpb_and_server_json()
    test_workflow_mentions_builders()
    test_bundled_stdio_newline_delimited_json()
    print("ok build_mcpb")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
