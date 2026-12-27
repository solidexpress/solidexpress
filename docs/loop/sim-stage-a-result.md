# Simulator Stage A (P29) result

Branch: `cursor/sim-stage-a-20261226` from `cursor/rung-12-pliers-20261226` tip `c3380e6d`. No PR. No merge. Do not edit `docs/plan/STATUS.md` from this branch.

## WP status

| WP | Status | Notes |
|---|---|---|
| WP1 Design + `sim_types` | pass | `docs/plan/sim-architecture.md`; mm / N / MPa JSON |
| WP2 `sim_stability` | pass | MaterialRegistry density; PrintSetup.rot; Andrew hull; rest poses |
| WP3 Catch2 `[sim]` | pass | 19 cases; cube/box/L/cone/cylinder/PLA/print-frame/determinism |
| WP4 Motion over AKI | pass | `asm.sweep`; no second motion engine |
| WP5 CommandBus + MCP | pass | `sim.stability`, `sim.motion`/`sim.motion.run`, `sim.drop`, `sim.quick.*` |
| WP6 Sim rail + overlay | pass | Stability / Motion / Drop; collapsed Quick beam; PanelLayout |
| WP7 Jolt drop | pass | `override.cfg` + `project.godot`; RigidBody3D convex from print mesh; 1 cm unit; 240 Hz |
| WP8 Godot suite | pass | `run_sim_stage_a_tests.gd` `tier=ci` |
| WP9 Walk `sim_a` | pass | 5 rows; `tools/confirm_all.sh` walks 1–12 + sim_a |

## confirm_all (`SX_WALK_JOBS=2`, default `SX_JOBS=$(nproc)`)

First pass: FAIL (godot icon tooltip, metrics ratchet, walk `sim_a` `sx_auto` clicks). Fixes: SimJoint tooltip, ratchet bump, palette/`sx_auto` tags.

Second pass (`build/confirm`): **`CONFIRM_EXIT:0`**.

| Gate | Result |
|---|---|
| build | 0 |
| kernel | 0 — Catch2 **13335 assertions / 614 cases** |
| lint_suites | 0 — **186** suites (91 ci, 91 full, 4 known-red) |
| godot | 0 — **182 run, 0 failed** (MCP parity **233/0**; sim_stage_a **19/0**) |
| ratchet / registry / unit_sim_a | 0 |
| Walks 1–12 + sim_a | all rc=0 |

| Walk | Rows | Wall |
|---|---|---|
| 1 | 77/77 | 603.5s |
| 2 | 44/44 | 175.8s |
| 3 | 44 PASS + 2 PARTIAL vis | 217.6s |
| 4 | 32/32 | 208.6s |
| 5 | 36/36 | 279.0s |
| 6 | 46/46 | 580.7s |
| 7 | 46/46 | 1742.9s |
| 8 | 48/48 | 1648.7s |
| 9 | 35/35 | 229.7s |
| 10 | 12/12 | 164.1s |
| 11 | 9/9 | 111.3s |
| 12 | 10/10 | 82.1s |
| sim_a | **5/5** | 11.4s |

Walk 3 PARTIAL is historical vis-cap (L7 cap colour, A24) — same as prior rungs; rc=0.

Tip SHA at that gate: `c8fdac9d583f4433da90e4a2770b1db3a873caec`.

Findings: [`sim-stage-a-findings.md`](sim-stage-a-findings.md).
