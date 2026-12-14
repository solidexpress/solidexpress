# Rung 8 result — confirm-r22 (fix8s)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r22`. Start 2026-12-14T14:31:09Z, end 2026-12-14T17:17:06Z. Confirm product `5ed383e6`. Head after this write is the docs commit. No PR.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all stays full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | confirm product `5ed383e6` (`build/confirm-r22`); docs WIP on `cursor/rung-08-20261019` |
| Confirm sha | `5ed383e6` (`build/confirm-r22`) |
| Walk 1 | **75** FAIL 2. N17 leftover Esc **PASS** (`Selection cleared`). N21b 7/9 wall samples under badges. A15 godot floor. wrench **28/28** blank **5/5** nut **7/7**. Same PASS class as r21 except N17 closed and N21b reopened |
| Walk 2 | **31** FAIL 12 BLOCKED 1. A9 Fillet **r=100** leftover (limit 30) cascade (shell 8/13, final 11/16). A25 floor. Worse than r21 **43** FAIL 1 |
| Walk 3 | **40** FAIL 6. A19 Fillet **r=100** leftover (limit 12.5) cascade. A26 floor. Worse than r21 **45** FAIL 1 |
| Walk 4 | **31** FAIL 1 (A21 godot floor only). A5 Vertical **PASS**. A10 **PASS cons=2** bbox **7.650×98.417** vol **6311.7** class. **VERIFIED** post-r21 construction fix. Same class as r20 **31** FAIL 1 |
| Walk 5 | **35** FAIL 1 (A25 godot floor). A12 Vertical **PASS**. final **10/10**. Same class as r21 |
| Walk 6 | **45** FAIL 1 (A36 godot floor). A12 **80 PASS**. A13 revolve **3/3**. sweep **4/4**. final **7/7**. Same class as r21 |
| Walk 7 | **40** FAIL 5 + runner-gap 1. A9 r=**15**. A10/A18/A21 C **1495.8** ring **275.2**. boss **5/5**. A24 `graph_add_fillet failed` cascade neck **4/5** vol **41852** final **7/8** vol **37988.8**. A37 floor. Worse than r21 **45** FAIL 1 / **8/8** |
| Walk 8 | **47** FAIL 1 (A37 godot floor). pin **3/3** pipes **5/5** bolted **7/7** final **10/10**. Same class as r21 |
| `check_rung05` | **10/10** |
| `check_rung06` | revolve **3/3**, sweep **4/4**, final **7/7** |
| `check_rung07` | boss **5/5** neck **4/5** final **7/8** vol **37988.8** bbox **281.450** |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **264/5** (`film_spanner` overflow n=2 **4000.9/275.2**, `place_tests` empty-drag ORBIT, `rung01_wrench` `5` off-canvas, `select_tests` empty-click, `visibility_tests` BOX_SELECT) |
| Kernel | **507/0** (11542) + sxvoice **8/0** |
| Lint | **268** (e2e clean) |
| Critique | **7/10** |

## Recess / volume (one line)

Walk 7 confirm-r22 C pad is kept through A21 (A10 elliptical_arc, A18 xmin **22.94**, C **1495.8**). A24 R30 `graph_add_fillet failed` then neck vol **41852** / final **37988.8** (2.0% below 38782). confirm-r21 was **38967.9** / **8/8**.

## Critique — 7/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516.

Named tools fire: 3-point Arc then typed R15 (walk 7 A9 labels include **15**), 17° held. Power Trim of the C mouth ([t0385.jpg](rung-07-frames/t0385.jpg), [t0415.jpg](rung-07-frames/t0415.jpg)): confirm A10/A21 **PASS** `elliptical_arc` C **1495.8**. Walk 4 A10 both construction ([walk4 A10](failure-shots/4-A10-construction-source/) class, live **cons=2**). Walk 6 A13 revolve **3/3**. Walk 1 N17 third Esc **Selection cleared**.

Findings that keep it off 9:

1. **Walk 2 A9 / walk 3 A19** Fillet r=**100** leftover (typed box 100 / max spin) — cascade. Film `2-A9-applied` before=r=10 after=limit 30.
2. **Walk 7 A24** `graph_add_fillet failed` — neck/final volume short ([t0181.jpg](rung-07-frames/t0181.jpg) envelope missed).
3. **Walk 1 N21b** 7/9 wall samples under badges.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg) two closed AF-25 polygons.
5. **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg). W cycle stays Shade / Edges / Wire.
6. In-suite `film_spanner` handle overflow n=2 **4000.9/275.2** (C gone).

Closed vs confirm-r21: walk 4 A10 **cons=2** / **5/5**; walk 1 N17 third Esc. Walks 5/6/8 still godot-floor only. Walks 2/3/7 worse (leftover 100 / A24 fillet). Headless **264/5** (r21 was **264/8**, post-r21 isolated closed 5 of those 8). leftover-hex sketch 4; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
