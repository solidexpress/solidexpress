# Release pipeline

SolidExpress ships desktop builds via **git tags** and GitHub Actions. Start with Linux; Windows and macOS use the same Godot export presets once native deps are built on those hosts.

## Versioning

- Single source: `VERSION` at repo root (SemVer, e.g. `0.1.0`).
- Release tags: `v0.1.0` (CI syncs `VERSION` from the tag).

## One-time setup (Linux)

```bash
./scripts/release/fetch-godot-templates.sh   # Godot 4.7 + export templates
make build
```

## Local Linux release

```bash
./scripts/release/export-linux.sh
```

Outputs:

- `dist/releases/SolidExpress-<version>-linux-x86_64/` — runnable folder
- `dist/releases/SolidExpress-<version>-linux-x86_64.tar.gz`
- `dist/releases/SolidExpress-<version>-linux-x86_64.tar.gz.sha256`

The script copies `libplanegcs.so` next to the exported binary (LGPL dynamic link).

### Windows / macOS (same scripts CI uses)

```bash
./scripts/release/export-windows.sh   # → SolidExpress-<ver>-windows-x86_64/ for Inno
./scripts/release/export-macos.sh     # → SolidExpress-<ver>-macos/SolidExpress.app for DMG
```

Published desktop artifacts (no Windows/macOS zip of the GUI-only folder):

- Windows: `SolidExpress-<version>-x64-setup.exe` (+ `.sha256`) via Inno (`packaging/windows/SolidExpress.iss`)
- macOS: `SolidExpress-<version>-macos.dmg` (+ `.sha256`) via `create-dmg.sh` + `sign-and-notarize.sh`
- Linux: `.tar.gz` (+ `.sha256`) as above

### Unified no-GUI / MCP assets (GitHub Release only — never committed)

Same `release.yml` jobs also emit agent-facing archives after the desktop
export (macOS after Developer ID app signing so the nested `.app` is signed):

- `solidexpress-<version>-linux-x86_64-unified.tar.gz` (+ `.sha256`)
- `solidexpress-<version>-macos-universal-unified.tar.gz` (+ `.sha256`)
- `solidexpress-<version>-windows-x64-unified.zip` (+ `.sha256`)

Each unified archive is a self-contained folder: exported app + bundled
libs, `tools/mcp/sx_mcp.py`, `sx_customize_cli` (`.exe` on Windows),
`VERSION`, `LICENSE` / `NOTICE` / `THIRD_PARTY.md`, and an agent README.
`python3 tools/mcp/sx_mcp.py` finds the app beside the script with no env
vars. No DISPLAY, Wayland, GPU, or source checkout is required.

MCP Registry bundles (ZIP with root `manifest.json` 0.3) and checksums:

- `solidexpress-mcp-<version>-linux-x86_64.mcpb` (+ `.sha256`)
- `solidexpress-mcp-<version>-macos-universal.mcpb` (+ `.sha256`)
- `solidexpress-mcp-<version>-windows-x64.mcpb` (+ `.sha256`)
- `server.json` — generated in the `publish` job after all platform
  artifacts are downloaded (`name`: `express.solid/solidexpress`; releases up to
  v0.1.8 used `io.github.solidexpress/solidexpress`),
  one `registryType: mcpb` package per platform).

Builders: `packaging/release/build_unified.py` and
`packaging/release/build_mcpb.py`. Outputs stay under `dist/releases/`
(gitignored). Do not publish these to PyPI or ghcr from this workflow.

### Publish to the Official MCP Registry

The release workflow only attaches the bundles and `server.json` to the GitHub
Release. Once the release is public with all three platform bundles, run
**publish-mcp-registry** manually from `main`:

```bash
gh workflow run publish-mcp-registry.yml -R solidexpress/solidexpress --ref main -f tag=v0.1.8
```

Add `-f dry_run=true` to verify without publishing. The workflow downloads
`server.json` from that release, checks that all three bundles are publicly
downloadable and match their checksums, validates the document with the
Official MCP Registry, and authenticates as the `solid.express` domain with
`mcp-publisher login http --domain solid.express`. The Ed25519 private key (hex
seed) is the repository secret `MCP_REGISTRY_PRIVATE_KEY`; its public key is
published at `https://solid.express/.well-known/mcp-registry-auth`
(`v=MCPv1; k=ed25519; p=...`). The server is published as
`express.solid/solidexpress`. If the release's `server.json` still carries the
legacy name `io.github.solidexpress/solidexpress` (v0.1.8 and earlier), the
preflight verifies it and rewrites only the `name` field before validation.
Rerunning with identical metadata accepts an existing identical registry version.

## CI release (recommended)

```bash
git tag v0.1.0
git push origin v0.1.0
```

Workflow `.github/workflows/release.yml`:

1. Kernel tests on Ubuntu
2. `export-linux.sh` / `export-windows.sh` / `export-macos.sh`
3. macOS: Developer ID sign, `notarytool`, staple (`packaging/macos/sign-and-notarize.sh`)
4. GitHub Release with Linux/Windows/macOS artifacts + checksums

If any platform build fails, the available artifacts are still uploaded, but that release is not made the latest release. After fixing the workflow on `main`, run **release** manually with the existing tag to rebuild all platforms and upload the missing downloads without moving the tag.

macOS release jobs: `macos-build` compiles and exports the app, then uploads it as artifact `macos-exported-app` (a `.tar.gz`, so executable bits and framework symlinks survive; kept 7 days). The `macos` job downloads that artifact, signs the app, builds the unified archive, `.mcpb`, and DMG, saves those as artifact `macos-pre-notarize` (7 days) before notarization, then signs, notarizes, and staples the DMG and uploads `SolidExpress-macos`. If signing or notarization fails, use **Re-run failed jobs** on that run: `macos-build` already succeeded, so only `macos` and `publish` run again and the app is not recompiled. `publish` still depends on `macos`, so the `make_latest` gate is unchanged.

The macOS jobs run on Apple Silicon. `macos-14` was retired on 2026-11-02. A manual **release** run can pick `macos_runner`: `macos-15` (default) or `macos-26`, both arm64. Tag pushes always use `macos-15`.

When rebuilding an existing tag, the Windows release workflow adds `synchronization.lib` to the checked-out CMake file if it is missing. Current builds link it through `sxkernel/CMakeLists.txt`.

Internal GUI testers use a separate rolling **prerelease** (`linux-test-build`), never GitHub latest. See [loop/linux-test-build.md](loop/linux-test-build.md).

macOS signing secrets (repo Actions secrets):

- `APPLE_CERTIFICATE` — base64 Developer ID Application `.p12`
- `APPLE_CERTIFICATE_PASSWORD`
- `APPLE_TEAM_ID`
- `APPLE_API_KEY_ID` / `APPLE_API_ISSUER_ID` / `APPLE_API_KEY` — App Store Connect API key (`.p8` contents)

## Demo movies (marketing site)

Needs a GPU/display (not covered by `release.yml` on GitHub-hosted runners):

```bash
make movies                 # → dist/movies/*.webm
make publish-demo-movies    # posters → ../solidexpress.github.io; WebMs → website Release tag demo-movies
```

Then commit/push poster (and any HTML) changes in `solidexpress.github.io`, and
commit `website/assets/published-demos.json` + posters in this repo. **Do not
commit `.webm` / `.mp4` / `.vtt` to either git repo** — those stay on the
Pages Release only. Run `make check-website-demos` — it must stay green. The
site will not show a play button for a film that is not on that Release.

Godot presets are in `game/export_presets.cfg` (`Windows Desktop`, `macOS`). Steps:

1. Build `libsxcore` for the target OS into `game/bin/` (CMake + godot-cpp cross-compile or native).
2. Copy `libplanegcs` (`.dll` / `.dylib`) beside the GDExtension.
3. Install matching Godot 4.7 export templates for that OS.
4. Export from Godot or:

   ```bash
   godot --headless --path game --export-release "Windows Desktop" dist/...
   godot --headless --path game --export-release "macOS" dist/...
   ```

**macOS:** Sign with Developer ID Application, notarize (`notarytool`), staple. App Store is optional and requires sandbox entitlements.

**Windows:** Authenticode-sign the `.exe`/installer; EV cert speeds SmartScreen reputation.

**Linux store:** Flatpak manifest (Flathub) can wrap the same tarball layout.

## Makefile shortcuts

```bash
make release-linux    # same as export-linux.sh (after fetch-godot-templates)
```

## Windows nightly CI

Windows kernel tests and Godot export (`windows-vcpkg` / `windows-export`) run from `.github/workflows/windows-nightly.yml`, not from PR CI.

- Schedule: 08:17 UTC daily, but only when `main` has new commits since the last green nightly. A red nightly retries the next day even with no new commits.
- Manual: Actions tab → workflow **windows-nightly** → Run workflow. Optional `force` input rebuilds even when `main` is unchanged.
- Pull requests no longer run the ~2-hour Windows jobs. Tag releases still use `release.yml` (and can restore the vcpkg cache this nightly saves on `main`).

## Next CI steps
- Windows vcpkg binary cache key: bump the cache key in .github/workflows/release.yml together with EXPECTED_VCPKG_WIN_CACHE_KEY in scripts/release/test_windows_vcpkg_cache_key.py (CI pin test).
