# Rung 8 failing — confirm-r14 (source teardown)

Test-and-fix on `cursor/rung-08-20261019` confirm product `478bbdc1`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-10T23:42:36Z at `build/confirm-r14`. Kernel **497/0** (11479). Lint **267**. Headless **263/0**. Isolation suite **61/0**. Walks 2–6 and 8 at expected row totals. Walk 1 **77 FAIL 1**. Walk 7 **46 FAIL 8**. wrench-t14 **18/22** stays DIAG (T=14).

## Closed this round

### Source of C-pad sharing (Andy)

Not an in-process hexkey singleton. Each suite is a new Godot process. Shared state was:

- `SketchMode` (one node on `Main`): `_c_head_armed` + `_c_pad_golden` keyed only by entity ids that **reuse** across sketches. `cancel()` / `_end_sketch_session()` left the hold. File→New replaced `SxDocument` and used to leave those fields.
- `ViewportInteraction` / `OpsPanel` / `sweep_boss` / `SxUi` static echo memo.
- Esc on the interaction overlay marked handled after `cancel_stack()`, so `Main._unhandled_input` never cancelled sweep.
- Harness leftovers (Xvfb reuse, `cp --reflink=auto` of `game/.godot`) from confirm-r13 stay as defense in depth.

Fix: `_clear_session_scratch()` on cancel/exit/New/Open; golden tagged `_c_pad_fid`; recapture from live geometry on activate; `reset_document_session` on interaction/ops; `SxUi.reset_input_state`; `cancel_stack` cancels sweep and place. Details: `docs/loop/rung-08-state-sharing.md`.

Isolation: `rung08_state_sharing` **61/0** (enter/Esc each mode, New/Open, reverse + two shuffles). In-suite film_spanner **12/0** n=3 C **1494.5** ring **275.2** vol **38961.319**. Isolated **12/0** vol **38957**.

### Walk 7 A24 view-key 0 (confirm-r13)

Parked pointer over fillet Radius arrows is no longer an arrow commit. confirm-r14 A24 is `graph_add_fillet failed` (runner-gap), not view-key 0. A25 R20 still applied.

## Remaining (log; do not loosen bands)

### Walk 7 A9 R15 r=14.34 (item 2 this confirm)

confirm-r13 A9 **15.006**. confirm-r14 **14.34**. Not leftover Xvfb 12.96. Three-point arc clicked; labels `20.0762` / `19.9956`. Cascade: A18 xmin **23.93**, A23 bbox **281.602** (−25.102), A24 fillet command fail, A34 vol **37705** **6/8**. A21 C **1498.3** ring **275.2** still present. A29 Offset **1895** PASS. Carry R15 click to **rung 9**.

### Film Convert+Offset never closed (isolated 5/5 including this round)

Walk A29 Convert+Offset is the lesson pocket when the walk reaches it (this confirm **1895**). Film Convert of the filleted handle-top still keeps C-jaw crumbs (dump n=18). Offset of that set is 0-area chips. Racetrack 40–215 fallback isolated **and** in-suite **12/0** vol **38961**. Do not inset the racetrack. Do not loosen 0.5%. Carry film Convert+Offset closure to **rung 9**.

| try | HEAD | offset_ok | film | vol | notes |
|---|---|---|---|---|---|
| 1–3 | confirm-r12 | false | isolated 12/0 racetrack | 38966.945 | 3 tries exhausted merge-prep |
| 4 | `ecaa7960` | false | **12/0** in-suite | **38970.868** | C-pad n=3; racetrack dv **−1925** |
| 5 | `478bbdc1` | false | **12/0** in-suite | **38961.319** | source teardown; walk A29 Offset **1895** |

### Walk 1 A9 construction-line trim

`Trim failed — the construction li…` (angle-datum line as cutter). Later rows still built a wrench (**28/28**). One-clean confirm — no restore. Carry to **rung 9**.

## Known findings (carried to rung 9)

- **wrench-t14 18/22 DIAG (T=14).** Four checker rows are T=14 vs the 10 mm head. By design on the DIAG part (same as rungs 1–7); not a regression. Full wrench checker stays **28/28**.
- **Hex wires (t0235).** Lesson Power-Trims inside both AF-25 hexes to a 12-point star in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**. Wires differ; solid matches.
- **C-head R1 (t0498).** Lesson fillets the outer C then remaining. Walk/film `fillet_remaining` is box-end 12-point face rims only.
- **Hidden Lines Removed (t0321).** Lesson uses HLR after Exit Sketch. W cycle stays Shade / Edges / Wire. Viewing-only.
- **Film Offset of Convert’d handle-top.** 18 ents / 0-area chips; elliptical_arc not an Offset KIND; film prune too weak vs walk chain-breaker prune. Racetrack in-band. Walk A29 Offset **1895** when the walk reaches it.
- **Walk 7 A9 R15 r=14.34.** Not leftover Xvfb; not A24 view-key 0.
- **Walk 1 A9 construction-line trim.** Wrench checker **28/28**.

## Not this round

No second confirm. No band move. No racetrack inset. No PR. Headless **263/0**. Walk 7 not product-green on this confirm (A9 r=14.34). Walk 1 not 77/77 on this confirm (A9 trim).
