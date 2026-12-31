#!/usr/bin/env python3
"""Static MCP-parity checks (no Godot). Runtime checks live in run_mcp_parity.gd."""
from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]


def fail(msg: str) -> None:
    print("FAIL", msg)
    sys.exit(1)


def main() -> int:
    template = ROOT / "docs/plan/mcp-parity-template.md"
    if not template.is_file():
        fail("missing docs/plan/mcp-parity-template.md")
    agents = (ROOT / "AGENTS.md").read_text(encoding="utf-8")
    if "MCP PARITY" not in agents:
        fail("AGENTS.md missing MCP PARITY rule")
    if "mcp-parity-template.md" not in agents:
        fail("AGENTS.md must point at mcp-parity-template.md")
    mcp = ROOT / "tools/mcp/sx_mcp.py"
    if not mcp.is_file():
        fail("missing tools/mcp/sx_mcp.py")
    text = mcp.read_text(encoding="utf-8")
    if "TCPServer" in text or "listen(" in text or "socket.socket" in text:
        fail("sx_mcp.py must not open a network listener")
    if "telemetry" in text.lower() and "zero telemetry" not in text.lower():
        fail("unexpected telemetry in sx_mcp.py")
    if "--display-driver" in text:
        fail("sx_mcp.py must not pass --display-driver (Godot 4.7 rejects dummy)")
    if "FALLBACK_TOOLS" in text:
        fail("sx_mcp.py must not silently fall back to FALLBACK_TOOLS")
    if "startswith((" in text or "replace(\"_\", \".\", 1)" in text:
        fail("sx_mcp.py must not use prefix-heuristic tool-name mapping")
    if "build_cmd_map" not in text:
        fail("sx_mcp.py must build mcp_name -> command_bus_name from the live registry")
    names_py = ROOT / "tools/mcp/test_mcp_tool_names.py"
    if not names_py.is_file():
        fail("missing tools/mcp/test_mcp_tool_names.py")
    bus = (ROOT / "game/scripts/command_bus.gd").read_text(encoding="utf-8")
    mcp_gd = (ROOT / "game/scripts/command_mcp.gd").read_text(encoding="utf-8")
    extra_gd = ""
    for extra in ("command_clamp.gd", "command_pliers.gd", "command_hinge.gd",
                  "command_split.gd", "command_text.gd", "command_print.gd",
                  "command_gear.gd", "command_openscad.gd", "command_manifold.gd"):
        extra_path = ROOT / "game/scripts" / extra
        if extra_path.is_file():
            extra_gd += extra_path.read_text(encoding="utf-8")
    for name in (
        "run_commands",
        "history.list",
        "document.new",
        "feature.extrude",
        "verify",
        "describe",
        "command.search",
        "command.suggest",
        "feature.press_pull",
        "feature.move_face",
        "body.translate",
        "sketch.spline_set_fit",
        "sketch.convert_edges",
        "print.generate_clearance_gauge",
        "print.measure_gauge_gaps",
        "print.calibrate_fit_profile",
        "feature.thread",
        "clamp.build",
        "clamp.dims",
        "pliers.build",
        "pliers.dims",
        "pliers.sweep",
        "print.check_fine_detail",
        "assembly.drag_to_mate",
        "assembly.copy_instance",
        "asm.add_joint",
        "asm.set_joint_value",
        "asm.add_coupler",
        "print.set_profile",
        "feature.offset_faces_clearance",
        "print.bed_edge_chamfer",
        "hinge.build",
        "hinge.dims",
        "feature.text",
        "feature.snap_tab",
        "feature.project_cut",
        "enclosure.build",
        "print.auto_split_for_bed",
        "print.split_colour_bands",
        "print.assign_colour_regions",
        "print.make_printable_checklist",
        "feature.dovetail_connector",
        "feature.gear",
        "gearbox.planetary",
        "gearbox.dims",
        "import.openscad",
        "feature.if_block",
        "feature.for_block",
        "feature.transform",
        "feature.hull",
        "feature.polyhedron",
        "feature.region_boolean",
        "manifold.build",
        "manifold.check_channels",
        "manifold.dims",
        "feature.heat_set_insert",
        "feature.captive_nut",
        "catalog.insert_and_mate",
        "catalog.fitting",
    ):
        if name not in bus and name not in mcp_gd and name not in extra_gd:
            fail("command %s not registered" % name)
    stdio = (ROOT / "game/scripts/mcp_stdio.gd").read_text(encoding="utf-8")
    if "TCPServer" in stdio or "listen(" in stdio:
        fail("mcp_stdio.gd must not listen on TCP")
    if "bus.entries" not in stdio and "entries()" not in stdio:
        fail("mcp_stdio must list CommandBus.entries()")
    if not (ROOT / "packaging/ci/suites.d/mcp_parity.suite").is_file():
        fail("missing mcp_parity.suite")
    if not (ROOT / "game/run_mcp_parity.gd").is_file():
        fail("missing game/run_mcp_parity.gd")
    if not (ROOT / "tools/mcp/test_mcp_live_e2e.py").is_file():
        fail("missing tools/mcp/test_mcp_live_e2e.py")
    if not (ROOT / "packaging/ci/suites.d/mcp_polish_tests.suite").is_file():
        fail("missing mcp_polish_tests.suite")
    # Registry names from CommandMcp._r("name"
    names = set(re.findall(r'_r\("([^"]+)"', mcp_gd))
    names.update(re.findall(r'_register\("([^"]+)"', bus))
    if len(names) < 40:
        fail("expected a broad CommandBus registry, got %d" % len(names))
    print("ok mcp-parity static (%d command names)" % len(names))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
