# Rung 8 result — confirm-r15 (typed R15; pin 90° grew C)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores) at `build/confirm-r15`. Start 2026-12-11T04:53:11Z, end 07:05:19Z. Confirm product `b2cad480`. No PR. No second confirm.

Andy chose typed 3-point radius (Dec 10). Product: driving Smart Dim on 3-point commit; typing rebuilds the bulge through the clicked ends (`SketchTangentArc.rebuild_keep_ends`) then Fix-pins those ends. Walk 7 A9 is **r=15.0** (Dimension updated / label `15`) — not click 12.96 / 14.34 / 15.006. The Fix-pin pair inferred **90°** and stretched the C (confirm C **1552.3**, xmin **−25.214**). Walk 1 A9 trim is **Trimmed open jaw** (77/77). Convert+Offset film pocket still chips; racetrack fallback in-suite **12/0**.

Walks 1–5 and 8 at expected **row** totals. Walk 6 **46 FAIL 5** (A12 missing 80, 90° present). Walk 7 **46 FAIL 10** (A9 r=**15.0**; A18 xmin **23.942**; A21 n=4 C **1552.3** ring **275.2**; A23 bbox **281.714**; A29 Offset **1895**; A37 godot **263/0**). Headless **263/0**. wrench-t14 **18/22 DIAG**.

| Bar | Count |
|---|---|
| Head sha | `23ebb4da` / confirm product `b2cad480` |
| Confirm sha | `b2cad480` (`build/confirm-r15`) |
| Walk 1 | **77**. wrench **28/28**. A9 **Trimmed open jaw** |
| Walk 2 | **44** |
| Walk 3 | **46** |
| Walk 4 | **32** |
| Walk 5 | **36**. final **10/10** |
| Walk 6 | **46** FAIL 5. A12 80 missing (90°). Sweep bbox **302.090**. final **5/7** |
| Walk 7 | **46** FAIL 10 + BLOCKED 4 (32 product PASS). A9 r=**15.0** labels `90°`. A18 xmin **23.942**. A21 C **1552.3** handle **3785.7** ring **275.2** extra **214.1**. A23 bbox **281.714** min **(−25.214)**. A29 Offset **1895**. A37 godot **263/0**. final checker missing |
| Walk 8 | **48**. final **10/10** |
| `check_rung05` | **10/10** (walk 5 final) |
| `check_rung06` | **5/7** (walk 6 final) |
| `check_rung07` | boss **3/5**, final missing |
| `check_rung08` | final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **263/0**. Isolated `film_spanner` **12/0** (C-pad n=3, vol **38954.567**) |
| Kernel | **497/0** (11479 assertions) |
| Lint | **267** (e2e clean) |
| Critique | **8/10** |

Walk 7 pre-confirm product runs (no `--a15`, A37 blocked): **c** 45/8/8 r=15.0 C **1495.6**; **d** 45/8/8 r=15.0 C **1495.6**; **e** 39 FAIL C **1550.6** 7/8. Not 3×46.

## Recess / volume (one line)

Film Convert+Offset still chips (`offset_ok=false`). Same-sketch racetrack fallback isolated **12/0** vol **38954.567** in 0.5% (dv **−1925**). Walk 7 A29 Offset **1895** landed; bbox/volume off from 90°-grown C. Do not loosen the band.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools: 3-point Arc then typed R15 ([t0147.jpg](rung-07-frames/t0147.jpg)), Power Trim C, Offset pocket **1895** ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)). Confirm A9 **r=15.0** is the tutorial value, but Fix-pin ends inferred 90° so C xmin **−25.214** and an extra 214 mm² island (n=4). Film still uses racetrack 40–215, not Convert+Offset. Caps at 8.

Findings that keep it off 10 (and off 9 on this confirm):

1. **Walk 7 pin 90°** — typed R15 stuck; 90° grew C **1552.3**, A23 bbox **281.714**, no final **8/8**.
2. **Walk 6 A12** — typed 3-point pin inferred 90°, 80 dim missing, sweep **5/7**.
3. **Film Convert+Offset** — Offset of Convert ents is chips; racetrack fallback **12/0** vol **38954**. Walk A29 Offset **1895** is the lesson pocket when the walk reaches it.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
5. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining; walk/film remaining is box-end rims.
6. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Closed vs confirm-r14: Walk 1 A9 construction-line trim; Walk 7 A9 r=14.34 (now types 15).

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
