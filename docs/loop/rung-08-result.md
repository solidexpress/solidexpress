# Rung 8 result — confirm-r16 (checkpoint harness; typed R15; 90° leftover)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r16`. Start 2026-12-11T22:01:48Z, end 2026-12-12T00:45:20Z. Confirm product `c9aa8837`. Head after docs `7e240742`. No PR.

Harness: zoom-to-target (`frame_target` ~48 mm) before geometry clicks; tutorial numbers are typed. Walks 6–7 `--subsections` load known-good `.sxp` so an early miss does not cascade; confirm_all stays full-chain. See `docs/loop/rung-08-checkpoints.md`.

Product this round: skip `pin_ends` after typed 3-point radius (`rebuild_keep_ends`); origin pin is **vertex** Fix (not whole-line); FinishBar Esc/Delete only on ThinFeature chips; stale contour indices skip instead of emptying the solid.

| Bar | Count |
|---|---|
| Head sha | `7e240742` / confirm product `c9aa8837` |
| Confirm sha | `c9aa8837` (`build/confirm-r16`) |
| Walk 1 | **76** FAIL 11 + runner-gap 1. wrench **28/28**. A15 godot floor. A9 trim not this confirm's first fail |
| Walk 2 | **44** FAIL 2 (L6 occlusion + A25 godot floor) |
| Walk 3 | **46** FAIL 2 (N2 Offset 0 + A26 godot floor). final **29/29** |
| Walk 4 | **32** FAIL 5 + runner-gap. final **3/5** |
| Walk 5 | **36** FAIL 1 (A25 godot floor only). final **10/10** |
| Walk 6 | **38** FAIL 1 + runner-gap (A28 sweep bbox **300.596**; A31 connection lost). revolve **3/3**. sweep **2/4**. final missing |
| Walk 7 | **46** FAIL 12 + BLOCKED 8. A9 r=**15.0** labels `17°` then A11 `90°`. A21 C **7260** (not 1496). final checker missing |
| Walk 8 | **48** FAIL 6 (A37 godot floor). pin **3/3** pipes **5/5** bolted **7/7** final **6/10** |
| `check_rung05` | **10/10** |
| `check_rung06` | revolve **3/3**, sweep **2/4**, final missing |
| `check_rung07` | neck/final missing on full chain (checkpoint dress was **8/8**) |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **6/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **263/1** (`film_spanner` 12/5 racetrack dv=0). Isolated + film-order `*film_*` **12/0** / **9/0** |
| Kernel | **499/0** (11492) on this product (confirm log shows the last Catch case only) |
| Lint | **267** (e2e clean) |
| Critique | **8/10** |

Walk 7 typed R15: checkpoint `c_head` **3/3** r=**15.0**; this confirm A9 r=**15.0**. Not 3×46 full-chain.

## Recess / volume (one line)

Film Convert+Offset still chips (`offset_ok=false`). Isolated / film-order racetrack **12/0** vol **38958**. Confirm in-suite racetrack Cut **dv=0** (12/5). Walk 7 A29 blocked after 90° C. Do not loosen the band.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools: 3-point Arc then typed R15 ([t0147.jpg](rung-07-frames/t0147.jpg)), Power Trim C, Offset pocket ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)). Confirm A9 **r=15.0** is the tutorial value. Checkpoint dress was **8/8** vol **38963**. Full-chain A11 inferred **90°** so C **7260** and no final **8/8**. Film still uses racetrack 40–215, not Convert+Offset. Caps at 8.

Findings that keep it off 10 (and off 9 on this confirm):

1. **Walk 7 pin 90°** — typed R15 stuck; A11 labels `90°`; A21 C **7260**; no final **8/8**.
2. **Walk 6 sweep bbox 300.6** — A28 **2/4**; A31 connection lost on drafted cut. Do not loosen.
3. **Film Convert+Offset** — Offset of Convert ents is chips; racetrack isolated **12/0**; confirm in-suite **12/5** dv=0.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
5. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining; walk/film remaining is box-end rims.
6. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Closed vs confirm-r15: subsection checkpoints; typed R15 **15.0** without `pin_ends` 90° on `c_head` 3/3; origin vertex pin; FinishBar Esc/Delete not SketchContextChrome; stale contour skip. Walk 6 profile 80 restored in checkpoint (full-chain A12 80 closed there).

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
