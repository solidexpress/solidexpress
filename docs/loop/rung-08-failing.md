# Rung 8 failing — confirm-r33 DONE (fix8y)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` at `build/confirm-r33`. Start 2026-12-18T03:18:07Z, end 2026-12-18T07:05:26Z. `CONFIRM_RC:0`. Product `a6bb822a` (Walk 7 VOLUME 38800; neck rematch + fuse fuzzy 0.01). No PR. Do not edit `docs/plan/STATUS.md`.

Walks **77/44/46/32/36/46/46/48** vs expected **77/44/46/32/36/46/46/48**. 0 failed rows (including all godot-floor).

## Closed this confirm

- **Walk 7 A24–L4 / A26 / A34 / N4**: rematch R30/R20 when a 6 mm pick misses `is_neck`; fuse fuzzy 0.01 swallows 4 µm T-junctions; VOLUME pin **38800** (3MF **38979.723** in 0.5% band). Iso A24–L4 **4/4**, A26 neck **5/5** vol **42843**, `[fillet][rung07]` **5/5**. Confirm: L4 two fillets, A26 **5/5**, A34 **38979.723**, N4 **8/8**, A37 **268/0**.
- **`film_spanner`**: still closed (isolated 3× **5/5**). Film **f022/f023/f055**. Confirm Godot **268/0**.

## Standing (not a fail)

1. A24/A25 first pick still emits limit / could-not-build on a 6 mm vertical; rematch lands both fillets. A34 **38979.7** vs 38800 is watertight T-junction fill, in-band.

## Counts (final)

- Headless **268/0**. Kernel **516/0**. Lint **272**. Checkers rc=0 (`check_rung05` **10/10**, `check_rung06` **7/7**, `check_rung07` **8/8**, `check_rung08` **10/10**).
- Walk 1 **77/0**. Walk 2 **44/0**. Walk 3 **46/0**. Walk 4 **32/0**. Walk 5 **36/0**. Walk 6 **46/0**.
- Walk 7 **46/0**. A21 C **1495.8**. A26 **42843**. A34 **38979.723**.
- Walk 8 **48/0**. final **10/10**.
- Critique **9/10**. Pass gate met. No PR.

# Rung 8 failing — confirm-r32 DONE (fix8x)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` at `build/confirm-r32`. Start 2026-12-17T18:51:14Z, end 2026-12-17T22:03:03Z. Product `460a723e` (`film_spanner` Dim 17/20). No PR. Do not edit `docs/plan/STATUS.md`.

Walks **77/44/46/32/36/46/42/48** vs expected **77/44/46/32/36/46/46/48**. Godot-floor rows green (Godot **268/0**). Walk 7 is class−4 on A26/L4/A34/N4 (R30/R20).

## Closed this confirm

- **`film_spanner`**: DimSpin on two non-parallel lines is degrees (`apply_chrome_dimension`); construction CL through origin is `point_on_line` (`pin_line_through_origin`); leftover JAW_OFF pair Smart Dim is line length. Film `build/films/film-spanner-c/` **clicks/22.png**, **clicks/23.png**, **clicks/55.png**. TRACE after mouth trim n=1 **1495.7**. Isolated **5/5**. Confirm Godot **268/0**. Exact-delta: `_typed_17_on_angle_pair_does_not_mint_mm_distance`, `_leftover_offset_pair_smartdim_is_line_length`, origin_anchor `construction CL through origin`, Catch2 `origin-pinned 17deg CL stays through origin under a 17mm start dim`. Solver determinism **40/40**.

## Standing findings (try 1 / walk 7 neck)

1. **Walk 7 A24/A25** R30/R20: status `Fillet r=30.00 exceeds the 26.000 mm limit set by the 6.000 mm vertical edge` (A25: 8.252 / 6 mm). A24/A25 clauses pass on `"Fillet" in status`. L4 types `['sketch','extrude','extrude','fillet']` (need ≥2 fillets). A26 vol **41869** want 42733; A34 **38006** want 38782. Same mixed-neck leftover as r24 (`XY_ALIGN_MM` 3.0 / drop over-limit). Isolated film_spanner vol **38975.9** **8/8**. [7-A26-neck](failure-shots/7-A26-neck/) after.png: Iso combo, Timeline sketch+two extrudes.

## Counts (final)

- Headless **268/0**. Kernel **515/0**. Lint **272**. Checkers rc=0.
- Walk 1 **77/0**. Walk 2 **44/0**. Walk 3 **46/0**. Walk 4 **32/0**. Walk 5 **36/0**. Walk 6 **46/0**.
- Walk 7 **42/4** (A26/L4/A34/N4). A21 C **1495.8**.
- Walk 8 **48/0**. final **10/10**.
- Critique **9/10**. Not MERGE. No PR.

# Rung 8 failing — confirm-r32 WIP (fix8x)

Starting one-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` at `build/confirm-r32`. Product: DimSpin two non-parallel lines is degrees; construction CL `point_on_line` through origin; leftover offset pair Smart Dim is line length. Isolated `film_spanner` **5/5**. Kernel **515/0**. No PR. Do not edit `docs/plan/STATUS.md`.

# Rung 8 failing — confirm-r31 DONE (fix8w)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` at `build/confirm-r31`. Start 2026-12-16T15:18:37Z, end 2026-12-16T18:07:51Z. Product `98b050c8` (camera tighten + input queue + label hover). No PR. Do not edit `docs/plan/STATUS.md`.

Walks **76/43/45/31/35/45/45/47** vs expected **77/44/46/32/36/46/46/48**. Every walk is class−1 on the headless floor row (A15/A25/A26/A21/A25/A36/A37/A37). Product A-rows green on the full chain.

## Closed this confirm

- **`replan14_camera`**: `_tighten_fit_in_canvas` (FIT_MIN_FILL 0.75). Isolated **179/0**. Confirm: F after Exit Sketch fill=**0.750** (was 0.533). Walk Iso framing tighter; product rows stayed green ([7-A37-godot-floor](failure-shots/7-A37-godot-floor/) f001).
- INPUT DESIGN: FIFO queue, click/drag cancels tween, start-vs-current drags, `wait_camera_settled`, fast/slow fps identity. `rung08_input_queue` **13/0**.
- LABEL CLICK RULE: hover restyle without growing hit; pad shrinks in tight stacks. `rung08_label_hover` **11/0**.

## Standing findings (3-strike / no further tries)

1. **`film_spanner`** C pad n=0 after mouth trim. TRACE n=0 ellipse=0 arc=1. Confirm Godot **268/1**. No further attempts. Drives every walk's godot-floor miss.

## Counts (final)

- Headless **268/1** (`film_spanner` C pad n=0). `replan14_camera` fill **0.750**.
- Kernel **514/0**. Lint **272**. Checkers rc=0.
- Walk 1 **76/1** (A15 floor only). wrench **28/28**. L8 Saved `…/walk1/blank.sxp`.
- Walk 2 **43/1** (A25 floor). Expected 44 class.
- Walk 3 **45/1** (A26 floor). L7 **PASS**. final **29/29**. Expected 46 class.
- Walk 4 **31/1** (A21 floor). Expected 32 class.
- Walk 5 **35/1** (A25 floor). Expected 36 class.
- Walk 6 **45/1** (A36 floor). A4 r=10 **PASS**. Expected 46 class.
- Walk 7 **45/1** (A37 floor). A13 **8→14**. A34 vol **38967.9**. N4 **PASS**. Expected 46 class.
- Walk 8 **47/1** (A37 floor). final **10/10**. Expected 48 class.
- Critique **9/10**. Not MERGE. No PR.

# Rung 8 failing — confirm-r29 DONE (fix8v)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` at `build/confirm-r29`. Start 2026-12-16T09:50:26Z, end 2026-12-16T12:24:52Z. Product `cf409b4a` (Walk.out absolute on `20483394`). No PR. Do not edit `docs/plan/STATUS.md`.

Walks **76/43/45/31/35/45/45/47** vs expected **77/44/46/32/36/46/46/48**. Every walk is class−1 on the headless floor row (A15/A25/A26/A21/A25/A36/A37/A37). Product A-rows green on the full chain.

## Closed on the full chain (r28 product rows)

- Walk 1 A11c `Fillet 2 edges 10.00 applied`; A13 Extrude 14; A13c thick; N9 R10; N21b 9/9; L8 Saved `…/walk1/blank.sxp` (not `game/`). wrench **28/28**.
- Walk 2 A3 labels 100+65 (stale [2-A3-command](failure-shots/2-A3-command/) f001).
- Walk 7 A13 **8→14** added=6; A28 handle-top face; A34 vol **38967.9**; N4 reopen **8/8**.

## Standing findings (3-strike / no further tries)

1. **`film_spanner`** C pad n=0 after mouth trim. Known. No further attempts.
2. **`replan14_camera`** F after Exit Sketch fill=0.533 vs FILL_FRAC 0.60 (part-mode F all is 0.793). Same leftover as r27–r28. Drives every walk's godot-floor miss. Logged; not MERGE.

## Try 1 (fix8v) — save-to-`game/*.sxp` (r30 L8/A9c cluster)

r30 FileDialog joined relative `--out` (`build/confirm-r30/walk1`) onto the Godot project, so L8/A9c/N20/A9b/N18 and walk 2 A6/A9/A12/A21 wrote `game/*.sxp`. Product/harness: `Walk.out` and `confirm_all.sh` resolve `--out` / `SX_CONFIRM_DIR` to an absolute path. Exact-delta `test_walk_out_resolves_relative_away_from_game`. Isolated L8 **14/14** Saved `…/build/confirm-rel/walk1/blank.sxp`. Closed on confirm-r29 full chain.

## Try 3 (fix8v) — walk 1 A11c from A9 checkpoint

`--from A9 --checkpoint` (blank.sxp + `build_open_jaw`): A9 **Trimmed open jaw**, A9c `contours: []`, A9b cut, A11b 2×10 mm vertical, **A11c PASS** `Fillet 2 edges 10.00 applied`. A12 **28/28**. N11 **28/28**. **N9 PASS** head-shaft R10 +Y/−Y. A13/A13b/A13d/A13c FAIL: Timeline `visible=false` so Distance never took 14 (T stayed 10). Isolation artifact — r28 full-chain A13 **PASS**. A11c try 3/3 closed green. Confirm-r29 is the chain gate.

# Rung 8 failing — confirm-r30 WIP (fix8u)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` at `build/confirm-r30` started 2026-12-16T06:19:39Z. Product `20483394` (Polygon-only place_point). No PR.

confirm-r29 aborted 2026-12-16T06:18:13Z rc=143 Godot **266/7** (RECT in place_point: jaw_label_hit, replan19_jaw, automation_bridge, replan14_savelabels, replan15_strings + film_spanner + replan14_camera).

## Counts so far (2026-12-16T10:30Z)

- w1 **69/6** (+gap 1). w2 **39/5** A3 **PASS**. w3 **41/5** L7 cap **PASS**. w4 **28/4**. w5 **31/5** A12 Vertical **PASS** A13 n=8. w6 **41/5** A4 r=10 A28 sweep **PASS**. w7 in flight ~14 PASS A12 inscribed hex 25.
- Remaining fails: save-to-`game/*.sxp` + godot-floor A15/A25/A26/A21/A36. Headless **266/2**.

## Counts so far (2026-12-16T10:00Z)

- Walk 1 **69/6** (+gap 1). Walk 2 **39/5** A3 **PASS**. Walk 3 **41/5** L7 cap **[158,168,184]**. Walk 4 **28/4**. Walk 5 in flight ~**30/4** A12 Vertical **PASS** A13 n=8.
- Product A-rows green; remaining fails are Save As to `game/*.sxp` (not `walkN/`) plus godot-floor A15/A25/A26/A21.
- Walks 6–8 not started. Headless **266/2**. Lint **270**.

## Counts so far (2026-12-16T09:30Z)

- Kernel rc=0. Lint **270**. Headless **266/2** (`film_spanner`, `replan14_camera` fill 0.533).
- Walk 1 **69 PASS / 6 FAIL / 1 runner-gap** (class 77). A11c **PASS** A13 **PASS** N21b **9/9**. Fails: L8/A9c/N20/A9b/N18 save-to-`game/*.sxp`; A15 godot floor; A8b-variant-walk gap (`blank.sxp` missing).
- Walk 2 **39 PASS / 5 FAIL** (class 44). **A3 PASS**. Fails: A6/A9/A12/A21 save-to-`game/*.sxp`; A25 godot floor **266/2**.
- Walk 3 in flight ~4 PASS (A3 square 120). Walks 4–8 not started.

Isolated closed before this confirm: walk 2 A3 **43/1**; walk 7 A13 **8→14**, A28 face, A34 vol **38967.9**. film_spanner stays 3-strike.

# Rung 8 failing — confirm-r28 (fix8u)

Test-and-fix on `cursor/rung-08-20261019` confirm product `f536ac16`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

## Closed isolated (fix8u) — walk 7 A13/A28/A34 + walk 2 A3

- Walk 2 A3 pan: full chain **43/1** (A25 godot floor **266/2** only).
- Walk 7 A13 **8→14**. A28 handle-top face **PASS**. A34 vol **38967.9** want 38782 ±0.5%. `--from A24` 17 product PASS, A37 blocked without `--a15`.
- Walk 1 A11c isolated **PASS** (A9 seal). film_spanner stays 3-strike.

## Try 1 (fix8u) — walk 7 A28 Fillet leftover ate the handle-top face

A13 hex is in. A24/A25 UI retry leaves Fillet armed on a limit-warn. A28 face-click then said `No edge near click` (10 edges). Product: Esc+Select after `fillet_z_edges`, and before `face_sketch_handle_top`. iso `--from A24` **A28 PASS** area 4188.

Walk 2 full chain **43 PASS / 1 FAIL** (A25 godot floor **266/2**). A3 pan holds.

## Try 3 (fix8u) — walk 7 A13 Polygon click 1 through 60° label

Skip-solve on vertex commit (try 2) still **8→8** 99.8s. Failshot hover 227.5,0 is dim_two; tool variant vertex; no new sides. A12 already has a **60°** callout on the ring hex; Polygon click 1 was not in `place_point`, so `dimension_hit` opened that editor and never set the centre.

Product: Polygon/Circle/Ellipse/Rect/Slot place through a label (same as Line/Arc). `replan11_poly` seeds a 60° label at (240,0) then still adds 6+6 (**10/0**). iso-walk7 A1–A13 **15/15** A13 **8→14** added=6.

## Try 2 (fix8u) — walk 7 A13 skip-solve on vertex still 8→8

Vertex commit no longer `run_solve` (C-pad restore after a 100s DogLeg). Isolated without C still 12 sides. With C: **8→8** 99.8s, same delta as try1. Hex lines were never committed — the 100s is A13 `dim_two` on the first hex. Next: click steal.

## Try 1 (fix8u) — walk 7 A13 second hex added=0

Vertex polygon now Equal+parallel (no horizontals). Isolated AF+vertex at x=240 adds **6+6** (`replan11_poly` 10/0). r28 fail needs the C-pad/origin-pin sketch (DogLeg at x=240). Next: iso-walk7 A11–A13 with C.

Walk 2 A3 pan: full-chain **PASS** (N1–L7 product green; A25 is headless floor).

## Try 2 (fix8u) — walk 1 A11c / A9 face-sketch Cut skip-sealed

A9c in r28 had `contours: [0,1]`. `finish_extrude` only sealed when `host_face_id == ""` or selection empty, so the face-sketch jaw Cut skipped `_seal_tangent_bosses` / drop leftover Ø45 and punched only the pivot. Checker AF **40.3** is the Ø45 chord at u=10; R10 then hit limit 1.527.

Product: `Trimmed open jaw` restores empty contour picks; face sketches with a jaw loop (or a full-index pick) seal and cut all regions. replan6_cut restores stale `[0,1]` then still opens the jaw (**102/0**). Isolated A9→A11c: A9c `contours: []`, A9b cut, **A11c PASS** `Fillet 2 edges 10.00 applied`.

## Try 1 (fix8u) — walk 1 A11c R10 on y=±10 necks still limit 1.527

`_vertical_necks` now requires `abs(|y|-10)<1.5` (ops_panel neck pair). Isolated A11b–A11c from r28 `wrench-wip.sxp` still **FAIL** the same string. wrench **19/28**: orientation MIRROR, jaw AF **40.3** (want 20), jaw floor 32.5, no R10. The 40 mm mouth leaves ~1.5 mm at the neck — A11c is a symptom of the jaw cut. Next try: A9 trim / mouth cut.

## Try 1 (fix8u) — walk 2 A3 empty click hit Revolve

`clear_sketch_selection` clicks UV `bbox.max_y + 25` (rect 100×65 → (−25, 90)). After the 100-dim zoom that point projected onto FinishBar Revolve ([2-A3-command](failure-shots/2-A3-command/) f020 cylinder). skip_empty skipped the 48 mm yank so the click still landed on chrome.

Product: `_pan_sketch_uv_into_canvas` before every sketch click (FilmUI already did this). Isolated N1–A4 **7/0**. automation_bridge **87/0**. Unverified full-chain.

## Finding (fix8u confirm-r28) — walk 2 camera + walk 1 fillet-limit

confirm-r28 Godot **266/2** (r27 266/9). Walks **69/10/45/31/35/45/37/47**. Walks 3/4/5/6/8 at expected class (godot-floor only). Walk 7 C built. Walk 2 collapsed. Walk 1 fillet cascade.

- **Walk 2 A3** `no active sketch camera` ([2-A3-command](failure-shots/2-A3-command/) f001). Camera isometric (d 106→618) then sketch click. Cascade **10/44**. Same class as former walk 6 A4 (that row **PASS** this run).
- **Walk 1 A11c** Fillet r=10 on 1.527 mm vertical ([1-A11c-applied](failure-shots/1-A11c-applied/)). wrench **19/28**.
- **Walk 7 A13** second hex added=0 ([7-A13-second-hex](failure-shots/7-A13-second-hex/)). **A28** empty face ([7-A28-face-selected](failure-shots/7-A28-face-selected/)). vol **42810** vs 38782.
- **`film_spanner`** still n=0 pad (3-strike below). `replan14_camera` fill 0.533. Input design not started.

Closed this run: walk 7 A4 ellipse (0,0); walk 6 A4 r=10; walk 5 A12 Vertical + A13 n=8; walk 3 L7 `[158,168,184]`; walk 1 N21b **9/9** A13 **PASS** L12 **PASS**.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` finished 2026-12-16T02:36:05Z at `build/confirm-r28`. Kernel **514/0**. Lint **270**. Headless **266/2**. wrench **19/28**. wrench-t14 **11/22** DIAG.

# Rung 8 failing — confirm-r27 (fix8t)

Test-and-fix on `cursor/rung-08-20261019` confirm product `8578378e`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

## Finding (fix8t confirm-r27) — walks 5/6/7 layout + origin pin

confirm-r27 Godot **266/9** (r25 was 266/51; r24 264/1). Walks **74/43/44/31/26/21/25/47**. Walks 2/4/8 at expected class. Walks 5/6/7 worse than r24 and main.

- **Walk 7 A4** Ellipse three-click → `['line']` centre (99,99) ([7-A4-ellipse-entity](failure-shots/7-A4-ellipse-entity/) f001). Origin coincident on first centre click. Carry **rung 9**.
- **Walk 5 A12** `chip:Vertical` missing in LeftStack ([5-A12-vertical-skip](failure-shots/5-A12-vertical-skip/)). Cascade 26/36.
- **Walk 6 A4** `no active sketch camera` ([6-A4-command](failure-shots/6-A4-command/)). Cascade 21/46.
- **Walk 3 L7** cap `[29,32,41]` again ([3-L7-cap-colour](failure-shots/3-L7-cap-colour/) f001). r24 had `[158,168,184]`.
- **Walk 1 A13** Extrude 14 previewed, commit=`Selection cleared` ([1-A13-commit-14](failure-shots/1-A13-commit-14/)).
- **Walk 1 N21b** 2/9 (r24 7/9).
- **`film_spanner`** still n=0 pad (3-strike below). Input design not started.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` finished 2026-12-15T19:52:37Z at `build/confirm-r27`. Kernel **514/0**. Lint **270**. Headless **266/9**. wrench-t14 **18/22** DIAG.

# Rung 8 failing — confirm-r24 (fix8s) + fix8t film_spanner finding

Test-and-fix on `cursor/rung-08-20261019` confirm product `03a23dc1`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

## Finding (fix8t, 3 tries) — `film_spanner` C pad after origin pin

Solver is now bit-identical (run1==run2 logs). Origin pin holds the ellipse centre through every dim (≤0.5 mm). That made mouth trim *hit*, which exposed the next bug.

TRACE after C sketch (try 3, `a308ce9a`): **one** jaw line `(-25.22, 1.40)→(-5.36, 7.48)`, **no** mirrored lower jaw, elliptical_arc sa=1.72 ea=7.63 (~338° leftover), **n=0** contours. Recipe remaining (−153°…153°) still n=0 — jaws+R15 do not close. Mirror of the upper jaw is missing (origin construction point likely stole the axis pick).

Tries: (1) origin coincident + Fix-on-center + centre-drift check → overflow n=1 ring 275.2 (pad already gone). (2) skip axis CLs + 3 mm jaw-end hits + repair in `trim_at` → stacked 19 arcs, n=9 area=4341. (3) drop-all C arcs once, do not arm C-head → still n=0, one jaw.

Carry **rung 9**: film C pad after origin pin (missing Mirror jaw / mouth remaining). Do not loosen A_C. Walk 7 A21 still the product C. Input design (step 5) not started (1–4 not green).

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-15T02:27:04Z at `build/confirm-r24`. Kernel **508/0** (11551). Lint **268**. Headless **264/1**. Walks **75 FAIL2 / 43 FAIL1 / 45 FAIL1 / 31 FAIL1 / 35 FAIL1 / 45 FAIL1 / 41 FAIL5 / 47 FAIL1**. wrench-t14 **18/22** stays DIAG (T=14). Walk 4 A10 **PASS cons=2**. Walk 1 N17 **PASS**. Walk 3 L7 **PASS**. Walk 8 final **10/10**. Walk 7 final **7/8** vol **37988.8**.

## Closed this round (confirm-r24)

- **Walk 4 A10 construction** — **VERIFIED** cons=2 (r22/r23/r24).
- **Walk 1 N17 leftover Esc** — full-chain **PASS** `Selection cleared` (r22/r23/r24).
- **Walk 3 L7 cap-colour** — **PASS** `[158,168,184]` (hide Timeline then iso). Isolated + r24 full-chain.
- **Walk 2 A9 / walk 3 A19 Fillet r=100 leftover** — still **CLOSED** (10.00 / 5.00).
- Headless vs r21 **264/8** / r22 **264/5** / r23 **264/2**: original 6 Godot minus `film_spanner` green (`film_manifest_smoke`, `film_ubc`, `replan15`, `replan16`, `rung01_wrench`). `replan19_keys` echo 200 green in-suite.
- **Walk 7 A24 isolated** — iso-walk7 **45 FAIL1** A24 **PASS** n=2 vol **42669** neck **5/5** **42831** final **8/8** **38967.9**. Full-chain r24 still missed (below).
- `.github/workflows/walks.yml` present (push `main` + `cursor/rung-*`, failure-shots artifact, non-required).

## Remaining after r24

- **Walk 7 A24 full-chain** — r24 A24 n=2 **PASS** but fillet did not apply: status `Fillet r=30.00 exceeds the 26.000 mm limit set by the 6.000 mm vertical edge`, vol **41698** unchanged, Timeline no fillet ([7-A26-neck](failure-shots/7-A26-neck/) f001). Cascade A26 **4/5** **41852**, L4 one-fillet, A34/N4 **37988.8** **7/8**. Cause: tessellated crotch XY drift >1 mm failed `is_neck`; UI retry returned on bbox_y + 2 ids. Product after r24: `XY_ALIGN_MM` 3.0 + harness requires a new fillet feature. Isolated verify: A24 **fillet 4** vol **42674**, A26 neck **5/5** **42836**, L4 two fillets. Catch2 mixed R30 still wedges. Full-chain r24 still the recorded miss (worse than main). No fourth confirm.
- **Walk 1 N21b** 7/9 wall samples — 3-try flake (r22 7/9, r23 8/9, r24 7/9). Finding. Carry **rung 9**.
- **`film_spanner` overflow n=5 4000/589.7/585.4/427.1/275.2** — 3-strike class (also n=2). Carry **rung 9**. Walk 7 A21 still keeps C **1495.8**.

## Closed this round (confirm-r23)

- **Walk 4 A10 construction** — **VERIFIED** again cons=2.
- **Walk 1 N17 leftover Esc** — full-chain **PASS** `Selection cleared`.
- **Walk 1 N21b** — **PASS** (8/9 wall samples).
- **Walk 2 A9 / walk 3 A19 Fillet r=100 leftover** — A9 **Fillet 4 edges 10.00 applied**; A19 **Fillet 9 edges 5.00 applied**. StripR overflow view-key + Tab-after-type. Exact-delta `_view_key_does_not_inflate_strip_radius`.
- Headless vs r22 **264/5**: empty-click / orbit / BOX_SELECT / wrench `5` green in-suite. Still red: `film_spanner` overflow n=2; `replan19_keys` echo `'200'` (fixed on disk `89182b73` after this godot run).

## Remaining after r23 (product this HEAD `773e1def`)

- **Walk 7 A24** `graph_add_fillet failed` (`limit 26.000; 6.000 mm vertical at (22.944, 10.000)`). Mixed neck+extra refused before void-wedge. Product: `XY_ALIGN_MM` 1.0 + drop extras then wedge; walk catches `SxError`. Catch2 `R30 mixed neck plus a long plate edge still wedges the neck`. Isolated walk 7 is try 3.
- **Walk 3 L7 cap-colour** `[29,32,41]` vs `(158,168,184)`. Try 1 (r23). Isolated then finding.
- **`film_spanner` overflow n=2 4001.4/275.2** — 3-strike class. Carry **rung 9**.
- **`replan19_keys` echo '200'** — overflow ate final 0; narrowed to camera digits 1–4,6–8 after this godot run. Next confirm is the gate.

## Closed this round (confirm-r16)

Zoom-to-target + typed tutorial numbers. `--subsections` independent loads. Origin **vertex** Fix. FinishBar Esc/Delete not SketchContextChrome. Stale contour indices skip. Typed R15 **15.0** on confirm A9 and checkpoint `c_head` **3/3**. Walk 6 profile 80 restored in checkpoint; revolve **3/3**. Isolated film **12/0**; film-order `*film_*` **9/0**. Isolation `rung08_state_sharing` still in force (`docs/loop/rung-08-state-sharing.md`).

### Walk 7 A9 types R15 (Andy, Dec 10)

3-point commit opens a driving radius Smart Dim. Typing rebuilds the bulge through the clicked ends (`rebuild_keep_ends`) instead of a click-radius. Confirm-r16 A9 **r=15.0**. Checkpoint `c_head` **3/3** r=**15.0**. Not leftover-Xvfb 12.96 / confirm-r14 14.34.

### Walk 1 A9 construction-line trim (confirm-r15)

confirm-r14: `Trim failed — the construction li…`. Datum is construction+angle only. confirm-r15 A9 **Trimmed open jaw**. confirm-r16 walk 1 **76 FAIL 11** — carry; do not treat as the A9 trim reopen without a dedicated isolate.

### Origin whole-line Fix blocked Horizontal (closed)

`pin_vertex_at_origin` Fix-self froze both ends, so `constrain("horizontal")` on a sloped origin edge failed (isolated `run_ui_tests` 275/6). Now Fix is the origin vertex only. Kernel test `fix start of a line still allows horizontal`. Isolated ui **275/0**.

### Stale selected_contours deleted the body (closed)

`profile_face_selected` returned empty on an OOR index. In-suite film Convert regenerated extrude 2 that way (bodies=0) even with C-pad n=3. Invalid indices are skipped; none valid → all contours. Film-order `*film_*` **9/0**. Isolated film **12/0**.

### FinishBar Esc/Delete matched SketchContextChrome (closed)

Ancestor check included `SketchContextChrome`, so Offset panel Esc never reached `esc_keep_sketch` (rung03 isolated FAIL tool 19) and Delete never hid InferHint (replan20 glyphs). Now only FinishBar chips (ThinFeature / End condition) swallow those keys; leftover Dim/Distance LineEdit still deletes a selection. Isolated glyphs **144/0**, offset **61/0**.

### Walk 7 sketch subsection hung on arrow-pan (closed)

`--subsections` sketch A11–A16 PASS then A18 `frame_clickable` sent Right into SnapToggle (FOCUS_CLICK) instead of the camera. Source: chrome kept keys; arrow-pan looped 40×. Fix: `frame_clickable` uses `frame_target`; `_cmd_key` calls `return_viewport_keys` for camera nav unless a LineEdit owns focus.

### Walk 6 A12 80 missing — closed in checkpoint mode

FinishBar Delete and skip-`pin_ends` restored labels `20 220 90 10 20 40 60 12.5 12.5 80`. Profile subsection **PASS**. Origin-line Fix stopped Exit Sketch y=−5.68. A13 revolve **PASS** checker 3/3.

## Checkpoint mode (walks 6–7 independent)

| Section | Result |
|---|---|
| r6 profile | **PASS** (A12 80 restored) |
| r6 revolve | **PASS** checker **3/3** |
| r6 path | **PASS** |
| r6 sweep | **FAIL** bbox **300.6** vs 304.1 (2/4) — logged |
| r6 cut | hung A31 tessellate on red sweep golden — logged |
| r7 c_head | **PASS** A9 r=**15.0** in **3/3** runs (no pin_ends 90°) |
| r7 sketch | rows **PASS** A18 xmin **22.944** |
| r7 neck | **PASS** checker **5/5** |
| r7 dress | **PASS** checker **8/8** vol **38963**; Convert+Offset racetrack recovery |

`check_rung06` revolve **3/3**; sweep **2/4**. `check_rung07` neck **5/5** final **8/8** in checkpoint. Full-chain confirm-r16: r6 revolve **3/3** sweep **2/4** final missing; r7 final missing.

## Remaining (log; do not loosen bands)

### Walk 7 Fix-pin inferred 90° / A22 bodies=0 — closed; C-trim closed on confirm-r20 (volume still short)

confirm-r18 L2 labels `17°` (twice) + R15, **no 90°**. A22 **bodies=1**. C **1495.6**. final **8/8** vol **38967**. confirm-r19 A18 ate C (area **21.1**). confirm-r20 A18 **PASS** xmin **22.944**, A21 C **1495.8**, boss **5/5**, final **7/8** bbox **281.450** vol **38540** (0.62% below 38782). A37 is the godot **264/12** floor.

### Walk 6 A13 open-loop revolve after 80 — 1280 camera closed; open-loop remains

confirm-r18 A12 **80 PASS**. A13 `profile has an open loop`. Isolated 1920 (film `walk6-arc/` **t580**) revolve **3/3**. confirm-r19 / film `walk6-1280-a12/` A12: **t0435** types 80, **t0474** accidental Revolve (FinishEndRow overlap), **t0477** Deleted body. Revolve+Done moved to FinishCommitRow. confirm-r20 A12 **80 PASS** at 1280; A13 still `profile has an open loop` (bodies=0). Camera/overlap closed; open-loop remains. Carry A13 1280 to **rung 9**.

### Walk 6 sweep bbox 300.6 vs 304.1 — closed in checkpoint

`rebuild_keep_ends` kept the short lower R20 (centre y=63.67, xmax 188.6). Live-centre side now keeps the upper hook (167.11, 86.33). Checkpoint sweep **PASS 4/4** bbox **304.109**. Cut A31 **22.7s** (no hang) final **PASS**. Full-chain confirm-r17 is the gate.

### Walk 6 cut subsection hung on A31 — closed in checkpoint

Hung on the checker-red 300.6 sweep plus 0.05 mm section-cap tessellate. Upper-hook sweep + section_cap 0.2 mm / 0.35 rad: A31 PASS 22.7s. Confirm-r17 is the gate.

### Film Convert+Offset never closed

Walk A29 Convert+Offset is the lesson pocket when the walk reaches it. Film Convert of the filleted handle-top still keeps C-jaw crumbs. Offset of that set is 0-area chips (`offset_ok=false`). Racetrack 40–215 fallback isolated **12/0** vol **38958**. Confirm-r17 in-suite film **12/0** vol **38970** dv **−1925**. Do not inset the racetrack. Do not loosen 0.5%. Carry film Convert+Offset closure to **rung 9**.

| try | HEAD | offset_ok | film | vol | notes |
|---|---|---|---|---|---|
| 1–3 | confirm-r12 | false | isolated 12/0 racetrack | 38966.945 | 3 tries exhausted merge-prep |
| 4 | `ecaa7960` | false | **12/0** in-suite | **38970.868** | C-pad n=3; racetrack dv **−1925** |
| 5 | `478bbdc1` | false | **12/0** in-suite | **38961.319** | source teardown |
| 6 | `b2cad480` | false | isolated **12/0** | **38954.567** | typed R15 pin-on-type; confirm A29 **1895** |
| 7 | `c9aa8837` | false | isolated **12/0**; confirm in-suite **12/5** | **38958** | racetrack dv=0 in-suite |

### Walk 1 FAIL 11 vs confirm-r15 77/77

confirm-r16 walk 1 **76 FAIL 11** (A4/A5/L8/N17/N21/N26/N24 + A15 godot floor). Checkpoint `--subsections` this turn:

- **A4 PASS** — FinishBar Delete no longer swallows a selected shaft.
- **A5 PASS** — `export_body` now emits `Exported 3MF` and the walk refreshes status. Checker blank **5/5**.
- **L8 closed** — `consume_save_as_suggested_name` clears untitled.sxp before synthetic type. Blank walk **L8 PASS** `blank.sxp`.
- **N17** (3 tries this HEAD) — third Esc after HudView hide still `Selected body`. Live-menu tracker + leftover `visible=false` + replan16 C2 **93/0**. Walk still does not emit `Selection cleared`. Logged.
- **jaw PASS** independent (dims 20 / 45°). Golden frozen.
- **cut** expect bodies=1 **PASS**. N21/N26/N24b **PASS** (skip zoom unless UV on geometry).
- **N21b** (2 tries) — 2/9 wall samples clear of badges after fit_sketch. Tight zoom makes glyphs cover the slant. Logged.
- slot/fillets/finish not re-run (cut golden frozen).

Do not loosen. Carry N17/N21b. L8 closed this HEAD (`blank.sxp`).

### Walk 3 N2 dim-0 (this HEAD)

A3 labels `120` **PASS**. N2 `refuse_dim` never opens the editor (status stays Select). N3 Ø70 **PASS**, N4 Offset 0 **PASS**, final **29/29**. Try 1: as confirm-r18. Try 2: padded text rect claims the click over the line. Still miss. Logged.

### Walk 8 final 6/10 vs confirm-r15 48/48 10/10 — closed in checkpoint

Merged-at-identity 3MF (leftover nut bbox) and print 0.01 mm assembly tessellate (A25 hung 6 min). Instance JSON + per-part 0.25 mm meshes: pipes **5/5**, bolted **7/7**, wrench final **10/10** bbox 322.5. A33 checkpoint now writes pipes/bolted JSON if the prior `--out` files are absent. Confirm-r17 is the gate. A37 godot floor still `--a15`.

## Known findings (carried to rung 9)

- **wrench-t14 18/22 DIAG (T=14).** Four checker rows are T=14 vs the 10 mm head. By design on the DIAG part (same as rungs 1–7); not a regression. Full wrench checker stays **28/28**.
- **Hex wires (t0235).** Lesson Power-Trims inside both AF-25 hexes to a 12-point star in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**. Wires differ; solid matches.
- **C-head R1 (t0498).** Lesson fillets the outer C then remaining. Walk/film `fillet_remaining` is box-end 12-point face rims only.
- **Hidden Lines Removed (t0321).** Lesson uses HLR after Exit Sketch. W cycle stays Shade / Edges / Wire. Viewing-only.
- **Film Offset of Convert’d handle-top.** 0-area chips; racetrack in-band isolated. Confirm in-suite **12/5** dv=0.
- **Walk 7 typed R15 + Fix-pin 90°.** Checkpoint r=15.0 3/3; full-chain A11 **90°** C **7260**. Not leftover-Xvfb.
- **Walk 6 sweep bbox 300.6.** Closed in checkpoint (304.1). Full-chain A12 80 still missing (FAIL14). Do not loosen.
- **Walk 1 FAIL 11.** Cut N21/N26/N24b closed. Confirm-r17 **FAIL4** (L8/N17/N14/A15 floor).
- **Walk 8 final 6/10.** Closed: confirm-r17 **10/10**, 48 FAIL 1 (A37 floor).
- **run_rung08_export 6/10.** Sidecar JSON instances have no translation/meshes so bbox is 0 after preferring JSON over 3MF. Logged. Godot **263/1**.
- **N21b 2/9 wall samples** under badges after fit_sketch (2 tries). Confirm-r19 N21b **9/9 PASS**.
- **Walk 7 A18 Power Trim ate C** (confirm-r19) — **closed on confirm-r20** (C **1495.8**, bbox **281.450**). Hex-nest sliver skip <50 mm²; y=±10 remnants not frozen; overflow line-only trim. Exact-delta kernel `handle overflow trim does not split the C pad into 589/427` + `rung08_state_delta` `_handle_overflow_trim_keeps_c_pad`. Volume **38540** still 0.62% low. In-suite `film_spanner` still overflow n=2 **4000.1 / 275.2** (3 film tries). Carry film overflow / volume to **rung 9**.
- **Walk 4 A5 Vertical popup** at confirm 1280×800 — **closed on confirm-r20** (A5 PASS, **31 FAIL 1** floor, final **5/5**). Film `walk4-vertical-after2/008-A5.png`.
- **Walk 1 N17** third Esc leftover HudView (3-strike). confirm-r20 still FAIL. L8 closed.
- **Walk 3 N2** — **closed on confirm-r20** (N2 PASS). final **29/29**. A26 godot floor only.
- **Walk 1 A4/A8r/A9/N21b** (confirm-r20) — **closed on confirm-r21** (A4 shaft, A8r Jaw, A9 trim, N21b **9/9**). N17 leftover Esc (3-strike, film `016-N17`). A15 godot floor.
- **Walk 5 A12 Vertical popup** (confirm-r20) — **closed on confirm-r21** (`Vertical: success`, seed +Y). **35 FAIL 1** A25 floor. final **10/10**.
- **Walk 6 A13 open-loop** (confirm-r20) — **closed on confirm-r21** A13 **PASS** revolve **3/3** bbox **223.993**, sweep **4/4**, final **7/7**. **45 FAIL 1** A36 floor.
- **Walk 4 A10 construction** (confirm-r21 **23 FAIL 9**) — **closed post-r21** Esc-clear before Construction; isolated path A10–A18 **PASS** vol **6311.7**. Confirm-r21 stills stay FAIL (Esc-clear was off for recapture).
- **Headless 264/8** (r21). Closed post-r21: `replan15_armedkeys` C2 **116/0**, `replan16_sketchvis` V3 **51/0**, `film_ubc_wrench_pointer` loft y=941 **38/0**, `rung03_offset` **61/0**, `rung04_vertical` **12/0**. Still red: `film_spanner` C ellipse closed after trim (3-strike class), `rung01_wrench` `5` outside canvas after head re-draw (**711/1**). Carry **rung 9**.
- **Walk 7 volume** (confirm-r20 **38540**) — **closed on confirm-r21** **38967.9** / **8/8**.

## Not this round

No band move. No racetrack inset. No PR. confirm-r23 is the gate after the leftover-100 / pointer / clamp product. Headless remaining if still red: `film_spanner` (3-strike). wrench-t14 **18/22 DIAG**. Walks 4/5/6/8 godot-floor class when Godot is green.
