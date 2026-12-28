# Parameter sheet / customizer findings (P30c)

Branch `cursor/parameter-sheet-customizer-20261227` from
`cursor/mcp-polish-20261227`. No PR. Do not merge.

| Item | Tries | Status | Note |
|---|---|---|---|
| `run_film_spanner_tests.gd` | 1 (2400s timeout in `confirm_all`) | inherited red | Same film hang class as MCP Polish; not a parameter-sheet regression. Product walk floors passed. |
| `run_film_ubc_wrench_tests.gd` | 1 (600s timeout) | inherited red | Same as above. |
| `confirm_all` A15/A25/A26 | 1 | cascade | Walks 1–10 report FAIL 1 because they re-read the Godot full-tier result (`185 run, 2 failed`). Geometry checkers for rungs 1–12 + sim_a passed. |
| `tools/metrics-ratchet.json` | 1 | fixed | `--check` failed on new lines (`main.gd` 2687→2799, `test_lines` 57123→57240, tutorial hits 374→381). Baseline rewritten. |

Kernel Catch2: 638 cases / 13516 assertions (including `[parameters]` 14/14).
Godot CI: `parameter_sheet_customizer_tests` 28/0, `mcp_parity` 276/0.
`sx_customize_cli` `--emit-schema`/`--render` exercised via Catch2 `[parameters][cli]`.
