# Rung 8 — why state was shared (and the source fix)

The in-suite `film_spanner` C-pad n=2 leak was **not** “hexkey’s Godot process
left fields on a later suite.” Each suite is a new process. The shared state
was product-owned, sitting on long-lived nodes, plus two harness accidents
that made a *different* process look like the previous one.

## What was shared

| What | Where | Why it leaked | Fix |
|------|--------|----------------|-----|
| C-pad hold `_c_head_armed` + `_c_pad_golden` | `SketchMode` node on `Main` (not per-document, not per-sketch) | Entity ids reuse (`e1`…). Hexkey’s golden pad was restored onto the spanner Front C during trim. `cancel()` / `_end_sketch_session()` left the hold on the node. File→New replaced `SxDocument` and used to leave SketchMode fields intact. | Session-owned: `_clear_session_scratch()` on cancel, exit, File→New/Open. Golden tagged with `_c_pad_fid`; restore skipped if the fid does not match. Next activate recaptures from **this** sketch via `_rearm_c_head_from_sketch()`. |
| Jaw angle-datum `_angle_datum_lines` | Same `SketchMode` node | Undo/redo of the Jaw (walk 1 N5) reissues `e1`… ids. The dict still named the old ids, so a later profile Line cutter could be skipped as a “datum” and Power Trim fell through to an along-jaw construction (`Trim failed — the construction line…`). | `_is_angle_datum_line()`: never treat a profile line as a datum; live construction + angle constraints (not midpoint on a CL) are the source of truth. Profile Line that crosses both jaw walls is the cutter. |
| Selection / trim drag / jaw ids / solver `last_dofs` | Same `SketchMode` instance | Survived Esc and File→New because they lived on the mode controller, not the sketch graph. | Cleared in `_clear_session_scratch()`. |
| Place ghost `_place_kind`, body-move drag, hole markers | `ViewportInteraction` (one overlay for the app) | File→New disarmed place only; fillet/hole pending and drag flags stayed. | `ViewportInteraction.reset_document_session()`. |
| Fillet / Hole Wizard `_pending` + Radius `_sx_arrow_press` | `OpsPanel` | Esc had `cancel_pending_pick()`; New/Open did not. Leftover arrow-press meta on the Radius spin. | `OpsPanel.reset_document_session()`; meta cleared on Esc and New. |
| Swept Boss armed panel | `Main.sweep_boss` | File→New did not cancel it. Esc was handled in `ViewportInteraction._input` (`cancel_stack()` then always `set_input_as_handled`), so `Main._unhandled_input` never ran `sweep_boss.cancel()`. | `cancel_stack()` cancels sweep (and place). File→New also calls `sweep_boss.cancel()`. |
| Echo-burst `_accept_memo` / `_last_accepted_code` | `SxUi` **static** (process-wide) | A leftover KEY_0 burst could be accepted as a view key in the next document. | `SxUi.reset_input_state()` on New/Open. |
| Parked pointer = arrow commit | `SxUi._is_arrow_commit` | Pointer sitting on fillet Radius arrows after a click released focus mid-`30`; digit **0** became view key 0 (walk 7 A24). | Arrow commit requires the press meta or a **live** LMB. Parked pointer is typing. |
| Leftover Xvfb socket | `packaging/ci/run_suites.sh` `start_suite_xvfb` | If `/tmp/.X11-unix/X{n}` existed, the suite reused a 1280×800 walk display as 1600×900. Clicks / C-pad n=2. Cross-process, not a Godot singleton. | Always kill leftover Xvfb, then start 1600×900 (suites) / 1280×800 (walks). |
| `cp --reflink=auto` of `game/.godot` | suite clone | CoW pages shared with the source tree; hexkey→spanner still leaked with unique HOME. | `--reflink=never`. |
| `FilmUI.fail_count`, `FilmHarness.load_reason` | test statics | In-process multi-film. | `FilmHarness.boot` resets fail_count + input state. Not product. |
| `/tmp/sx-film-spanner-check.3mf` | `OS.get_temp_dir()` | Per-suite `TMPDIR` already isolates this. Hardcoded `/tmp/sx-*` in other tests is test-only. | Left as test debt; not the C-pad leak. |

There is **no** Godot autoload. Kernel C++ has no document/sketch process singleton
that survived a new `SxDocument`. The ownership bug was UI: one `SketchMode` +
one `ViewportInteraction` + one `OpsPanel` for the whole app, with session
fields stored on those nodes instead of on the document / sketch feature.

## In-app teardown (same fix)

Leaving a mode must not require a harness `reset_for_suite()`:

- **Leave sketch / Esc discard** — `cancel()` and `_end_sketch_session()` call
  `_clear_session_scratch()`. Pencil re-entry of Sketch1 recaptures the C from
  live geometry; it does not keep the previous node-level golden.
- **Cancel / Esc a feature dialog** — fillet/chamfer/hole still go through
  `cancel_pending_pick()`; New/Open now call `reset_document_session()` so a
  leftover Radius spin and `_pending` cannot sit under the next part.
- **File → New** — discards (`cancel()`), does not `exit_sketch()`-commit into
  a document that is about to be thrown away. Then resets sketch, interaction,
  ops, sweep, and `SxUi` statics.
- **Open / switch document** — already cancelled the sketch; now uses the same
  `_reset_document_tool_state()` path as New.

`Main.session_scratch()` / `SketchMode.session_scratch()` /
`ViewportInteraction.session_scratch()` are the baseline the tests compare.

## Tests

`tests/run_rung08_state_sharing.gd` (suite `rung08_state_sharing`, `tier=ci`):

1. Enter and escape each of sketch, C-pad hold, place, fillet, swept boss;
   assert shared state equals the boot baseline.
2. File → New after an armed C-pad; Open after an armed place.
3. Reverse order and two shuffled orders of those five modes, with File → New
   between items, to prove isolation without a harness-only reset.

Harness isolation (Xvfb kill, `--reflink=never`, `FilmHarness.boot` →
`reset_for_suite`) stays as defense in depth. It is not the source of truth
for in-app mode changes.
