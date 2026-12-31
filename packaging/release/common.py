"""Shared helpers for unified archives, .mcpb bundles, and server.json."""
from __future__ import annotations

import hashlib
import os
from pathlib import Path

PLATFORMS = ("linux-x86_64", "macos-universal", "windows-x64")

PLATFORM_TO_MCPB_OS = {
    "linux-x86_64": "linux",
    "macos-universal": "darwin",
    "windows-x64": "win32",
}

MCP_PYTHON_CMD = {
    "linux-x86_64": "python3",
    "macos-universal": "python3",
    "windows-x64": "python",
}

ARCHIVE_EXT = {
    "linux-x86_64": "tar.gz",
    "macos-universal": "tar.gz",
    "windows-x64": "zip",
}

MCP_ENTRY = "tools/mcp/sx_mcp.py"

SERVER_NAME = "express.solid/solidexpress"
# Releases up to v0.1.8 published server.json under the GitHub namespace.
LEGACY_SERVER_NAMES = ("io.github.solidexpress/solidexpress",)
SERVER_TITLE = "SolidExpress"
# server.schema.json description maxLength is 100.
SERVER_DESCRIPTION = (
    "Offline parametric CAD MCP: model, export 3MF/STL/STEP, save native .sxp."
)

MCPB_DESCRIPTION = (
    "SolidExpress local stdio MCP for parametric CAD. No GUI required."
)


def unified_stem(version: str, platform: str) -> str:
    return f"solidexpress-{version}-{platform}-unified"


def mcpb_name(version: str, platform: str) -> str:
    return f"solidexpress-mcp-{version}-{platform}.mcpb"


def download_url(version: str, filename: str) -> str:
    return (
        "https://github.com/solidexpress/solidexpress/releases/download/"
        f"v{version}/{filename}"
    )


def write_sha256(path: Path) -> str:
    digest = file_sha256(path)
    side = path.with_name(path.name + ".sha256")
    side.write_text(f"{digest}  {path.name}\n", encoding="utf-8")
    return digest


def file_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def read_sha256_file(path: Path) -> str:
    text = path.read_text(encoding="utf-8").strip().split()
    if not text:
        raise ValueError(f"empty sha256 file: {path}")
    hexdig = text[0].lower()
    if len(hexdig) != 64 or any(c not in "0123456789abcdef" for c in hexdig):
        raise ValueError(f"bad sha256 in {path}: {hexdig!r}")
    return hexdig


def copy_mode(src: Path, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    data = src.read_bytes()
    dest.write_bytes(data)
    try:
        os.chmod(dest, src.stat().st_mode)
    except OSError:
        pass
