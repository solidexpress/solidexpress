# Rung 8 result — confirm-r9 (round 9)

**Does not pass the bar.** One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores) at `build/confirm-r9`. Start 2026-12-10T02:50:58Z, walks end 04:40:24Z. Confirm product `b8d12a1a`. Later `36178d14` insets the recess racetrack (no second full confirm). No PR. No godot-floor flags (headless **262/0**).

| Bar | Count |
|---|---|
| Head sha | `36178d14` / confirm `b8d12a1a` |
| Walk 1 | **77/77** |
| Walk 2 | **44/44** |
| Walk 3 | **46/46** |
| Walk 4 | **32/32** |
| Walk 5 | **36/36** |
| Walk 6 | **46/46**. Sweep **4/4**, final **7/7** |
| Walk 7 | **40/46**. A18 ellipse west **(22.94, 10)/(23.93, −10)** xmin **22.944**. A21 C **1495.7** ring **275.2**. A23 boss **5/5** bbox **281.450**. A26 neck **42836** (5/5, in 0.5% of 42733). A29 Convert+Offset then racetrack Cut open-shell. A30/A34/A35/L5/N4/A37 |
| Walk 8 | **48/48** |
| `check_rung05` | **10/10** (walk 5 final) |
| `check_rung06` | **7/7** (walk 6 final) |
| `check_rung07` | boss **5/5**, neck **5/5**, final **5/8** (volume / recessBoth / outside) |
| `check_rung08` | final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **262/0**. In-suite `film_spanner` **12/0** n=3 C **1494.6** R30 dv **971** extrude 7. `rung07_boss` neck **42837** |
| Kernel | **484/0** (11375 assertions) |
| Lint | **266** (e2e clean) |
| Critique | **9/10** |

## C-pad / volume (one line)

Walk-7 A18 seats on the 17° ellipse ([t0285](rung-07-frames/t0285.jpg)). A26 neck **42836** (both R30 crotches, dv≈972). A34 stays **42836** — racetrack 40×215 overlapped the new R30 top (open shell 74/6517); film Blind Cut is green.

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools in the video’s order land on this confirm walk: File → New `mmgs`, datum Front, construction CL + 17° ([t0068.jpg](rung-07-frames/t0068.jpg)), 3-click ellipse 55 steep × 50 along 17° ([t0100.jpg](rung-07-frames/t0100.jpg)), Parallel jaw offset 12.50 length 20 ([t0123.jpg](rung-07-frames/t0123.jpg)), Mirror + Symmetric ([t0135.jpg](rung-07-frames/t0135.jpg)), 3-point R15 ([t0147.jpg](rung-07-frames/t0147.jpg)), Power Trim ellipse → C ([t0156.jpg](rung-07-frames/t0156.jpg)), Ø33 + two AF-25 hexes ([t0181.jpg](rung-07-frames/t0181.jpg), [t0192.jpg](rung-07-frames/t0192.jpg), [t0208.jpg](rung-07-frames/t0208.jpg)) nest-punched to A_RING **275.172**, centre 240, handle half-width 10 Horizontal then Mirror, west seat on the remaining elliptical arc ([t0285.jpg](rung-07-frames/t0285.jpg), [t0315.jpg](rung-07-frames/t0315.jpg)), Boss Mid Plane 10 then handle Mid Plane 6 ([t0335.jpg](rung-07-frames/t0335.jpg), [t0347.jpg](rung-07-frames/t0347.jpg)), R30 / R20 necks ([t0366.jpg](rung-07-frames/t0366.jpg), [t0380.jpg](rung-07-frames/t0380.jpg)). Convert/offset recess Cut Blind 1 ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg), [t0430.jpg](rung-07-frames/t0430.jpg)) open-shelled on this walk; in-suite film racetrack Cut is **extrude 7**. R3 / Feature Mirror Front / R1 remaining did not land. FEATURES stop at `sketch 1 … fillet 5, sketch 6, sketch 7`. Bbox **281.450×54.590×10**. Film final **8/8** in 0.5%. Caps at 8 not used: no Box/Hole/polyline-C stand-in.

Findings that keep it off 10:

1. **Recess Cut** — [t0415.jpg](rung-07-frames/t0415.jpg) Cut Blind 1 after Offset 5. Walk racetrack 40–215 sits on the R30 top (both crotches, [t0366.jpg](rung-07-frames/t0366.jpg)); kernel_cut open-shell. A34 **42836** vs 38782. Inset 56–204 landed after this confirm (`36178d14`); no second all-8 pass.
2. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) trimmed 12-point in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**.
3. **Convert of neck fillets** — [t0385.jpg](rung-07-frames/t0385.jpg) Convert on the filleted handle. OCCT stores some edges as in-plane BSplines; film racetrack is recovery when Convert fails.
4. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining. Walk/film `fillet_remaining` is box-end 12-point rims only.
5. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°.
