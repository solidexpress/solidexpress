#pragma once
// C ABI for the 3MF-only in-browser customizer (native slim + Emscripten).

#include <cstddef>
#include <cstdint>

#ifdef __cplusplus
extern "C" {
#endif

// JSON Schema of exposed parameters (same as sx_customize_cli --emit-schema).
// Caller frees the returned buffer with sx_wasm_free.
char* sx_wasm_schema(const std::uint8_t* sxp, std::size_t n);

// Regenerates with overrides JSON and writes a .3mf. On success *out_3mf is a
// malloc buffer of *out_n bytes and *out_meta is a JSON object with
// ok/error/body_count/triangle_count/volume_mm3/regen_ms. Caller frees both.
int sx_wasm_customize_3mf(const std::uint8_t* sxp, std::size_t n, const char* overrides_json,
                          std::uint8_t** out_3mf, std::size_t* out_n, char** out_meta);

// Built-in parametric sample .sxp (two boxes driven by width/height).
char* sx_wasm_sample_sxp(std::size_t* out_n);

void sx_wasm_free(void* p);

#ifdef __cplusplus
}
#endif
