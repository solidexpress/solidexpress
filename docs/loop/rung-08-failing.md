# Rung 8 failing — confirm-r10 (round 10)

Test-and-fix on `cursor/rung-08-20261019` confirm `700cfb69`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-10T08:33:31Z at `build/confirm-r10`. Headless **262/0**. In-suite film **12/0**. Walks 1–6 and 8 at expected totals. wrench-t14 **18/22** stays DIAG (T=14). No godot-floor flags.

## Remaining (3 tries, do not loosen bands)

### Walk 7 A18 / A26 / A34 / N4 — west seat, then volume band

A18 ellipse west **FAIL**: trim ends **(23.09, 9.98) / (24.01, −10.03)** xmin **24.009** (want ~22.94 at [t0285](rung-07-frames/t0285.jpg) / [t0315](rung-07-frames/t0315.jpg)). A21 still C **1498.5** + extra **1401.7** ring **275.2**. Boss **5/5** vol **41684**.

A26 neck **42393** vs 42733 (band 42519–42947) — **4/5**. Both R30/R20 n=2 applied; smaller neck than confirm-r9 **42836** because the west chord sits ~1 mm east.

A29 Convert+Offset then film racetrack 40–215 Cut Blind 1: **PASS** (no open shell). Convert: 3 lines + 4 arcs. Offset 5. Recovery `Extrude Blind 1.0000 mm` → `extrude 8`. A30 R3 n=2 **PASS**. A35 recessBoth/outside **PASS**. L5 **PASS**. A37 **PASS**.

A34 **38551** vs 38782 (band 38588–38976) — **7/8**, 38 below. Recess dv ≈ 3842 (neck 42393 → 38551) vs film V_RECESS **3791**. N4 same volume on reopen.

| try | HEAD | A18 west xmin | A26 neck | A34 final | notes |
|---|---|---|---|---|---|
| confirm-r8 | `fed0a886` | west chord | **42370** | **38528** | recess *did* cut |
| confirm-r9 | `b8d12a1a` | **22.944** | **42836** PASS | **42836** FAIL | seated ellipse; racetrack open-shell 74/6517 |
| confirm-r10 | `700cfb69` | **24.009** FAIL | **42393** FAIL | **38551** FAIL | Convert analytic; Cut Blind 1 closed; 38 below band |

Film in-suite Blind Cut **extrude 7**, final **38958** in 0.5%. Do not loosen. Do not inset the racetrack. Do not re-tune sliver. Keep the handle re-seat (it did not stick on this walk).

42 PASS / 4 FAIL (A18, A26, A34, N4). Boss **5/5**. Neck **4/5**. Final **7/8**.

### Root cause (dump vs film)

Kernel dump (`test_convert_analytic`): after Z-fillets the handle-top outline is GeomAbs_Line + GeomAbs_Circle; Convert → Arc+Line, 0 splines. Walk Convert on this confirm: `Convert: external arc|line` × 7 (3 lines + 4 arcs) — BSpline-as-Spline is closed.

Offset of leftover **elliptical_arc** (C-head Convert) is still skipped by `kOffsetters` (Line/Circle/Arc only), so the offset wire is not a closed tutorial pocket. Recovery is the same racetrack `film_spanner` uses (40–215×11). ShapeFix/sew before `kernel_cut` plus a closed racetrack tool: no open-shell boolean.

A34 miss is **not** the Cut: it is the A18 west seat (24.01 vs 22.94) feeding a light neck. Re-seating was already tried (confirm-r9). Next: make the west coincident on the live elliptical arc survive solve without a rung-specific walk hack; do not loosen 0.5%.

## Closed this round

- Convert Entities: in-plane BSpline/Bezier fit as Line/Arc before Spline (`kAnalyticFitTol` 0.05 mm). Kernel **488/0**.
- Cut: ShapeFix/sew target+tool; refuse open tool / open result. Open-shell overlapping-fillet kernel test.
- Walk 7 A29 Convert+Offset first; recovery = film 40–215 Cut Blind 1 (not inset 56–204).
- Recess chain: A29/A30/A35/L5/A37 **PASS**. Final checker **7/8** (was 5/8).
- Walks 1 **77/77**, 2 **44/44**, 3 **46/46**, 4 **32/32**, 5 **36/36**, 6 **46/46**, 8 **48/48**. Headless **262/0**. In-suite film **12/0**.

## Not this round

wrench-t14 **18/22 DIAG** (T=14). No PR. No second confirm-r10.
