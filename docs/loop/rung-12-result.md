# Rung 12 BUILD result — needle-nose pliers

Branch: `cursor/rung-12-pliers-20261226` (from Rung-11 `8bdfe801` after merging `main`). No PR. No merge.

## WP status

| WP | Status | Notes |
|---|---|---|
| WP1 Kernel fixtures + `check_rung12.py` | pass | Pin Ø3/8"×1/2"; handle head Ø3/4", lap 1/4", hole Ø3/8", 4"×1" handle, 32×1/32" 45° serrations; 3 instances |
| WP2 ExactValue inch/fractions (F2) | pass | `3/8 in` = 9.525 mm bit-equal; field with Range step 0.5 stores 9.525 (no snap) |
| WP3 Sketch/feature gaps | pass | Midpoint construction, Equal+45° wedge, thin both-flip, half-lap cut, open/mirror cut, `ConnectedToEndFace` fillet, linear 32×1/32" |
| WP4 Drag-to-mate M4 | pass | Alt-drag ghost on `connector_overlay`; release → `assembly.drag_to_mate`; Ctrl-drag `assembly.copy_instance` |
| WP5 AKI revolute 0–30° + sweep | pass | As-built revolute keeps complementary half-laps; 1° sweep 0..30; handle–handle BRep volume 0 |
| WP6 Spline grip + print + 3MF (F8/F10) | pass | Grip fused on handle; print hole `"free"` addend; fine detail 0.794 mm / 0.4 mm nozzle pass; 3-object 3MF `xmlns:sx` |
| WP7 CommandBus / MCP | pass | `pliers.build/dims/sweep`, `print.check_fine_detail`, `assembly.drag_to_mate`, `assembly.copy_instance` |
| WP8 Walk 12 | pass | 10 `p12_*` rows; two clean passes 10/10, 1C 10K |

## Geometry (inch → mm, `kMmPerInch=25.4`)

| Dim | Inch | mm |
|---|---|---|
| Pin Ø / H | 3/8 / 1/2 | 9.525 / 12.7 |
| Head Ø / thick / lap | 3/4 / 1/2 / 1/4 | 19.05 / 12.7 / 6.35 |
| Handle L × W / thin | 4 × 1 / 0.3 | 101.6 × 25.4 / 7.62 |
| Nose / fillet / pitch | 1/8 / 0.1 / 1/32 | 3.175 / 2.54 / 0.79375 |
| Tip lever `L` | 1 | 25.4 |

Tip opening: `L · sin(θ)`. At 30°: **12.7 mm**.

Two identical handles: instance B is 180° about X so half-laps sit face-to-face (`z≥0` vs `z≤0`). The revolute is **as-built** from that pose; a raw home joint would stack both copies.

## Motion sweep (`pliers.sweep` / kernel `run_motion_sweep`)

1° steps, `0° ≤ θ ≤ 30°`, 31 rows. Handle–handle BRep Common volume **0** at every step (kernel `[rung12][aki]`, 1e-4 mm³ margin). Mesh `instance_interference` is not the gate (same tessellation caveat as Rung-11).

| θ | tip_gap_mm (formula) | min_clearance | interference_mm³ |
|---|---|---|---|
| 0° | 0.000 | coincident faces | 0 |
| 15° | 6.573 | opening | 0 |
| 30° | **12.700** | opening | 0 |

Max interference on the table: **0**. Tip at 0° is `0 ± 0.2 mm`; at 30° matches `25.4 · sin(30°) = 12.7` within `±0.2 mm`.

Print variant: pin hole opened by `"free"` (`2 × (0.30 + 0.10) = 0.80 mm` diameter addend). Pin–handle mesh clash is false after that open.

## 3MF (`tools/check_rung12.py print`)

Walk export `/tmp/sx-rung12-a/pliers.3mf` (and `-b`): **7/7**

- objects **3**, build items 3, basematerials 1, `xmlns:sx` true, transforms true
- asm span x=136.525 (≥80), z=12.7 (~pin H)

## Fine detail (Print Checks)

- Pitch **0.79375 mm** (`1/32"`), nozzle 0.4 mm → **1.984 beads** → pass (`>= 1.98`, rule `"fine detail >= 2 beads"`)
- Wedge overhang listed at **45°**

## Walk 12 (twice)

| Run | Out | Wall | Result |
|---|---|---|---|
| 1 | `/tmp/sx-rung12-a` | 52.3s | **10/10 PASS** |
| 2 | `/tmp/sx-rung12-b` | 52.2s | **10/10 PASS** |

Rows: `p12_pin`, `p12_head_sketch`, `p12_head_extrude`, `p12_handle_thin`, `p12_cuts`, `p12_mirror_fillet`, `p12_serrations`, `p12_asm`, `p12_motion`, `p12_print`.

UUIDs differ per session. Step names, instance names (`pin`, `handle_a`, `handle_b`), 3MF checker lines, and **1C 10K** match.

## Screenshots

Saved at 1280×800. Walks on this VM have **no DRM render node**, so Godot is launched with `--rendering-driver dummy` (lavapipe + OCCT/TBB is known to SIGSEGV on 3MF export). Viewport PNGs are empty charcoal plates.

### 1. `/opt/cursor/artifacts/r12-pliers-assembly.png` — **2 / 10**

Dummy-renderer capture of the 3-instance assembly at iso (key 7). Layout size is 1280×800; the mesh is not visible. Honest miss: no jaws, serrations, or pin on the plate.

### 2. `/opt/cursor/artifacts/r12-motion-print.png` — **2 / 10**

Dummy capture after `pliers.sweep`. Same empty plate. Print Checks fine-detail readout is not in the pixels; it is in `print.check_fine_detail` and the kernel JSON.

## CommandBus / MCP

`pliers.build`, `pliers.dims`, `pliers.sweep`, `print.check_fine_detail`, `assembly.drag_to_mate`, `assembly.copy_instance`. Static `tools/test_mcp_parity.py` ok; Godot `test_mcp_parity` 219 checks, 0 failures.

## Kernel / ExactValue

Catch2 `[rung12]`: 5 cases, 85 assertions, 0 failed. Pin bbox and volume within `1e-6`. Spline-handle volume 2-run relative delta `< 1e-6`.

## confirm_all (`SX_WALK_JOBS=2`, unpatched)

`SX_CONFIRM_DIR=/tmp/sx-confirm-r12` **`CONFIRM_EXIT:0`**. `SX_JOBS` left at default (`nproc` → 4).

| Gate | Result |
|---|---|
| build | 0 |
| kernel | 0 — Catch2 **13251 assertions / 595 cases** |
| lint_suites | 0 — **185** suites (90 ci, 91 full, 4 known-red) |
| lint_e2e | 0 |
| unit_rung02–12, unit_sx_exact, registry, unit_walk_poll | 0 |
| ratchet | 0 — 10 checked |
| godot | 0 — **181 run, 0 failed** (rung12 suite **14/0**; MCP parity **219/0**; exact_value **41/0**) |
| Walks 1–12 | all **PASS** |

Walks:

| Walk | Rows | Wall | Notes |
|---|---|---|---|
| 1 | 77/77 | 391.3s | |
| 2 | 44/44 | 117.9s | |
| 3 | 44/46 + PARTIAL 2 | 134.8s | same historical PARTIAL as prior rungs; checkers 29/29 |
| 4 | 32/32 | 132.2s | |
| 5 | 36/36 | 192.0s | |
| 6 | 46/46 | 379.8s | |
| 7 | 46/46 | 1200.1s | |
| 8 | 48/48 | 1062.0s | |
| 9 | 35/35 | 154.5s | |
| 10 | 12/12 | 118.6s | |
| 11 | 9/9 | 76.7s | print 9/9 |
| 12 | **10/10** | **53.3s** | 3MF **7/7**, 1C 10K |

Tip SHA at gate: `6db13bbb859b22d26b137455a3c1a9c938e01830`.
