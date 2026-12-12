# Rung 8 result — confirm-r18 (side-effect hunt)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r18`. Start 2026-12-12T15:45:32Z, end 2026-12-12T17:57:02Z. Confirm product `e2cc0f3a`. Head after hunt WIP `fb2872bf`. No PR.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row (`tools/state_snapshot`, `docs/loop/side-effects.md`). Confirm_all stays full-chain.

| Bar | Count |
|---|---|
| Head sha | `fb2872bf` / confirm product `e2cc0f3a` |
| Confirm sha | `e2cc0f3a` (`build/confirm-r18`) |
| Walk 1 | **76** FAIL 4 + runner-gap 1. wrench **28/28**. L8/N17/N14 logged. A15 godot floor |
| Walk 2 | **44** FAIL 1 (A25 godot floor only). final **16/16** |
| Walk 3 | **46** FAIL 2 (N2 Offset 0 + A26 godot floor). final **29/29** |
| Walk 4 | **32** FAIL 6 + blocked/runner-gap. final **2/5** |
| Walk 5 | **36** FAIL 1 (A25 godot floor only). final **10/10** |
| Walk 6 | **46** FAIL 13 (A12 **80 PASS**; A13 revolve open-loop cascade). Confirm sweep **2/4** final **3/7** |
| Walk 7 | **46** FAIL 1 (A37 godot floor only). L2 **no 90°**. A22 **bodies=1**. C **1495.6**. final **8/8** vol **38967** |
| Walk 8 | **48** FAIL 1 (A37 godot floor only). final **10/10** |
| `check_rung05` | **10/10** |
| `check_rung06` | confirm sweep **2/4**, final **3/7** |
| `check_rung07` | final **8/8** vol **38967** bbox **281.450** |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **264/3** (`film_spanner` in-suite C trim; `replan5_smartdim` Ø10 rim-as-centre on 0.55 r cap — isolated **66/0** after 12 mm cap; `origin_anchor` infer-off rect DOF). Isolated export **55/0** bbox **322.5** |
| Kernel | **499/0** (11492) |
| Lint | **268** (e2e clean) |
| Critique | **9/10** |

## Recess / volume (one line)

Walk 7 confirm-r18 recess both empty at z=±2.5, vol **38967** (band 38782 ± 0.5%). Film Convert+Offset still chips (`offset_ok=false`). Do not loosen the band.

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools: 3-point Arc then typed R15 ([t0147.jpg](rung-07-frames/t0147.jpg)), Power Trim C, Offset pocket ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)). Confirm-r18 walk 7 final **8/8** vol **38967**, C **1495.6**, 17° held (no stray 90°), A22 body, bbox **281.450**. Isolated film_spanner was **12/0** on prior product; this confirm’s in-suite film failed C-trim.

Findings that keep it off 10:

1. **Walk 6 A13 open loop** after the 80 height dim moves R60 — revolve refuses, cascade FAIL 13. A12 **80** itself holds.
2. **Film Convert+Offset** — Offset of Convert ents is chips; in-suite film_spanner red on this confirm.
3. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
4. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Closed vs confirm-r17: leftover Smart Dim 90° (empty-miss pair, axis-aligned length); R60 centre pick vs radius-label steal; union-frame pending+pick2; walk 6 A12 **80** full-chain; walk 7 A22 **bodies=1** / final **8/8**; export sidecar bbox **322.5**.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
