# Rung-13 findings

Branch: `cursor/rung-13-print-in-place-hinge-20261228`. No PR. Do not edit `docs/plan/STATUS.md`.

## Simulator-A flop

`sim.drop` (Jolt drop/settle) does not drive an as-built revolute. Proof of 0–180° close is `sim.motion` on the hinge joint plus `asm.interference` at 0° / 90° / 180°. `c_sim_flap` is not used.

## Fit names

The profile has no `running` or `tight`. Leaf gap uses fit `free` (0.30 mm). Cone gap uses fit `slide` (0.20 mm), applied as an oversized female cone at boolean time so the named fit regenerates with the active profile. Leaf mating faces use `feature.offset_faces_clearance`.

## Slope convention

`print.cpp` `slope_deg` is `asin(-n_z)` in print space: 0° = vertical wall, 90° = flat ceiling. `cone_angle_deg` default 55 is that slope from vertical, so the cone semi-angle from the hinge axis is 35°.

## Known skips

- Palette `add_box` bodies have no FeatureGraph parent; `feature.offset_faces_clearance` mutates immediately. Graph `DirectEdit` `kind=offset_face` stores the fit and regenerates.
- Cone prism-offset on already-cleared sockets is skipped; cone clearance is the female boolean extra from fit `slide`.
