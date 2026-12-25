# Foundation F5 — MCP server + verify + AI eval + MCP-health template

Pass P20. Branch `cursor/foundation-f5-mcp-server-20261224` from
`cursor/rung-09-20261224` (`c69c95be`). No PR. Do not merge. Do not edit
`docs/plan/STATUS.md` or `VERSION`.

Sources: ROADMAP F5; rung-09-plan §4 (WP12 moved); F1 named states/ids; F2
ExactValue; F3 diagnostics; F4 stable refs + selector grammar.

## Audit (step 1)

| Piece | Where | Note |
|---|---|---|
| CommandBus | `game/scripts/command_bus.gd` | `run`, `run_batch` (no failed_index), undo/redo apply; `_fail` has message/ids/state, **no `code`** |
| Registry | `_register_all` ~70 names | Menu/key wrappers; modeling often returns `_ok()` even when the kernel refused |
| Refusals | `refuse_extrude`, ops `_note_op_fail` | Status bar + F3 log; `_apply_extrude`/`_apply_fillet` still `_ok()` |
| `sx_query` | `game/scripts/sx_query.gd` | Snapshot/scratch/rects only — no describe/verify/topology |
| Snapshot | `game/scripts/state_snapshot.gd` | Bodies/features/sketches/mates/camera; sketches dump **all** entities |
| Bridge cap | `automation_bridge.gd` `_sketch_state` | **80-entity break** — lift for describe |
| Kernel | `graph_features`, `measure_*`, `print_analyze`, `diagnose_feature`, `list_topo_refs`, `eval_selector` | Face/edge rich fields not structured; `shape::describe_face` is a sentence |
| Sketch | `entity_ids`, `solve`, `analyze`, `contour_outlines` | Regions lack stable ids; no per-entity DOF |
| MCP | none | No `tools/mcp/`; automation is TCP (not MCP) |

## Baseline (gates 1–4)

Start commit `c69c95be` (rung-09 result `confirm-r09b`):

| Gate | Count |
|---|---|
| 1 Kernel | **549/0** (12448) + sxvoice 8/1 |
| 2 Godot full | **171/0** (skip extra `make test-godot`) |
| 3 Lint + ratchet | **175** suites; ratchet ok (`largest_gd_lines` 5823, `test_lines` 56461) |
| 4 Walks | **77/44/46/32/36/46/46/48/35** FAIL 0 |

## Intended behaviour changes

- Refused modeling ops return `ok: false` with `{code, message, state, ids}`.
- `run_commands` atomic batch + `history.list`.
- `sx_query.describe` / `verify` + rich face/edge/sketch region fields.
- CommandBus ID/selector helpers; stdio MCP thin wrapper (no TCP, no telemetry).
- MCP-parity CI + pillow-block oracle.

## Sub-moves

- F5-a: `refuse`/`code`/`_finish_apply`; `run_commands` + `failed_index`; `history.list`; UI hooks (extrude/revolve/boolean/shell/mate) write structured fails.
- F5-b: kernel `sx/describe.{hpp,cpp}` + GDExtension JSON; `SxQuery.describe/verify/sketch_describe`; 80-entity bridge cap lifted; sketch region ids on `contour_outlines`.
- F5-c: `game/scripts/command_mcp.gd` ID/selector/compound/preflight/assembly/measure/view/print verbs.
- F5-d: `mcp_stdio.gd` file JSON host + `tools/mcp/sx_mcp.py` stdio MCP (no TCP).
- F5-e/f: `run_mcp_parity.gd`, `run_mcp_eval.gd` (pillow oracle), `docs/plan/mcp-parity-template.md`, AGENTS.md MCP PARITY, `tools/test_mcp_parity.py`.

## Gate result (`SX_WALK_JOBS=2`, checkpoint OFF, 1280×800)

`tools/confirm_all.sh` `build/confirm` **CONFIRM_RC:0**. Tip `4e864170` plus this
progress note. No PR. Do not merge.

| Gate | Baseline (rung-09) | F5 |
|---|---|---|
| 1 Kernel | 549/0 (12448) + sxvoice 8/1 | **554/0** (12537) + sxvoice 8/1 (+5 `[describe]`) |
| 2 Godot full | 171/0 | **173/0** (+`mcp_parity`, +`mcp_eval`) |
| 3 Lint + ratchet | 175 suites | **177** suites; ratchet ok (down-only) |
| 4 9-walk | 77/44/46/32/36/46/46/48/35 | **same PASS** FAIL 0 |
| 5 Critique | 9/10 | **9/10** (walk1 wrench AF 20.0 / pivot Ø10; walk7 final vol 38973.761 handle xmax 256.5; walk9 t2_shell vol 215355.7 vs 215358; named tools unchanged) |
| 6 Side-effects | rung-09 ledger | Intended: structured `{ok,code,message,state,ids}` on refused ops; `run_commands` undo on fail; describe/verify JSON; MCP stdio only when `SX_MCP=1`. Walk leftover rows unchanged. |

Walk 1 **77** 289C 443K; walk 2 **44**; walk 3 **46**; walk 4 **32**; walk 5 **36**;
walk 6 **46**; walk 7 **46** 362C 203K (brief cited 363C); walk 8 **48**; walk 9 **35**.

### MCP / eval

- CommandBus / MCP tool names: **146** (`python3 tools/test_mcp_parity.py`).
- `test_mcp_parity` (Godot): **130 checks, 0 failures**.
- `run_mcp_eval`: **20 checks, 0 failures**.
  - refusals: fillet limit + `limiting_edge`, shell planar, `mate.incomplete`, cut >50%.
  - MCP cmds vs UI: walk1-hex **4** vs 289C/443K; walk7 stand-in **12** vs 363C/203K; walk2-box **3**.
  - X2 pillow: **2 requests**, **9 commands**, volume **11887.1211124294**, rel **0** (≤1e-6).

## Findings

- Cloud image had no `/opt/occt-8.0.1`; built from source (needed `libgl1-mesa-dev`;
  `/tmp/occt-src-8.0.1` was root-owned so install used sudo).
- `nlohmann` `value()` on JSON null `host_face` threw type_error.306 — describe
  uses `is_string`/`is_number` guards.
- Dressup stored `F:` prefixed ids; `EntityId` parse requires bare UUID — store
  `eid.str()` after `parse_id`.
- `main.gd` FILE_TARGETS ratchet: MCP host starts from `CommandBus.bind` when
  `SX_MCP=1`, not from `main.gd`.
- Eval MCP rebuilds of walks 1–8 are **representative stand-ins** (3–12 cmds),
  not the full UI walk scripts. Full walks still run through `confirm_all.sh`.
- Walk 7 click count 362 vs brief 363 — one click better, still 203 keys.
- No PR (brief). Do not edit STATUS.md / VERSION.
