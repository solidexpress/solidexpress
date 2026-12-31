# Foundation-13 findings

Branch `cursor/f13-wasm-customizer-20261230` from
`cursor/f12b-single-surface-face-packing-20261230` (`0d7e9fbe`). No PR from this
agent. `docs/plan/STATUS.md` not edited.

| Item | Tries | Status | Note |
|---|---|---|---|
| Desktop Catch2 glob picked up `test_wasm_slim.cpp` (`CATCH_CONFIG_MAIN`) | 1 | fixed | Duplicate Catch symbols when linking `sxkernel_tests`. Exclude the slim test from the desktop glob. |
| Emscripten `emcc` | 1 | skipped | Not installed on this VM; native `SX_WASM_SLIM=ON` + worker/UI harness pass. Slim OCCT-for-wasm not built. |
| OCCT 8.0.1 local install | 1 | env | `/opt/occt-8.0.1` missing; built to `$HOME/.local/opt/occt-8.0.1`. First attempt failed without `libstdc++-14-dev` / `libgl1-mesa-dev`. |
