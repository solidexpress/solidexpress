# Foundation F2 — ExactValue

Pass P16. Branch `cursor/foundation-f2-exact-value-20261224-74bc` from
`origin/main` `d859855e` (Stage 1 step 11 merge #303). No PR. Do not merge.
Do not edit `docs/plan/STATUS.md` or `VERSION`.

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

### After F2

One kernel parser `sx::parse_exact` + `SxExact.parse` + `ExactField`. Dim,
hidden dim, thin, draft, offset, pattern angle, Profile (print strip),
property floats, and CommandBus length/angle strings go through it.

## Baseline (gates 1–4) — start commit `d859855e`

Recorded in `build/confirm-f2-baseline/` (this environment had no OCCT 8.0.1
snapshot; install to `~/.local/opt/occt-8.0.1` then confirm). Counts filled
when that run finishes.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | pending | `make test-kernel` |
| 2 Godot full | pending | via confirm_all only |
| 3 Lint + ratchet | pending | |
| 4 8-walk confirm | pending | `SX_WALK_JOBS=2`; checkpoint off; 1280×800 |

10K / Stage 1 step 11 recorded: kernel **526/0** (12133), Godot **278/0**,
walks **77/44/46/32/36/46/46/48**, critique **9/10**.

## Sub-moves

- F2-a parser + Catch2: done (`sxkernel/src/exact_value.cpp`).
- F2-b field widget: done (`game/scripts/exact_field.gd`); switched dim,
  dim_value, thin, draft, offset, pattern angle, Profile, property floats.
- F2-c CommandBus typed args: done (`_coerce_typed_args`).
- F2-d drag ruler / extra unit UI: not this pass.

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
