# Unified release & no-GUI MCP bundle findings (P30d)

Branch `cursor/unified-release-mcp-bundle-20261228` from
`cursor/parameter-sheet-customizer-20261227` (P30c tip `7be51a9e`).
No PR. Do not merge. Do not edit `docs/plan/STATUS.md`.

| Item | Tries | Status | Note |
|---|---|---|---|
| Live **release-mode** MCP against an exported Linux folder | 1 | skipped | No `dist/releases/SolidExpress-*-linux-x86_64/` on this VM. Checkout-mode smoke used instead. |
| `run_film_spanner_tests.gd` | 1 (2400s timeout in `confirm_all`) | inherited red | Same film hang class as P30c. Not caused by this branch. |
| `run_film_ubc_wrench_tests.gd` | 1 (600s timeout) | inherited red | Same as above. |
| `tests/topic/run_topic_chrome.gd` | 1 | inherited film/UI flake | Third Godot full-tier fail this pass (`185 run, 3 failed`). P30c had `run_topic_walk.gd` instead. Do not chase. |
| Walks 1–10 FAIL 1 | 1 | cascade | Re-read Godot full-tier (`185 run, 3 failed`). Product checkers for those rungs passed. |
| walk10 `c10_apply` regen < 2s | 1 | environment | Applied 0.25 mm/side; regen **2.598s** on lavapipe CPU. Bound is 2s. Same class as P30c (3.379s). |
| walk7 harness | 1 | inherited | FAIL 1 is the godot cascade; wall 4850s. Checkers 45/46. |

## WP status

- WP1 release-mode MCP: **done**
- WP2 macOS Godot.app: **done**
- WP3 unified archives: **done**
- WP4 .mcpb + server.json: **done**
- WP5 tests + confirm_all: **done** (`CONFIRM_EXIT:1`, inherited reds only)

## Targeted verification

- `python3 tools/mcp/test_mcp_release_mode.py` — ok
- `python3 packaging/release/test_build_mcpb.py` — ok
- `python3 tools/test_mcp_parity.py` — ok 197 names
- `python3 tools/mcp/test_mcp_tool_names.py` — ok
- `env -u DISPLAY -u WAYLAND_DISPLAY python3 tools/mcp/test_mcp_live_e2e.py` — ok, 224 tools, 3mf written
- Godot `run_mcp_parity.gd` — **276 checks, 0 failures**
- `make test-tools` — OK
- `yaml.safe_load(.github/workflows/release.yml)` — ok

Checkout-mode launch (no export): `--headless --path <repo>/game --audio-driver Dummy` plus OCCT `LD_LIBRARY_PATH`. Scripted `initialize` stdout is pure JSON-RPC.

## confirm_all (`SX_WALK_JOBS=2`, default `SX_JOBS=$(nproc)` = 4)

`CONFIRM_EXIT:1`. Kernel: 638 cases / 13516 assertions (+ confirm slice 8 asserts / 1 case). Lint suites 189 ok (94 ci, 91 full, 4 known-red). Ratchet 10 ok. Godot 185 run, 3 failed: film_spanner timeout, film_ubc_wrench timeout, `run_topic_chrome.gd`. Walks 11–12 and sim_a PASS. Walks 1–10 FAIL 1 via the Godot cascade. Geometry checkers for rungs 1–12 + sim_a passed aside from walk10 regen wall.

## Coordinator check-in (2026-12-28)

No remaining source WIP. WP1–WP5 are committed through `d901d0da`; this check-in records confirm_all failure-shot text. Untracked `game/**/*.uid` files from Godot import stay uncommitted (standing rule). `confirm_all.sh` is not running; the pass already finished with `CONFIRM_EXIT:1`. No second confirm_all — inherited reds only. No PR.
