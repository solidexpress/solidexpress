# Rung 8 failing — confirm-r16 (checkpoint harness; 90° leftover)

Test-and-fix on `cursor/rung-08-20261019` confirm product `c9aa8837`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-12T00:45:20Z at `build/confirm-r16`. Kernel **499/0**. Lint **267**. Headless **263/1** (film_spanner 12/5). Walks **76 FAIL11 / 44 FAIL2 / 46 FAIL2 / 32 FAIL5 / 36 FAIL1 / 38 FAIL1 / 46 FAIL12 / 48 FAIL6**. wrench-t14 **18/22** stays DIAG (T=14).

## Closed this round (confirm-r16)

Zoom-to-target + typed tutorial numbers. `--subsections` independent loads. Origin **vertex** Fix. FinishBar Esc/Delete not SketchContextChrome. Stale contour indices skip. Typed R15 **15.0** on confirm A9 and checkpoint `c_head` **3/3**. Walk 6 profile 80 restored in checkpoint; revolve **3/3**. Isolated film **12/0**; film-order `*film_*` **9/0**. Isolation `rung08_state_sharing` still in force (`docs/loop/rung-08-state-sharing.md`).

### Walk 7 A9 types R15 (Andy, Dec 10)

3-point commit opens a driving radius Smart Dim. Typing rebuilds the bulge through the clicked ends (`rebuild_keep_ends`) instead of a click-radius. Confirm-r16 A9 **r=15.0**. Checkpoint `c_head` **3/3** r=**15.0**. Not leftover-Xvfb 12.96 / confirm-r14 14.34.

### Walk 1 A9 construction-line trim (confirm-r15)

confirm-r14: `Trim failed — the construction li…`. Datum is construction+angle only. confirm-r15 A9 **Trimmed open jaw**. confirm-r16 walk 1 **76 FAIL 11** — carry; do not treat as the A9 trim reopen without a dedicated isolate.

### Origin whole-line Fix blocked Horizontal (closed)

`pin_vertex_at_origin` Fix-self froze both ends, so `constrain("horizontal")` on a sloped origin edge failed (isolated `run_ui_tests` 275/6). Now Fix is the origin vertex only. Kernel test `fix start of a line still allows horizontal`. Isolated ui **275/0**.

### Stale selected_contours deleted the body (closed)

`profile_face_selected` returned empty on an OOR index. In-suite film Convert regenerated extrude 2 that way (bodies=0) even with C-pad n=3. Invalid indices are skipped; none valid → all contours. Film-order `*film_*` **9/0**. Isolated film **12/0**.

### FinishBar Esc/Delete matched SketchContextChrome (closed)

Ancestor check included `SketchContextChrome`, so Offset panel Esc never reached `esc_keep_sketch` (rung03 isolated FAIL tool 19) and Delete never hid InferHint (replan20 glyphs). Now only FinishBar chips (ThinFeature / End condition) swallow those keys; leftover Dim/Distance LineEdit still deletes a selection. Isolated glyphs **144/0**, offset **61/0**.

### Walk 7 sketch subsection hung on arrow-pan (closed)

`--subsections` sketch A11–A16 PASS then A18 `frame_clickable` sent Right into SnapToggle (FOCUS_CLICK) instead of the camera. Source: chrome kept keys; arrow-pan looped 40×. Fix: `frame_clickable` uses `frame_target`; `_cmd_key` calls `return_viewport_keys` for camera nav unless a LineEdit owns focus.

### Walk 6 A12 80 missing — closed in checkpoint mode

FinishBar Delete and skip-`pin_ends` restored labels `20 220 90 10 20 40 60 12.5 12.5 80`. Profile subsection **PASS**. Origin-line Fix stopped Exit Sketch y=−5.68. A13 revolve **PASS** checker 3/3.

## Checkpoint mode (walks 6–7 independent)

| Section | Result |
|---|---|
| r6 profile | **PASS** (A12 80 restored) |
| r6 revolve | **PASS** checker **3/3** |
| r6 path | **PASS** |
| r6 sweep | **FAIL** bbox **300.6** vs 304.1 (2/4) — logged |
| r6 cut | hung A31 tessellate on red sweep golden — logged |
| r7 c_head | **PASS** A9 r=**15.0** in **3/3** runs (no pin_ends 90°) |
| r7 sketch | rows **PASS** A18 xmin **22.944** |
| r7 neck | **PASS** checker **5/5** |
| r7 dress | **PASS** checker **8/8** vol **38963**; Convert+Offset racetrack recovery |

`check_rung06` revolve **3/3**; sweep **2/4**. `check_rung07` neck **5/5** final **8/8** in checkpoint. Full-chain confirm-r16: r6 revolve **3/3** sweep **2/4** final missing; r7 final missing.

## Remaining (log; do not loosen bands)

### Walk 7 Fix-pin inferred 90° (item 1 leftover)

Typing R15 then `pin_ends` (construction Fix + coincident) inferred **90°**. Skip-`pin_ends` after type still leaves A11 labels `90°` on the full chain (confirm-r16 A9 r=**15.0** then A11 `90°`; A21 C **7260.5**). Cascade: no A29 Offset, no final **8/8**. Checkpoint `c_head`/`sketch` stay independent-green. Carry pin/90° isolation to **rung 9**.

### Walk 6 sweep bbox 300.6 vs 304.1

Independent of A12 80. Sweep solid created (A27). Checker **2/4**: bbox **300.596×220×223.941** want **304.1×220×224**. Handle xmax **188.6** vs ~192. Three related tries (origin pin, clip-rim rebuild, R20–stem coincident) did not grow the handle. confirm-r16 A28 **2/4**, A31 runner-gap (connection lost). Carry to **rung 9**. Do not loosen the band.

### Walk 6 cut subsection hung on A31

`--subsections` cut loads the checker-red sweep.sxp then drafted Blind Cut 25 / 15°. A30 PASS (Ø30 on top disc). A31 Extrude never returned (Godot 113% CPU, 1.4 GB RSS, 6+ min). Same tessellate-at-print-deflection class as A28 before `mesh_linear=0.25`. Full-chain confirm-r16 also lost A31 (connection). One try; do not re-run 16 min. Cut checker not produced. Carry with the sweep bbox finding.

### Film Convert+Offset never closed

Walk A29 Convert+Offset is the lesson pocket when the walk reaches it. Film Convert of the filleted handle-top still keeps C-jaw crumbs. Offset of that set is 0-area chips (`offset_ok=false`). Racetrack 40–215 fallback isolated **12/0** vol **38958**. Confirm-r16 in-suite film **12/5** racetrack Cut **dv=0**. Do not inset the racetrack. Do not loosen 0.5%. Carry film Convert+Offset closure to **rung 9**.

| try | HEAD | offset_ok | film | vol | notes |
|---|---|---|---|---|---|
| 1–3 | confirm-r12 | false | isolated 12/0 racetrack | 38966.945 | 3 tries exhausted merge-prep |
| 4 | `ecaa7960` | false | **12/0** in-suite | **38970.868** | C-pad n=3; racetrack dv **−1925** |
| 5 | `478bbdc1` | false | **12/0** in-suite | **38961.319** | source teardown |
| 6 | `b2cad480` | false | isolated **12/0** | **38954.567** | typed R15 pin-on-type; confirm A29 **1895** |
| 7 | `c9aa8837` | false | isolated **12/0**; confirm in-suite **12/5** | **38958** | racetrack dv=0 in-suite |

### Walk 1 FAIL 11 vs confirm-r15 77/77

confirm-r16 walk 1 **76 FAIL 11** (A4/A5/L8/N17/N21/N26/N24 + A15 godot floor). Checkpoint `--subsections` this turn:

- **A4 PASS** — FinishBar Delete no longer swallows a selected shaft.
- **A5 PASS** — `export_body` now emits `Exported 3MF` and the walk refreshes status. Checker blank **5/5**.
- **L8** (3 tries) — Save As types `untitled.sxpblank.sxp`. Name field is not selected when typing; Ctrl+A is not part of the row. Logged.
- **N17** (3 tries) — third Esc after HudView hide does not emit `Selection cleared` (`cancel_stack` same-frame menu skip / ViewsDrop). Logged.
- **jaw PASS** independent (dims 20 / 45°). Golden frozen.
- **cut** expect bodies=1 PASS; N21/N26/N24b were empty-frame (zoom to 300,80 parked the jaw under the rail). Product now skips zoom-to-target unless the UV is on geometry. Re-run cut before carrying.
- slot/fillets/finish missing goldens until cut rows green.

Do not loosen. Carry L8/N17. N21/N26/N24b retry once after empty-frame skip.

### Walk 8 final 6/10 vs confirm-r15 48/48 10/10

confirm-r16 pin **3/3** pipes **5/5** bolted **7/7** final **6/10**. A29–A31 assembly bbox + A37 godot floor. Carry. Do not loosen.

## Known findings (carried to rung 9)

- **wrench-t14 18/22 DIAG (T=14).** Four checker rows are T=14 vs the 10 mm head. By design on the DIAG part (same as rungs 1–7); not a regression. Full wrench checker stays **28/28**.
- **Hex wires (t0235).** Lesson Power-Trims inside both AF-25 hexes to a 12-point star in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**. Wires differ; solid matches.
- **C-head R1 (t0498).** Lesson fillets the outer C then remaining. Walk/film `fillet_remaining` is box-end 12-point face rims only.
- **Hidden Lines Removed (t0321).** Lesson uses HLR after Exit Sketch. W cycle stays Shade / Edges / Wire. Viewing-only.
- **Film Offset of Convert’d handle-top.** 0-area chips; racetrack in-band isolated. Confirm in-suite **12/5** dv=0.
- **Walk 7 typed R15 + Fix-pin 90°.** Checkpoint r=15.0 3/3; full-chain A11 **90°** C **7260**. Not leftover-Xvfb.
- **Walk 6 sweep bbox 300.6.** Independent. Do not loosen.
- **Walk 1 FAIL 11 / walk 8 final 6/10.** Full-chain regressions vs confirm-r15. Logged.

## Not this round

No second confirm. No band move. No racetrack inset. No PR. Headless **263/1**. Walk 7 not product-green on this confirm (90° C). Walk 6 not 46/46 on this confirm (sweep/cut). Walk 1 not 77/77 on this confirm.
