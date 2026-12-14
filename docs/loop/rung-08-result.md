# Rung 8 result — confirm-r23 (fix8s)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r23`. Start 2026-12-14T17:38:05Z, end 2026-12-14T21:59:17Z. Confirm product `df1395f2` (walk 1); walks 2+ saw disk `89182b73` (overflow camera-digit only). Head after A24 kernel fix is later. No PR.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all stays full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | A24 fix `773e1def` (post-r23); confirm product `df1395f2` |
| Confirm sha | `df1395f2` (`build/confirm-r23`) |
| Walk 1 | **76** FAIL 1. N17 leftover Esc **PASS** (`Selection cleared`). N21b **PASS** (8/9). A15 godot floor. wrench **28/28** blank **5/5** nut **7/7**. Expected 77 class (A15 only) |
| Walk 2 | **43** FAIL 1. A9 Fillet **4 edges 10.00 applied** (r=100 leftover **CLOSED**). A25 floor. Expected 44 class |
| Walk 3 | **44** FAIL 2. A19 Fillet **9 edges 5.00 applied**. Extra **L7 cap-colour** `[29,32,41]` vs `(158,168,184)`. A26 floor. Expected 46 FAIL 1 |
| Walk 4 | **31** FAIL 1 (A21 floor). A10 **PASS cons=2**. **VERIFIED** again. Expected 32 class |
| Walk 5 | **35** FAIL 1 (A25 floor). A12 Vertical **PASS**. Expected 36 class |
| Walk 6 | **45** FAIL 1 (A36 floor). A12 **80 PASS**. A13 revolve **PASS**. Expected 46 class |
| Walk 7 | **40** FAIL 5 + runner-gap 1. A9 r=**15**. A10/A18/A21 C **1495.8** ring **275.2**. boss **5/5**. A24 `graph_add_fillet failed` (`limit 26.000; 6.000 mm vertical at (22.944, 10.000)`) cascade neck **4/5** vol **41858.4** final **7/8** vol **37995.0**. A37 floor. Worse than r21 **45** FAIL 1 / **8/8**. Product fix landed after this run |
| Walk 8 | **47** FAIL 1 (A37 floor). pin **3/3** pipes **5/5** bolted **7/7** final **10/10**. Expected 48 class |
| `check_rung05` | **10/10** |
| `check_rung06` | revolve **3/3**, sweep **4/4**, final **7/7** |
| `check_rung07` | boss **5/5** neck **4/5** final **7/8** vol **37995.0** bbox **281.450** |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **264/2** (`film_spanner` overflow n=2 **4001.4/275.2**; `replan19_keys` echo `'200'` reads `'20 mm'` — overflow narrowed to camera digits **after** this godot run, `89182b73`) |
| Kernel | **507/0** (11542) + sxvoice **8/0** |
| Lint | **268** (e2e clean) |
| Critique | **8/10** |

## Recess / volume (one line)

Walk 7 confirm-r23 C pad kept through A21 (A10 `elliptical_arc`, A18 xmin **22.94**, C **1495.8**). A24 R30 mixed-refused `limit 26` at the 6 mm crotch then neck vol **41858** / final **37995** (2.0% below 38782). confirm-r21 was **38967.9** / **8/8**. Kernel drop-extras-then-wedge + walk `SxError` catch pushed after this run (`773e1def`).

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516.

Named tools fire: 3-point Arc then typed R15 (walk 7 A9 labels include **15**), 17° held. Power Trim of the C mouth ([t0385.jpg](rung-07-frames/t0385.jpg)): confirm A10/A21 **PASS** `elliptical_arc` C **1495.8**. Walk 4 A10 both construction ([walk4 A10](failure-shots/4-A10-construction-source/) live **cons=2**). Walk 6 A13 revolve. Walk 1 N17 third Esc **Selection cleared**. Walk 2 A9 [2-A9-applied](failure-shots/2-A9-applied/) class now **Fillet 4 edges 10.00** (not 100).

Findings that keep it off 9:

1. **Walk 7 A24** `graph_add_fillet failed` — `limit 26.000; 6.000 mm vertical at (22.944, 10.000)` ([7-A24-command](failure-shots/7-A24-command/) f001–f011, before=unfilleted C crotch). Mixed neck+extra refused before the 112° void-wedge. Product fix after this run.
2. **Walk 3 L7** cap-colour `[29,32,41]` background vs `(158,168,184)` ([3-L7-cap-colour](failure-shots/3-L7-cap-colour/) f001: section on, sample missed the cap).
3. In-suite `film_spanner` handle overflow n=2 **4001.4/275.2** (C gone) — 3-strike, carry rung 9.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg). **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg).

Closed vs confirm-r22: walk 2 A9 / walk 3 A19 r=100 leftover; walk 1 N21b; empty-click / orbit / BOX_SELECT / wrench `5` (in-suite). Walks 1/2/4/5/6/8 at expected class. Walk 7 still A24. Headless **264/2** (r22 **264/5**). leftover-hex sketch 4; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
