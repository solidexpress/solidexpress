# Rung 8 result — confirm-r11 (round 11, FINAL)

**Product walks at expected totals.** One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores) at `build/confirm-r11`. Start 2026-12-10T10:49:56Z, end 12:33:11Z. Confirm product `c76c2518`. No PR. Godot-floor flags only (headless **262/1** `film_spanner`).

| Bar | Count |
|---|---|
| Head sha | `4a9028a53c12139f5b7326a26c4afbf7ea7b401c` / confirm `c76c2518` |
| Walk 1 | **77** (76 product + A15 godot-floor) |
| Walk 2 | **44** (43 product + A25 godot-floor) |
| Walk 3 | **46** (45 product + A26 godot-floor) |
| Walk 4 | **32** (31 product + A21 godot-floor) |
| Walk 5 | **36** (35 product + A25 godot-floor) |
| Walk 6 | **46** (45 product + A36 godot-floor). Sweep **4/4**, final **7/7** |
| Walk 7 | **46** (45 product + A37 godot-floor). A18 xmin **22.944**. A21 n=3 C **1495.7** handle **3998.1** ring **275.2**. A23 boss **5/5** bbox **281.450**. A26 neck **42834** **5/5**. A29 Convert+Offset area **1895** Cut Blind 1 **PASS**. A32 R1 n=48. A34 **38970** **8/8**. N4 |
| Walk 8 | **48** (47 product + A37 godot-floor) |
| `check_rung05` | **10/10** (walk 5 final) |
| `check_rung06` | **7/7** (walk 6 final) |
| `check_rung07` | boss **5/5**, neck **5/5**, final **8/8** |
| `check_rung08` | pin **3/3**, pipes **5/5**, bolted **7/7**, final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **262/1**. In-suite `film_spanner` **12/2** vol **38977** (1.1 above 38976). Walk floors are this suite |
| Kernel | **497/0** (11479 assertions) |
| Lint | **266** (e2e clean) |
| Critique | **9/10** |

## Recess / volume (one line)

Walk Convert of handle-top is Line/Arc plus leftover elliptical_arc; kOffsetters samples the arc; Offset 5 closes at **1895**; Cut Blind 1; A32 R1 n=48 (chord-centre mid, not endpoint). Final **38970** in 0.5%. In-suite film still draws the 40–215 racetrack (**1925**) and lands **38977** (1 over).

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools in the video’s order land on this confirm walk: File → New `mmgs`, datum Front, construction CL + 17° ([t0068.jpg](rung-07-frames/t0068.jpg)), 3-click ellipse 55 steep × 50 along 17° ([t0100.jpg](rung-07-frames/t0100.jpg)), Parallel jaw offset 12.50 length 20 ([t0123.jpg](rung-07-frames/t0123.jpg)), Mirror + Symmetric ([t0135.jpg](rung-07-frames/t0135.jpg)), 3-point R15 ([t0147.jpg](rung-07-frames/t0147.jpg)), Power Trim ellipse → C ([t0156.jpg](rung-07-frames/t0156.jpg)), Ø33 + two AF-25 hexes ([t0181.jpg](rung-07-frames/t0181.jpg), [t0192.jpg](rung-07-frames/t0192.jpg), [t0208.jpg](rung-07-frames/t0208.jpg)) nest-punched to A_RING **275.2**, centre 240, handle half-width 10 Horizontal then Mirror, west trim on the remaining elliptical arc at **22.94** ([t0285.jpg](rung-07-frames/t0285.jpg), [t0315.jpg](rung-07-frames/t0315.jpg)), Boss Mid Plane 10 then handle Mid Plane 6 ([t0335.jpg](rung-07-frames/t0335.jpg), [t0347.jpg](rung-07-frames/t0347.jpg)), R30 / R20 necks ([t0366.jpg](rung-07-frames/t0366.jpg), [t0380.jpg](rung-07-frames/t0380.jpg)). Convert Entities on the filleted handle-top ([t0385.jpg](rung-07-frames/t0385.jpg)) projects Line/Arc; Offset 5 inward ([t0415.jpg](rung-07-frames/t0415.jpg)) of that wire (area **1895**, [t0430.jpg](rung-07-frames/t0430.jpg)); Cut Blind 1 **extrude 8**, R3 both ends, Feature Mirror Front. Remaining R1 ([t0516.jpg](rung-07-frames/t0516.jpg)) n=48 box-end 12-point rims. FEATURES: `sketch 1 … fillet 5, sketch 6, sketch 7, extrude 8, fillet 9, mirror 10, fillet 11`. Bbox **281.450×54.590×10**. Walk final **8/8** vol **38970**. Caps at 8 not used: no Box/Hole/polyline-C stand-in.

Findings that keep it off 10:

1. **In-suite film racetrack** — walk Offset 5 of the Convert’d outline is the lesson pocket ([t0415.jpg](rung-07-frames/t0415.jpg), 1895). `film_spanner` still draws the 40–215 recovery racetrack, so in-suite 3mf **38977** (1.1 above 38976) and headless **262/1**. Walk A34 is in band.
2. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) trimmed 12-point in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**.
3. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining. Walk/film `fillet_remaining` is box-end 12-point rims only (n=48, dv≈−21).
4. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
