# Foundation F4 — stable refs + SelectByRule

Pass P18. Branch `cursor/foundation-f4-select-by-rule-20261224-46a7` from
`origin/main` `c0116e82` (F2 ExactValue merge #305). No PR. Do not merge.
Do not edit `docs/plan/STATUS.md` or `VERSION`.

Prerequisite said F1–F3 merged. F1 (#304) and F2 (#305) are on this main.
F3 (`cursor/foundation-f3-diagnostics-ui-20261224-d1b3`) is **not** on main
(based on F1, no F2). F4-d preview tint is a separate cyan overlay so it
will not clobber F3 red diagnostics when that lands.

Sources: ROADMAP F4; ADR-002 UUIDs; F2 `parse_exact`; ClickTargets / CommandBus
/ PanelLayout; naming v3.2 signatures.

## Audit (step 1)

| Piece | Where | Note |
|---|---|---|
| ADR-002 UUIDs | `sx/ids.hpp`, `Body::subshape_ids`, `Document::find_subshape` | Fillet/chamfer/shell store UUID strings; naming remaps on `replace_body_shape` |
| Naming | `sxkernel/src/naming.cpp` | Greedy signature match; `stable_sort` + quantized keys; exact-key first |
| TopExp order | `register_subshapes` | Map index is OCCT order; F4 list API sorts by quantized key |
| ExactValue | `sx/exact_value.hpp` | Grammar lengths go through `parse_exact` |
| ClickTargets | `game/scripts/click_targets.gd` | RMB context → SelectMenu; `label_hit_rect` hover-independent |
| CommandBus | `game/scripts/command_bus.gd` | `select_by_rule` / `select_by_query` undoable selection |
| Context menu | `select_menu.gd` (out of VI) | Select… submenu = `valid_select_rules` only |
| Query | `sx/query.hpp` `run_query` | Wave-3 `type=` clauses; F4 grammar is a new evaluator |

## Baseline (gates 1–4)

Start commit `c0116e82`. F2 recorded confirm_all on that merge:

| Gate | F2 / this start |
|---|---|
| 1 Kernel | **533/0** (12179) + sxvoice 8/0 |
| 2 Godot full | **167/0** (confirm_all; skip extra `make test-godot`) |
| 3 Lint + ratchet | 171 suites; ratchet ok |
| 4 8-walk | **77/44/46/32/36/46/46/48** FAIL 0 |

## Sub-moves

- F4-a naming determinism + `TopoRef` compact ids + **final-body rematch**
  after `FeatureGraph::regenerate` (`capture_topo_snapshot` /
  `rebind_topo_snapshot`). Replay otherwise assigns ephemeral ids at each
  primitive→fillet→hole `replace_body_shape`.
- F4-b `select_rule` / `valid_select_rules` (10 rules).
- F4-c selector grammar + F2 units.
- F4-d CommandBus + Select… menu + cyan preview (not F3 red).

## Local kernel (after F4-a rematch)

Catch2 `[topo]`: 4 cases, 145 assertions, 0 fail.
Full kernel: **545/0** (12369) + sxvoice 8/0. (Baseline 533/12179; +4 `[topo]`
plus existing cases now counted in this binary.)

## Godot (targeted)

- `run_select_by_rule.gd`: 24/0 (Select… submenu, preview, cancel snapshot,
  tangent 4+ edges, Fillet pre-fill, `top faces` / `holes Ø10`, ref survives
  height edit, `label_hit_rect` hover-independent).
- `run_command_bus.gd`: 48/0.
- lint_suites: **172** (was 171; +select_by_rule).
- ratchet: `largest_gd_lines` / VI **5854 → 5823**.

## Gate result (`SX_WALK_JOBS=2`, checkpoint OFF, 1280×800)

`tools/confirm_all.sh` `build/confirm-f4b` **CONFIRM_RC:0**
2026-12-24T12:51:21Z–14:27:53Z. Tip `b315d092`.

| Gate | Baseline F2 | F4 |
|---|---|---|
| 1 Kernel | 533/0 (12179) + sxvoice 8/0 | **545/0** (12369) + sxvoice 8/0 |
| 2 Godot full | 167/0 | **168/0** (+`select_by_rule`) |
| 3 Lint + ratchet | 171; VI 5854 | **172**; VI **5823** |
| 4 8-walk | 77/44/46/32/36/46/46/48 | **same PASS** FAIL 0 |
| 5 Critique | 9/10 | **9/10** (walk7 A21 C **1495.6**, ring **275.2**, handle **3999.2**; Select… valid-rules only; cyan preview; `label_hit_rect` unchanged) |
| 6 Side-effects | F2 ledger | Intended: selection via `select_by_rule`/`select_by_query`; extra `bump_revision` only after a non-empty rematch. No new leftover rows. |

Walk 1 **77**; walk 2 **44** (isolated ping flake on the first confirm was two Godots racing `game/`; confirm-f4b clean); walk 3 **46**; walk 4 **32**; walk 5 **36**; walk 6 **46**; walk 7 **46**; walk 8 **48**.

## Intended behaviour changes

- Compact refs `F:/E:/V:<uuid>` survive parametric rebuild via final-body rematch.
- `select_rule` / `valid_select_rules` / selector grammar (`top faces`, `holes Ø10`, F2 units).
- CommandBus `select_by_rule` / `select_by_query`; RMB Select…; hover preview cyan; Fillet pre-fill.

## Findings

- Feature replay naming matches consecutive shapes, not previous finals.
  F4-a rematch is the stable-ref layer the brief asked for.
- `rebind_topo_snapshot` must **not** `bump_revision` on an empty snapshot
  (first regen): that refresh ate typed sketch dims (topic Circle r=5, AF 20).
- Lowest-Z edge after all-edge fillet + hole can be a rim that goes blind
  when height grows; the `[topo][refs]` test pins a bottom **line**.
- F3 not on main; preview uses `PREVIEW_TINT` (0.12, 0.78, 0.72).
- Cloud image has no `/opt/occt-8.0.1`; local prefix
  `~/.local/opt/occt-8.0.1`. Godot 4.7-stable fetched to `tools/godot/godot`.
- No PR (brief). Do not merge.
