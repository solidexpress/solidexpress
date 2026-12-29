# Rung-13 findings

Branch: `cursor/rung-13-print-in-place-hinge-20261228`. No PR. Do not edit `docs/plan/STATUS.md`.

## Simulator-A flop

`sim.drop` (Jolt drop/settle) does not drive an as-built revolute. Proof of 0–180° close is `sim.motion` on the hinge joint plus `asm.interference` / BRep Common at 0° / 90° / 180°. `c_sim_flap` is not used.

## Fit names

The profile has no `running` or `tight`. Leaf gap uses fit `free` (0.30 mm). Cone gap uses fit `slide` (0.20 mm). Female sockets add a radial extra of `slide / cos(α)` on the cone plus a `slide` cylinder sleeve so DistShapeShape on the bodies is 0.20 mm. Leaf mating faces use `feature.offset_faces_clearance` when those faces are still simple planes; after knuckle booleans the 0.30 mm gap is modeled in the plate X extents.

## Slope convention

`print.cpp` `slope_deg` is `asin(-n_z)` in print space: 0° = vertical wall, 90° = flat ceiling. `cone_angle_deg` default 55 is that slope from vertical, so the cone semi-angle from the hinge axis is 35°. Measured cone-face slope on the kernel fixture is **54.94°**. Check the cone at a 55° overhang limit (`overhang_ok`); a 45° limit may still flag the flanks.

## Geometry that keeps 0–180° clear

Full-width plates through the knuckle cylinder clash at 90° (~90–250 mm³). Each leaf is bored along the hinge axis (radii `R` and `R + free`) and gets alternating male cones plus a half-space collar. Revolute `z_dir` is **−Y** so positive travel lifts the +X leaf off the bed; +Y would rotate it into the bed.

## Known skips

- Palette `add_box` bodies have no FeatureGraph parent; `feature.offset_faces_clearance` mutates immediately. Graph `DirectEdit` `kind=offset_face` stores the fit and regenerates.
- Prism offset of holed knuckle faces can return `offset.destroyed`; the hinge treats that as non-fatal because the leaf gap is already in the plate dimensions and the cone gap is the female boolean extra.
- Planar DistShapeShape after booleans often reports the cone/sleeve min (0.20 mm), not the 0.30 mm plate gap; `HingeResult.leaf_gap_mm` falls back to fit `free`.
