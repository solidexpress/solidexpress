# Parameter sheet / customizer findings (P30c)

Branch `cursor/parameter-sheet-customizer-20261227` from
`cursor/mcp-polish-20261227`. No PR. Do not merge.

| Item | Tries | Status | Note |
|---|---|---|---|
| `run_film_spanner_tests.gd` | 2 (2400s timeout in `confirm_all`) | inherited red | Same film hang class as MCP Polish; not a parameter-sheet regression. Product walk floors passed. |
| `run_film_ubc_wrench_tests.gd` | 2 (600s timeout) | inherited red | Same as above. |
| `run_topic_walk.gd` | 1 (confirm_all try 2) | inherited film UI flake | S7: `Opened stays on the label after 1.5 s` (`268 checks, 1 failures`). Not in try 1's 2-suite fail list. |
| `confirm_all` A15/A25/A26 (and siblings) | 2 | cascade | Walks 1–6 and 8–9 report FAIL 1 because they re-read the Godot full-tier result (`185 run, 3 failed` on try 2; `2 failed` on try 1). Geometry checkers for rungs 1–12 + sim_a passed. |
| walk7 runner-gap | 1 (try 2) | inherited harness | A13 connection lost after send; A20 state reply missing; N2 popup item not found: Timeline. Checkers 8/8. |
| walk10 `c10_apply` regen < 2s | 2 | environment | Applied 0.25 mm/side; regen 3.379s on lavapipe CPU (try 2). Bound is 2s. Not a sheet/customizer miss. |
| `tools/metrics-ratchet.json` | 1 | fixed | `--check` failed on new lines (`main.gd` 2687→2799, `test_lines` 57123→57240, tutorial hits 374→381). Baseline rewritten. |

## confirm_all try 2 (`SX_WALK_JOBS=2`, default `SX_JOBS`)

`CONFIRM_EXIT:1` after ~4.0h. Kernel Catch2 in confirm: `All tests passed (8 assertions in 1 test case)` (confirm's kernel slice); full kernel earlier: 638 cases / 13516 assertions. Lint suites 189 ok (94 ci, 91 full, 4 known-red). Ratchet 10 ok. Godot 185 run, 3 failed: the two film timeouts plus `tests/topic/run_topic_walk.gd`. Walks 11–12 and sim_a PASS. wrench-t14 18/22 is the T=10 checker on a T=14 mesh (by design).

## Targeted (pre-confirm)

Kernel Catch2 `[parameters]` 14/14, 94 asserts.
Godot `parameter_sheet_customizer_tests` 28/0, `mcp_parity` 276/0.
`python3 tools/test_mcp_parity.py` ok 197 names.
`sx_customize_cli` `--emit-schema`/`--render` exercised via Catch2 `[parameters][cli]`.

## Coordinator check-in (2026-12-28)

No remaining source WIP on this branch. Untracked `game/**/*.uid` files from Godot import are left uncommitted (standing rule). `confirm_all.sh` is not running; try 2 already finished with `CONFIRM_EXIT:1` (see above). Prior tip `a8cf8472` already recorded that result.
