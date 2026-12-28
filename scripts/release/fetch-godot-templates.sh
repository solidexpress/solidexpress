#!/usr/bin/env bash
# Download Godot 4.7 editor + export templates (all platforms in template pack).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# Pin to 4.7-stable (not 4.7.1): GDExtension API JSON in thirdparty/godot-api
# is dumped from that exact build (see AGENTS.md / THIRD_PARTY.md).
GODOT_BUILD="${GODOT_BUILD:-4.7}"
GODOT_VERSION="${GODOT_VERSION:-${GODOT_BUILD}.stable}"
BASE="https://github.com/godotengine/godot-builds/releases/download/${GODOT_BUILD}-stable"
TOOLS="$ROOT/tools/godot"

os="$(uname -s)"
case "$os" in
  Linux)
    TEMPLATES_DEFAULT="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}"
    ;;
  Darwin)
    TEMPLATES_DEFAULT="$HOME/Library/Application Support/Godot/export_templates/${GODOT_VERSION}"
    ;;
  MINGW*|MSYS*|CYGWIN*|Windows*)
    TEMPLATES_DEFAULT="${APPDATA:-$HOME/AppData/Roaming}/Godot/export_templates/${GODOT_VERSION}"
    ;;
  *)
    echo "Unsupported OS for fetch-godot-templates: $os" >&2
    exit 1
    ;;
esac
TEMPLATES="${GODOT_TEMPLATES_DIR:-$TEMPLATES_DEFAULT}"

# Extract a zip archive. The v0.1.7 Windows release job failed because unzip was
# not on the Git Bash PATH ("unzip: command not found"; cause unconfirmed), so
# fall back to bsdtar (Windows' tar.exe / macOS tar, both read zip) and then
# Python's zipfile. Prefers unzip when available so Linux/macOS are unchanged.
extract_zip() {
  local zip="$1" dest="${2:-.}"
  mkdir -p "$dest"
  if command -v unzip >/dev/null 2>&1; then
    unzip -o -q "$zip" -d "$dest"
  elif tar -tf "$zip" >/dev/null 2>&1; then
    tar -xf "$zip" -C "$dest"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -m zipfile -e "$zip" "$dest"
  elif command -v python >/dev/null 2>&1; then
    python -m zipfile -e "$zip" "$dest"
  else
    echo "No zip extractor found (need unzip, bsdtar, or python) for $zip" >&2
    return 1
  fi
}

mkdir -p "$TOOLS" "$TEMPLATES"
cd "$TOOLS"

case "$os" in
  Linux)
    editor_zip="Godot_v${GODOT_BUILD}-stable_linux.x86_64.zip"
    editor_path="$TOOLS/godot"
    if [[ ! -x "$editor_path" ]]; then
      echo "Fetching Godot editor ${GODOT_BUILD} (Linux)..."
      curl -fsSL -o godot.zip "${BASE}/${editor_zip}"
      extract_zip godot.zip
      mv "Godot_v${GODOT_BUILD}-stable_linux.x86_64" godot
      chmod +x godot
      rm -f godot.zip
    fi
    ;;
  Darwin)
    # Keep Godot.app intact. Copying the Mach-O out of the bundle and deleting
    # the .app makes macOS 15 kill the editor (SIGKILL / exit 137).
    editor_path="$TOOLS/godot"
    app_bundle="$TOOLS/Godot.app"
    inner="$app_bundle/Contents/MacOS/Godot"
    if [[ ! -x "$inner" ]]; then
      echo "Fetching Godot editor ${GODOT_BUILD} (macOS)..."
      curl -fsSL -o godot.zip "${BASE}/Godot_v${GODOT_BUILD}-stable_macos.universal.zip"
      extract_zip godot.zip
      app="Godot.app"
      if [[ ! -d "$app" ]]; then
        app="$(find . -maxdepth 1 -name 'Godot*.app' -print -quit)"
      fi
      if [[ -z "$app" || ! -d "$app" ]]; then
        echo "Godot.app not found in macOS editor zip" >&2
        exit 1
      fi
      if [[ "$app" != "Godot.app" && "$app" != "./Godot.app" ]]; then
        rm -rf Godot.app
        mv "$app" Godot.app
      fi
      rm -f godot.zip
    fi
    if [[ ! -x "$inner" ]]; then
      echo "Godot.app executable missing at $inner" >&2
      exit 1
    fi
    chmod +x "$inner"
    # tools/godot/godot stays the caller path (Makefile, export-macos.sh).
    ln -sfn "Godot.app/Contents/MacOS/Godot" "$editor_path"
    if ! codesign --verify --deep --strict "$app_bundle" >/dev/null 2>&1; then
      echo "Re-signing Godot.app ad hoc (signature missing or rejected)..."
      codesign --force --deep -s - "$app_bundle"
    fi
    ;;
  MINGW*|MSYS*|CYGWIN*|Windows*)
    editor_path="$TOOLS/godot.exe"
    rm -f "$TOOLS/godot"
    if [[ ! -f "$editor_path" ]]; then
      echo "Fetching Godot editor ${GODOT_BUILD} (Windows)..."
      curl -fsSL -o godot.zip "${BASE}/Godot_v${GODOT_BUILD}-stable_win64.exe.zip"
      extract_zip godot.zip
      if [[ -f "Godot_v${GODOT_BUILD}-stable_win64.exe" ]]; then
        mv "Godot_v${GODOT_BUILD}-stable_win64.exe" godot.exe
      elif [[ -f Godot_win64.exe ]]; then
        mv Godot_win64.exe godot.exe
      else
        exe="$(find . -maxdepth 1 -name '*.exe' -print -quit)"
        [[ -n "$exe" ]] && mv "$exe" godot.exe
      fi
      rm -f godot.zip
    fi
    if [[ ! -f "$editor_path" ]]; then
      echo "Godot.exe not found after Windows editor download" >&2
      exit 1
    fi
    ;;
esac

if [[ ! -f "$TEMPLATES/version.txt" && ! -f "$TEMPLATES/linux_release.x86_64" && ! -f "$TEMPLATES/macos.zip" ]]; then
  echo "Fetching export templates (all platforms)..."
  curl -fsSL -o templates.zip "${BASE}/Godot_v${GODOT_BUILD}-stable_export_templates.tpz"
  rm -rf /tmp/godot-templates-unpack
  mkdir -p /tmp/godot-templates-unpack
  extract_zip templates.zip /tmp/godot-templates-unpack
  cp -a /tmp/godot-templates-unpack/templates/* "$TEMPLATES/"
  rm -rf /tmp/godot-templates-unpack templates.zip
fi

echo "Godot editor: ${editor_path:-$TOOLS/godot}"
echo "Templates: $TEMPLATES"
