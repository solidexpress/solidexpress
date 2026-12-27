# Foundation-11 findings

Branch `cursor/foundation-11-custom-features-20261227` from
`cursor/sim-stage-a-20261226` (`ba4fa088`). No PR. Do not merge.

Items that failed three tries go here; otherwise keep this file short.

| Item | Tries | Status | Note |
|---|---|---|---|
| metrics ratchet `test_lines` | 1 | raised | Confirm failed `56696 -> 56950` after adding `run_foundation11_tests.gd`. Baseline updated in the same branch. `tutorial_hits_total` stayed 374 after renaming the tool_catalog `open_end_wrench` slot (substring hit). |
| confirm_all first pass | 1 | ratchet only | `CONFIRM_EXIT:1 FAILED: ratchet`. Kernel, Godot 183/0, walks 1–12 + `sim_a` all rc 0. Rung 3 walk `PARTIAL 2` (visual L7/A24) is pre-existing and rc 0. Did not re-run the 90-minute walk block after the ratchet JSON fix. |
| — | — | — | — |
