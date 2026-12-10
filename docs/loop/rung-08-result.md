# Rung 8 result — confirm-r14 (source teardown; walk 7 A9 r=14.34)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores) at `build/confirm-r14`. Start 2026-12-10T21:45:07Z, end 23:42:36Z. Confirm product `478bbdc1` (session teardown `7201ba57` + sweep Esc `478bbdc1`). No PR. No second confirm.

Andy source-sharing: C-pad golden lived on the long-lived `SketchMode` node (entity ids reuse). Session scratch clears on cancel/exit/New/Open; golden tagged `_c_pad_fid`. Place/fillet/sweep/SxUi teardown on document change. Esc `cancel_stack` cancels sweep. Isolation suite **61/0**. Findings: `docs/loop/rung-08-state-sharing.md`.

Walks 2–6 and 8 at expected **row** totals. Walk 1 **77 FAIL 1** (A9 construction-line trim; wrench checker still **28/28**). Walk 7 **46 FAIL 8** (A9 R15 **r=14.34**; A21 C **1498.3** ring **275.2**; A29 Offset **1895**; A24 `graph_add_fillet failed`; final **6/8**). Headless **263/0**. Convert+Offset film pocket still chips; racetrack fallback in-suite **12/0**.

| Bar | Count |
|---|---|
| Head sha | `6dc705e7` / confirm product `478bbdc1` |
| Walk 1 | **77** FAIL 1 (A9 trim construction line). wrench **28/28** |
| Walk 2 | **44** |
| Walk 3 | **46** |
| Walk 4 | **32** |
| Walk 5 | **36** |
| Walk 6 | **46**. Sweep **4/4**, final **7/7** |
| Walk 7 | **46** FAIL 8 + runner-gap 1 (37 product PASS). A9 r=**14.34**. A18 xmin **23.93**. A21 n=4 C **1498.3** handle **3945.4** ring **275.2**. A23 boss **3/5** bbox **281.602**. A24 `graph_add_fillet failed`. A29 Offset **1895**. A34 vol **37705** **6/8**. A37 godot **263/0** |
| Walk 8 | **48**. pin **3/3**, pipes **5/5**, bolted **7/7**, final **10/10** |
| `check_rung05` | **10/10** (walk 5 final) |
| `check_rung06` | **7/7** (walk 6 final) |
| `check_rung07` | boss **3/5**, final **6/8** |
| `check_rung08` | pin **3/3**, pipes **5/5**, bolted **7/7**, final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **263/0**. `rung08_state_sharing` **61/0**. In-suite `film_spanner` **12/0** (C-pad n=3, vol **38961.319**) |
| Kernel | **497/0** (11479 assertions) |
| Lint | **267** (e2e clean) |
| Critique | **8/10** |

## Recess / volume (one line)

Film Convert+Offset still chips (`offset_ok=false`, 0-area). Same-sketch racetrack fallback in-suite **12/0** vol **38961.319** in 0.5%. Walk 7 A29 Offset **1895** landed; bbox/volume still off from A9 r=14.34. Do not loosen the band.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516. Named tools through A21 (C **1498.3**, ring **275.2**) and A29 Offset **1895** ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)) follow the lesson. A9 3-point R15 landed **r=14.34** not 15 ([t0147.jpg](rung-07-frames/t0147.jpg)), so C xmin **−25.10** and final vol **37705**. Film still uses racetrack 40–215, not Convert+Offset. Caps at 8.

Findings that keep it off 10 (and off 9 on this confirm):

1. **Walk 7 A9 R15** — r=**14.34** (not leftover-Xvfb 12.96). Cascade A23 bbox **281.602**, A34 **37705**, final **6/8**.
2. **Film Convert+Offset** — Offset of 18 Convert ents is chips; racetrack fallback in-suite **12/0** vol **38961**. Headless **263/0**. Walk A29 Offset **1895** is the lesson pocket when the walk reaches it.
3. **Walk 1 A9** — trim named the construction line; wrench checker still **28/28**.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
5. **C-head R1** — [t0498.jpg](rung-07-frames/t0498.jpg) outer C then remaining; walk/film remaining is box-end rims.
6. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.

Not used as stand-ins: leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
