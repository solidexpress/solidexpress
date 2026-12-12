# Rung 8 result — confirm-r17 (checkpoint greens; full-chain leaks)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r17`. Start 2026-12-12T05:33:34Z, end 2026-12-12T08:01:27Z. Confirm product `fe140141`. Head `7fd776f7` (WIP docs after confirm started). No PR.

Harness: zoom-to-target (`frame_target` ~48 mm) before geometry clicks; tutorial numbers are typed. Walks 1/4/6/7/8 `--subsections` load known-good `.sxp`. Confirm_all stays full-chain. See `docs/loop/rung-08-checkpoints.md`.

| Bar | Count |
|---|---|
| Head sha | `7fd776f7` / confirm product `fe140141` |
| Confirm sha | `fe140141` (`build/confirm-r17`) |
| Walk 1 | **76** FAIL 4 + runner-gap 1. wrench **28/28**. L8/N17 logged. N14 Esc. A15 godot floor |
| Walk 2 | **44** FAIL 2 (L6 occlusion + A25 godot floor) |
| Walk 3 | **46** FAIL 2 (N2 Offset 0 + A26 godot floor). final **29/29** |
| Walk 4 | **32** FAIL 6 + blocked/runner-gap. final **2/5**. Independent hex/path/sweep **PASS** |
| Walk 5 | **36** FAIL 1 (A25 godot floor only). final **10/10** |
| Walk 6 | **46** FAIL 14 (A12 80 missing full-chain). Checkpoint sweep **4/4** bbox 304.1 / cut **PASS**. Confirm sweep **2/4** |
| Walk 7 | **46** FAIL 8 + blocked cascade (A22 bodies=0). Checkpoint c_head/sketch/neck/dress **PASS**, C **1495.6**. Confirm final missing |
| Walk 8 | **48** FAIL 1 (A37 godot floor only). pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| `check_rung05` | **10/10** |
| `check_rung06` | confirm sweep **2/4**, final **2/7**. Checkpoint sweep **4/4** final **PASS** |
| `check_rung07` | confirm final missing. Checkpoint dress **8/8** vol **38963** |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **263/1** (`run_rung08_export` sidecar JSON without poses/meshes → bbox 0). In-suite film_spanner **12/0** vol **38970** 8/8 |
| Kernel | **499/0** (11492) on this product (confirm log shows the last Catch case only) |
| Lint | **267** (e2e clean) |
| Critique | **8/10** |

## Recess / volume (one line)

Film Convert+Offset still chips (`offset_ok=false`). In-suite racetrack **12/0** vol **38970** dv **−1925**. Walk 7 A29 blocked on this confirm. Do not loosen the band.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools: 3-point Arc then typed R15 ([t0147.jpg](rung-07-frames/t0147.jpg)), Power Trim C, Offset pocket ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)). Checkpoint dress **8/8** vol **38963**, C **1495.6**, 17° held. Confirm-r17 in-suite film **12/0**. Full-chain A22 bodies=0 so no final **8/8**. Caps at 8.

Findings that keep it off 10 (and off 9 on this confirm):

1. **Walk 7 full-chain A22 bodies=0** — checkpoint 17° + C 1495.6; confirm cascade, no final **8/8**.
2. **Walk 6 full-chain A12 80 missing** — checkpoint sweep **304.1** / cut no hang; confirm sweep **2/4**.
3. **Film Convert+Offset** — Offset of Convert ents is chips; racetrack isolated **12/0**.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
5. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining; walk/film remaining is box-end rims.
6. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Closed vs confirm-r16: empty-canvas zoom skip (walk 1 N21/N26/N24b); typed 3-point keeps live bulge (walk 6 hook y=86.33); assembly JSON checkers (walk 8 final **10/10**); in-suite film_spanner **12/0**; section_cap tessellate 0.2 mm.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
