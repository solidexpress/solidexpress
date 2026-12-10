# Rung 8 result — confirm-r12 (merge-prep, 3 tries exhausted)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores) at `build/confirm-r12`. Start 2026-12-10T14:53:48Z, end 17:40:33Z. Confirm product `dafbd6d9` (film `cd537c7b`). No PR. No second confirm.

Walks 1–6 and 8 at expected **row** totals (godot-floor only). Walk 7 **46** rows but **FAIL 8** (A9 R15 click flake → cascade). Headless still **262/1**. Convert+Offset film pocket did not close in 3 isolated tries.

| Bar | Count |
|---|---|
| Head sha | (this result commit) / confirm `dafbd6d9` |
| Walk 1 | **77** (76 product + A15 godot-floor) |
| Walk 2 | **44** (43 product + A25 godot-floor) |
| Walk 3 | **46** (45 product + A26 godot-floor) |
| Walk 4 | **32** (31 product + A21 godot-floor) |
| Walk 5 | **36** (35 product + A25 godot-floor) |
| Walk 6 | **46** (45 product + A36 godot-floor). Sweep **4/4**, final **7/7** |
| Walk 7 | **46** FAIL 8 + runner-gap 1 (37 product PASS). A9 R15 r=**12.96**. A18 xmin **22.944**. A21 n=3 C **1495.0** handle **3999.8** ring **275.2**. A23 boss **4/5** bbox xmin **−25.214**. A24 R30 `graph_add_fillet failed`. A26 neck **3/5** vol **41858**. A29 Convert+Offset area **1895** Cut Blind 1 **PASS**. A32 n=4. A34 **37994** **6/8**. N4 bbox/vol. A37 floor |
| Walk 8 | **48** (47 product + A37 godot-floor) |
| `check_rung05` | **10/10** (walk 5 final) |
| `check_rung06` | **7/7** (walk 6 final) |
| `check_rung07` | boss **4/5**, neck **3/5**, final **6/8** |
| `check_rung08` | pin **3/3**, pipes **5/5**, bolted **7/7**, final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **262/1**. In-suite `film_spanner` **12/7** (C-pad n=2, C gone, vol **26743**). Isolated Xvfb **12/0** vol **38966.945** |
| Kernel | **497/0** (11479 assertions) |
| Lint | **266** (e2e clean) |
| Critique | **8/10** |

## Recess / volume (one line)

Walk A29 Convert+Offset still closes at **1895** Cut Blind 1 (untouched). Film Convert of the filleted handle-top yields **18** ents (C-jaw crumbs + duplicate arcs); Offset of that set is 0-area chips (`offset_ok=false`). Same-sketch racetrack fallback isolated **12/0** vol **38966.945**. In-suite dummy never reached the pocket (C-pad n=2). Do not loosen the band.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. confirm-r11 walk (`c76c2518`) was **9/10** with A18/A26/A34/N4 PASS and Offset 1895. This confirm’s walk 7 A9 3-point R15 landed **r=12.96** not 15 ([t0147.jpg](rung-07-frames/t0147.jpg)); C opening xmin **−25.214**; R30 missing. Named tools otherwise same as r11. Film still does not land the lesson Convert+Offset pocket ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg), [t0430.jpg](rung-07-frames/t0430.jpg)). Caps at 8: A9 radius miss on this confirm + film racetrack fallback.

Findings that keep it off 10 (and off 9 on this confirm):

1. **Film Convert+Offset** — 3 isolated tries; Offset of 18 Convert ents is chips, not 1895. Racetrack fallback isolated in-band; in-suite C-pad flake **12/7**. Headless **262/1**.
2. **This confirm A9** — 3-point Arc tool armed; bulge click gave r=12.96. Cascade A23–A34/N4. Not a product-path edit (film/docs only vs `c76c2518`).
3. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
4. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining; walk/film remaining is box-end rims.
5. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
