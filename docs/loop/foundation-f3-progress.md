# Foundation F3 — diagnostics UI

Pass P17. Branch `cursor/foundation-f3-diagnostics-ui-20261224-d1b3`
from F1 tip `675610ed` (PR #304 still open; F2 PR #305 also open).
Prerequisite payload is F1 (`OpResult` / `SolveResult` / CommandBus
`failure_log` `{ids, state}`). ExactValue is unused by this pass.
No PR. Do not merge. Do not edit `docs/plan/STATUS.md` or `VERSION`.

Sources: steal-this-matrix Q2; critique-9plus #14/#20; ux-teardown
§4/§5/§9; F1 named states.

## Audit (start commit, no product edits)

### F1 failure payload

- Kernel `sx::OpResult::to_json`: `state`, `ids`, `message`, `solver`.
  Named states: Okay / Inconsistent / Didn't converge / Redundant /
  Too many unknowns (`sxkernel/src/result.cpp`).
- `SolveResult` adds `status`, `dofs`, `residual`, `conflicting`,
  `redundant`.
- GDExtension: `SxSketch.solve()` and `SxDocument.graph_last_result()`
  copy those fields. `apply_graph_edit` failure stores `last_op_result_`.
- CommandBus `failure_log` entries: `{command, message, ids, state}`.
  `note_kernel()` is the F1 copy door. `sketch_constrain.run_solve`
  calls it only when `status == "failed"` (Redundant-while-Success
  stays off the log).
- Fillet / boolean / shell CommandBus applies currently return `_ok()`
  even when `graph_add_*` fails; ops_panel writes status text only.
  F3 must `note_kernel` those sites so the overlay/panel see ids.

### ClickTargets / highlight

- `ClickTargets.label_hit_rect` is hover-independent (Label Click Rule).
- 3D hover/select overlay is `DocumentView.set_hover` + `_highlight_edge`
  (selected/hover materials; no failing-id set). No red overlay path.
- Sketch conflict colour already uses `_conflict_entities` →
  `COLOR_CONFLICT` in `_entity_draw_color` (conflicting constraints
  only; redundant ids are not tinted).

### PanelLayout

- `_collect` slots: TopChrome, StatusBar, LeftStack, SelectionStrip,
  ViewHud (edge); Assembly, Timeline, Variables (float).
- No Diagnostics slot. Overlap + target-clear tests live in
  `tests/run_panel_layout_tests.gd` (1280×800 and 1024×700).

### Sketch colour / HUD

- Under-defined: `COLOR_ENTITY` blue `(0.25, 0.55, 1.0)`.
- Fully defined (whole-sketch DOF 0): `COLOR_CONSTRAINED` near-white
  `(0.92, 0.94, 0.96)` — dark/charcoal canvas only; no light-theme black.
- Conflict: `COLOR_CONFLICT` red.
- HUD chip (`main_sketch_host._on_sketch_solve`): `—` / `!` / `OK` /
  dof count. Walks treat zero as `OK` or `0` (`walk/chrome.py`).
  Named solver states are not shown.

### Walk reports

- `walk/harness.py` FAIL recs: row, verdict, evidence, status, clauses.
  No `ids` / `state` from CommandBus. Bridge `_state_full` has no
  `failure_log` key. Failure PNGs stay out of git.

### Session reset

- `SessionState.reset` ORDER: sketch_mode, viewport_interaction,
  ops_panel, main_tool_state, sx_ui. Diagnostics overlay must register
  here (document reasons + suite boot).

## Baseline (gates 1–4) — start commit `675610ed`

Kernel binary is this start-commit build. OCCT 8.0.1 at
`~/.local/opt/occt-8.0.1` (VM had no `/opt` install).

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **534/0** (12178) + sxvoice **8 assertions / 1 case** | `make test-kernel` |
| 2 Godot full | **166/0** | `build/confirm-f3-baseline/godot.log` |
| 3 Lint + ratchet | lint_suites **170** ok (79 ci, 87 full, 4 known-red); lint_e2e clean; ratchet **ok** (10 checked) | start commit |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | `SX_WALK_JOBS=2`; checkpoint off; 1280×800 |

F1 recorded Godot 278/0 and walks 77/44/46/32/36/46/46/48 FAIL 0 on
this same kernel SHA family. Confirm_all will freeze the Godot/walk
numbers for this branch.

## Intended behaviour (this pass)

- Red, non-flickering overlay on failing face/edge/vertex/constraint
  ids via ClickTargets / DocumentView highlight; hover does not grow
  hit rects; SessionState reset clears overlay.
- Diagnostics panel (TR toast, not a competing PanelLayout float):
  plain-word why + click-to-focus / Remove constraint via CommandBus.
  Closed while a sketch is live so wall-press hits stay on the jaw.
- Sketch colour grammar: blue / black-or-near-white / red; HUD named
  states without OCCT enum names. Walk `dof_zero()` must still treat
  fully-defined as zero.
- Walk FAIL recs include non-empty `ids` and named `state` when the
  CommandBus log has them.

## Sub-moves

- F3-a red overlay: ClickTargets.set_failing_ids + DocumentView red
  materials. SessionState `diagnostics` skip-esc reset door.
- F3-b diagnostics panel: TR toast via `Diagnostics._dock_panel` (not
  a PanelLayout float — reflow shoved Variables onto jaw wall samples).
  Closed while a sketch is live; fillet/boolean/shell still open it.
  CommandBus `sketch.remove_constraint`. ops_panel `note_kernel`.
- F3-c colour grammar: constrained token follows canvas (near-white /
  black). HUD tooltip named state; chip stays `!` / `OK` / n.
- F3-d FAIL recs: `Walk.attach_kernel_failure` + bridge `failure_log`.
  Unit: `tools/test_walk_failure_report.py`.

## Iteration

- Kernel after F3: **534/0** (12178) + sxvoice 8/1 — same as baseline.
- lint_suites **171** ok (80 ci, 87 full, 4 known-red); ratchet ok.
- `run_diagnostics.gd` 48/0; `run_command_bus.gd` 44/0; topic_labels 604/0;
  topic_saveload 525/0.
- `test_walk_failure_report.py` 2/0.
- Full gate `build/confirm-f3-gate` **EXIT 0**: kernel **534/0** (12178) +
  sxvoice 8/1; Godot **167/0** (baseline 166 + diagnostics); lint_suites
  171; walks **77/44/46/32/36/46/46/48** FAIL 0. Critique **9/10**
  (walk 7 A21 C **1495.6** ring **275.2** handle **3999.2**; final bbox
  **281.450×54.590×10**; A34 vol **38973.761** watertight — same as
  baseline). Tip `fa6d4911`.

## Findings

- F1 and F2 are not merged; F3 is stacked on F1 so the failure payload
  exists. F2 is orthogonal.
- Duplicate Horizontal can be GCS Redundant while `ok()` is true — F3
  must colour redundant/conflict even when the solve is not Failed.
- `fillet` CommandBus still returns `_ok()` on arm; dress-up failure
  calls `note_kernel` from ops_panel so overlay/log still fill.
- Redundant-only GCS (ok() true, dofs 0) is not painted red so walks
  keep `OK`; conflicting/failed still overlay.
- topic_labels wall-press / ° editor: `_ensure_command_bus` on every
  solve rebound InputQueue; PanelLayout.reflow of a visible Diagnostics
  float shoved Variables onto the jaw (frames: 20%/35% wall at
  `(574,381)` `(602,381)` `(661,381)`). Reverted those paths: no bus
  create on success, panel closed in sketch, dock without reflow.
- Sketch conflict **why** is overlay ids + HUD tooltip + red entities
  while the sketch is live; the floating panel is for 3D op failures.
