# Rung 8 failing — confirm-r15 (typed R15; pin 90°)

Test-and-fix on `cursor/rung-08-20261019` confirm product `b2cad480`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-11T07:05:19Z at `build/confirm-r15`. Kernel **497/0** (11479). Lint **267**. Headless **263/0**. Walks 1–5 and 8 at expected row totals. Walk 6 **46 FAIL 5**. Walk 7 **46 FAIL 10**. wrench-t14 **18/22** stays DIAG (T=14).

## Closed this round

### Walk 7 A9 types R15 (Andy, Dec 10)

3-point commit opens a driving radius Smart Dim. Typing rebuilds the bulge through the clicked ends (`rebuild_keep_ends`) instead of a click-radius. Confirm A9 **r=15.0** (label `15`). Pre-confirm product runs **c** and **d** were checker **8/8** at r=15.0. Not leftover-Xvfb 12.96 / confirm-r14 14.34.

### Walk 1 A9 construction-line trim

confirm-r14: `Trim failed — the construction li…`. Datum is construction+angle only (not midpoint, not recycled profile Line ids). confirm-r15 A9 **Trimmed open jaw**. Walk 1 **77/77**. wrench **28/28**.

### Source of C-pad sharing (Andy, confirm-r14)

Still in force: session scratch clears on cancel/exit/New/Open; golden tagged `_c_pad_fid`. Isolation `rung08_state_sharing` **61/0**. Details: `docs/loop/rung-08-state-sharing.md`.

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

`check_rung06` revolve **3/3**; sweep **2/4**. `check_rung07` neck **5/5** final **8/8**.

## Remaining (log; do not loosen bands)

### Walk 7 Fix-pin inferred 90° (item 1 leftover)

Typing R15 then `pin_ends` (construction Fix + coincident) inferred **90°**. Confirm labels `['17°', '29.817', '19.9978', '90°', '15']`. Cascade: A18 xmin **23.942**, A21 n=4 C **1552.3** extra **214.1**, A23 bbox **281.714** min **(−25.214)**, A24 R30 over limit, A29 Offset **1895** then bodies=0, no final **8/8**. Pre-confirm **e** was the same 90° / C **1550.6** 7/8. Three product tries (c/d 8/8, e 7/8) then this confirm. Carry pin/90° isolation to **rung 9**.

### Walk 6 A12 80 missing (same 90°) — closed in checkpoint mode

FinishBar Delete and skip-`pin_ends` restored labels `20 220 90 10 20 40 60 12.5 12.5 80`. Profile subsection **PASS**. Origin-line Fix stopped Exit Sketch y=−5.68. A13 revolve **PASS** checker 3/3.

### Walk 6 sweep bbox 300.6 vs 304.1

Independent of A12 80. Sweep solid created (A27). Checker **2/4**: bbox **300.596×220×223.941** want **304.1×220×224**. Handle xmax **188.6** vs ~192. Three related tries (origin pin, clip-rim rebuild, R20–stem coincident) did not grow the handle. Carry to **rung 9**. Do not loosen the band.

### Walk 7 A10 90° if construction CL is not pinned

Try: skip Fix on construction CLs so hex solves are not 20 s/click. A9 still r=15.0; A10 trim then labels **90°** (17° gone). Reverted. Pin-on-CL stays; 90° pin_ends finding unchanged.

### Origin whole-line Fix blocked Horizontal (closed)

`pin_vertex_at_origin` Fix-self froze both ends, so `constrain("horizontal")` on a sloped origin edge failed (isolated `run_ui_tests` 275/6). Now Fix is the origin vertex only. Kernel test `fix start of a line still allows horizontal`. Isolated ui **275/0**.

### Stale selected_contours deleted the body (closed)

`profile_face_selected` returned empty on an OOR index. In-suite film Convert regenerated extrude 2 that way (bodies=0) even with C-pad n=3. Invalid indices are skipped; none valid → all contours. Film-order `*film_*` **9/0**. Isolated film **12/0**.

### FinishBar Esc/Delete matched SketchContextChrome (closed)

Ancestor check included `SketchContextChrome`, so Offset panel Esc never reached `esc_keep_sketch` (rung03 isolated FAIL tool 19) and Delete never hid InferHint (replan20 glyphs). Now only FinishBar chips (ThinFeature / End condition) swallow those keys; leftover Dim/Distance LineEdit still deletes a selection. Isolated glyphs **144/0**, offset **61/0**, sketch_tools FinishBar still no-op.

### Walk 7 sketch subsection hung on arrow-pan (closed)

`--subsections` sketch A11–A16 PASS then A18 `frame_clickable` sent Right into SnapToggle (FOCUS_CLICK) instead of the camera. Source: chrome kept keys; arrow-pan looped 40×. Fix: `frame_clickable` uses `frame_target`; `_cmd_key` calls `return_viewport_keys` for camera nav unless a LineEdit owns focus.

### Walk 6 cut subsection hung on A31

`--subsections` cut loads the checker-red sweep.sxp then drafted Blind Cut 25 / 15°. A30 PASS (Ø30 on top disc). A31 Extrude never returned (Godot 113% CPU, 1.4 GB RSS, 6+ min). Same tessellate-at-print-deflection class as A28 before `mesh_linear=0.25`. Full-chain confirm historically finishes A31; this hang is load-from-golden + remesh of the short-handle sweep. One try; do not re-run 16 min. Cut checker not produced. Carry with the sweep bbox finding.

### Film Convert+Offset never closed

Walk A29 Convert+Offset is the lesson pocket when the walk reaches it (this confirm **1895**). Film Convert of the filleted handle-top still keeps C-jaw crumbs. Offset of that set is 0-area chips (`offset_ok=false`). Racetrack 40–215 fallback isolated **12/0** vol **38954.567**. Do not inset the racetrack. Do not loosen 0.5%. Carry film Convert+Offset closure to **rung 9**.

| try | HEAD | offset_ok | film | vol | notes |
|---|---|---|---|---|---|
| 1–3 | confirm-r12 | false | isolated 12/0 racetrack | 38966.945 | 3 tries exhausted merge-prep |
| 4 | `ecaa7960` | false | **12/0** in-suite | **38970.868** | C-pad n=3; racetrack dv **−1925** |
| 5 | `478bbdc1` | false | **12/0** in-suite | **38961.319** | source teardown |
| 6 | `b2cad480` | false | isolated **12/0** | **38954.567** | typed R15 pin-on-type; confirm A29 **1895** |

## Known findings (carried to rung 9)

- **wrench-t14 18/22 DIAG (T=14).** Four checker rows are T=14 vs the 10 mm head. By design on the DIAG part (same as rungs 1–7); not a regression. Full wrench checker stays **28/28**.
- **Hex wires (t0235).** Lesson Power-Trims inside both AF-25 hexes to a 12-point star in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**. Wires differ; solid matches.
- **C-head R1 (t0498).** Lesson fillets the outer C then remaining. Walk/film `fillet_remaining` is box-end 12-point face rims only.
- **Hidden Lines Removed (t0321).** Lesson uses HLR after Exit Sketch. W cycle stays Shade / Edges / Wire. Viewing-only.
- **Film Offset of Convert’d handle-top.** 0-area chips; racetrack in-band. Walk A29 Offset **1895** when the walk reaches it.
- **Walk 7 typed R15 + Fix-pin 90°.** r=15.0 stuck; C grew. Not leftover-Xvfb.
- **Walk 6 A12 80 / 90°.** Same pin class.

## Not this round

No second confirm. No band move. No racetrack inset. No PR. Headless **263/0**. Walk 7 not product-green on this confirm (90° C). Walk 6 not 46/46 on this confirm (80 dim). Walk 1 **is** 77/77.
