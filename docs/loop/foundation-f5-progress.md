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

## Gate

Pending OCCT 8.0.1 compile in this VM, then `make test-kernel`, targeted Godot, metrics, `confirm_all.sh`.
