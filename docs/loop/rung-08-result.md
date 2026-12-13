# Rung 8 result — confirm-r20 (fix8q)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r20`. Start 2026-12-13T20:13:14Z, end 2026-12-13T22:31:33Z. Confirm product `87023e3f`. Head after this write is the docs commit. No PR.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all stays full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | confirm product `87023e3f` (`build/confirm-r20`); docs WIP on `cursor/rung-08-20261019` |
| Confirm sha | `87023e3f` (`build/confirm-r20`) |
| Walk 1 | **70** FAIL 6 BLOCKED 1. L8 **PASS** `blank.sxp`. N17 leftover Esc. A4 line-2 miss; A8r Jaw uncommitted; A9 first trim; N21b **2/9**; A15 godot floor. wrench **28/28** blank **5/5** nut **7/7**. Worse than confirm-r19 **75** |
| Walk 2 | **43** FAIL 1 (A25 godot floor only). final **16/16**. Same class as r19 |
| Walk 3 | **45** FAIL 1 (A26 godot floor). N2 **PASS**. final **29/29**. Better than r19 **44** FAIL 2 |
| Walk 4 | **31** FAIL 1 (A21 godot floor). A5 Vertical **PASS** at 1280×800. final **5/5** bbox **7.650×98.417**. Better than r19 **20** FAIL 6 |
| Walk 5 | **27** FAIL 8 + runner-gap 1 (A12 Vertical popup at 1280). final **9/10** boltRing. Worse than r19 **35** FAIL 1 |
| Walk 6 | **32** FAIL 13 BLOCKED 1. A12 **80 PASS** at 1280. A13 open-loop (bodies=0). sweep **2/4** final **2/7**. Better pass than r19 **30**; A13 carried |
| Walk 7 | **42** FAIL 4. A18 Power Trim **PASS** xmin **22.944** C **1495.8**. A21/A22 contours C+ring+strip. boss **5/5**. neck **4/5** vol **42403** vs **42733**. final **7/8** bbox **281.450** vol **38540** vs **38782**. Better than r19 **35** FAIL 10 / C crumb **21.1** / vol **23045** |
| Walk 8 | **47** FAIL 1 (A37 godot floor). pin **3/3** pipes **5/5** bolted **7/7** final **10/10** bbox **322.497**. Same class as r19 |
| `check_rung05` | **9/10** (boltRing after A12 Vertical miss) |
| `check_rung06` | confirm sweep **2/4**, final **2/7** |
| `check_rung07` | boss **5/5** neck **4/5** final **7/8** vol **38540** bbox **281.450** |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** bbox **322.497** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **264/12** (`film_spanner` overflow n=2 4000/275; +11 listed in failing) |
| Kernel | **506/0** (11540) + sxvoice **8/0** |
| Lint | **268** (e2e clean) |
| Critique | **8/10** |

## Recess / volume (one line)

Walk 7 confirm-r20 C pad is **1495.8** (A21 contour 2), recess-both empty at z=±2.5, bbox **281.450**. Volume **38540** is **0.62%** below 38782 (band 0.5% floor 38588). Do not loosen the band. confirm-r19 was crumb **21.1** / vol **23045**; confirm-r18 was **38967** / **8/8**.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516.

Named tools fire: 3-point Arc then typed R15, 17° held (labels `17°` twice + R15, no stray 90°). Power Trim of the C mouth ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)): confirm A18 **PASS** lefts **(22.94, 10.0) / (23.93, −9.99)** xmin **22.944**; A21 C **1495.8** not crumb **21.1**. Solid matches the handle+C+ring envelope ([t0181](rung-07-frames/t0181.jpg) class): bbox **281.450×54.590×10.000**, inside C/handle/ring, recess both empty. Offset pocket volume is **38540** vs **38782** (Convert+Offset chips), so the still does not match mass.

Findings that keep it off 9:

1. **Volume 38540 vs 38782** (0.62%) — same class as film Convert+Offset chips; in-suite `film_spanner` still overflow-split n=2 (**4000.1 / 275.2**). Isolated overflow trim keeps C **1495.8**.
2. **Walk 6 A13 open-loop** at 1280 after A12 **80 PASS** (film `walk6-1280-a12/` t0435 Dim 80). Cascade sweep **2/4**.
3. **Walk 5 A12 Vertical popup** at 1280 (`popup item not found: Vertical`) — new vs r19.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
5. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Closed vs confirm-r19: walk 7 A18 C **1495.8** / bbox **281.45** (not 21.1 / 233.56); walk 4 A5 Vertical + final **5/5** at 1280; walk 6 A12 **80** at 1280 (FinishCommitRow Revolve+Done; film t0474 accidental Revolve closed); walk 3 N2 **PASS**. Walks 2/8 1-fail remain the `--a15` godot floor.

Worse than r19 / not used as stand-ins: walk 1 **70** (A4/A8r/A9/N21b); walk 5 **27**; headless **264/12**; leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
