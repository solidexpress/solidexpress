# Unified release & no-GUI MCP bundle findings (P30d)

Branch `cursor/unified-release-mcp-bundle-20261228` from
`cursor/parameter-sheet-customizer-20261227` (P30c tip `7be51a9e`).
No PR. Do not merge. Do not edit `docs/plan/STATUS.md`.

| Item | Tries | Status | Note |
|---|---|---|---|
| Live **release-mode** MCP against an exported Linux folder | 1 | skipped | No `dist/releases/SolidExpress-*-linux-x86_64/` on this VM. Checkout-mode smoke used instead. |
| `run_film_spanner_tests.gd` | inherited | inherited red | Do not chase unless caused by this branch. |
| `run_film_ubc_wrench_tests.gd` | inherited | inherited red | Same film timeout class. |
| Walk cascade re-reading Godot full-tier | inherited | inherited | Confirm_all A15/A25/A26 siblings. |

## WP status

- WP1 release-mode MCP: done (`sx_mcp.py` discovery + dynamic version + instructions; export descriptions)
- WP2 macOS Godot.app: done (keep bundle, symlink `tools/godot/godot`, fail loud on SIGKILL)
- WP3 unified archives: done (`packaging/release/build_unified.py` wired after Snap / installer checksum / app sign)
- WP4 .mcpb + server.json: done (`build_mcpb.py`; `publish` generates `server.json`)
- WP5 tests: unit + live e2e + mcp_parity green; `confirm_all` follows

## Targeted verification (this VM)

- `python3 tools/mcp/test_mcp_release_mode.py` — ok
- `python3 packaging/release/test_build_mcpb.py` — ok
- `python3 tools/test_mcp_parity.py` — ok 197 names
- `python3 tools/mcp/test_mcp_tool_names.py` — ok
- `env -u DISPLAY -u WAYLAND_DISPLAY python3 tools/mcp/test_mcp_live_e2e.py` — ok, 224 tools, 3mf written
- Godot `run_mcp_parity.gd` — **276 checks, 0 failures**
- `make test-tools` — OK (includes new tests)
- `yaml.safe_load(.github/workflows/release.yml)` — ok

Checkout-mode launch (no export): `--headless --path <repo>/game --audio-driver Dummy` plus OCCT `LD_LIBRARY_PATH`. Stdio initialize session is pure JSON-RPC on stdout.

## confirm_all

See the later section if a pass has finished; otherwise still running with
`SX_WALK_JOBS=2` and default `SX_JOBS=$(nproc)`.
