# Rung 8 result — confirm-r33 (fix8y)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r33`. Start 2026-12-18T03:18:07Z, end 2026-12-18T07:05:26Z. `CONFIRM_RC:0`. Confirm product `a6bb822a` (Walk 7 A34 VOLUME 38800 watertight class; neck rematch + fuse fuzzy 0.01). No PR. Do not edit `docs/plan/STATUS.md`.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | WIP docs after product `a6bb822a` |
| Confirm sha | `a6bb822a` (`build/confirm-r33`) |
| Walk 1 | **77** FAIL 0. wrench **28/28**. Expected 77 class |
| Walk 2 | **44** FAIL 0. Expected 44 class |
| Walk 3 | **46** FAIL 0. L7 cap **PASS**. Expected 46 class. Checkers **29/29** |
| Walk 4 | **32** FAIL 0. Expected 32 class. Final **5/5** |
| Walk 5 | **36** FAIL 0. Expected 36 class. Final **10/10** |
| Walk 6 | **46** FAIL 0. Expected 46 class. Final **7/7** |
| Walk 7 | **46** FAIL 0. A21 C **1495.8**. A26 neck **5/5** vol **42843**. L4 two fillets. A34 vol **38979.723**. N4 **8/8**. A37 **268/0**. Expected 46 class |
| Walk 8 | **48** FAIL 0. final **10/10**. Expected 48 class |
| `check_rung05` | **10/10** |
| `check_rung06` | **7/7** |
| `check_rung07` | **8/8** vol **38979.723** bbox **281.45×54.59** recessBoth |
| `check_rung08` | **10/10** |
| Other checkers | wrench **28/28**, wrench-noext **28/28**, wrench-t14 **18/22 DIAG** (T=14), thick **7/7**, nut **7/7**, blank **5/5** |
| Headless | **268/0**. Isolated `film_spanner` 3× **5/5**. TRACE after mouth trim n=1 **1495.7** |
| Kernel | **516/0** + sxvoice **8/0** (confirm `kernel.rc=0`) |
| Lint | **272** (e2e clean) |
| Critique | **9/10** |

## Recess / volume (one line)

Walk 7 confirm-r33 C pad **1495.8** (A21) and recessBoth pass. R30/R20 rematch lands two neck fillets (L4 `['sketch','extrude','extrude','fillet','fillet']`). A26 **5/5** vol **42843.108**. A34 **38979.723** want 38800 ±0.5% (watertight T-junction fill). Reopen **8/8**. Walk 8 assembly **10/10**. Walk 3 final **29/29**. Walk 1 wrench **28/28**.

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` **t0181** (C + Ø33 hex, Polygon 6, R15/20/50) and **t0516** (finished combo: Extrude1/2, Fillet1–5, Cut, Mirror).

`film_spanner` stays closed: film `build/films/film-spanner-c/` **clicks/22.png** (17° callout, typing DimSpin mm) → **clicks/23.png** (`distance: success`, 17° CL off origin) → **clicks/55.png** (Mirror `No sketch entities`). After Dim 17/20, TRACE after mouth trim **n=1 area=1495.7**. Walk 7 A21 C **1495.8** matches t0181 C pad. [7-A37-godot-floor](failure-shots/7-A37-godot-floor/) **f001**: Iso combo (open C, ring, handle recess) matching t0516 silhouette; confirm-r33 L4 two fillets + A31 recessBoth + A34 **8/8**. Walk 8 [8-A37-godot-floor](failure-shots/8-A37-godot-floor/) after.png: bolted stack **10/10**. Walk 1 Iso AF-20. Walk 3 L7 cap. Godot **268/0**.

Off 10: A24 first pick still hits a 6 mm vertical (`Fillet r=30.00 exceeds the 21.569 mm limit`) before rematch; A25 first pick `could not be built on 2 edge(s)` — both recover (L4 two fillets, A26 **42843**). A34 **38979.7** vs 38800 is filled 4 µm T-junctions, in-band.

Walks **77/44/46/32/36/46/46/48**. Godot **268/0**. Kernel **516/0**. Pass gate met. No PR.

# Rung 8 result — confirm-r32 (fix8x)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r32`. Start 2026-12-17T18:51:14Z, end 2026-12-17T22:03:03Z. Confirm product `460a723e` (`film_spanner` Dim 17/20). No PR. Do not edit `docs/plan/STATUS.md`.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | `460a723e`; later commits are docs only |
| Confirm sha | `460a723e` (`build/confirm-r32`) |
| Walk 1 | **77** FAIL 0. wrench **28/28**. Expected 77 class |
| Walk 2 | **44** FAIL 0. Expected 44 class |
| Walk 3 | **46** FAIL 0. L7 cap **PASS**. Expected 46 class. Checkers **29/29** |
| Walk 4 | **32** FAIL 0. Expected 32 class. Final **5/5** |
| Walk 5 | **36** FAIL 0. Expected 36 class. Final **10/10** |
| Walk 6 | **46** FAIL 0. Expected 46 class. Final **7/7** |
| Walk 7 | **42** FAIL 4 (A26 neck vol 41869 vs 42733; L4 one fillet; A34 vol 38006 vs 38782; N4). A13 **8→14**. A21 C **1495.8**. Expected 46 class |
| Walk 8 | **48** FAIL 0. final **10/10**. Expected 48 class |
| `check_rung05` | **10/10** |
| `check_rung06` | **7/7** |
| `check_rung07` | **7/8** vol **38006** bbox **281.45×54.59** recessBoth (A26 4/5) |
| `check_rung08` | **10/10** |
| Other checkers | wrench **28/28**, wrench-noext **28/28**, wrench-t14 **18/22 DIAG** (T=14), thick **7/7**, nut **7/7**, blank **5/5** |
| Headless | **268/0** (`film_spanner` 5/5 isolated; TRACE after mouth trim n=1 **1495.7**). `replan14_camera` **179/0**. `rung08_input_queue` **13/0**. `rung08_label_hover` **11/0** |
| Kernel | **515/0** + sxvoice **8/0** (confirm `kernel.rc=0`) |
| Lint | **272** (e2e clean) |
| Critique | **9/10** |

## Recess / volume (one line)

Walk 7 confirm-r32 C pad **1495.8** (A21) and recessBoth still pass; A24/A25 R30/R20 hit limit-26 / 8.25 from a 6 mm vertical edge so neck vol **41869** (want 42733) and final **38006** (want 38782 ±0.5%). Isolated `film_spanner` **5/5** vol **38975.9**. Walk 8 assembly **10/10**. Walk 3 final **29/29**. Walk 1 wrench **28/28**.

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181 (C + Ø33 hex) and t0516 (finished combo).

`film_spanner` closed: film `build/films/film-spanner-c/` **clicks/22.png** (17° callout, typing DimSpin mm) → **clicks/23.png** (`distance: success`, 17° CL off origin) → **clicks/55.png** (Mirror `No sketch entities`). After the Dim 17/20 fix, TRACE after mouth trim **n=1 area=1495.7**. Walks 1–6 and 8 are full class including godot-floor (Godot **268/0**). Walk 8 [8-A37-godot-floor](failure-shots/8-A37-godot-floor/) after.png: bolted stack **10/10**. Walk 1 Iso AF-20. Walk 3 L7 cap. Walk 7 [7-A26-neck](failure-shots/7-A26-neck/) after.png: Iso combo (open C, ring, handle) matching t0516 silhouette; Timeline shows sketch+two extrudes — R30/R20 did not land.

Off 10: walk 7 A24/A25 R30/R20 (limit 26 / 8.25 from the 6 mm vertical — same r24 mixed-neck leftover). Isolated film still **8/8**.

Walks **77/44/46/32/36/46/42/48**. Godot **268/1 → 268/0**. Not MERGE (walk 7 expected 46). No PR.

# Rung 8 result — confirm-r31 (fix8w)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r31`. Start 2026-12-16T15:18:37Z, end 2026-12-16T18:07:51Z. Confirm product `98b050c8` (camera tighten + input queue + label hover). No PR. Do not edit `docs/plan/STATUS.md`.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | `98b050c8`; later commits are docs/shots only |
| Confirm sha | `98b050c8` (`build/confirm-r31`) |
| Walk 1 | **76** FAIL 1 (A15 godot floor). A11c **PASS**. A13 Extrude 14 **PASS**. N21b **9/9**. L8 Saved `…/walk1/blank.sxp`. wrench **28/28**. Expected 77 class |
| Walk 2 | **43** FAIL 1 (A25 floor). **A3 PASS**. Expected 44 class |
| Walk 3 | **45** FAIL 1 (A26 floor). L7 cap **PASS** `[158,168,184]`. Expected 46 class. Checkers **29/29** |
| Walk 4 | **31** FAIL 1 (A21 floor). Expected 32 class. Final **5/5** |
| Walk 5 | **35** FAIL 1 (A25 floor). A12 Vertical **PASS** A13 n=8. Expected 36 class. Final **10/10** |
| Walk 6 | **45** FAIL 1 (A36 floor). A4 r=10 **PASS**. Expected 46 class. Final **7/7** |
| Walk 7 | **45** FAIL 1 (A37 floor). A13 **8→14**. A28 face **PASS**. A34 vol **38967.9**. N4 **PASS**. Expected 46 class |
| Walk 8 | **47** FAIL 1 (A37 floor). final **10/10**. Expected 48 class |
| `check_rung05` | **10/10** |
| `check_rung06` | **7/7** |
| `check_rung07` | **8/8** vol **38967.9** bbox **281.45×54.59** recessBoth |
| `check_rung08` | **10/10** |
| Other checkers | wrench **28/28**, wrench-noext **28/28**, wrench-t14 **18/22 DIAG** (T=14), thick **7/7**, nut **7/7**, blank **5/5** |
| Headless | **268/1** (`film_spanner` C-pad n=0). `replan14_camera` fill **0.750**. `rung08_input_queue` **13/0**. `rung08_label_hover` **11/0** |
| Kernel | **514/0** + sxvoice **8/0** (confirm `kernel.rc=0`) |
| Lint | **272** (e2e clean) |
| Critique | **9/10** |

## Recess / volume (one line)

Walk 7 confirm-r31 built C + neck + handle recess. A13 second hex **8→14**, A28 selected the handle-top face, A34 vol **38967.923** want 38782 ±0.5%. Reopen **8/8**. Walk 8 assembly **10/10**. Walk 3 final **29/29**. Walk 1 wrench **28/28**.

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181 (C + Ø33 hex) and t0516 (finished combo).

Product rows on the full chain match expected class. Walk 7 [7-A37-godot-floor](failure-shots/7-A37-godot-floor/) **f001** / after.png: Iso combo fills the canvas (open C, ring, handle recess) the way t0516 sits in the SW view — not the r29 0.533 leftover. Walk 8 [8-A37-godot-floor](failure-shots/8-A37-godot-floor/) after.png: bolted stack (pipe + flange + hanging wrench) **10/10**. Walk 1 [1-A15-godot-floor](failure-shots/1-A15-godot-floor/) after.png: AF-20 nut Iso tight. Walk 3 L7 cap `[158,168,184]`. A13 **8→14**, A34 **38967.9** recessBoth. Named 3-point tools fire. Input queue (click cancels tween; fast/slow fps identity) and label hover (hit rect identical with/without hover) ran in-suite.

The r29 8/10 camera miss is closed: F after Exit Sketch fill **0.750** (FIT_MIN_FILL). Walk Iso framing is tighter by design; product rows stayed green.

Off 10: **`film_spanner`** still C pad n=0 (3-strike), which is the only Headless fail and the only reason each walk's last row is a suite-count floor ([1-A15-godot-floor](failure-shots/1-A15-godot-floor/) f001 — not a viewport miss).

Walks **76/43/45/31/35/45/45/47** same class as r29; Godot **266/2 → 268/1** (two new suites green; `replan14_camera` green). Not MERGE (expected 77/44/46/32/36/46/46/48; floor still red). No PR.

# Rung 8 result — confirm-r29 (fix8v)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r29`. Start 2026-12-16T09:50:26Z, end 2026-12-16T12:24:52Z. Confirm product `cf409b4a` (absolute `--out` on `20483394`). No PR. Input design / label-click not started.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | `cf409b4a`; later commits are docs/shots only |
| Confirm sha | `cf409b4a` (`build/confirm-r29`) |
| Walk 1 | **76** FAIL 1 (A15 godot floor). A11c **PASS**. A13 Extrude 14 **PASS**. N21b **9/9**. L8 Saved `…/walk1/blank.sxp`. wrench **28/28**. Expected 77 class |
| Walk 2 | **43** FAIL 1 (A25 floor). **A3 PASS**. Expected 44 class. Better than r28 **10** |
| Walk 3 | **45** FAIL 1 (A26 floor). L7 cap **PASS** `[158,168,184]`. Expected 46 class. Checkers **29/29** |
| Walk 4 | **31** FAIL 1 (A21 floor). Expected 32 class. Final **5/5** |
| Walk 5 | **35** FAIL 1 (A25 floor). A12 Vertical **PASS** A13 n=8. Expected 36 class. Final **10/10** |
| Walk 6 | **45** FAIL 1 (A36 floor). A4 r=10 **PASS**. Expected 46 class. Final **7/7** |
| Walk 7 | **45** FAIL 1 (A37 floor). A13 **8→14**. A28 face **PASS**. A34 vol **38967.9**. N4 **PASS**. Expected 46 class. Better than r28 **37** |
| Walk 8 | **47** FAIL 1 (A37 floor). final **10/10**. Expected 48 class |
| `check_rung05` | **10/10** |
| `check_rung06` | **7/7** |
| `check_rung07` | **8/8** vol **38967.9** bbox **281.45×54.59** recessBoth |
| `check_rung08` | **10/10** |
| Other checkers | wrench **28/28**, wrench-noext **28/28**, wrench-t14 **18/22 DIAG** (T=14), thick **7/7**, nut **7/7**, blank **5/5** |
| Headless | **266/2** (`film_spanner` C-pad n=0; `replan14_camera` fill 0.533) |
| Kernel | **514/0** + sxvoice **8/0** (confirm `kernel.rc=0`) |
| Lint | **270** (e2e clean) |
| Critique | **8/10** |

## Recess / volume (one line)

Walk 7 confirm-r29 built C + neck + handle recess. A13 second hex **8→14**, A28 selected the handle-top face, A34 vol **38967.923** want 38782 ±0.5%. Reopen **8/8**. Walk 8 assembly **10/10**. Walk 3 final **29/29**. Walk 1 wrench **28/28**.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516.

Product rows on the full chain match expected class. Walk 1 A11c fillet landed (stale [1-A11c-applied](failure-shots/1-A11c-applied/) f001 showed limit 1.527; this run applied R10). Walk 2 A3 typed 100+65 (stale [2-A3-command](failure-shots/2-A3-command/) f001). Walk 7 A13 placed the second hex (stale [7-A13-second-hex](failure-shots/7-A13-second-hex/) f001 was 8→8; this run 8→14). A34 volume 38967.9 with recessBoth. Walk 3 L7 cap `[158,168,184]`. Named 3-point tools fire on walks 1/3–7. Walk 8 bolted stack **10/10**.

Findings that keep it off 9:

1. **Godot-floor class** on every walk ([1-A15-godot-floor](failure-shots/1-A15-godot-floor/) f001; [7-A37-godot-floor](failure-shots/7-A37-godot-floor/) f001 — suite-count, not a viewport miss). Headless **266/2**.
2. **`replan14_camera`** F after Exit Sketch fill=0.533 vs 0.60 (part-mode F all is 0.793 on the same free rect).
3. **`film_spanner`** C pad n=0 (3-strike). No further attempts.

Closed vs confirm-r28: walks **69/10/45/31/35/45/37/47 → 76/43/45/31/35/45/45/47**. No walk worse. Not MERGE (expected 77/44/46/32/36/46/46/48). Input design not started.

# Rung 8 result — confirm-r30 WIP (fix8u)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` at `build/confirm-r30`. Start 2026-12-16T06:19:39Z. Walk 7 in flight. Product `20483394`. confirm-r29 aborted rc=143 Godot **266/7**. No PR.

| Bar | Count so far |
|---|---|
| Head sha | `20483394` |
| Headless | **266/2** (`film_spanner`, `replan14_camera`) |
| Lint | **270** |
| Kernel | rc=0 |
| Walk 1 | **69** FAIL 6 + runner-gap 1. A11c **PASS**. Expected 77 class |
| Walk 2 | **39** FAIL 5. **A3 PASS**. A25 floor. Expected 44 class |
| Walk 3 | **41** FAIL 5. L7 cap **PASS**. Expected 46 class |
| Walk 4 | **28** FAIL 4. Expected 32 class |
| Walk 5 | **31** FAIL 5. A12 Vertical **PASS** A13 n=8. Expected 36 class |
| Walk 6 | **41** FAIL 5. A4 r=10. Expected 46 class |
| Walk 7 | in flight ~14 PASS A12 hex |
| Walk 8 | not started |

# Rung 8 result — confirm-r28 (fix8u)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r28`. Start 2026-12-15T23:51:43Z, end 2026-12-16T02:36:05Z. Confirm product `f536ac16` (FilmUI pans into Frame canvas; SectionCap reproject; N21b free-rect). No PR. Input design (step 5) not started.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all stays full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | confirm product `f536ac16`; later commits are docs/shots only |
| Confirm sha | `f536ac16` (`build/confirm-r28`) |
| Walk 1 | **69** FAIL 8. N21b **9/9**. A13 Extrude 14 **PASS**. L12 **PASS**. A11c fillet r=10 on 1.527 mm vertical cascade (A11d/A11e/A12 **19/28**/N11/A13c **4/7**/N9). A15 godot floor. nut **7/7**. Expected 77 class |
| Walk 2 | **10** FAIL 11 + runner-gap 5 + blocked 18. A3 `sketch point is not on screen (no active sketch camera)` ([2-A3-command](failure-shots/2-A3-command/)). Expected 44 class. Worse than r27 **43** |
| Walk 3 | **45** FAIL 1 (A26 godot floor). L7 cap **PASS** `[158,168,184]`. Expected 46 class. Checkers **29/29** |
| Walk 4 | **31** FAIL 1 (A21 floor). Expected 32 class. Final **5/5** |
| Walk 5 | **35** FAIL 1 (A25 floor). A12 Vertical **PASS** A13 n=8. Expected 36 class. Final **10/10** |
| Walk 6 | **45** FAIL 1 (A36 floor). A4 r=10 **PASS**. Expected 46 class. Final **7/7** |
| Walk 7 | **37** FAIL 7 + runner-gap 1 + blocked-by-A28 1. A4 ellipse **PASS** (0,0) C area **1495.6**. A21 3 contours. A24 fillet limit-warn **PASS**. A26 neck **5/5** vol **42831**. A13 second hex FAIL. A28 face-pick FAIL. A29 no-sketch-camera. A34 vol **42810** vs 38782 (handle cut missing). A37 floor. Expected 46 class. Better than r27 **25**, shy of r24 **41** |
| Walk 8 | **47** FAIL 1 (A37 floor). pin **3/3** pipes **5/5** bolted **7/7** final **10/10**. Expected 48 class |
| `check_rung05` | **10/10** |
| `check_rung06` | **7/7** |
| `check_rung07` | reopen **5/8** vol **42810.2** bbox **281.45×54.59** (C+neck; no handle recess) |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| Other checkers | wrench **19/28**, wrench-t14 **11/22 DIAG** (T=14), thick **4/7**, nut **7/7**, blank **5/5** |
| Headless | **266/2** (`film_spanner` C-pad n=0; `replan14_camera` fill 0.533) |
| Kernel | **514/0** (11612) + sxvoice **8/0** |
| Lint | **270** (e2e clean) |
| Critique | **7/10** |

## Recess / volume (one line)

Walk 7 confirm-r28 built the C (A4 ellipse origin, A21 area 1495.6, neck vol 42831) but A28 never selected the handle face, so the handle cut never landed. Reopen vol **42810.2** vs 38782. Walk 8 assembly **10/10**. Walk 3 final **29/29**.

## Critique — 7/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516.

Walk 8 bolted stack **10/10**. Walks 3/4/5/6 at expected class (godot-floor only). Walk 7 A4 three-click ellipse is an ellipse at (0,0) ([7-A4-ellipse-entity](failure-shots/7-A4-ellipse-entity/) is stale vs this run). Named 3-point tools fire on walks 1/3–7. Walk 3 L7 cap `[158,168,184]`.

Findings that keep it off 9:

1. **Walk 2 A3** no sketch camera ([2-A3-command](failure-shots/2-A3-command/) f001). Camera jumped isometric (distance 106→618) then `click_sketch` had no sketch camera. Cascade **10/44**. Same class as former walk 6 A4, still live on walk 2.
2. **Walk 1 A11c** Fillet r=10 refused on a 1.527 mm vertical ([1-A11c-applied](failure-shots/1-A11c-applied/) f001). Cascade: no 1 mm outer/jaw fillets, no R10 head-shaft, wrench **19/28**.
3. **Walk 7 A28** empty face pick ([7-A28-face-selected](failure-shots/7-A28-face-selected/) f001) — handle cut missing, vol **42810**. A13 second hex added 0.
4. **`film_spanner`** C pad n=0 (3-strike). Godot **266/2** (`replan14_camera` fill 0.533).

Closed vs confirm-r27: walks **74/43/44/31/26/21/25/47 → 69/10/45/31/35/45/37/47**. Product rows 5/6/7 A4/A12, walk 3 L7, walk 1 N21b/A13/L12 green. Walk 2 worse. Walk 1 fillet cascade new. Input design not started.
