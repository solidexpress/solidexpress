# Simulator architecture (Stage A / B / C)

SolidExpress simulation is **one CommandBus + `sx_query` path**. Kernel studies
live in `sxkernel` (`sx::sim`). Godot never owns physics truth except the Jolt
drop/settle **preview**. Shared kinematics, mesh clash, materials, and closed-form
beams come from **simcore** (`libsimcore_ffi`, MIT OR Apache-2.0). OCCT and
Godot stay outside `simcore`.

## Module layout

```
sxkernel/include/sx/sim_types.hpp     StudyId, Frame, units, JSON (mm / N / MPa)
sxkernel/include/sx/sim_stability.hpp COM, support polygon, rest poses
sxkernel/include/sx/sim_motion.hpp    Motion study: AKI sweep + keyframes
sxkernel/include/sx/sim_quick.hpp     Closed-form checks (simcore + fea oracle)
sxkernel/include/sx/sim_drop.hpp      Drop payload (meshes, mass, inertia)
sxcore  SxSim                         Thin Dictionaries / Packed arrays
game/scripts/sim_rail.gd              Stability / Motion / Drop + Quick beam
game/scripts/sim_overlay.gd           COM, plumb, support polygon, clash
game/scripts/sim_physics.gd           Isolated Jolt space, 240 Hz, 1 cm unit
```

| Concern | Owner | Not allowed |
|---|---|---|
| Density, E, yield | `MaterialRegistry` (F10, simcore cards) | Hard-coded PLA except tests |
| Print orientation | `PrintSetup.rot` | Silent body rotation |
| Motion / clash | AKI (`asm.sweep`, `sweep_joint`) + simcore BVH | A second motion or clash engine |
| Quick beams / hoop | `simcore_cantilever_rect` / `simcore_lame`; `fea.cpp` remains the SX oracle | CalculiX / Gmsh |
| Drop / settle preview | Godot 4.7 **Jolt Physics** | V-HACD / CoACD (log as follow-up) |
| Truth JSON | mm, N, MPa, g, deg; compact `dump()` | Mixed unit keys |

## Units

| Quantity | Kernel / JSON | Jolt preview |
|---|---|---|
| Length | mm | 1 physics unit = 10 mm (1 cm) |
| Force | N | — |
| Stress / modulus | MPa | — |
| Mass | g (`mass_g`) | kg = g / 1000 |
| Gravity | direction (unit) + 9.81 m/s² implied | `981` units/s² |
| Angle | deg in reports (`tip_angle_deg`); joints still rad in AKI | — |

Shape margins in Jolt: `≤ 0.5%` of part size. Dynamic **mesh** shapes are
avoided: one `ConvexPolygonShape3D` per part from kernel print-mesh vertices.
Headless Godot 4.7 leaves `project.godot` `[physics]` at `DEFAULT` unless
`game/override.cfg` restates `3d/physics_engine="Jolt Physics"` (and a
non-`3d/…` first key such as `common/physics_ticks_per_second=60`).

## Frames

`Frame::Print` — vertices and COM transformed by `PrintSetup.rot` (row-major
3×3). Gravity defaults to print −Z.

`Frame::AsPlaced` — instance world transforms (or body as-is when there are no
instances). Gravity from the request (`gravity_dir`, default −Z).

## Stage boundaries

**Stage A (this pass)** — gravity, COM, tip-over stability, mate-driven motion
over AKI, Jolt drop/settle preview, quick engineering checks, Sim panel v1,
walk `sim_a`.

**Stage B (not this pass)** — nonlinear contact, multi-body Jolt with
constraints mirroring AKI joints, time-history charts, export of motion
film as a first-class document object.

**Stage C (not this pass)** — continuum FEA (beyond closed-form / simcore
beam), thermal, and any GPU solver. Still no GPL FEA stack.

## CommandBus (MCP parity)

Registered on CommandBus (not the automation bridge):

- `sim.stability` — exact body ids, frame `print` \| `as_placed`
- `sim.motion` / `sim.motion.run` — joint id, from, to, steps; first clash frame
- `sim.drop` — height_mm; returns convex points, mass, inertia (preview only)
- `sim.quick.cantilever`, `sim.quick.hoop`, `sim.quick.beam`

Refusals are F1 `{ok, code, message, state, ids}`. `describe` includes last
stability summary when a study has been run on the document session (UI);
kernel `describe_document` already exposes mass / COM per body.

## Follow-ups (owned here, not chat)

- V-HACD / CoACD convex decomposition for concave drop parts (Stage B).
- Jolt constraints driven by AKI joints (Stage B).
