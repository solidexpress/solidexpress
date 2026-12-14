# Rung 8 result — confirm-r21 (fix8r)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r21`. Start 2026-12-14T01:35:38Z, end 2026-12-14T04:02:17Z. Confirm product `20eb221e`. Head after this write is the docs commit. No PR.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all stays full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | confirm product `20eb221e` (`build/confirm-r21`); docs WIP on `cursor/rung-08-20261019` |
| Confirm sha | `20eb221e` (`build/confirm-r21`) |
| Walk 1 | **75** FAIL 2. A4/A8r/A9/N21b **9/9 PASS**. N17 leftover Esc. A15 godot floor. wrench **28/28** blank **5/5** nut **7/7**. Better than confirm-r20 **70** FAIL 6; same class as r19 **75** FAIL 2 |
| Walk 2 | **43** FAIL 1 (A25 godot floor only). Same class as r19/r20 |
| Walk 3 | **45** FAIL 1 (A26 godot floor). N2 **PASS**. Same class as r20 |
| Walk 4 | **23** FAIL 9. A5 Vertical **PASS** at 1280. A10 `cons=1` (one construction leg became profile) cascade A11–A18 vol **4436** vs **6313**. A21 floor. Worse than r20 **31** FAIL 1 |
| Walk 5 | **35** FAIL 1 (A25 godot floor). A12 Vertical **PASS** (`Vertical: success`, seed +Y). final **10/10**. Better than r20 **27** FAIL 8; same class as r19 **35** FAIL 1 |
| Walk 6 | **45** FAIL 1 (A36 godot floor). A12 **80 PASS**. A13 revolve **PASS** **3/3** bbox **223.993**. sweep **4/4**. final **7/7**. Better than r20 **32** FAIL 13 |
| Walk 7 | **45** FAIL 1 (A37 godot floor). A9 r=**15.0**. A10 C mouth **PASS**. A18 C kept. boss **5/5** neck **5/5** final **8/8** bbox **281.450** vol **38967.9**. Better than r20 **42** FAIL 4 / vol **38540** |
| Walk 8 | **47** FAIL 1 (A37 godot floor). pin **3/3** pipes **5/5** bolted **7/7** final **10/10**. Same class as r19/r20 |
| `check_rung05` | **10/10** |
| `check_rung06` | revolve **3/3**, sweep **4/4**, final **7/7** |
| `check_rung07` | boss **5/5** neck **5/5** final **8/8** vol **38967.9** bbox **281.450** |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **264/8** (`film_manifest_smoke`, `film_spanner`, `film_ubc_wrench_pointer`, `replan15_armedkeys`, `replan16_sketchvis`, `rung01_wrench`, `rung03_offset`, `rung04_vertical`) |
| Kernel | **507/0** (11542) + sxvoice **8/0** |
| Lint | **268** (e2e clean) |
| Critique | **9/10** |

## Recess / volume (one line)

Walk 7 confirm-r21 C pad is kept (A10 elliptical_arc, A18 xmin **22.94** class). Recess both empty at z=±2.5, bbox **281.450×54.590×10.000**, volume **38967.9** inside 38782 ±0.5%. confirm-r20 was **38540** (0.62% low); confirm-r18 was **38967** / **8/8**.

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516.

Named tools fire: 3-point Arc then typed R15 (walk 7 A9 **r=15.0**, labels include **15**), 17° held. Power Trim of the C mouth ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)): confirm A10 **PASS** `Trimmed` + `elliptical_arc`, no full ellipse. Solid matches the handle+C+ring envelope ([t0181.jpg](rung-07-frames/t0181.jpg)): bbox **281.450×54.590×10.000**, inside C/handle/ring, recess both empty, volume **38967.9**. Walk 6 A13 revolve **3/3** (film `walk6-1280-a13/` **017-A13** class). Walk 5 A12 Vertical (film `walk5-1280-a12/015-A12.png` then product `Vertical: success`). Walk 1 Jaw/Trim off ViewHud (film `walk1-1280-a9/` **022-A8r**, **029-A9**).

Findings that keep it off 10:

1. **Walk 4 A10** one construction leg classified as profile (`cons=1`) — cascade vol **4436** vs **6313**. A5 Vertical **PASS**. Film `walk4-vertical-after2/008-A5.png` still the Vertical success still.
2. **Walk 1 N17** third Esc leftover body (film `walk1-esc/016-N17.png`) — 3-strike.
3. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
4. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.
5. In-suite `film_spanner` C ellipse stayed closed after trim (3-strike). loft_guide_rail y=941 **closed** post-r21.

Closed vs confirm-r20: walk 1 A4/A8r/A9/N21b **9/9**; walk 5 A12 Vertical; walk 6 A13 revolve **3/3** + sweep **4/4**; walk 7 final **8/8** vol **38967.9**. Walks 2/3/5/6/7/8 1-fail remain the `--a15` godot floor (264/8). Walk 4 is the leftover product miss.

Worse than r20 / not used as stand-ins: walk 4 **23** FAIL 9 (A10 construction). Headless **264/8** (r19 was **264/1**). leftover-hex sketch 4 / extrude 5; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
