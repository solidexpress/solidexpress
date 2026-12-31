#pragma once
// Compile-only stand-in used when SX_WASM_SLIM=ON. Never linked against
// simcore; every call returns a non-OK status so callers use OCCT fallbacks.

#include <cstddef>
#include <cstdint>

#ifndef SIMCORE_OK
#define SIMCORE_OK 0
#endif

struct SimcoreBuf {
    char* data = nullptr;
    size_t len = 0;
};

inline void simcore_buf_free(SimcoreBuf* b) {
    (void)b;
}

inline int simcore_materials_json(SimcoreBuf* buf) {
    if (buf) {
        buf->data = nullptr;
        buf->len = 0;
    }
    return 1;
}

inline int simcore_mesh_clearance_batch(const char*, const char*, SimcoreBuf* buf) {
    if (buf) {
        buf->data = nullptr;
        buf->len = 0;
    }
    return 1;
}

inline int simcore_mesh_clearance(const double*, size_t, const std::uint32_t*, size_t,
                                  const double*, size_t, const std::uint32_t*, size_t, double*,
                                  std::int32_t*) {
    return 1;
}

inline int simcore_mesh_clearance_detail(const double*, size_t, const std::uint32_t*, size_t,
                                         const double*, size_t, const std::uint32_t*, size_t,
                                         const char*, SimcoreBuf* buf) {
    if (buf) {
        buf->data = nullptr;
        buf->len = 0;
    }
    return 1;
}

inline int simcore_bisect_coupled(const double*, size_t, const std::uint32_t*, size_t, const double*,
                                  size_t, const std::uint32_t*, size_t, const char*, double, double,
                                  double,
                                  double, double, double, double, double, double, double, double,
                                  double, double, double, double, double, void*, double*, double*) {
    return 1;
}

inline int simcore_bisect_revolute(const double*, size_t, const std::uint32_t*, size_t, const double*,
                                   size_t, const std::uint32_t*, size_t, double, double, double,
                                   double, double, double, double, double, double, double*) {
    return 1;
}

inline int simcore_bisect_slider(const double*, size_t, const std::uint32_t*, size_t, const double*,
                                 size_t, const std::uint32_t*, size_t, double, double, double, double,
                                 double, double, void*, double*) {
    return 1;
}

inline int simcore_cantilever_rect(double, double, double, double, double, double, double*, double*,
                                   double*) {
    return 1;
}

inline int simcore_lame(double, double, double, double, double, double*, double*) {
    return 1;
}
