# Rung 8 result — confirm-r27 (fix8t)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r27`. Start 2026-12-15T15:49:18Z, end 2026-12-15T19:52:37Z. Confirm product `8578378e` (planegcs determinism + origin pin + free-rect band fix). No PR. Input design (step 5) not started.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all stays full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | confirm product `8578378e`; later commits are docs/shots only |
| Confirm sha | `8578378e` (`build/confirm-r27`) |
| Walk 1 | **74** FAIL 3. N17 leftover Esc **PASS**. Extra **N21b 2/9** (worse than r24 7/9). **A13** Extrude Distance 14 previewed, commit=`Selection cleared` ([1-A13-commit-14](failure-shots/1-A13-commit-14/)). A15 godot floor. wrench **28/28** blank **5/5** nut **7/7**. Expected 77 class |
| Walk 2 | **43** FAIL 1 (A25 godot floor). A9 Fillet **4 edges 10.00**. Expected 44 class |
| Walk 3 | **44** FAIL 2. L7 cap-colour **FAIL** `[29,32,41]` ([3-L7-cap-colour](failure-shots/3-L7-cap-colour/)). A26 floor. Expected 46 class. Checkers still **29/29** |
| Walk 4 | **31** FAIL 1 (A21 floor). A10 **PASS cons=2**. Expected 32 class. Final **5/5** |
| Walk 5 | **26** FAIL 9 + runner-gap 1. A12 `chip:Vertical` missing ([5-A12-vertical-skip](failure-shots/5-A12-vertical-skip/)) cascade. Expected 36 class. Final **9/10** |
| Walk 6 | **21** FAIL 12 + blocked-from-A4. A4 `sketch point is not on screen (no active sketch camera)` ([6-A4-command](failure-shots/6-A4-command/)). Expected 46 class. Final **2/7** |
| Walk 7 | **25** FAIL 17. A4 three-click Ellipse produced a **line**, centre (99,99) ([7-A4-ellipse-entity](failure-shots/7-A4-ellipse-entity/) f001). C pad gone. Final missing / reopen **4/8** vol **6639**. Expected 46 class. Worse than r24 **41** and main |
| Walk 8 | **47** FAIL 1 (A37 floor). pin **3/3** pipes **5/5** bolted **7/7** final **10/10**. Expected 48 class |
| `check_rung05` | **9/10** |
| `check_rung06` | **2/7** |
| `check_rung07` | reopen **4/8** vol **6639.9** bbox **30.1×29.8** (C not built) |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **266/9** (`film_spanner` C-pad n=0; property panel; fillet dblclick; replan14 fill 0.533; replan19 glyphs; replan20 traces; origin_anchor; state_delta; visual_ux) |
| Kernel | **514/0** (11612) + sxvoice **8/0** |
| Lint | **270** (e2e clean) |
| Critique | **6/10** |

## Recess / volume (one line)

Walk 7 confirm-r27 never built the C: A4 Ellipse at origin created a line (origin-anchor / first-click). Reopen vol **6639.9** vs 38782. Walk 8 assembly **10/10**. Walk 3 final **29/29** despite L7 sample.

## Critique — 6/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516.

Walk 8 bolted stack **10/10**. Walk 2/4 at expected class (godot-floor only). Walk 1 N17 **Selection cleared**. Named 3-point tools still fire on walks 1–4.

Findings that keep it off 9:

1. **Walk 7 A4** first ellipse is a line. [7-A4-ellipse-entity](failure-shots/7-A4-ellipse-entity/) **f001**: status `Ellipse — click the centre…` but entities=`['line']`, centre (99,99). Origin coincident on the first centre click stole the ellipse. Cascade: no C pad, A21 n=3 areas 3998/664/275, final vol **6639**. Carry **rung 9**.
2. **Walk 5 A12** `chip:Vertical` not in LeftStack ([5-A12-vertical-skip](failure-shots/5-A12-vertical-skip/) f001). Pattern 8 never landed.
3. **Walk 6 A4** no sketch camera ([6-A4-command](failure-shots/6-A4-command/) f001). Profile path blocked.
4. **Walk 3 L7** cap `[29,32,41]` ([3-L7-cap-colour](failure-shots/3-L7-cap-colour/) f001) — sample under chrome again (r24 had `[158,168,184]`).
5. **`film_spanner`** C pad n=0 after origin pin (3-strike). **Walk 1 N21b** 2/9 wall samples. Godot **266/9**.

Closed vs confirm-r25: Godot **266/51 → 266/9** (corner Assembly no longer eats the bottom band; Frame no longer parks Ø20 at y=-175). Walks 2/4/8 back at r24 class. Walks 5/6/7 worse than r24. Input design not started.
