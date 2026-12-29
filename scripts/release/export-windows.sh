#!/usr/bin/env bash
# Windows desktop export folder for Inno Setup. Run from repo root (Git Bash on windows-latest).
# Produces dist/releases/SolidExpress-<ver>-windows-x86_64/ (MySourceDir for SolidExpress.iss).
# Does not create a zip — the shipped artifact is the Inno setup.exe from CI.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

VERSION="$(tr -d '[:space:]' < VERSION)"
GODOT="${GODOT:-tools/godot/godot.exe}"
PRESET="${EXPORT_PRESET:-Windows Desktop}"
OUT_DIR="$ROOT/dist/releases/SolidExpress-${VERSION}-windows-x86_64"

if [[ ! -x "$GODOT" && ! -f "$GODOT" ]]; then
  if [[ -x tools/godot/godot.exe ]]; then GODOT=tools/godot/godot.exe; fi
fi
if [[ ! -f "$GODOT" ]]; then
  echo "Missing Godot — run fetch-godot-templates.sh" >&2
  exit 1
fi

echo "==> cmake build (Release, sxcore only)"
# Force GDExtension ON: windows-nightly.yml windows-export configures tests
# with SX_BUILD_GDEXTENSION=OFF first, and the cached OFF would otherwise leave
# no sxcore target ("ninja: error: unknown target 'sxcore'").
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DSX_BUILD_TESTS=OFF \
  -DSX_BUILD_GDEXTENSION=ON \
  -DSX_BUILD_VOICE=OFF \
  -DGODOTCPP_TARGET=template_release \
  -DGODOTCPP_USE_STATIC_CPP=OFF \
  ${CMAKE_TOOLCHAIN_FILE:+-DCMAKE_TOOLCHAIN_FILE=$CMAKE_TOOLCHAIN_FILE}
cmake --build build -j "${NUMBER_OF_PROCESSORS:-4}" --target planegcs
cmake --build build -j "${NUMBER_OF_PROCESSORS:-4}" --target sxcore
cmake --build build -j "${NUMBER_OF_PROCESSORS:-4}" --target sx_customize_cli

mkdir -p game/bin
PLANEGCS_DLL="$(find build -name 'planegcs.dll' -print -quit 2>/dev/null || true)"
PLANEGCS_LIB="$(find build -name 'planegcs.lib' -print -quit 2>/dev/null || true)"
if [[ -z "$PLANEGCS_DLL" ]]; then
  PLANEGCS_DLL="$(find build -name 'libplanegcs.dll' -print -quit 2>/dev/null || true)"
fi
if [[ -n "$PLANEGCS_DLL" ]]; then cp -f "$PLANEGCS_DLL" game/bin/libplanegcs.dll; fi
if [[ -z "$PLANEGCS_LIB" ]]; then
  echo "error: planegcs.lib missing after build (sxcore link will fail)" >&2
  find build -name '*.lib' 2>/dev/null | head -20 >&2 || true
  exit 1
fi

# Godot expects game/bin/libsxcore.dll (see sxcore.gdextension).
# CMake RUNTIME_OUTPUT_DIRECTORY writes there directly; also accept build/ fallbacks.
mkdir -p game/bin
if [[ -f game/bin/libsxcore.dll ]]; then
  SXCORE_DLL="game/bin/libsxcore.dll"
elif [[ -f game/bin/sxcore.dll ]]; then
  SXCORE_DLL="game/bin/sxcore.dll"
else
  SXCORE_DLL="$(find game/bin build -name 'libsxcore.dll' -print -quit 2>/dev/null || true)"
  if [[ -z "$SXCORE_DLL" ]]; then
    SXCORE_DLL="$(find game/bin build -name 'sxcore.dll' -print -quit 2>/dev/null || true)"
  fi
fi
if [[ -z "$SXCORE_DLL" || ! -f "$SXCORE_DLL" ]]; then
  echo "error: libsxcore.dll/sxcore.dll missing after sxcore build" >&2
  find game/bin build -name '*sxcore*.dll' 2>/dev/null | head -20 >&2 || true
  exit 1
fi
# Git Bash `cp` fails when source and dest are the same file (e.g. already game/bin/libsxcore.dll).
SXCORE_DEST="game/bin/libsxcore.dll"
src_resolved="$(cd "$(dirname "$SXCORE_DLL")" && pwd)/$(basename "$SXCORE_DLL")"
dest_resolved="$(cd "$(dirname "$SXCORE_DEST")" && pwd)/$(basename "$SXCORE_DEST")"
if [[ "$src_resolved" != "$dest_resolved" ]]; then
  cp -f "$SXCORE_DLL" "$SXCORE_DEST"
fi

"$GODOT" --headless --path game --import >/dev/null 2>&1 || true
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR" "$ROOT/dist/releases"
EXPORT_BIN="$OUT_DIR/SolidExpress.exe"

echo "==> Godot export-release preset=${PRESET}"
"$GODOT" --headless --path game --export-release "$PRESET" "$EXPORT_BIN"
if [[ ! -f "$EXPORT_BIN" ]]; then echo "Export failed" >&2; exit 1; fi

# Copy GDExtension + every runtime DLL cmake/vcpkg already staged in game/bin.
shopt -s nullglob
for dll in game/bin/*.dll; do
  cp -f "$dll" "$OUT_DIR/"
done
shopt -u nullglob
if [[ ! -f "$OUT_DIR/libsxcore.dll" ]]; then
  echo "error: $OUT_DIR/libsxcore.dll missing after export" >&2
  exit 1
fi
CLI="$(find build -name 'sx_customize_cli.exe' -print -quit 2>/dev/null || true)"
if [[ -z "$CLI" ]]; then
  CLI="$(find build -name 'sx_customize_cli' -print -quit 2>/dev/null || true)"
fi
if [[ -z "$CLI" || ! -f "$CLI" ]]; then
  echo "error: sx_customize_cli.exe missing after cmake build" >&2
  exit 1
fi
cp -f "$CLI" "$OUT_DIR/sx_customize_cli.exe"

echo "==> bundle non-system DLLs (OCCT, TBB, …) next to libsxcore"
chmod +x "$ROOT/packaging/windows/bundle-dlls.sh"
"$ROOT/packaging/windows/bundle-dlls.sh" "$OUT_DIR"

[[ -f "$ROOT/NOTICE" ]] && cp -f "$ROOT/NOTICE" "$OUT_DIR/NOTICE"
[[ -f "$ROOT/THIRD_PARTY.md" ]] && cp -f "$ROOT/THIRD_PARTY.md" "$OUT_DIR/THIRD_PARTY.md"
[[ -f "$ROOT/LICENSE" ]] && cp -f "$ROOT/LICENSE" "$OUT_DIR/LICENSE"

echo "OK: $OUT_DIR (Inno source folder; no zip)"
