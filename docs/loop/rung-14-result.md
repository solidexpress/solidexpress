# Rung-14 result

Catch2 `[text]` / `[rung14]` and Godot `rung14_tests` (tier=ci) on this branch.

## Text (M6)

- Modes: raise (fuse), cut (pocket into target), flush (inlay body + matching pocket).
- Cylindrical wrap via `cylinder_radius` / `cylinder_axis` / `cylinder_origin`.
- Stroke vs nozzle: default `max(0.4, 0.18 × height)`; `"SX-14"` raise at `stroke_mm=0.8` → `min_stroke_mm=0.8`, `nozzle_mm=0.4`, `printable_stroke=true`.
- Below-nozzle stroke (`0.2` vs `0.4`) still builds and warns (`printable_stroke=false`).
- Refusals: `text.empty`, `text.invalid_target`; failed boolean → `text.failed`.
- Glyphs: self-contained stick-font (A–Z, 0–9, `-._:`, space). No third-party font.

## Enclosure

- Board: 60×40×1.6 mm PCB + USB-C 9×3.2×3.2 + button boss, STEP written at runtime (not committed).
- Wall 2.0 mm shell, `feature.split_body` at z=6, `in_context.lip` fit `slide`.
- Lip gap measured **0.20 mm** (= `kFitSlideMm` ±0.01); lip–base interference 0.
- Editing enclosure box `a` and shell thickness regenerates lip at **0.20 mm**.
- Port cutter bbox = USB-C + 2×slide (0.20 mm) per side (±0.05 mm).
- `snap_tab` library slot (`placeholder: false`); instantiate + param edit rebuilds (arm 18→20 mm grows volume).

## Sim-A cantilever (PLA, arm 16×6×1.5 mm, hook 0.5 mm)

From `build_enclosure(..., "sim")` / `cantilever_check` with PLA card (E=2580 MPa, yield=35 MPa, ν=0.36):

- force: **1.594 N**
- deflection: **0.504 mm** (hook 0.5 mm)
- root stress: **11.34 MPa**
- strain: **0.00439**
- safety factor: **3.09** (yield / stress > 1)

## Exports

Walk 15 writes STEP, STL, and multi-object 3MF (`xmlns:sx`, ≥2 objects). Checker: `tools/check_rung14.py`.
