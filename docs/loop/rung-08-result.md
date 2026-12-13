# Rung 8 result — confirm-r19 (side-effect hunt)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r19`. Start 2026-12-12T21:41:58Z, end 2026-12-13T00:45:44Z. Confirm product `eab5b463`. Head `72bb77b4`. No PR.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row (`tools/state_snapshot`, `docs/loop/side-effects.md`). Confirm_all stays full-chain.

| Bar | Count |
|---|---|
| Head sha | `72bb77b4` / confirm product `eab5b463` |
| Confirm sha | `eab5b463` (`build/confirm-r19`) |
| Walk 1 | **75** FAIL 2. L8 **PASS** `blank.sxp`. N14 **PASS**. N21b **9/9 PASS**. N17 leftover Esc logged. A15 godot floor. wrench **28/28** blank **5/5** nut **7/7** |
| Walk 2 | **43** FAIL 1 (A25 godot floor only). final **16/16**. Not a product regression vs confirm-r18 / main |
| Walk 3 | **44** FAIL 2 (N2 dim-0 + A26 godot floor). N4 Offset 0 **PASS**. final **29/29** |
| Walk 4 | **20** FAIL 6 + blocked/runner-gap (A5 Vertical popup at 1280×800). Isolated 1920×1143 was **31/31** final **5/5**. Confirm final **2/5** |
| Walk 5 | **35** FAIL 1 (A25 godot floor only). final **10/10**. Not a product regression vs confirm-r18 / main |
| Walk 6 | **30** FAIL 12 (A12 camera runner-gap at 1280×800, not the 80-open-loop). Isolated 1920×1143 N1–A15 **19/19** revolve **3/3**. Confirm sweep **2/4** final **2/7** |
| Walk 7 | **35** FAIL 10 (A18 Power Trim ate C; crumb area **21.1** vs **1495**). Confirm-r18 was FAIL 1 floor / final **8/8** — product regression. final **4/8** vol **23045** bbox **233.556** xmin **22.944** |
| Walk 8 | **47** FAIL 1 (A37 godot floor only). pin **3/3** pipes **5/5** bolted **7/7** final **10/10**. Not a product regression vs confirm-r18 / main |
| `check_rung05` | **10/10** |
| `check_rung06` | confirm sweep **2/4**, final **2/7** |
| `check_rung07` | boss **2/5** neck **2/5** final **4/8** vol **23045** bbox **233.556** |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** bbox **322.497** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **264/1** (`film_spanner` in-suite C trim n=2 xmin 22.9; same class as walk 7 A18). Isolated origin_anchor + replan5 closed this HEAD |
| Kernel | **501/0** (11516) |
| Lint | **268** (e2e clean) |
| Critique | **7/10** |

## Recess / volume (one line)

Walk 7 confirm-r19 C pad is a 21.1 mm crumb (A21 contour 3), so recess-both still empty at z=±2.5 but volume **23045** is off-band (want 38782 ± 0.5%). Confirm-r18 was **38967** with C **1495.6**. Do not loosen the band.

## Critique — 7/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools still fire: 3-point Arc then typed R15 ([t0147.jpg](rung-07-frames/t0147.jpg)), 17° held (no stray 90°), A18 xmin **22.944** after handle-trim. Power Trim of the C mouth ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)) on this confirm opened the ellipse (crumb **21.1**, not C **1495**), so the solid is handle+ring only (bbox **233.556**, not **281.450**). Offset pocket and C-head stills do not match.

Findings that keep it off 9:

1. **Walk 7 A18 C-trim** — same class as in-suite `film_spanner` n=2. Confirm-r18 walk 7 final **8/8** C **1495.6**; this confirm **4/8**.
2. **Walk 6 A12 camera** at confirm 1280×800 (`sketch point is not on screen`) vs isolated 1920×1143 revolve **3/3**. The 80-open-loop source is closed in isolation.
3. **Film Convert+Offset** — Offset of Convert ents is chips; in-suite film_spanner red.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
5. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Closed vs confirm-r18: walk 6 isolated 80 keeps R60 closed (trim Vertical + remnant remove); walk 4 isolated **31/31** final **5/5**; walk 1 L8 `blank.sxp`; N14/N21b PASS; origin_anchor DOF 14 + replan5 Ø10 rim (headless 264/3 → 264/1). Walks 2/5/8 1-fail remain the `--a15` godot floor, not product vs main.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
