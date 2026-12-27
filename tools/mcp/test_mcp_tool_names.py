#!/usr/bin/env python3
"""WP1: MCP tool names map 1:1 from the CommandBus registry (no prefix heuristic)."""
from __future__ import annotations

import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "mcp"))

from sx_mcp import build_cmd_map, mcp_name_for  # noqa: E402


def fail(msg: str) -> None:
    print("FAIL", msg)
    sys.exit(1)


def test_map_covers_multi_dot_and_underscore_commands() -> None:
    commands = [
        {"name": "asm.sweep"},
        {"name": "clamp.build"},
        {"name": "export.threemf"},
        {"name": "history.list"},
        {"name": "print.generate_clearance_gauge"},
        {"name": "run_commands"},
        {"name": "new_document"},
        {"name": "feature.edit_params"},
        {"name": "sim.quick.cantilever"},
    ]
    m = build_cmd_map(commands)
    cases = {
        "asm_sweep": "asm.sweep",
        "asm.sweep": "asm.sweep",
        "clamp_build": "clamp.build",
        "export_threemf": "export.threemf",
        "history_list": "history.list",
        "print_generate_clearance_gauge": "print.generate_clearance_gauge",
        "run_commands": "run_commands",
        "new_document": "new_document",
        "feature_edit_params": "feature.edit_params",
        "sim_quick_cantilever": "sim.quick.cantilever",
        "sim.quick.cantilever": "sim.quick.cantilever",
    }
    for advertised, bus in cases.items():
        got = m.get(advertised)
        if got != bus:
            fail(f"{advertised!r} mapped to {got!r}, expected {bus!r}")
    if mcp_name_for("asm.sweep") != "asm_sweep":
        fail("mcp_name_for asm.sweep")
    if "FALLBACK" in m:
        fail("unexpected FALLBACK in map")


def test_unknown_stays_unknown() -> None:
    m = build_cmd_map([{"name": "feature.thread"}])
    if m.get("history_list") is not None:
        fail("history_list should not resolve without registry entry")
    if m.get("feature_thread") != "feature.thread":
        fail("feature_thread")


def main() -> int:
    test_map_covers_multi_dot_and_underscore_commands()
    test_unknown_stays_unknown()
    print("ok mcp tool-name map")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
