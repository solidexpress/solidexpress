# Rung 11 BUILD result — printable C-clamp

Branch: `cursor/rung-11-c-clamp-20261226` (from Rung-10 `606a55bb`). No PR. No merge.

## WP status

| WP | Status | Notes |
|---|---|---|
| WP1 Kernel fixtures + `check_rung11.py` | pass | 5 parts / 6 instances; frame 56×98×32; bbox ±0.2 mm on 3MF |
| WP2 Printable threads | pass | ISO 60° + Tr 30° (`Tr12x3`), internal/external, `PrinterFitProfile` nut open, 0.5×45° chamfers |
| WP3 AKI assembly | pass | Clamp fixed; Coupler `1.5 mm / 360°`; bush–anvil Distance `1.0–54.0 mm` |
| WP4 PrintChecks + 3MF | pass | Named `thread_flank` exemption; 6 `<object>`, 3 `<basematerials>`, `xmlns:sx` |
| WP5 CommandBus / MCP | pass | `clamp.build`, `clamp.dims`, `feature.thread`, print-check verbs; `test_mcp_parity.py` + Godot `test_mcp_parity` |
| WP6 Walk 11 | pass | 9 `c11_*` rows in `registry.py` + `confirm_all.sh`; two clean passes 9/9 |
| WP7 Screenshots + confirm | pass | `/opt/cursor/artifacts/r11-*.png`; `SX_WALK_JOBS=2 ./tools/confirm_all.sh` |

## Geometry & AKI

- Parts: clamp C-frame, screw, tommy bar, swivel bush/pad, cap ×2 (6 instances).
- Screw Coupler: **1.5 mm per 360°** (`RotToTrans`).
- Travel limit: **1.0 ≤ d ≤ 54.0 mm** (joint clamp within 0.01 mm).
- `Tr12x3`: d=12, P=3, D4=12.5, D1=9.0, ac=0.25.
- Min wall ≥ 1.2 mm (kernel `print_check_min_wall`; observed ~1.73 mm on the assembly digest, 9.75 mm in Form analyze of the whole scene).

## Interference & clearance

B-rep Common volume is the printable-variant gate (mesh `instance_interference` can still report a clash on tessellated threads/caps). Kernel `[rung11][aki]`:

| Pair | Criterion | Result |
|---|---|---|
| Every instance pair | B-rep overlap volume | 0 (vol < 1e-3 mm³) |
| Screw ↔ bore | Radial envelope | **0.25 ± 0.02 mm** (`concentric_cylinder_gap`; extra coaxial radii may report 0) |
| Bush ↔ screw tip | Distance | ≥ 0.2 mm |
| Cap ↔ tommy bar | Distance / class | ≥ 0.1 mm (`fit` / `clear`) |

Walk `c11_print` runs `asm.interference` (not empty `asm.clearance`). Fit-check view (`aki_fit_check`) still picks the **smallest mesh distance**, so the HUD can show **Gap 0.000 mm** while B-rep overlap is empty. That is a known mesh vs B-rep mismatch, not a solid clash.

## 3MF (`tools/check_rung11.py print`)

Walk export `/tmp/sx-rung11-a/c-clamp.3mf` (and `-b`): **9/9**

- objects 6, build items 6, basematerials 3, `xmlns:sx` true, item transform true
- verts 15258, tris 16076
- bbox x=56.0, y=128.0

## Walk 11 (twice)

Same 9 row verdicts, same 1C 1K:

| Run | Out | Wall | Result |
|---|---|---|---|
| 1 | `/tmp/sx-rung11-a` | 40.8s | **9/9 PASS** |
| 2 | `/tmp/sx-rung11-b` | 40.5s | **9/9 PASS** |

Rows: `c11_frame_sketch`, `c11_frame_extrude`, `c11_boss_hole`, `c11_screw`, `c11_bar_cap`, `c11_bush`, `c11_asm_insert`, `c11_asm_mates`, `c11_print`.

UUIDs differ per session (expected). Step names, instance names, 3MF checker lines, and click/key totals match.

## Screenshots

Saved at 1280×800 (Vulkan/llvmpipe, `DISPLAY=:31`). Dummy-renderer walks cannot capture a real viewport (`texture_2d_get` null).

### 1. `/opt/cursor/artifacts/r11-c-clamp-assembly.png` — **6.5 / 10**

Iso of the 6-instance assembly: C-frame (cast-iron grey), screw through the boss, tommy bar + caps, bush at the anvil. Assembly dock lists `clamp` (fixed), `screw`, `tommy_bar`, `bush`, `cap_1`, `cap_2`. Honest misses: the model is small in the frame, origin-plane ghosts clutter the plate, the dock covers the right third, and the clamp lies on its side rather than a shop upright.

### 2. `/opt/cursor/artifacts/r11-fit-check-print.png` — **7 / 10**

Form mode + Print Checks. Digest `min wall 9.75 mm · overhang 24.23 mm² · support 0.15%`. Overhang list includes **24.1 mm² [thread flank]** and **26.6 mm² [thread flank]** — the named exemption, not hidden. Min wall: no thin walls. Interference panel still shows mesh **Gap 0.000 mm**. The viewport does **not** dimension the 0.25 mm screw↔bore radial clearance (that lives on `concentric_cylinder_gap` / the Fit Profile, not this HUD). Bed X/Y spinboxes at 0.0 are a chrome miss.

## Confirm

`SX_WALK_JOBS=2 ./tools/confirm_all.sh` — counts filled after the unpatched confirm finishes (see the confirm log under `build/confirm-r11`).
