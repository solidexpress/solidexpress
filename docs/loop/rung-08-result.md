# Rung 8 result — confirm-r10 (round 10)

**Does not pass the bar.** One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores) at `build/confirm-r10`. Start 2026-12-10T06:46:51Z, end 08:33:31Z. Confirm product `700cfb69`. No PR. No godot-floor flags (headless **262/0**).

| Bar | Count |
|---|---|
| Head sha | `e4960b60` / confirm `700cfb69` |
| Walk 1 | **77/77** |
| Walk 2 | **44/44** |
| Walk 3 | **46/46** |
| Walk 4 | **32/32** |
| Walk 5 | **36/36** |
| Walk 6 | **46/46**. Sweep **4/4**, final **7/7** |
| Walk 7 | **42/46**. A18 ellipse west xmin **24.009** (ends 23.09/+ 24.01/−). A21 C **1498.5** + extra **1401.7** ring **275.2**. A23 boss **5/5** bbox **281.345**. A26 neck **42393** (4/5). A29 Convert arcs+lines, Offset 5, film racetrack Cut Blind 1 **PASS**. A30 R3 **PASS**. A35 recessBoth **PASS**. L5 `extrude 8` **PASS**. A34 **38551** (7/8). N4 |
| Walk 8 | **48/48** |
| `check_rung05` | **10/10** (walk 5 final) |
| `check_rung06` | **7/7** (walk 6 final) |
| `check_rung07` | boss **5/5**, neck **4/5** (volume), final **7/8** (volume) |
| `check_rung08` | pin **3/3**, pipes **5/5**, bolted **7/7**, final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **262/0**. In-suite `film_spanner` **12/0** features sketch1…fillet10 (`extrude 7`) `check_rung07` **8/8** vol **38958** |
| Kernel | **488/0** (11421 assertions) |
| Lint | **266** (e2e clean) |
| Critique | **9/10** |

## Recess / volume (one line)

Convert of handle-top now emits Line/Arc (not BSpline); Offset 5 lands. Walk then uses the film racetrack 40–215 Cut Blind 1 (same as `film_spanner`) — no open shell. A34 **38551** is 38 below the 0.5% band because A18 west sits at **24.01** (not 22.94), so neck is **42393** not 42836.

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools in the video’s order land on this confirm walk: File → New `mmgs`, datum Front, construction CL + 17° ([t0068.jpg](rung-07-frames/t0068.jpg)), 3-click ellipse 55 steep × 50 along 17° ([t0100.jpg](rung-07-frames/t0100.jpg)), Parallel jaw offset 12.50 length 20 ([t0123.jpg](rung-07-frames/t0123.jpg)), Mirror + Symmetric ([t0135.jpg](rung-07-frames/t0135.jpg)), 3-point R15 ([t0147.jpg](rung-07-frames/t0147.jpg)), Power Trim ellipse → C ([t0156.jpg](rung-07-frames/t0156.jpg)), Ø33 + two AF-25 hexes ([t0181.jpg](rung-07-frames/t0181.jpg), [t0192.jpg](rung-07-frames/t0192.jpg), [t0208.jpg](rung-07-frames/t0208.jpg)) nest-punched to A_RING **275.2**, centre 240, handle half-width 10 Horizontal then Mirror, west trim at the remaining elliptical arc ([t0285.jpg](rung-07-frames/t0285.jpg), [t0315.jpg](rung-07-frames/t0315.jpg)), Boss Mid Plane 10 then handle Mid Plane 6 ([t0335.jpg](rung-07-frames/t0335.jpg), [t0347.jpg](rung-07-frames/t0347.jpg)), R30 / R20 necks ([t0366.jpg](rung-07-frames/t0366.jpg), [t0380.jpg](rung-07-frames/t0380.jpg)). Convert Entities on the filleted handle-top ([t0385.jpg](rung-07-frames/t0385.jpg)) now projects Line/Arc; Offset 5 inward ([t0415.jpg](rung-07-frames/t0415.jpg)); Cut Blind 1 ([t0430.jpg](rung-07-frames/t0430.jpg)) is the film racetrack 40–215 (recovery, same as in-suite `film_spanner`) — **extrude 8**, R3 both ends, Feature Mirror Front. Remaining R1 ([t0498.jpg](rung-07-frames/t0498.jpg)) n=0. FEATURES: `sketch 1 … fillet 5, sketch 6, sketch 7, extrude 8, fillet 9, mirror 10`. Bbox **281.345×54.601×10**. Film final **8/8** in 0.5%. Caps at 8 not used: no Box/Hole/polyline-C stand-in.

Findings that keep it off 10:

1. **West seat** — [t0285.jpg](rung-07-frames/t0285.jpg) handle meets the C at ~22.94. This walk’s trim ends are **(23.09, 10) / (24.01, −10)** xmin **24.009**, so A26 neck **42393** vs 42733 and A34 **38551** vs 38782 (38 below the band). Recess itself is in-band relative to that neck.
2. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) trimmed 12-point in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**.
3. **Convert then racetrack** — [t0385.jpg](rung-07-frames/t0385.jpg) Convert is analytic (3 lines + 4 arcs) and Offset 5 runs; the Cut that lands is still the film racetrack, not the offset wire (sketch 6 leftover + sketch 7).
4. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining. Walk/film `fillet_remaining` is box-end 12-point rims only (n=0 here).
5. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°.
