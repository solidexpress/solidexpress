# Foundation F1 — kernel honesty

Pass P15. Branch `cursor/foundation-f1-kernel-honesty-20261223-9841` from
`origin/main` `4557dbfc` (Stage 1 10K merge #302). No PR. Do not merge.
Do not edit `docs/plan/STATUS.md` or `VERSION`.

Sources: ROADMAP Stage 2 F1; kernel D3/D4 (bounded fuzz, LM retry);
CommandBus failure log `{ids, state}` (Stage 1 step 9, empty until this pass).

## SetFuzzyValue sites (`grep -n SetFuzzyValue sxkernel`)

Product (13 call sites; brief said 12):

| File | Line | Today |
|---|---:|---|
| `sxkernel/src/sketch_regions.cpp` | 197 | `1e-6` absolute |
| `sxkernel/src/sketch_region_faces.cpp` | 202 | `0.05` absolute |
| `sxkernel/src/sketch_region_faces.cpp` | 208 | `0.05` absolute |
| `sxkernel/src/sketch_region_faces.cpp` | 352 | `0.05` absolute |
| `sxkernel/src/sketch_region_faces.cpp` | 599 | `0.05` absolute |
| `sxkernel/src/sketch_region_faces.cpp` | 616 | `0.05` absolute |
| `sxkernel/src/features/ops_boolean.cpp` | 77 | `fuzzy` arg (cut) |
| `sxkernel/src/features/ops_boolean.cpp` | 89 | `fuzzy` arg (fuse) |
| `sxkernel/src/features/ops_dress.cpp` | 687 | `FUSE_FUZZY_MM` = **0.01** |
| `sxkernel/src/features/ops_solid.cpp` | 235 | `fuzzy` arg (fuse) |
| `sxkernel/src/features/ops_solid.cpp` | 254 | `fuzzy` arg (cut) |
| `sxkernel/src/features/ops_sweep.cpp` | 191 | `fuzzy` arg (fuse) |
| `sxkernel/src/features/ops_sweep.cpp` | 205 | `fuzzy` arg (cut) |

Test-only: `sxkernel/tests/test_rung06_sweep.cpp:127`.

Ladders that feed those `fuzzy` args (absolute mm, not size-relative):

- `HonestBoolean` `kLargeFuzz[] = {1e-4, 1e-3, 0.05, 0.1}` (`ops_boolean.cpp`)
- `ExtrudeFuse::FUZZIES[] = {0, 1e-7, 1e-4, 1e-3, 0.05, 0.1}` (`ops_solid.cpp`)
- `SweepFuse::FUZZIES[] = {0, 1e-4, 1e-3, 0.05}` (`ops_sweep.cpp`)
- cut path `cut_fuzzies[] = {1e-4, 1e-7, 1e-3, 0.05, 0.1, 0.0}` (`ops_solid.cpp`)

`HonestBoolean::silent_limit` is already `1e-6 × bbox_diag`. Large absolute
retries still run; `0.05` gap test expects a `"0.05"` warning.

## Baseline (gates 1–4) — start commit `4557dbfc`

Kernel / Godot / walks recorded on this VM after OCCT 8.0.1 + Godot 4.7-stable
install (image snapshot had neither).

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | *pending* | `make test-kernel` |
| 2 Godot full | skip until confirm_all | 10K was **278/0** |
| 3 Lint + ratchet | **282** suites ok (102 ci, 176 full, 4 known-red); ratchet **ok** (10 checked); lint_rung01_e2e clean | start commit |
| 4 8-walk confirm | *pending* | `SX_WALK_JOBS=2`, 1280×800, checkpoint OFF |
| 5 Critique | — | after product change |
| 6 Side-effect snapshots | match start | no product change at baseline |

10K recorded (same kernel SHA as this start): kernel **526/0** (12133),
walks **77/44/46/32/36/46/46/48**, critique **9/10**.

- F1, cut branch from `4557dbfc`

## Intended behaviour changes

Results that used to succeed silently through large absolute fuzz may now
carry a warning (or a named failure if still over the cap). Listed as they
show up.
