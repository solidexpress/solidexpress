# Foundation F9 — AKI + simcore

Pass P24. Branch `cursor/foundation-f9-aki-simcore-20261225` from
`cursor/foundation-f8-exactness-ii-20261225`. No PR. Do not merge.
Do not edit `docs/plan/STATUS.md` or `VERSION`.

simcore: `snadrus/simcore` `v0.5.0` / `ca6d4816ac6d7733ddd7fef6e10e59986fc7eab5`
via CMake FetchContent, target `simcore::ffi` (static `libsimcore_ffi.a`).

## Sub-moves

| WP | Status | Note |
|---|---|---|
| F9-a | done | FetchContent `ca6d4816`; CI rust on kernel/macos/godot + release/Windows; smoke version/crank/clearance |
| F9-b | done | Distance/Angle limits; Coupler rot_to_trans/rot_to_rot/trans_to_trans; as-built; `solve_aki` |
| F9-c | done | batch + pairwise `simcore_mesh_clearance`; sweep + bisect; InterferencePanel + `frame_fit_gap` |
| F9-d | done | 9 `asm.*` CommandBus; MCP 172 names; `test_mcp_parity` 171/0 |

## Oracles (Catch2 `[aki][oracle]` + `[simcore]`)

1. Screw 1.5 mm/rev ± 0.01 — pass
2. Slider stops 1.0 / 54.0 ± 0.01 — pass
3. Ø12 / Ø12.5 concentric gap 0.25 ± 1e-6 — pass (analytical `|Ra−Rb|`)
4. Revolute flap 90° ± 0.01 via `simcore_bisect_revolute` — pass
5. `crank_slider_x` vs `simcore_crank_slider_x` 1e-3 — pass
6. Planetary ratio −2 within 0.1% — pass

## Gate result (`SX_WALK_JOBS=2`, checkpoint OFF, 1280×800)

`SX_CONFIRM_DIR=/tmp/sx-confirm-f9` **CONFIRM_EXIT:0**. Tip `9133c86d`.
No PR. Do not merge.

| Gate | F8 | F9 |
|---|---|---|
| 1 Kernel | 560/0 (12806) + sxvoice 8/1 | **569/0** (12858) + sxvoice 8/1 |
| 2 Godot full | 176/0 | **178/0** (aki + interference) |
| 3 Lint + ratchet | 180 suites | **182** suites; ratchet ok |
| 4 9-walk | 77/44/46/32/36/46/46/48/35 | **same PASS** FAIL 0 |
| 5 Critique | 9/10 | **9/10** (Interference `clash 0.000 mm`; Fit-check section + `Gap 0.000 mm`; coupler/limits in Catch2) |
| 6 Side-effects | F8 exactness | Walks 1–9 unchanged; rust on Linux/macOS CI + release |

Walk 1 **77** 289C 443K; 2 **44**; 3 **46**; 4 **32**; 5 **36**; 6 **46**;
7 **46** 362C 203K; 8 **48**; 9 **35**.

### MCP

- CommandBus / MCP names: **172** (`python3 tools/test_mcp_parity.py`).
- `test_mcp_parity` Godot: **171/0**.
- New: `asm.joint_limits`, `asm.mate_limits`, `asm.coupler`, `asm.coupler_edit`,
  `asm.as_built_joint`, `asm.interference`, `asm.clearance`, `asm.sweep`,
  `asm.fit_check_view`.

## Notes

- Godot `add_joint` without face ids returns empty (same as prior assembly API).
  Kernel as-built/coupler oracles do not need tessellated faces.
- `simcore_mesh_clearance_batch` JSON may miss pairs; pairwise FFI is the fallback.
- Rust ≥1.85 required (edition2024 in getrandom 0.4). `dtolnay/rust-toolchain@stable`.
- OCCT 8.0.1 in `~/.local/opt/occt-8.0.1` on this VM.
