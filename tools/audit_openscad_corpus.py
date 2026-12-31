#!/usr/bin/env python3
"""Run the Foundation-14 OpenSCAD corpus audit via sxkernel_tests and print summary."""
from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AUDIT = ROOT / "docs" / "loop" / "foundation-14-audit.md"


def find_tests() -> Path:
    env = os.environ.get("SXKERNEL_TESTS")
    if env and Path(env).is_file():
        return Path(env)
    for cand in (
        ROOT / "build" / "sxkernel" / "sxkernel_tests",
        ROOT / "build-debug" / "sxkernel" / "sxkernel_tests",
        ROOT / "build-wasm-slim" / "sxkernel" / "test_wasm_slim",
    ):
        if cand.is_file():
            return cand
    raise SystemExit("sxkernel_tests not found; build the kernel first")


def occt_lib() -> str:
    for p in ("/opt/occt-8.0.1/lib", str(Path.home() / ".local/opt/occt-8.0.1/lib")):
        if Path(p).is_dir():
            return p
    return ""


def main() -> int:
    exe = find_tests()
    env = os.environ.copy()
    lib = occt_lib()
    if lib:
        env["LD_LIBRARY_PATH"] = lib + (":" + env["LD_LIBRARY_PATH"] if env.get("LD_LIBRARY_PATH") else "")
    cmd = [str(exe), "[openscad][corpus]"]
    print("+", " ".join(cmd), flush=True)
    r = subprocess.run(cmd, cwd=str(ROOT), env=env)
    if AUDIT.is_file():
        print(AUDIT.read_text(encoding="utf-8")[:4000])
    return r.returncode


if __name__ == "__main__":
    raise SystemExit(main())
