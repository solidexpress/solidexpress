# Third-Party Dependency Ledger

Policy: **never GPL/AGPL**. LGPL is allowed with dynamic linking only. Every dependency must be recorded here before the first commit that uses it.

| Dependency | Version | License | Linkage | Source | Notes |
|---|---|---|---|---|---|
| Open CASCADE Technology (OCCT) | **8.0.1** (pinned: `packaging/occt.version`; Linux/macOS source install, Windows vcpkg override) | LGPL-2.1 with OCCT exception | **Dynamic** (bundled / system `.so`/`.dylib`/`.dll`) | [Open-Cascade-SAS/OCCT](https://github.com/Open-Cascade-SAS/OCCT) tag `V8_0_1` | Geometry kernel. Prominent notice required in About/docs. |
| PlaneGCS | FreeCAD snapshot (see `thirdparty/planegcs/VENDORED_FROM.txt`) | LGPL-2.1-or-later | **Dynamic** (built as shared lib) | github.com/FreeCAD/FreeCAD `src/Mod/Sketcher/App/planegcs` | 2D constraint solver, isolated behind `SolverBackend`. |
| godot-cpp | master @ API 4.7 | MIT | Static into GDExtension | github.com/godotengine/godot-cpp | C++ bindings for GDExtension. |
| Godot Engine (editor binary, not distributed) | 4.7-stable | MIT | Tool only (`tools/godot/`, gitignored) | github.com/godotengine/godot-builds | Runtime/editor + headless test runner. |
| Eigen | 3.4.0 (Ubuntu `libeigen3-dev`) | MPL-2.0 | Header-only | Ubuntu archive | Required by PlaneGCS. |
| Boost (headers) | 1.90 (Ubuntu `libboost-dev`) | BSL-1.0 | Header-only | Ubuntu archive | `boost::graph` used by PlaneGCS diagnostics. |
| miniz | 3.0.2 | MIT | Static (vendored) | github.com/richgel999/miniz | Zip read/write for `.sxp` container. |
| nlohmann/json | 3.12.0 | MIT | Header-only (vendored) | github.com/nlohmann/json | Manifest/feature-graph JSON. |
| stb_truetype | 1.28 | MIT / public domain | Header-only (vendored) | github.com/nothings/stb `stb_truetype.h` | OpenSCAD `text()` TrueType outlines. No FreeType/HarfBuzz. |
| Catch2 | 2.13.10 (single header) | BSL-1.0 | Test-only (vendored) | github.com/catchorg/Catch2 | Kernel unit tests. |
| whisper.cpp | optional (`thirdparty/whisper.cpp`) | MIT | **Separate** static lib into `sxvoice` only | github.com/ggml-org/whisper.cpp | Offline STT. Enabled with `-DSX_BUILD_VOICE=ON` when vendored. Model weights (`tools/whisper/*.bin`) are not committed. |
| simcore | **0.5.0** (`ca6d4816`) via CMake FetchContent | MIT OR Apache-2.0 | Static `simcore::ffi` (`libsimcore_ffi.a`) into `sxkernel` | [snadrus/simcore](https://github.com/snadrus/simcore) | Shared kinematics + mesh BVH / clearance / bisection. OCCT stays out; AKI tessellates B-rep and calls `simcore.h`. Needs Rust ≥1.85 (`cargo`). |

Known banned (GPL) libraries we must NOT use: libdxfrw, Gmsh, CalculiX, Netgen-GPL variants, Qt (policy: Godot UI only).
