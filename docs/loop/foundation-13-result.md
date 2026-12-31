# Foundation-13 result

Slim 3MF-only in-browser WASM customizer (Web Worker). Desktop kernel unchanged
when `SX_WASM_SLIM` is OFF.

## WP1 — `SX_WASM_SLIM` CMake + C ABI

- Flag `-DSX_WASM_SLIM=ON` builds `sxkernel_core` (modeling OCCT + miniz +
  planegcs + `sx_json`). No FetchContent simcore, no Godot, no DE/HLR libs.
- `#if !defined(SX_WASM_SLIM)` around STEP/IGES/StlAPI/HLR/board-STEP.
- Simcore call sites include `sx/simcore_link.hpp` (real FFI vs compile stub).
- C ABI: `sx_wasm_schema`, `sx_wasm_customize_3mf`, `sx_wasm_sample_sxp`.
- Native `test_wasm_slim`: 3 cases, 32 assertions, all passed.

Linked libraries of `build-wasm-slim/sxkernel/test_wasm_slim` (`readelf -d`
NEEDED): `TKOffset`, `TKFillet`, `TKFeat`, `TKBool`, `TKBO`, `TKPrim`, `TKMesh`,
`TKShHealing`, `TKTopAlgo`, `TKGeomAlgo`, `TKBRep`, `TKGeomBase`, `TKG3d`,
`TKG2d`, `TKMath`, `TKernel` (+ libstdc++/m/gcc/c). **Not** linked:
`TKDESTEP`, `TKDEIGES`, `TKDESTL`, `TKXSBase`, `TKHLR`, `simcore`.

`.3mf` round-trip (native ABI): sample two-box parametric `.sxp`, overrides
`width=30` `height=12`, volume `3240 mm³`, zip contains `[Content_Types].xml`,
`_rels/.rels`, `3D/3dmodel.model`, `body_count >= 2`.

## WP2 — Emscripten

`packaging/wasm/build_wasm.sh` + README. `.wasm` gitignored.

`emcc` not on PATH. No `sx_customizer.wasm` size. Native slim + JS harness used
instead.

## WP3 — Worker UI

`web/customizer/{index.html,customizer-app.js,worker.js}`: load `.sxp` / sample,
P30c controls, worker protocol `load_sxp` / `get_schema` / `customize_3mf` /
`cancel`, no 3D canvas.

`python3 tools/test_wasm_customizer.py` **PASS**.

## WP4 — confirm_all

`SX_WALK_JOBS=2 ./tools/confirm_all.sh` **CONFIRM_EXIT:0**

- kernel 0 (`sxkernel_tests` 14000 assertions / 673 cases, then `sxvoice_tests`)
- godot 0 — `suites: 191 run, 0 failed`
- ratchet 0
- walks 1–12, sim_a, rung13–16 all rc 0 (rung3 PARTIAL 2 pre-existing, rc 0)

## Tip

`ea3e7ad6` plus the docs commit on this branch. Coordinator opens the PR.
