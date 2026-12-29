# Rung-15 result

Multicolour sign split, parametric connectors, Print workspace, Make-it-printable checklist.

## Bed / split (M1)

- PrintSetup bed: **256 × 256 × 256 mm** (Bambu Lab P1S). Sign: **384 × 90 × 12 mm** (`1.5 × bed_x`).
- `print.auto_split_for_bed` with `dovetail` / `snug`: **≥2 pieces**, each bbox ≤ bed. Catch2 `[print_split]`: 80×20×10 on a 50 mm bed → 2 pieces; 384×90×12 on 256 mm → 2 pieces.
- Dovetail/peg clearance = `PrinterFitProfile` fit ± 0.02 mm (`snug` 0.10, `slide` 0.20). Seam interference volume ≈ 0.
- `dovetail_connector` library: `placeholder: false`; instantiate is not `macro.placeholder`.

## Colour / 3MF (M3)

- `print.split_colour_bands` (`bands=3`) yields **≥3** distinct material/colour bodies.
- 3MF: `xmlns:sx`, `basematerials` / `m:colorgroup`, object count ≥ 3 (`tools/check_rung15.py` print stage).

## Checklist (G4 / Workflow 1)

Six steps: `orient`, `bed_chamfer`, `overhangs`, `print_together`, `thin_wall`, `fits_bed`.

- Before split: `fits_bed` status `fail`, `fits_bed: false`.
- After auto-split: `fits_bed` status `ok`, `fits_bed: true`.

## Commands (MCP)

`print.auto_split_for_bed`, `print.split_colour_bands`, `print.assign_colour_regions`, `print.make_printable_checklist`, `feature.dovetail_connector` (plus peg/dowel). Registry-driven MCP. `python3 tools/test_mcp_parity.py` and `tools/mcp/test_mcp_tool_names.py` green.

## Walk

CLI **16** = `rung15`. Checker `tools/check_rung15.py`. Godot suite `rung15_tests.suite` (`tier=ci`).
