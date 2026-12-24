# Foundation F2 — ExactValue

Pass P16. Branch `cursor/foundation-f2-exact-value-20261224-74bc` from
`origin/main` `d859855e` (Stage 1 step 11 merge #303). No PR. Do not merge.
Do not edit `docs/plan/STATUS.md` or `VERSION`. Tip `948cf7eb` (parser/field/bus)
plus this gate note.

F1 was not on `main` at start (kernel-honesty branch only). F2 branches from
current `main` as specified.

Sources: ROADMAP Stage 2 F2; rung 9 WP2 typed values; old rung 11 / R12 WP2
fractions and inches; steal-this-matrix Q8; Stage 1 step 9 CommandBus
`args_schema` unit/kind.

## Numeric input paths (start commit)

Grep: `SpinBox`, `.step =`, `to_float`, `float(` in `game/scripts`.

### User-typed number fields (F2 target)

| Path | Widget | Start parser |
|---|---|---|
| Sketch dim blank | `SketchContextChrome._dim_spin` | `SxUi.parsed_spin_value` / `is_valid_float` |
| Hidden `dim_value` | `main.dim_value` | copied from chrome |
| Extrude distance | `_extrude_spin` | `_parse_spin_text` |
| Thin wall | `_thin_spin` | `SxUi.spin_number` |
| Draft angle | `_draft_spin` | `SxUi.spin_number` |
| Offset distance | `SketchOffset._distance_spin` | `SxUi.parsed_spin_value` |
| Pattern angle | `SketchCircularPattern._angle_spin` | `SxUi.parsed_spin_value` |
| Feature properties | `PropertyPanel` float schema | `_parse_spin_text` / `is_valid_float` |
| Print Profile (nozzle, hang, bed, mesh) | `PrintStrip._mini_spin` | SpinBox Range |
| Transform HUD | `transform_hud.gd` | `_apply_typed_spin` / `is_valid_float` |
| Place snap / strip radius / ops panel / hole / sim | various `SxUi.configure_spin` | Range + `parsed_spin_value` |
| CommandBus typed args | `float(args.get(...))` | no parser |

`to_float` sites: `selection_strip.gd` (AF text), `ops_panel.gd` / `document_view.gd` (expr).

`float(` elsewhere is geometry/camera, not typed fields.

### After F2 — switched (9 product paths)

One kernel parser `sx::parse_exact` + `SxExact.parse` + `ExactField`.

1. Sketch dim blank (`sketch_context_chrome.gd`)
2. Hidden `dim_value` (`main_ui_build.gd` `sx_exact_kind`)
3. Thin wall
4. Draft angle
5. Offset distance
6. Pattern angle
7. Print Profile (`print_strip.gd`)
8. Property-panel floats
9. CommandBus length/angle strings (`_coerce_typed_args`)

`SxUi.parsed_spin_value` / `spin_number` also call `ExactField.parse`, so any
field that already used those helpers inherits the parser.

### Not this pass (listed, not switched)

- Transform HUD W/H/D / XYZ (`is_valid_float` then clamp). GUI: typed `12.34`
  stores 12.34; typed `3/8` hits Range min `0.1`.
- Place-snap spin (`viewport_interaction.gd`, step 0.01).
- Strip radius, datum offset, hole/sim spins that never went through
  `parsed_spin_value`.

## Baseline (gates 1–4)

This VM had no OCCT 8.0.1 snapshot; install `~/.local/opt/occt-8.0.1`. A
separate baseline confirm on `d859855e` was not completed before product
edits. Counts below use Stage 1 step 11 / 10K recorded bars, then this
branch’s one clean `confirm_all`.

| Gate | Start (step 11 / 10K) | F2 `build/confirm-f2-final` |
|---|---|---|
| 1 Kernel | **526/0** (12133) + sxvoice 8/0 | **533/0** (12179) + sxvoice 8/0 |
| 2 Godot full | **166/0** (confirm_all tier; older notes 278/0) | **167/0** (`suites: 167 run, 0 failed`) |
| 3 Lint + ratchet | lint_suites **171** this main | **171** ok (80 ci, 87 full, 4 known-red); lint_e2e 0; ratchet **ok** (10) |
| 4 8-walk | **77/44/46/32/36/46/46/48** | same PASS, FAIL 0 |

## Sub-moves

- F2-a parser + Catch2: done (`sxkernel/src/exact_value.cpp`). Commit
  `5a63ecd4`. Glued units (`3/8in`) bind to the whole term: `948cf7eb`.
- F2-b field widget: done (`game/scripts/exact_field.gd`). Groups: dim /
  dim_value, thin+draft, offset+pattern, Profile+property floats.
  `177dc4f8`.
- F2-c CommandBus typed args: done. `9d433171`.
- F2-d drag ruler / extra unit UI: not this pass.
- Reverts: none.

## Gate result (`SX_WALK_JOBS=2`, checkpoint OFF, 1280×800)

`tools/confirm_all.sh` `CONFIRM_EXIT:0` 2026-12-24 01:48:33Z–03:31:00Z.

| Bar | Count |
|---|---|
| Kernel | 533/0 (12179); confirm `kernel.log` also concatenates sxvoice 8/0 |
| Godot | 167/0 (added `exact_value_tests.suite`) |
| Walk 1 | **77** wrench 28/28; t14 **18/22 DIAG** (T=14 vs T=10 handout; same as rung-8) |
| Walk 2 | **44** |
| Walk 3 | **46** checkers 29/29 |
| Walk 4 | **32** final 5/5 |
| Walk 5 | **36** final 10/10 |
| Walk 6 | **46** final 7/7; A12 dims 20/220/90/80 |
| Walk 7 | **46** C pad **1495.6**; ring 275.2; handle 3999.2 |
| Walk 8 | **48** final 10/10 |
| unit_* / registry | all 0 |

### Exactness (Catch2 + `run_exact_value_tests.gd` in confirm godot.log)

| Input | Stored |
|---|---|
| 9.525, 12.34, 1.2, 2.54 | bit-equal to `stod` |
| 3/8 in, 3/8in, 3/8" | 9.525 mm bit-equal `(3/8)*25.4` |
| 1/32 in | 0.79375 mm |
| 1 1/2 in | 38.1 mm |
| 3*nozzle (0.4) | 1.2 |
| jaw_af+clearance (10+0.2) | 10.2 |
| SpinBox step 0.5 + type 12.34 | spin.value 12.34 (not 12.5) |
| "3/", "abc" | error; previous value kept |
| CommandBus `distance: "3/8 in"` | 9.525 |

Walk 1 WALK_LOG: `distance 10=ok typed=10 field=10`; `distance 14=ok typed=14
field=14`; Circle `typed=5` / `typed=22.5`; Polygon AF 20. Fast/slow fps not
re-filmed; same parser is deterministic (bit-equal tests).

### Side-effect snapshots

Walk dumps under `build/confirm-f2-final/walkN/state/`. Intended: typed
plain decimals stay the same doubles; non-float expr kept on constraints
when the field goes through ExactField. Sample vs ledger:

- walk6 A12 labels **20 220 90 10 20 40 20 60 12.5 12.5 80** (80 present).
- walk2 A24 distances **100** and **60**.
- walk1 A13 extrude bbox Z **14.0** vol **63114.3** (typed 14).
- wrench-t14 18/22 DIAG unchanged (T≠10 handout).
- No new leftover rows. HUD W/H/D still `is_valid_float` (not a walk path).

### Critique **9/10** (same build)

Shop-tool / combo stills `docs/loop/rung-07-frames/t0181.jpg` (C + Ø33 hex,
R15) vs walk7 A21/A22: C **1495.6**, ring **275.2**, handle **3999.2**. Walk 1
typed Distance 10→14, Circle 5 / 22.5, AF 20, wrench **28/28**. Walk 6 Dim 80
on closed profile. Godot 167/0.

Off 10: Transform HUD W/H/D is still `is_valid_float` (GUI `3/8` → Range min
0.1). Not a switched F2-b field; walks type decimal tutorial numbers.

## Intended behaviour changes

- Typed `12.34` with Range step 0.5 stores 12.34.
- `3/8 in` / `1/32 in` / `1 1/2 in` store millimetre doubles bit-equal to
  `n * 25.4`.
- `3*nozzle` and `jaw_af+clearance` use document variables; constraint `expr`
  keeps the typed text so regen follows the variable.
- Bad input (`3/`, `abc`) shows an in-place error and keeps the previous value.

## Findings

- F1 not merged; F2 from `main` `d859855e`.
- Cloud snapshot had no `/opt/occt-8.0.1`; local prefix `~/.local/opt/occt-8.0.1`.
- Existing `eval_expression` had no units or mixed numbers; F2 is that parser.
- Godot `real_t` is single at the GDExtension edge; kernel doubles stay in
  `parse_exact` / constraint `expr` / `value64`.
- First Catch2 of `3/8in` parsed as `3/(8 in)`; glue unit at end of term.
- Leftover typed paths: Transform HUD, place-snap, some configure_spin
  sites. Switch them when F7/F11 touch those chrome pieces.
- confirm `kernel` summary line tails sxvoice (8 asserts); real kernel is
  533/12179 earlier in the same log.
- test_lines ratchet: Godot suite lives at `game/run_exact_value_tests.gd`
  (not under `game/tests/`).
