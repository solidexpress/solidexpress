# Rung-14 result

Filled after kernel / Godot / walk verification.

## Text (M6)

- Modes: raise, cut, flush (inlay body + pocket).
- Cylindrical wrap via `cylinder_radius` / `cylinder_axis`.
- Stroke vs nozzle: `min_stroke_mm`, `nozzle_mm`, `printable_stroke`.

## Enclosure

- Board: 60×40×1.6 mm PCB + USB-C block + button boss (generated STEP).
- Wall 2.0 mm, split via `feature.split_body`, lip via `in_context.lip` (slide 0.20 mm).
- Port cut with profile clearance; snap tab library instantiate; Sim-A cantilever.

## Sim-A cantilever (PLA, arm 16×6×1.5 mm, hook 0.5 mm)

- Recorded after `build_enclosure(..., "sim")`.

## Exports

- STEP, STL, multi-object 3MF (`base` + `lid`, `xmlns:sx`).
