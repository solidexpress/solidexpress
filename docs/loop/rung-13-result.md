# Rung-13 result — print-in-place cone-knuckle hinge

Branch: `cursor/rung-13-print-in-place-hinge-20261228`. No PR. No merge. Do not edit `docs/plan/STATUS.md`.

## Chosen parametric sizes

| Param | Default | Notes |
|---|---|---|
| `leaf_length_mm` | 36 | Each leaf, along X away from the joint |
| `leaf_width_mm` | 28 | Along the hinge axis (Y) |
| `leaf_thickness_mm` | 3.2 | Plate; knuckle stock is `2 × knuckle_radius_mm` high |
| `knuckle_count` | 3 | Alternating male/female cones |
| `knuckle_radius_mm` | 4 | Axis at Z = R so the cone sits on the bed |
| `cone_angle_deg` | 55 | Slope from vertical (`print.cpp` convention) |
| `leaf_fit` | `free` | 0.30 mm per side (Bambu P1S / PLA) |
| `cone_fit` | `slide` | 0.20 mm per side |
| `fillet_mm` | 1.2 | Knuckle/leaf blend; non-fatal fallback 0.8 / 0.4 |
| `bed_chamfer_mm` | 0.8 | Source tutorial; profile default first-layer is 0.4 |

Two separate solids (`leaf_a`, `leaf_b`) in one document. Not fused.

## Geometry / kernel checks (1e-6 mm / 1e-6 relative volume)

Recorded after `build_hinge(..., Print)` (filled by kernel test + walk):

| Metric | Value |
|---|---|
| bbox X×Y×Z | see kernel `[rung13][hinge]` |
| volume_a / volume_b | > 0, two solids |
| leaf gap | **0.30 ± 0.05 mm** (`free`) |
| cone gap | **0.20 ± 0.05 mm** (`slide`) |
| interference | **0** (BRep Common) |
| cone slope_deg | ~55° (`asin(-n_z)`) |
| overhang @ 45° | cone may flag (steeper than 45°) |
| overhang @ 55° | `overhang_ok` |

## Sweep table (revolute radians; 180° = π)

| theta_deg | min_clearance_mm | interference_mm3 |
|---|---|---|
| 0 | leaf/cone gaps | 0 |
| 90 | > 0 | 0 |
| 180 | > 0 | 0 |

`asm.sweep` samples 24 steps and stops at first contact. Extra samples at 0° / 90° / 180° so a mid-range hit cannot hide.

## Simulator-A

`sim.drop` cannot drive the revolute. `sim.motion` 0→π plus settle/interference is the flop proof. Moving leaf does not pass through the other leaf.

## Library

`feature_lib.instantiate` `print_in_place_hinge` — filled `sx_custom_feature_v1` (not `macro.placeholder`). Changing a parent dimension or fit replays `hinge.build` without fusing the leaves.

## Commands

- `feature.offset_faces_clearance` — fit `press|snug|slide|free` or explicit mm per side; refusals `fit.unknown`, `face.unknown`, `offset.destroyed`
- `print.bed_edge_chamfer` — ChamferCommand on `print_bed_edges`; default profile `first_layer_chamfer_mm`; hinge uses 0.8
- `print.check_clearance` — pairs include `point_a/b`, `face_a/b`
- `hinge.build` / `hinge.dims`

## Exports

`export` STEP / STL / 3MF and `export.threemf`. Multi-object 3MF contains both leaves (`xmlns:sx`).

## Screenshots (not committed)

- `/opt/cursor/artifacts/r13-hinge-closed.png`
- `/opt/cursor/artifacts/r13-hinge-open.png`
