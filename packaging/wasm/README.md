# Slim 3MF WASM customizer

Builds `sxkernel` with `-DSX_WASM_SLIM=ON`: document + features + parameters +
tessellation + miniz 3MF. No STEP/IGES/STL data-exchange, no HLR, no simcore,
no Godot, no MCP.

## Native proof (no Emscripten)

```bash
cmake -S . -B build-wasm-slim -G Ninja \
  -DSX_WASM_SLIM=ON -DSX_BUILD_GDEXTENSION=OFF -DSX_BUILD_TESTS=ON \
  -DCMAKE_PREFIX_PATH=/opt/occt-8.0.1
cmake --build build-wasm-slim -j "$(nproc)" --target test_wasm_slim
./build-wasm-slim/sxkernel/test_wasm_slim
```

`test_wasm_slim` loads a parametric sample `.sxp`, emits the P30c schema, and
writes a multi-object `.3mf`. Linked libraries must not include `TKDESTEP`,
`TKDEIGES`, `TKDESTL`, `TKXSBase`, `TKHLR`, or `simcore`.

Full check: `python3 tools/test_wasm_customizer.py`.

## Emscripten (optional)

Requires `emcc` on PATH. `packaging/wasm/build_wasm.sh` cross-compiles a static
OCCT (Foundation + Modeling only) plus `sxkernel_core` into:

- `build-wasm/sx_customizer.js`
- `build-wasm/sx_customizer.wasm`

Copy those next to `web/customizer/` for the browser worker. **Do not commit
`.wasm` binaries.** Flags: `-Os -flto`, `ALLOW_MEMORY_GROWTH=1`, `MODULARIZE=1`.

If OCCT-for-Emscripten hits an environment limit, keep the native slim build
and the JS worker harness green; record the exact blocker in
`docs/loop/foundation-13-result.md`.
