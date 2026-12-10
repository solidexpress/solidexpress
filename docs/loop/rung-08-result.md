# Rung 8 result — confirm-r13 (C-pad leak fixed; walk7 A24 view-key 0)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores) at `build/confirm-r13`. Start 2026-12-10T19:06:05Z, end 21:25:53Z. Confirm product `ecaa7960` (isolation `d61e5afa`). No PR. No second confirm.

Walks 1–6 and 8 at expected **row** totals (godot-floor rows PASS: headless **262/0**). Walk 7 **46** rows **FAIL 11** (A9 R15 **PASS r=15.006**; A24 R30 view-key 0 cascade). Headless **262/0**. Convert+Offset film pocket still chips; racetrack fallback in-suite **12/0**.

| Bar | Count |
|---|---|
| Head sha | (this commit) / confirm `ecaa7960` |
| Walk 1 | **77** |
| Walk 2 | **44** |
| Walk 3 | **46** |
| Walk 4 | **32** |
| Walk 5 | **36** |
| Walk 6 | **46**. Sweep **4/4**, final **7/7** |
| Walk 7 | **46** FAIL 11 + runner-gap 1 (34 product PASS). A9 r=**15.006**. A18 trim **(22.94, 10)/(23.93, −10)**. A21 n=3 C **1495.7** handle **3998.2** ring **275.2**. A23 boss **5/5** bbox **281.450×54.590×10**. A24 R30 `No view for key 0` ids=[]. A26 neck 3MF empty. A34 **41674** **5/8**. N4 same. A37 leftover graph errors (godot clause **262/0**) |
| Walk 8 | **48**. pin **3/3**, pipes **5/5**, bolted **7/7**, final **10/10** |
| `check_rung05` | **10/10** (walk 5 final) |
| `check_rung06` | **7/7** (walk 6 final) |
| `check_rung07` | boss **5/5**, final **5/8** |
| `check_rung08` | pin **3/3**, pipes **5/5**, bolted **7/7**, final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **262/0**. In-suite `film_spanner` **12/0** (C-pad n=3, vol **38970.868**) |
| Kernel | **497/0** (11479 assertions) |
| Lint | **266** (e2e clean) |
| Critique | **8/10** |

## Recess / volume (one line)

Film Convert+Offset still chips (`offset_ok=false`, 0-area). Same-sketch racetrack fallback in-suite **12/0** vol **38970.868** in 0.5% (isolated **38965.478**). Walk 7 never reached a closed Offset 1895 (A24 killed the solid). Do not loosen the band.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. confirm-r13 walk 7 A9 3-point R15 landed **r=15.006** ([t0147.jpg](rung-07-frames/t0147.jpg)); A18/A21/A23 match r11. Named tools through boss are the lesson path. Film still does not land the lesson Convert+Offset pocket ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg), [t0430.jpg](rung-07-frames/t0430.jpg)) — racetrack 40–215 is recovery. Caps at 8: A24 R30 view-key 0 cascade (neck/final **5/8**) + film racetrack fallback.

Findings that keep it off 10 (and off 9 on this confirm):

1. **Film Convert+Offset** — Offset of 18 Convert ents is chips, not 1895. Racetrack fallback in-suite **12/0** vol **38970**. Headless **262/0**.
2. **This confirm A24** — Fillet R30 typed with the pointer on the radius-spin arrows; digit 0 became view key 0. Cascade A25–A34/N4. **Not** the confirm-r12 A9 r=12.96 flake (that was leftover Xvfb; this confirm A9 **15.006**).
3. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
4. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining; walk/film remaining is box-end rims.
5. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
