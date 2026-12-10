# Rung 8 failing — confirm-r11 (round 11, FINAL)

Test-and-fix on `cursor/rung-08-20261019` confirm `c76c2518`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-10T12:33:11Z at `build/confirm-r11`. Kernel **497/0** (11479). Lint **266**. Headless **262/1**. Walks 1–8 product at expected totals. wrench-t14 **18/22** stays DIAG (T=14).

Godot-floor (not product fails): r1 A15, r2 A25, r3 A26, r4 A21, r5 A25, r6 A36, r7 A37, r8 A37 — all `suites: 262 run, 1 failed` (`film_spanner`).

## Remaining (3 tries, do not loosen bands)

### In-suite `film_spanner` volume 38977 (1.1 above 38976)

Walk 7 A18/A21/A26/A34/N4 **PASS** on this confirm: west xmin **22.944** ([t0285](rung-07-frames/t0285.jpg) / [t0315](rung-07-frames/t0315.jpg)), n=3 C **1495.7** handle **3998.1** ring **275.2**, neck **42834** **5/5**, Convert+Offset area **1895** Cut Blind 1, A32 R1 n=48, final **38970** **8/8**. Recess A29–A35/L5 **PASS** (not regressed).

In-suite film: after handle trim xmin **22.940** n=3 C **1495.8** handle **3999.9** ring **275.2**. Neck **42851**. R1 n=48 dv **−21**. Then racetrack 40–215 area **1925** (not the Offset wire). 3mf **38977.036** vs band max **38976**. Checker **7/8** twice → film **12/2**.

Same root as A21 extra in r10 is **closed** on the walk (no 1401 island; Mirror no longer clones an on-axis C). Film volume miss is the racetrack recovery still used in `film_spanner` after Convert+Offset now closes (`kOffsetters` elliptical_arc). Do not inset the racetrack. Do not loosen 0.5%. Next: film Convert+Offset first (area ~1895, same as the walk / [t0415](rung-07-frames/t0415.jpg)), racetrack only if that cut fails.

| try | HEAD | A18 west xmin | A26 neck | A34 final | notes |
|---|---|---|---|---|---|
| confirm-r8 | `fed0a886` | west chord | **42370** | **38528** | recess *did* cut |
| confirm-r9 | `b8d12a1a` | **22.944** | **42836** PASS | **42836** FAIL | seated ellipse; racetrack open-shell |
| confirm-r10 | `700cfb69` | **24.009** FAIL | **42393** FAIL | **38551** FAIL | Convert analytic; Cut closed; west drifted |
| walk7-r11c | `60f14706` | **22.944** PASS | **42834** PASS | **38991** FAIL | A32 R1 ids=[] (mid=endpoint) |
| confirm-r11 | `c76c2518` | **22.944** PASS | **42834** PASS | **38970** PASS | R1 n=48; film **38977** |

## Closed this round

- Trim/solver: coincident on a live elliptical_arc remaps Self/Center/minor onto the remaining arc; PointOnEllipse binds ArcOfEllipse. Unit test: handle ends stay at x=22.944 after trim+re-solve.
- Contour: drop T-junction west-cap chord that sat on the ellipse; split elliptical_arc at on-curve line ends; shared-open weld 0.05. Walk A18 xmin **22.944**.
- Mirror: skip Circle/Ellipse/EllipticalArc whose centre already lies on the axis (A17 no longer clones −17° C). A21 extra **1401** island gone.
- `kOffsetters`: sample `elliptical_arc` (spline approx) + test. Walk A29 Offset of Convert’d C-head closes at **1895**.
- Automation edge `mid`: two-point lines use chord centre, not `pts[n/2]` (an endpoint). A32 R1 remaining n=48, walk A34 **38970**.
- Recess chain (r10) not regressed: A29/A30/A35/L5 **PASS**.
- Walks 1–6 and 8 product-green. Walk 7 **46** product (A18/A26/A34/N4 PASS). Kernel **497/0**. Lint **266**.

## Known findings (carried to rung 9)

- **wrench-t14 18/22 DIAG (T=14).** Four checker rows are T=14 vs the 10 mm head. By design on the DIAG part (same as rungs 1–7); not a regression. Full wrench checker stays **28/28**.
- **Hex wires (t0235).** Lesson Power-Trims inside both AF-25 hexes to a 12-point star in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**. Wires differ; solid matches.
- **C-head R1 (t0498).** Lesson fillets the outer C (tangent-propagated Edge\<1\>, Arc Length 139.23) then remaining. Walk/film `fillet_remaining` is box-end 12-point face rims only (n=48, dv≈−21). C-head 10 mm Z-edge pulled xmin (281.09) and leftover UI created `fillet 11 failed`.
- **Hidden Lines Removed (t0321).** Lesson uses HLR after Exit Sketch. W cycle stays Shade / Edges / Wire. Viewing-only; no geometry effect.

## Not this round

wrench-t14 **18/22 DIAG** (T=14). Headless **262/1** (`film_spanner` racetrack 38977) is the merge blocker: film now tries Convert+Offset first. No PR. No second confirm-r11.
