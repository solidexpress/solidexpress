#!/usr/bin/env python3
"""Build per-platform MCP Registry .mcpb bundles and server.json (stdlib only).

.mcpb is a ZIP whose root contains manifest.json (manifest_version 0.3) plus
the unified payload (exported app, sx_mcp.py, customize CLI, licenses).
"""
from __future__ import annotations

import argparse
import json
import os
import stat
import sys
import zipfile
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

from common import (  # noqa: E402
    MCP_ENTRY,
    MCP_PYTHON_CMD,
    MCPB_DESCRIPTION,
    PLATFORM_TO_MCPB_OS,
    PLATFORMS,
    SERVER_DESCRIPTION,
    SERVER_NAME,
    SERVER_TITLE,
    download_url,
    file_sha256,
    mcpb_name,
    read_sha256_file,
    write_sha256,
)

SCHEMA_URL = "https://static.modelcontextprotocol.io/schemas/2025-12-11/server.schema.json"
PYTHON_RUNTIME = ">=3.10"


def manifest_for(version: str, platform: str) -> dict:
    plat_os = PLATFORM_TO_MCPB_OS[platform]
    cmd = MCP_PYTHON_CMD[platform]
    return {
        "manifest_version": "0.3",
        "name": "solidexpress",
        "version": version,
        "description": MCPB_DESCRIPTION,
        "author": {"name": "SolidExpress"},
        "server": {
            "type": "python",
            "entry_point": MCP_ENTRY,
            "mcp_config": {
                "command": cmd,
                "args": [f"${{__dirname}}/{MCP_ENTRY}"],
            },
        },
        "compatibility": {
            "platforms": [plat_os],
            "runtimes": {"python": PYTHON_RUNTIME},
        },
    }


def _zip_info_for_file(path: Path, arcname: str) -> zipfile.ZipInfo:
    info = zipfile.ZipInfo(arcname)
    st = path.stat()
    info.date_time = (2020, 1, 1, 0, 0, 0)
    info.create_system = 3  # Unix
    info.external_attr = (st.st_mode & 0xFFFF) << 16
    if stat.S_ISDIR(st.st_mode):
        if not arcname.endswith("/"):
            info.filename = arcname + "/"
    return info


def add_tree_to_zip(zf: zipfile.ZipFile, root: Path) -> None:
    """Add files under root at ZIP top level (not wrapped in root's name)."""
    for dirpath, dirnames, filenames in os.walk(root, followlinks=False):
        dirnames.sort()
        filenames.sort()
        base = Path(dirpath)
        for name in filenames:
            path = base / name
            rel = path.relative_to(root).as_posix()
            if path.is_symlink():
                dest = os.readlink(path)
                info = zipfile.ZipInfo(rel)
                info.create_system = 3
                info.external_attr = (0o120777 << 16)
                zf.writestr(info, dest)
                continue
            info = _zip_info_for_file(path, rel)
            with path.open("rb") as fh:
                zf.writestr(info, fh.read(), compress_type=zipfile.ZIP_DEFLATED)


def build_mcpb(
    *,
    staging: Path,
    out_dir: Path,
    version: str,
    platform: str,
) -> Path:
    if platform not in PLATFORMS:
        raise SystemExit(f"unknown platform {platform}")
    if not staging.is_dir():
        raise SystemExit(f"staging dir not found: {staging}")
    mcp_py = staging / MCP_ENTRY
    if not mcp_py.is_file():
        raise SystemExit(f"missing MCP entry point {mcp_py}")

    out_dir.mkdir(parents=True, exist_ok=True)
    dest = out_dir / mcpb_name(version, platform)
    if dest.exists():
        dest.unlink()
    with zipfile.ZipFile(dest, "w") as zf:
        manifest = json.dumps(manifest_for(version, platform), indent=2) + "\n"
        minfo = zipfile.ZipInfo("manifest.json")
        minfo.create_system = 3
        minfo.external_attr = (0o644 << 16)
        zf.writestr(minfo, manifest.encode("utf-8"), compress_type=zipfile.ZIP_DEFLATED)
        add_tree_to_zip(zf, staging)
    write_sha256(dest)
    return dest


def build_server_json(*, releases_dir: Path, version: str) -> Path:
    packages = []
    for platform in PLATFORMS:
        bundle = mcpb_name(version, platform)
        path = releases_dir / bundle
        sha_path = releases_dir / (bundle + ".sha256")
        if not path.is_file():
            continue
        if sha_path.is_file():
            digest = read_sha256_file(sha_path)
        else:
            digest = file_sha256(path)
        ident = download_url(version, bundle)
        if "mcp" not in ident:
            raise SystemExit(f"identifier must contain 'mcp': {ident}")
        packages.append({
            "registryType": "mcpb",
            "identifier": ident,
            "fileSha256": digest,
            "transport": {"type": "stdio"},
        })
    if not packages:
        raise SystemExit(f"no .mcpb packages found in {releases_dir}")
    doc = {
        "$schema": SCHEMA_URL,
        "name": SERVER_NAME,
        "title": SERVER_TITLE,
        "description": SERVER_DESCRIPTION,
        "version": version,
        "websiteUrl": "https://solid.express",
        "packages": packages,
    }
    if len(doc["description"]) > 100:
        raise SystemExit("server.json description exceeds schema maxLength 100")
    out = releases_dir / "server.json"
    out.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")
    return out


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_mcpb = sub.add_parser("mcpb", help="Build one platform .mcpb from a unified staging dir")
    p_mcpb.add_argument("--platform", required=True, choices=PLATFORMS)
    p_mcpb.add_argument("--version", required=True)
    p_mcpb.add_argument("--staging-dir", required=True, type=Path)
    p_mcpb.add_argument("--out-dir", required=True, type=Path)

    p_sj = sub.add_parser("server-json", help="Generate server.json after all .mcpb artifacts exist")
    p_sj.add_argument("--version", required=True)
    p_sj.add_argument("--releases-dir", required=True, type=Path)

    args = ap.parse_args(argv)
    if args.cmd == "mcpb":
        path = build_mcpb(
            staging=args.staging_dir.resolve(),
            out_dir=args.out_dir.resolve(),
            version=args.version,
            platform=args.platform,
        )
        print(f"OK: {path}")
        return 0
    path = build_server_json(releases_dir=args.releases_dir.resolve(), version=args.version)
    print(f"OK: {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
