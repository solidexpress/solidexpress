#!/usr/bin/env python3
"""Build a no-GUI unified release archive from an already-exported folder.

Layout (fixed relative paths so sx_mcp.py finds the app with no env vars):

  solidexpress-<ver>-<platform>-unified/
    SolidExpress.x86_64 | SolidExpress.exe | SolidExpress.app/
    bundled libs beside the app (Linux/Windows) or in Contents/Frameworks
    tools/mcp/sx_mcp.py
    sx_customize_cli[.exe]
    VERSION, LICENSE, NOTICE, THIRD_PARTY.md
    README.md
"""
from __future__ import annotations

import argparse
import os
import shutil
import stat
import sys
import tarfile
import zipfile
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

from common import (  # noqa: E402
    ARCHIVE_EXT,
    MCP_ENTRY,
    PLATFORMS,
    copy_mode,
    unified_stem,
    write_sha256,
)


def _repo_root(explicit: Path | None) -> Path:
    if explicit is not None:
        return explicit.resolve()
    return _HERE.parents[1]


def find_customize_cli(export_dir: Path, repo: Path, platform: str) -> Path | None:
    names = ("sx_customize_cli.exe", "sx_customize_cli") if platform == "windows-x64" else ("sx_customize_cli",)
    candidates: list[Path] = []
    for name in names:
        candidates.append(export_dir / name)
        candidates.append(export_dir / "SolidExpress.app" / "Contents" / "MacOS" / name)
        candidates.append(repo / "build" / "sxkernel" / name)
    if platform == "macos-universal":
        candidates.append(export_dir / "SolidExpress.app" / "Contents" / "MacOS" / "sx_customize_cli")
    for cand in candidates:
        if cand.is_file():
            return cand
    # Last-ditch walk of the export dir (CI output layout).
    for name in names:
        hits = list(export_dir.rglob(name))
        if hits:
            return hits[0]
    return None


def _copy_tree(src: Path, dest: Path) -> None:
    if dest.exists():
        shutil.rmtree(dest)
    shutil.copytree(src, dest, symlinks=True, dirs_exist_ok=False)


def stage_unified(
    *,
    platform: str,
    version: str,
    export_dir: Path,
    repo: Path,
    staging: Path,
    allow_missing_cli: bool = False,
) -> Path:
    if platform not in PLATFORMS:
        raise SystemExit(f"unknown platform {platform}")
    if not export_dir.is_dir():
        raise SystemExit(f"export dir not found: {export_dir}")

    if staging.exists():
        shutil.rmtree(staging)
    staging.mkdir(parents=True)

    # Copy exported payload to the staging root (app + bundled libs).
    for child in sorted(export_dir.iterdir()):
        dest = staging / child.name
        if child.is_dir():
            _copy_tree(child, dest)
        else:
            copy_mode(child, dest)

    mcp_src = repo / "tools" / "mcp" / "sx_mcp.py"
    if not mcp_src.is_file():
        raise SystemExit(f"missing {mcp_src}")
    mcp_dest = staging / MCP_ENTRY
    copy_mode(mcp_src, mcp_dest)
    mcp_dest.chmod(mcp_dest.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    cli = find_customize_cli(export_dir, repo, platform)
    if cli is None:
        if not allow_missing_cli:
            raise SystemExit("sx_customize_cli not found (build it in the export scripts)")
    else:
        dest_name = "sx_customize_cli.exe" if platform == "windows-x64" else "sx_customize_cli"
        copy_mode(cli, staging / dest_name)
        if platform == "macos-universal":
            nested = staging / "SolidExpress.app" / "Contents" / "MacOS" / "sx_customize_cli"
            if not nested.is_file():
                copy_mode(cli, nested)

    version_text = version.strip() + "\n"
    (staging / "VERSION").write_text(version_text, encoding="utf-8")
    for name in ("LICENSE", "NOTICE", "THIRD_PARTY.md"):
        src = repo / name
        if src.is_file() and not (staging / name).is_file():
            copy_mode(src, staging / name)

    readme_src = _HERE / "README-MCP.md"
    copy_mode(readme_src, staging / "README.md")
    return staging


def _archive_tar_gz(staging: Path, archive: Path, arc_root: str) -> None:
    if archive.exists():
        archive.unlink()
    with tarfile.open(archive, "w:gz") as tf:
        tf.add(staging, arcname=arc_root, recursive=True)


def _archive_zip(staging: Path, archive: Path, arc_root: str) -> None:
    if archive.exists():
        archive.unlink()
    with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for path in sorted(staging.rglob("*")):
            rel = path.relative_to(staging).as_posix()
            arcname = f"{arc_root}/{rel}"
            if path.is_symlink():
                dest = os.readlink(path)
                info = zipfile.ZipInfo(arcname)
                info.create_system = 3
                info.external_attr = (0o120777 << 16)
                zf.writestr(info, dest)
                continue
            if path.is_dir():
                continue
            info = zipfile.ZipInfo.from_file(path, arcname)
            mode = path.stat().st_mode
            info.create_system = 3
            info.external_attr = (mode & 0xFFFF) << 16
            with path.open("rb") as fh:
                zf.writestr(info, fh.read(), compress_type=zipfile.ZIP_DEFLATED)


def build_archive(staging: Path, out_dir: Path, version: str, platform: str) -> Path:
    stem = unified_stem(version, platform)
    ext = ARCHIVE_EXT[platform]
    archive = out_dir / f"{stem}.{ext}"
    out_dir.mkdir(parents=True, exist_ok=True)
    if ext == "zip":
        _archive_zip(staging, archive, stem)
    else:
        _archive_tar_gz(staging, archive, stem)
    write_sha256(archive)
    return archive


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--platform", required=True, choices=PLATFORMS)
    ap.add_argument("--version", required=True)
    ap.add_argument("--export-dir", required=True, type=Path)
    ap.add_argument("--repo-root", type=Path, default=None)
    ap.add_argument("--out-dir", type=Path, default=None)
    ap.add_argument("--staging-dir", type=Path, default=None)
    ap.add_argument("--allow-missing-cli", action="store_true")
    args = ap.parse_args(argv)

    repo = _repo_root(args.repo_root)
    out_dir = (args.out_dir or (repo / "dist" / "releases")).resolve()
    stem = unified_stem(args.version, args.platform)
    staging = (args.staging_dir or (out_dir / stem)).resolve()
    stage_unified(
        platform=args.platform,
        version=args.version,
        export_dir=args.export_dir.resolve(),
        repo=repo,
        staging=staging,
        allow_missing_cli=args.allow_missing_cli,
    )
    archive = build_archive(staging, out_dir, args.version, args.platform)
    print(f"OK: {archive}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
