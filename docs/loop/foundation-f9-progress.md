# Foundation F9 — AKI + simcore

Pass P24. Branch `cursor/foundation-f9-aki-simcore-20261225` from
`cursor/foundation-f8-exactness-ii-20261225`. No PR. Do not merge.
Do not edit `docs/plan/STATUS.md` or `VERSION`.

simcore: `snadrus/simcore` `v0.5.0` / `ca6d4816` via CMake FetchContent,
target `simcore::ffi`. Static `libsimcore_ffi.a` into `sxkernel`.

## Sub-moves

| WP | Status | Note |
|---|---|---|
| F9-a | done | FetchContent `ca6d4816`; CI `dtolnay/rust-toolchain@stable` on kernel/macos/godot; smoke `simcore_version` + crank_slider + mesh_clearance |
| F9-b | done | Distance/Angle limits; Coupler rot_to_trans/rot_to_rot/trans_to_trans; as-built; `solve_aki` |
| F9-c | done | instance interference (batch + pairwise fallback); sweep + bisect; InterferencePanel + `frame_fit_gap` |
| F9-d | wip | `asm.*` CommandBus; 6 oracles green in Catch2; MCP prefix `asm.` |

## Oracles (Catch2 `[aki][oracle]` + `[simcore]`)

1. Screw 1.5 mm/rev ± 0.01 — pass
2. Slider stops 1.0 / 54.0 ± 0.01 — pass
3. Ø12 / Ø12.5 concentric gap 0.25 ± 1e-6 — pass
4. Revolute flap 90° ± 0.01 via `simcore_bisect_revolute` — pass (flap y≤0, wall x≤0 y≥0.5)
5. `crank_slider_x` vs `simcore_crank_slider_x` 1e-3 — pass
6. Planetary ratio −2 within 0.1% — pass

Catch2 `[aki],[simcore]`: 9 cases / 48 assertions.

## Gate

Kernel full / Godot / confirm_all / critique: running.
