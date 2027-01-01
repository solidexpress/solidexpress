#!/usr/bin/env bash
# Cross-compile the 3MF-only customizer with Emscripten.
# Produces build-wasm/sx_customizer.js + sx_customizer.wasm (gitignored).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="${SX_WASM_OUT:-$ROOT/build-wasm}"
OCCT_PREFIX="${SX_WASM_OCCT_PREFIX:-$OUT/occt-slim}"
JOBS="${SX_JOBS:-$(nproc)}"

if ! command -v emcc >/dev/null 2>&1; then
  echo "error: emcc not on PATH. Install Emscripten SDK, then retry." >&2
  echo "native slim proof: python3 tools/test_wasm_customizer.py" >&2
  exit 2
fi
if ! command -v emcmake >/dev/null 2>&1; then
  echo "error: emcmake not on PATH (Emscripten SDK env not sourced)." >&2
  exit 2
fi

mkdir -p "$OUT"

if [[ ! -f "$OCCT_PREFIX/lib/cmake/opencascade/OpenCASCADEConfig.cmake" ]]; then
  echo "==> building slim static OCCT for Emscripten at $OCCT_PREFIX"
  # shellcheck source=/dev/null
  source "$ROOT/packaging/occt.version"
  WORK="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/occt-wasm-${OCCT_VERSION}"
  TARBALL="$WORK/occt-${OCCT_VERSION}.tar.gz"
  mkdir -p "$WORK"
  if [[ ! -f "$TARBALL" ]]; then
    curl -fsSL --retry 5 --retry-all-errors \
      -o "$TARBALL" \
      "https://github.com/Open-Cascade-SAS/OCCT/archive/refs/tags/${OCCT_TAG}.tar.gz"
  fi
  SRC="$WORK/OCCT-${OCCT_TAG}"
  if [[ ! -d "$SRC" ]]; then
    tar -xzf "$TARBALL" -C "$WORK"
    if [[ ! -d "$SRC" ]]; then
      SRC="$(find "$WORK" -maxdepth 1 -type d -name 'OCCT-*' | head -1)"
    fi
  fi
  emcmake cmake -S "$SRC" -B "$WORK/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$OCCT_PREFIX" \
    -DBUILD_LIBRARY_TYPE=Static \
    -DBUILD_MODULE_Draw=OFF \
    -DBUILD_MODULE_Visualization=OFF \
    -DBUILD_MODULE_ApplicationFramework=OFF \
    -DBUILD_MODULE_DataExchange=OFF \
    -DBUILD_DOC_Overview=OFF \
    -DINSTALL_DIR_LAYOUT=Unix \
    -DINSTALL_TEST_CASES=OFF \
    -DUSE_TBB=OFF \
    -DUSE_FREETYPE=OFF \
    -DUSE_RAPIDJSON=OFF \
    -DUSE_TK=OFF \
    -DUSE_FREEIMAGE=OFF \
    -DUSE_VTK=OFF \
    -DCMAKE_CXX_FLAGS="-include mutex"
  cmake --build "$WORK/build" -j "$JOBS"
  cmake --install "$WORK/build"
fi

echo "==> configuring sxkernel_wasm"
# Locate header-only Eigen3 and create an isolated Boost header stub so host
# /usr/include does not shadow Emscripten sysroot headers during cross-compile.
EIGEN3_DIR="${SX_WASM_EIGEN3_DIR:-}"
if [[ -z "$EIGEN3_DIR" ]]; then
  for d in /usr/share/eigen3/cmake /usr/lib/cmake/eigen3 /opt/homebrew/share/eigen3/cmake; do
    if [[ -f "$d/Eigen3Config.cmake" ]]; then
      EIGEN3_DIR="$d"
      break
    fi
  done
fi

BOOST_DIR="${SX_WASM_BOOST_DIR:-}"
if [[ -z "$BOOST_DIR" ]]; then
  BOOST_INC="${SX_WASM_BOOST_INCLUDE_DIR:-}"
  if [[ -z "$BOOST_INC" ]]; then
    for d in /usr/include /usr/local/include /opt/homebrew/include; do
      if [[ -d "$d/boost" ]]; then
        BOOST_INC="$d"
        break
      fi
    done
  fi
  if [[ -n "$BOOST_INC" ]]; then
    BOOST_DIR="$OUT/boost-stub"
    mkdir -p "$BOOST_DIR/include"
    ln -sfn "$BOOST_INC/boost" "$BOOST_DIR/include/boost"
    cat > "$BOOST_DIR/BoostConfig.cmake" <<EOF_BOOST
set(Boost_VERSION 1.83.0)
if(NOT TARGET Boost::headers)
  add_library(Boost::headers INTERFACE IMPORTED)
  set_target_properties(Boost::headers PROPERTIES INTERFACE_INCLUDE_DIRECTORIES "$BOOST_DIR/include")
endif()
set(Boost_INCLUDE_DIRS "$BOOST_DIR/include")
set(Boost_FOUND TRUE)
EOF_BOOST
  fi
fi

EXTRA_CMAKE_ARGS=()
[[ -n "$EIGEN3_DIR" ]] && EXTRA_CMAKE_ARGS+=("-DEigen3_DIR=$EIGEN3_DIR")
[[ -n "$BOOST_DIR" ]] && EXTRA_CMAKE_ARGS+=("-DBoost_DIR=$BOOST_DIR")

emcmake cmake -S "$ROOT" -B "$OUT/sx" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DSX_WASM_SLIM=ON \
  -DSX_BUILD_GDEXTENSION=OFF \
  -DSX_BUILD_TESTS=OFF \
  -DCMAKE_CXX_FLAGS="-fexceptions" \
  -DCMAKE_PREFIX_PATH="$OCCT_PREFIX" \
  -DOpenCASCADE_DIR="$OCCT_PREFIX/lib/cmake/opencascade" \
  "${EXTRA_CMAKE_ARGS[@]}"

# Link the customizer entry as a MODULARIZE module. CMake already built
# sxkernel_core as a static archive; emcc wraps it for the worker.
cmake --build "$OUT/sx" -j "$JOBS" --target sxkernel_core

CORE="$OUT/sx/sxkernel/libsxkernel_core.a"
MINIZ="$OUT/sx/libminiz.a"
GCS="$OUT/sx/libplanegcs.a"
if [[ ! -f "$GCS" ]]; then
  GCS="$(find "$OUT/sx" -name 'libplanegcs.a' | head -1)"
fi

echo "==> linking sx_customizer.js / .wasm"
em++ -Os -flto -fexceptions \
  -s ALLOW_MEMORY_GROWTH=1 \
  -s MODULARIZE=1 \
  -s EXPORT_NAME=createSxCustomizer \
  -s EXPORTED_FUNCTIONS='["_sx_wasm_schema","_sx_wasm_customize_3mf","_sx_wasm_sample_sxp","_sx_wasm_free","_malloc","_free"]' \
  -s EXPORTED_RUNTIME_METHODS='["ccall","cwrap","UTF8ToString","HEAPU8","getValue","setValue"]' \
  -s ENVIRONMENT=worker,web,node \
  "$CORE" "$MINIZ" "$GCS" \
  -L"$OCCT_PREFIX/lib" \
  -lTKMesh -lTKFeat -lTKOffset -lTKFillet -lTKBool -lTKShHealing -lTKBO \
  -lTKPrim -lTKTopAlgo -lTKGeomAlgo -lTKBRep -lTKGeomBase -lTKG3d -lTKG2d \
  -lTKMath -lTKernel \
  -o "$OUT/sx_customizer.js"

echo "wrote $OUT/sx_customizer.js and $OUT/sx_customizer.wasm"
ls -l "$OUT/sx_customizer.js" "$OUT/sx_customizer.wasm"
