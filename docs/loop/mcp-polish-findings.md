# MCP polish findings (P30b)

Branch `cursor/mcp-polish-20261227` from
`cursor/foundation-11-custom-features-20261227`. No PR. Do not merge.

Items that fail three tries go here; otherwise keep this file short.

| Item | Tries | Status | Note |
|---|---|---|---|
| `film_spanner_tests` | 3 | hang | `timeout 2400s` in confirm (jobs=4) twice and isolated (`--jobs 1`) once. Last TRACE is `after seat_handle` + PlaneGCS `RedundantSolving-DogLeg`. Pre-existing film hang on lavapipe; not MCP polish. Blocks `godot.rc` and walk A15/A25 floors. |
| `film_ubc_wrench_tests` | 3 | flaky | `timeout 600s` under confirm `--jobs 4` (try 1+2). Isolated `--jobs 1`: **1 run, 0 failed**. Parallel load flake, not MCP. |
| confirm_all | 3 | red / aborted | Third pass (`SX_WALK_JOBS=2`, default `SX_JOBS`): kernel/lints/units/ratchet **0**. Godot **184 run, 2 failed** (`film_spanner` 2400s + `film_ubc_wrench` 600s). Walks 1–6 product rows green except godot-floor FAILs (A15/A21/A25/A26/A36). Walks 7–13 stopped on coordinator request. `mcp_parity` 270/0 and `mcp_polish` 24/0 in the same godot.log. |

Targeted MCP/kernel/Godot polish gates stayed green.

Check-in 2026-12-28 00:05 UTC: confirm_all stopped; remaining walks would only fail the Godot floor. No PR.
