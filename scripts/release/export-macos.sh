#!/usr/bin/env bash
# macOS desktop export .app for signing + DMG. Run from repo root on macOS.
# Godot 4.7.1 templates only ship godot_macos_release.universal, so we export
# a universal (Intel + Apple Silicon) app. That is the native Godot path.
# Produces dist/releases/SolidExpress-<ver>-macos/SolidExpress.app (create-dmg / sign).
# Does not create a zip — the shipped artifact is the notarized .dmg from CI.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

VERSION="$(tr -d '[:space:]' < VERSION)"
GODOT="${GODOT:-tools/godot/godot}"
PRESET="${EXPORT_PRESET:-macOS}"
OUT_APP="$ROOT/dist/releases/SolidExpress-${VERSION}-macos/SolidExpress.app"

if [[ ! -x "$GODOT" ]]; then
  echo "Missing Godot at $GODOT — run: ./scripts/release/fetch-godot-templates.sh" >&2
  exit 1
fi

echo "==> cmake build (Release, sxcore only)"
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DSX_BUILD_TESTS=OFF \
  -DGODOTCPP_TARGET=template_release \
  ${CMAKE_PREFIX_PATH:+-DCMAKE_PREFIX_PATH="${CMAKE_PREFIX_PATH}"}
cmake --build build -j "$(sysctl -n hw.ncpu 2>/dev/null || echo 4)" --target planegcs sxcore sx_customize_cli

mkdir -p game/bin
for candidate in build/libplanegcs.dylib build/thirdparty/planegcs/libplanegcs.dylib; do
  if [[ -f "$candidate" ]]; then cp -f "$candidate" game/bin/; break; fi
done
PLANEGCS="$(find build -name 'libplanegcs.dylib' -print -quit 2>/dev/null || true)"
if [[ -n "$PLANEGCS" && ! -f game/bin/libplanegcs.dylib ]]; then cp -f "$PLANEGCS" game/bin/; fi

if [[ ! -f game/bin/libsxcore.dylib ]]; then
  SXCORE="$(find build game/bin -name 'libsxcore.dylib' -print -quit 2>/dev/null || true)"
  if [[ -n "$SXCORE" ]]; then cp -f "$SXCORE" game/bin/libsxcore.dylib; fi
fi
if [[ ! -f game/bin/libsxcore.dylib ]]; then
  echo "error: game/bin/libsxcore.dylib missing after sxcore build" >&2
  exit 1
fi
if [[ ! -f game/bin/libplanegcs.dylib ]]; then
  echo "error: game/bin/libplanegcs.dylib missing after planegcs build" >&2
  exit 1
fi

# Godot --import often exits non-zero even on success. SIGKILL (137) and other
# fatal signals must not be masked — that was the macOS 15 "Killed: 9" hole.
run_godot() {
  local label="$1"
  shift
  set +e
  "$@"
  local rc=$?
  set -e
  if [[ "$rc" -ge 128 ]]; then
    echo "error: Godot ${label} killed (exit ${rc})" >&2
    exit "$rc"
  fi
  return 0
}

echo "==> Godot import"
run_godot import "$GODOT" --headless --path game --import

echo "==> pin ETC2 via ProjectSettings"
run_godot pin_vram "$GODOT" --headless --path game -s "$ROOT/scripts/release/pin_vram.gd"
rm -f "$ROOT/game/project.binary"
echo "==> project.godot VRAM flags before export:"
grep -n "vram_compression" "$ROOT/game/project.godot" || true

rm -rf "$ROOT/dist/releases/SolidExpress-${VERSION}-macos"
mkdir -p "$ROOT/dist/releases/SolidExpress-${VERSION}-macos"

echo "==> Godot export-release preset=${PRESET} (universal Intel + Apple Silicon)"
"$GODOT" --headless --path game --export-release "$PRESET" "$OUT_APP"
if [[ ! -d "$OUT_APP" ]]; then echo "Export failed: $OUT_APP" >&2; exit 1; fi

mkdir -p "$OUT_APP/Contents/MacOS" "$OUT_APP/Contents/Frameworks"
cp -f game/bin/libplanegcs.dylib "$OUT_APP/Contents/MacOS/"
CLI="$(find build -name 'sx_customize_cli' -type f -print -quit 2>/dev/null || true)"
if [[ -z "$CLI" || ! -f "$CLI" ]]; then
  echo "error: sx_customize_cli missing after cmake build" >&2
  exit 1
fi
# Nested Mach-O inside the .app is signed by sign-and-notarize.sh.
cp -f "$CLI" "$OUT_APP/Contents/MacOS/sx_customize_cli"
chmod +x "$OUT_APP/Contents/MacOS/sx_customize_cli"
if [[ ! -f "$OUT_APP/Contents/Frameworks/libsxcore.dylib" ]]; then
  cp -f game/bin/libsxcore.dylib "$OUT_APP/Contents/Frameworks/"
fi

echo "==> bundle OCCT / transitive dylibs into Frameworks"
chmod +x "$ROOT/packaging/macos/bundle-dylibs.sh"
"$ROOT/packaging/macos/bundle-dylibs.sh" "$OUT_APP"

BUNDLE_DIR="$(dirname "$OUT_APP")"
[[ -f "$ROOT/NOTICE" ]] && cp -f "$ROOT/NOTICE" "$BUNDLE_DIR/NOTICE"
[[ -f "$ROOT/THIRD_PARTY.md" ]] && cp -f "$ROOT/THIRD_PARTY.md" "$BUNDLE_DIR/THIRD_PARTY.md"
[[ -f "$ROOT/LICENSE" ]] && cp -f "$ROOT/LICENSE" "$BUNDLE_DIR/LICENSE"
mkdir -p "$OUT_APP/Contents/Resources"
[[ -f "$ROOT/NOTICE" ]] && cp -f "$ROOT/NOTICE" "$OUT_APP/Contents/Resources/NOTICE"
[[ -f "$ROOT/THIRD_PARTY.md" ]] && cp -f "$ROOT/THIRD_PARTY.md" "$OUT_APP/Contents/Resources/THIRD_PARTY.md"
[[ -f "$ROOT/LICENSE" ]] && cp -f "$ROOT/LICENSE" "$OUT_APP/Contents/Resources/LICENSE"

echo "OK: $OUT_APP (DMG source; no zip)"
