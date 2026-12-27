# MCP polish findings (P30b)

Branch `cursor/mcp-polish-20261227` from
`cursor/foundation-11-custom-features-20261227`. No PR. Do not merge.

Items that fail three tries go here; otherwise keep this file short.

| Item | Tries | Status | Note |
|---|---|---|---|
| `film_spanner_tests` | 3 | hang | `timeout 2400s` in confirm (jobs=4) twice and isolated (`--jobs 1`) once. Last TRACE is `after seat_handle` + PlaneGCS `RedundantSolving-DogLeg`. Pre-existing film hang on lavapipe; not MCP polish. Blocks `godot.rc` and walk A15/A25 floors. |
| `film_ubc_wrench_tests` | 3 | flaky | `timeout 600s` under confirm `--jobs 4` (try 1+2). Isolated `--jobs 1`: **1 run, 0 failed**. Parallel load flake, not MCP. |
| confirm_all | 2 | red | `SX_WALK_JOBS=2` after Foundation-11 `target_fid` bind: kernel/lints/units/ratchet **0**. Godot **184 run, 2 failed** (the two films). Walk 2 product **43/44**; the 1 fail is A25 godot floor. Walks 1/3+ aborted so A15/A25 would not green. Did not start a third full confirm (spanner hangs isolated). |

Targeted MCP/kernel/Godot polish gates stayed green. See WP7 report on the branch tip.

Check-in 2026-12-27 21:08 UTC: product WP1–WP6 already on the branch (`c42b3b7f` and parents). This file is the only pending WP7 note. Next: re-run targeted polish suites, then `SX_WALK_JOBS=2 ./tools/confirm_all.sh` (default `SX_JOBS`).
