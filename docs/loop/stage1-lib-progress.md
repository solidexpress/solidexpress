# Stage 1 library progress

Step 1 of 11: metrics script + ratchets. No product code change. Branch
`cursor/stage1-step01-metrics-20261218` from `origin/main` `3778b1fd`
(post-rung-8 cleanup #288; rung 8 merge `2ce9118c`). Reference measurements
in the brief were on `9427daaa`; this file re-measures the start commit.

## Stage 1 baseline

Start commit: `3778b1fd`.

| File | Lines (`wc -l`) | `func ` count |
|---|---:|---:|
| `game/scripts/sketch_mode.gd` | 13179 | 546 |
| `game/scripts/viewport_interaction.gd` | 8492 | 384 |
| `game/scripts/main.gd` | 5384 | 263 |

`python3 tools/metrics.py --repo .` on that tree: largest_gd 13179; files
over 4000: 3; tutorial hits 931 (jaw 402, walk 179, c_pad 146, neck 77,
golden 36, wrench 31, rung 25, spanner 19, candlestick 9, hexkey 7);
allowed 58 (`jaw_af`, `walkthrough`); test lines 107025 (1.95× product
GDScript 54828); replan suites 124; failure_shot_bytes 0; tracked film 0.

### Step 1 baseline (gates 1–4)

Gates started on the start commit before product edits. OCCT 8.0.1 was not
in this VM snapshot; compile in flight before `make test-kernel`.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **516/0** + sxvoice **8/0** (`kernel.rc=0`) | confirm-stage1-s1 |
| 2 Godot full | in flight (~22 logs; jobs=1) | expect **269** run (93 ci + 176 full; +1 vs rung 8 `268` because post-rung-8 `film_pipeline`); no new red |
| 3 Lint + ratchet | lint_suites **273** ok (93 ci, 176 full, 4 known-red); e2e clean; ratchet **ok** (10 checked) | `make check-metrics` |
| 4 8-walk confirm | pending | `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh`; want 77/44/46/32/36/46/46/48 |
| 5 Critique | pending | pass ≥ 9; no product change so expect 9/10 |
| 6 Side-effect snapshots | pending | no move; diffs must match start |

Rung 8 merge class (confirm-r33 on `a6bb822a`): kernel **516/0** + sxvoice
**8/0**, Godot **268/0**, lint **272**, walks **77/44/46/32/36/46/46/48**,
critique **9/10**.

## Step log

- step 1, cut branch from `3778b1fd`, line counts 13179/8492/5384 funcs 546/384/263
- step 1, metrics.py + ratchet JSON, `--check` prints `ratchets ok (10 checked)`
- step 1, self-test: copy JSON, `largest_gd_lines` −1, `--check` exits 1 `RATCHET FAIL largest_gd_lines: 13178 -> 13179` (not committed)
- step 1, Makefile `check-metrics` + Linux kernel job lint then check-metrics
- step 1, lint_suites **273** ok, e2e clean, `ratchets ok (10 checked)` `42095ce0`
- step 1, confirm kernel **516/0** + sxvoice **8/0**, lint **273**, units 0. Godot ~22/269 jobs=1, now `film_spanner` (~12 min). `549cffbe`

## Findings

None yet.

## Structural debt

None yet (no sub-move reverted).

## Metrics.py report (start commit `3778b1fd`)

# SolidExpress metrics — working tree (HEAD 3778b1fd) (3778b1fd)

## (a) Product script sizes vs targets

- GDScript product files: 78, 54828 lines. C++ product files: 94, 29359 lines.
- Line target: no product script >= 4000 lines; new Stage 1 files < 1500.
- Files at or over 4000 lines: 3 (sketch_mode.gd, viewport_interaction.gd, main.gd)

| File | Lines | Bytes | Functions | Target | Status |
|---|---:|---:|---:|---:|---|
| game/scripts/sketch_mode.gd | 13179 | 444 KB | 546 | 4000 | OVER (+9179) |
| game/scripts/viewport_interaction.gd | 8492 | 298 KB | 384 | 3000 | OVER (+5492) |
| game/scripts/main.gd | 5384 | 186 KB | 263 | 2000 | OVER (+3384) |
| game/scripts/automation_bridge.gd | 3405 | 109 KB | 177 | 4000 | ok |
| game/scripts/ops_panel.gd | 3176 | 111 KB | 149 | 4000 | ok |
| game/scripts/document_view.gd | 3111 | 101 KB | 170 | 4000 | ok |
| sxcore/src/sx_document.cpp | 2949 | 122 KB | 219 | 4000 | ok |
| sxkernel/src/sketch.cpp | 2826 | 111 KB | 101 | 4000 | ok |
| game/scripts/sketch_context_chrome.gd | 2512 | 84 KB | 139 | 4000 | ok |
| game/scripts/orbit_camera.gd | 1736 | 62 KB | 77 | 4000 | ok |
| sxkernel/src/sketch_tools.cpp | 1554 | 63 KB | 60 | 4000 | ok |
| sxkernel/src/features/ops_dress.cpp | 1363 | 59 KB | 34 | 4000 | ok |
| sxkernel/src/features.cpp | 1352 | 54 KB | 56 | 4000 | ok |
| game/scripts/ui_spin.gd | 836 | 28 KB | 59 | 4000 | ok |
| game/scripts/property_panel.gd | 823 | 29 KB | 42 | 4000 | ok |

## (b) Function counts (GDScript product files with the most functions)

| File | Functions | Lines/function |
|---|---:|---:|
| game/scripts/sketch_mode.gd | 546 | 24.1 |
| game/scripts/viewport_interaction.gd | 384 | 22.1 |
| game/scripts/main.gd | 263 | 20.5 |
| game/scripts/automation_bridge.gd | 177 | 19.2 |
| game/scripts/document_view.gd | 170 | 18.3 |
| game/scripts/ops_panel.gd | 149 | 21.3 |
| game/scripts/sketch_context_chrome.gd | 139 | 18.1 |
| game/scripts/orbit_camera.gd | 77 | 22.5 |
| game/scripts/ui_spin.gd | 59 | 14.2 |
| game/scripts/property_panel.gd | 42 | 19.6 |
| game/scripts/timeline_panel.gd | 37 | 22.0 |
| game/scripts/panel_layout.gd | 30 | 15.8 |
| game/scripts/state_snapshot.gd | 30 | 15.4 |
| game/scripts/measure_overlay.gd | 29 | 17.3 |
| game/scripts/assembly_panel.gd | 27 | 18.5 |

## (c) Tutorial-specific words in product code

- Total hits outside the allow-list: **931**. Allowed (inside jaw_af, walkthrough): 58.
- By word: jaw 402, walk 179, c_pad 146, neck 77, golden 36, wrench 31, rung 25, spanner 19, candlestick 9, hexkey 7

| File | Hits | Words |
|---|---:|---|
| game/scripts/sketch_mode.gd | 568 | jaw 316, c_pad 128, walk 46, golden 34, wrench 13, spanner 12, rung 11, hexkey 3, candlestick 3, neck 2 |
| sxkernel/src/features/ops_dress.cpp | 79 | neck 67, walk 11, rung 1 |
| game/scripts/viewport_interaction.gd | 57 | jaw 28, walk 23, wrench 4, rung 2 |
| game/scripts/main.gd | 48 | jaw 24, walk 14, wrench 5, c_pad 1, rung 1, spanner 1, hexkey 1, candlestick 1 |
| game/scripts/automation_bridge.gd | 45 | walk 26, jaw 11, c_pad 3, spanner 1, wrench 1, hexkey 1, candlestick 1, golden 1 |
| sxkernel/src/sketch.cpp | 16 | c_pad 10, walk 4, spanner 2 |
| game/scripts/orbit_camera.gd | 13 | walk 11, jaw 1, hexkey 1 |
| game/scripts/ops_panel.gd | 10 | neck 8, walk 1, wrench 1 |
| game/scripts/sketch_context_chrome.gd | 10 | walk 6, wrench 3, jaw 1 |
| game/scripts/sketch_tangent_arc.gd | 9 | walk 8, wrench 1 |
| sxkernel/src/sketch_tools.cpp | 8 | walk 4, c_pad 2, jaw 1, spanner 1 |
| game/scripts/variables_panel.gd | 7 | jaw 7 |
| game/scripts/panel_layout.gd | 5 | walk 5 |
| game/scripts/sketch_vertical.gd | 5 | walk 4, rung 1 |
| game/scripts/state_snapshot.gd | 5 | jaw 2, walk 2, golden 1 |

## (d) Repo and asset size

| Measure | Value |
|---|---|
| Tracked files / bytes | 3128 / 153.2 MB |
| Tracked image files | 776 (46.6 MB) |
| Tracked film files | 0 (0 KB) |
| Tracked model files | 21 (4224 KB) |
| Tracked other files | 2331 (102.5 MB) |
| Failure-shot images in git (docs/loop/failure-shots/) | 0 (0 KB) |
| .git folder | 566.2 MB |
| Godot test scripts / lines (game/tests/**, incl. lib/) | 385 / 107025 (product GDScript 54828 lines; ratio 1.95) |
| Top-level game/tests/run_*.gd suites | 275 |
| run_rung01_replan*.gd suites | 124 |
| Walk Python files / lines | 87 / 17449 |

## Ratchet values (may only go down)

```json
{
 "largest_gd_lines": 13179,
 "files_over_target": 3,
 "tutorial_hits_total": 931,
 "test_lines": 107025,
 "replan_suites": 124,
 "failure_shot_bytes": 0,
 "tracked_film_bytes": 0,
 "lines:game/scripts/sketch_mode.gd": 13179,
 "lines:game/scripts/viewport_interaction.gd": 8492,
 "lines:game/scripts/main.gd": 5384
}
```
