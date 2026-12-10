# Rung 8 failing — confirm-r13 (one-clean after leak fix)

Test-and-fix on `cursor/rung-08-20261019` confirm `ecaa7960` (isolation `d61e5afa` + racetrack `kernel_cut`). Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-10T21:25:53Z at `build/confirm-r13`. Kernel **497/0** (11479). Lint **266**. Headless **262/0**. Walks 1–6 and 8 at expected row totals (no godot-floor). Walk 7 **46 FAIL 11** (A9 R15 **PASS**; A24 R30 view-key 0 cascade). wrench-t14 **18/22** stays DIAG (T=14).

## Closed this round

### In-suite `film_spanner` C-pad n=2 (item 1)

confirm-r12 dummy in-suite: after handle trim **n=2** (C gone), R30 died, vol **26743**, **12/7**. Isolated Xvfb **12/0**. Bisect: leftover Xvfb reuse (`start_suite_xvfb` returned 0 without a pid if `/tmp/.X11-unix/X{n}` existed) plus `cp --reflink=auto` sharing `game/.godot` pages (hexkey→spanner, round 6). Per-suite HOME/runtime folders already existed.

Product/harness:

- Never reuse leftover Xvfb; kill+restart 1600×900 (suites) / 1280×800 (walks).
- Clone `game/` with `--reflink=never`.
- `FilmHarness.boot` → `reset_for_suite` clears C-pad hold / selection / solver.
- `blind_cut` stays in-session when Cut does not land so `kernel_cut` can `finish_extrude`.

confirm-r13 in-suite dummy **12/0** n=3 C **1495.8** handle **3998.2** ring **275.2** vol **38970.868**. Isolated dummy **12/0** vol **38965.478**. hexkey→spanner bisect **2/0**. Headless **262/0**.

### Walk 7 A9 R15 (item 2, same leftover Xvfb)

confirm-r12 A9 r=**12.96** (confirm-r11 r=15). Same leftover-display leak as C-pad n=2, not a walk-7 product edit. confirm-r13 A9 **PASS r=15.006**. A18 xmin **22.94**. A21 n=3 C **1495.7** handle **3998.2** ring **275.2**. A23 boss **5/5** bbox **281.450**.

## Remaining (log; do not loosen bands)

### Film Convert+Offset never closed (isolated 4/4 including this round)

Walk A29 Convert+Offset is the lesson pocket when the walk reaches it with a live C. Film Convert of the filleted handle-top still keeps C-jaw crumbs and duplicate arcs (dump n=18). Offset of that set is 0-area chips (`offset_ok=false`). Racetrack 40–215 fallback isolated **and** in-suite **12/0** vol **38970**. Do not inset the racetrack. Do not loosen 0.5%. Carry Convert+Offset closure to **rung 9**.

| try | HEAD | offset_ok | film | vol | notes |
|---|---|---|---|---|---|
| 1–3 | confirm-r12 | false | isolated 12/0 racetrack | 38966.945 | 3 tries exhausted merge-prep |
| 4 | `ecaa7960` | false | **12/0** in-suite | **38970.868** | C-pad n=3; racetrack dv **−1925** |

### Walk 7 A24 R30 view-key 0 (not A9)

A9 was 15.006 this confirm. A24 `fillet_z_edges` typed R30 with the pointer on the radius-spin arrows: digit **0** became view key 0 (`No view for key 0 — use 1 2 3 4 6 7 8`), ids=[]. Body then reported volume **0**, 3MF “no tessellated triangles”. Cascade A25/A26/L4/A28–A30/A34/A35/L5/N4/A37. Final **41674** **5/8**. One-clean confirm — no restore. Same class as `ui_spin.gd` mid-entry (“10”→“1”). Carry to **rung 9**.

## Known findings (carried to rung 9)

- **wrench-t14 18/22 DIAG (T=14).** Four checker rows are T=14 vs the 10 mm head. By design on the DIAG part (same as rungs 1–7); not a regression. Full wrench checker stays **28/28**.
- **Hex wires (t0235).** Lesson Power-Trims inside both AF-25 hexes to a 12-point star in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**. Wires differ; solid matches.
- **C-head R1 (t0498).** Lesson fillets the outer C then remaining. Walk/film `fillet_remaining` is box-end 12-point face rims only.
- **Hidden Lines Removed (t0321).** Lesson uses HLR after Exit Sketch. W cycle stays Shade / Edges / Wire. Viewing-only.
- **Film Offset of Convert’d handle-top.** 18 ents / 0-area chips; elliptical_arc not an Offset KIND; film prune too weak vs walk chain-breaker prune. Racetrack in-band.
- **Walk A24 R30 view-key 0.** Typing 30 with pointer on spin arrows. A9 was not the cascade this confirm.

## Not this round

No second confirm. No band move. No racetrack inset. No PR. Headless **262/0**. Walk 7 not product-green on this confirm (A24).
