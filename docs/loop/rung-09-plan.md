# Rung 9 plan — SOLIDWORKS Lesson 2 Assembly (Tutor2)

**PLAN only, no product code.** One BUILD agent implements this in order, one
commit per work package, on the branch it is given. Push that branch. Do not
open a PR. Source: [Learn SOLIDWORKS Lesson 2: Assembly](https://www.youtube.com/watch?v=au8Vdnw-XyU)
(Tutor2). Everything from the lesson is in [`rung-09-prep.md`](rung-09-prep.md),
the stills in [`rung-09-frames/`](rung-09-frames/), and below. Do not re-watch
it. The 2009 movie was IP-blocked on the prep VM; labeled schematics plus 2026
help are the source of truth until a pixel dump exists — then **frames win**.

Model: `rung-07-plan.md` package shape (goal, files, change, line delta, one
cheap check, revert). Part / frame / walk like `rung-03-plan.md`. Same machinery
(`tools/walk/` `Rung`, `automation-bridge.md`).

**P19 scope** (reordered-master-roadmap; `/workspace/sx-prep` was not on the
prep VM; skip list is from the launch brief). This rung does **not** implement
WP1, WP2, WP3, WP7, WP8, WP11, WP12. Kept: **WP4, WP5, WP6, WP9, WP10**.

| Skipped | Why (foundation-first) |
|---|---|
| WP1 Hidden Lines Visible / Removed | Chrome. visual-survey #15. Walk uses Iso / key 7. |
| WP2 Display states | Chrome. Lesson epilogue only. |
| WP3 Color of a part | Viewing-only. |
| WP7 Film | Film is a post-rung pass, not this BUILD. |
| WP8 Film tests | same |
| WP11 Extra confirm / chrome | WP10 is the pass. |
| WP12 Poster / website card | same |

`check_rung09.py` lives in **WP4** because P19 dropped WP1 (the usual checker
slot). Do not recreate WP1.

**Frames are mandatory evidence.** Every view, plane, dimension, mate selection
and expected on-screen state below cites a file in `docs/loop/rung-09-frames/`.
Where 2026 help and the 2010/2011 classic disagree, **classic R5 fillet** wins
(prep Decision); say so. Where frames and prep disagree, **follow the frames**.

## Where we are

Baseline: `main` after rung 8 #286 + P01 #287 (post-rung-8 cleanup branch).
Rung 1 walk 77/77. Rung 2 44/44. Rung 3 46/46. Rung 4 32/32. Rung 5 36/36.
Rung 6 46/46. Rung 7 46/46. Rung 8 48/48. Headless 268/0
(`docs/loop/rung-08-result.md` confirm-r33). `tools/test_walk_registry.py`
freezes those eight row lists.

Rung 9 goal: build Tutor2 with the **named tools in the lesson’s order**, by
clicking, insert it with Tutor1 into a New Assembly, mate edge then faces, and
end on an assembly that passes `tools/check_rung09.py` at every stage.

Pass bar (all of):

- Tutor2 one solid. Bbox **120 × 120 × 90** mm, min `(−60, −60, 0)`. Wall **4**.
  Lip offset **2**, cut **20**. Fillet **R5** on the four vertical corners (not
  R10). Open at **+Z**.
- Nested assembly: one Tutor1 + one Tutor2. Combined bbox **120 × 120 × 90**.
  Three mates: edge coincident (lip), face coincident right, face coincident top.
- Every checklist row PASS (no `FAIL`, `PARTIAL`, `BLOCKED`, `runner-gap`).
  Critique ≥ 9 (rule at the end).
- On the same build: walks 77/44/46/32/36/46/46/48, `check_rung01`…`08` at
  their bars, `check_rung09` at every stage, headless `0 failed`.

Whole-plan acceptance is **WP10**. Earlier packages run the one cheap check they
name. They do not run `make test`, `make test-godot`, `confirm_all.sh`, or a
walk without `--dry-run`.

## Frame (decision, not a question)

Same axis map as rungs 3–8. Front = XY (normal +Z). Extrude +Z. Units MMGS.

| Item | Tutorial | SolidExpress |
|---|---|---|
| Sketch | Front, Center Rectangle 120×120 at origin ([01-t2-base.jpg](rung-09-frames/01-t2-base.jpg)) | Datum Front. `rail:Rect` Center. Smart Dim 120, 120. |
| Base | Blind **90** | Extrude New, Blind, type 90. `Z 0..90`. |
| Fillet | Four vertical corners **R5** ([02-t2-fillet.jpg](rung-09-frames/02-t2-fillet.jpg)). 2026 help R10 is mutant | Fillet 5, four Z-edges. Zoom first. |
| HLV / HLR | After fillet, then before shell ([03-hidden-lines.jpg](rung-09-frames/03-hidden-lines.jpg)) | **Out of scope (WP1).** Iso / key 7. |
| Shell | Remove **front**, thickness **4** ([04-t2-shell.jpg](rung-09-frames/04-t2-shell.jpg)) | `strip:shell`, face z=90, 4. |
| Lip | Thin-wall front face. Convert outer. Offset **2** Reverse. Cut Blind **20**, Flip to outer band ([05-t2-rim-cut.jpg](rung-09-frames/05-t2-rim-cut.jpg)) | Face sketch on the 4 mm rim. `rail:Convert`, `rail:Offset` 2 Reverse, Cut 20. |
| Color | Viewing | **Out of scope (WP3).** |
| Insert | New Assembly. Tutor1 left, Tutor2 right ([06-asm-insert.jpg](rung-09-frames/06-asm-insert.jpg)) | File → New Assembly. Insert two `.sxp` (no goldens in git). |
| Mate 1 | Coincident **top back edge of Tutor1** ↔ **outside edge of the lip on the top of Tutor2** ([07-mate1-edges.jpg](rung-09-frames/07-mate1-edges.jpg)) | New edge coincident (WP9). Not two faces. |
| Mates 2–3 | Coincident rightmost faces, then top faces ([08-mate-faces.jpg](rung-09-frames/08-mate-faces.jpg)) | `plane_coincident`. Flip if stacked wrong. |
| Display states | Tutor2 Hidden Lines Visible ([09-display-states.jpg](rung-09-frames/09-display-states.jpg)) | **Out of scope (WP2).** |

**Classic vs 2026.** Fillet **R5**. Shell front 4, offset 2, cut 20, bbox 120×120×90 are the same in both.

**Tutor1** (already locked, not re-litigated): 120×120×55, wall 1, back open,
`check_rung03.py final` 29/29.

### Pass-bar numbers (prep analytic; replica in WP4)

| Stage | Meaning | AABB | Volume (analytic) |
|---|---|---|---|
| `t2_base` | 120×120×90 | 120×120×90 | 1 296 000 |
| `t2_fillet` | + R5 ×4 vertical | 120×120×90 | 1 294 069 |
| `t2_shell` | shell 4, open +Z | 120×120×90 | replica |
| `t2_rim_cut` / `final` | offset 2, cut 20 outer band | 120×120×90 | replica |
| `asm_insert` | 2 instances, no mates | n/a | n/a |
| `asm_mates` | 3 mates, nested | **120×120×90** | n/a |

Mutants that must fail: Blind 50 (Student Guide leftover), fillet R10 as the
only fillet (volume / inner opening, not bbox), shell the **back**, offset 5
(Tutor1’s number), cut 90, boss-out assembly (Z > 90).

## Work packages

Modeling first (WP4 checker+fillet, WP5 shell, WP6 lip, WP9 insert+edge mate),
then walk + full pass (WP10).

### WP4 — Checker `check_rung09.py` + fillet land-green

Goal: stages `t2_base`, `t2_fillet`, `t2_shell`, `t2_rim_cut`, `asm_insert`,
`asm_mates` with the numbers in the frame table. Unit tests use a stub, not the
app. Pin volumes from an OCCT 8.0.1 replica of the kernel calls (box, R5×4
vertical, `MakeThickSolidByJoin` remove +Z thickness 4, outer-band cut 2×20).
If a volume differs from the prep analytic by more than 0.2 %, put the OCCT
number in `VOLUMES` and say so. Do not widen the band to skip the replica.
Fillet land-green: click-built 120×120×90 + R5×4 exports and `t2_fillet` exits 0.

Files: new `tools/check_rung09.py`, `tools/test_check_rung09.py`. `Makefile`
`test-tools` gains the unit file. Reuse `tools/solid.py`. Optional
`game/tests/lib/tutor2_fixture.gd` reading `SxChecker.run("rung09", ["params"])`.
`game/tests/run_rung09_fillet.gd` + `packaging/ci/suites.d/rung09_fillet.suite`
(`tier=full`) only if the click path is not already covered by an existing
rung-2/3 fillet suite on a 90 mm box — prefer a new suite so 90 and R5 are
typed.

Change: `PART` holds `SIDE=120`, `H=90`, `R=5`, `WALL=4`, `OFFSET=2`, `CUT=20`,
`OPEN="+Z"`, `TOL=0.2`. Volume band 1 % until the replica, then 0.5 %.
`STAGES` match the checkpoint names. `params` prints JSON. R10 / H=50 / wall=1
mutants fail.

Expected delta: about +400 lines.

Check: C-py `test_check_rung09.py` red on the missing module, then green. C-one
`--only 'rung09_fillet'` (or the named suite) exports `t2_fillet` 0. Then C-one
a rung-3 fillet suite (Tutor1 R5 unchanged).

Revert: revert if C-py is still red after two attempts.

### WP5 — Shell front, thickness 4

Goal: Faces-to-Remove = the **+Z** face of the WP4 solid. Thickness **4**.
`check_rung09.py t2_shell` exits 0. HAVE `strip:shell`; this WP is the click
suite plus any glue the red test finds (wrong face, thickness default 1).

Files: `game/tests/run_rung09_shell.gd` + `packaging/ci/suites.d/rung09_shell.suite`
(`tier=full`). Catch2 only if a kernel glue bug shows up.

Change: from the filleted box, Shell 4, click z=90, OK. One body, open +Z,
back wall 4 mm. Export, `t2_shell` 0. Shell of the back (Tutor1 move) is a
mutant.

Expected delta: about +120 lines of test. Product 0 if green on first try.

Check: C-one `--only 'rung09_shell.suite'` passes. Then C-one a rung-3 or
rung-5 shell suite (back-open / pipe reshell unchanged).

Revert: revert the test commit if it stays red after two product-fix attempts.

### WP6 — Convert + Offset 2 on the narrow rim, Cut Blind 20

Goal: sketch on the **front thin-wall face** (4 mm rim at z=90). Convert the
**outer** edges (filleted rectangle). Offset **2**, Reverse inward. Cut Blind
**20**, Flip so the band between the loops is removed on the **outer** face.
`check_rung09.py t2_rim_cut` / `final` exit 0.
([05-t2-rim-cut.jpg](rung-09-frames/05-t2-rim-cut.jpg), Completing the Lip)

Files: product only if Convert/Offset/Cut refuse the thin face or the
line+arc chain — likely `sketch_convert_edge.gd` / face pick / contour chip /
Flip-side. Catch2 for convert of a filleted-rectangle face and offset of that
chain by −2. `game/tests/run_rung09_lip.gd` +
`packaging/ci/suites.d/rung09_lip.suite` (`tier=full`).

Change: zoom/frame onto the rim **before** the pick. Convert emits the outer
loop (lines + R5 arcs). Offset 2 Reverse is a closed inner loop 2 mm in.
Cut 20 removes the outer band, not the cavity. Open-end outer ~116 for
Z 70..90. AABB still 120×120×90.

Expected delta: about +250 lines.

Check: red first, Catch2: filleted 120 box, project outer of the +Z rim, offset
−2, region area ≈ outer-frame 2 mm. Then C-one `rung09_lip.suite`. Then C-one
`rung03` offset / `rung07` convert-arc (full-circle Offset and handle Convert
unchanged).

Revert: revert. Do not walk four construction lines as the lip. Do not skip
Flip by cutting Through All.

### WP9 — New Assembly, insert, edge coincident, face mates

Goal: File → New Assembly. Insert Tutor1 and Tutor2 (rebuild via fixture or
rung-3 walk; no golden `.sxp` in git). Mate 1: **edge coincident** of Tutor1
top-back rim edge with Tutor2 lip outer top edge
([07-mate1-edges.jpg](rung-09-frames/07-mate1-edges.jpg)). Mate 2–3:
`plane_coincident` right faces, then top faces
([08-mate-faces.jpg](rung-09-frames/08-mate-faces.jpg)). Nested combined bbox
120×120×90. `check_rung09.py asm_insert` then `asm_mates` exit 0.

Files: kernel `MateType` + `apply_mate` for two **edges** (linear, same
direction or anti, coincident in space; leftover slide along the edge is OK
until mates 2–3 kill it). AssemblyPanel type list + two-click edge picks
(zoom/frame first). `docs/loop/automation-bridge.md`. Catch2 `test_mates.cpp`.
`game/tests/run_rung09_asm.gd` + `packaging/ci/suites.d/rung09_asm.suite`
(`tier=full`).

Change: `add_mate("edge_coincident", inst_a, edge_a, inst_b, edge_b)` (name
may be `coincident` with edge ids — one table, not a second dialog). Face
mates unchanged. Empty pick refuses. Two faces must not silently take the
edge type. Tutor2 leftover DOF after mate 1 only is required (drag still
moves it).

Expected delta: about +350 lines.

Check: red first, Catch2: two boxes, one edge each, edge coincident, shared
line, slide still free; then two face mates fully constrain. Then C-one
`rung09_asm.suite`. Then C-one `assembly_tests` / a rung-8 mate suite (face
`plane_coincident` and concentric unchanged).

Revert: revert. Do not walk three face mates as the only path (that is a
different lesson). Do not skip mate 1.

### WP10 — Walk, checkpoints, export, floor, the single full pass

Goal: `tools/walk_rung09.py` runs the checklist. Registry freezes the row
list. Rungs 1–8 stay frozen. Subsection checkpoints load on their own:
`t2_base`, `t2_fillet`, `t2_shell`, `t2_rim_cut`, `asm_insert`, `asm_mates`,
`export`, `floor`. Full-chain `tools/confirm_all.sh` from row 1 stays the
pass gate (checkpoint OFF, 1280×800).

Files: `tools/walk/registry.py` (`RUNG9_ROWS`, `_RUNG_SPEC["rung09"]`),
`tools/walk/rung9/`, `tools/walk_rung09.py`. `tools/test_walk_registry.py`
gains `FROZEN_ROWS_09`. `tools/confirm_all.sh` gains walk 9 and
`check-rung09`. `docs/loop/rung-09-checklist.md` (row text; do not restate
the plan). `docs/loop/README.md`. `docs/loop/automation-bridge.md` for the
edge-mate click form.

Change: each checklist row calls `ui09` helpers and `self.clause(...)`.
Export rows share one 3MF / sidecar per stage. Floor is the headless evidence
row (`--a15`). Zoom/frame onto the rim and onto each mate edge before the
click. Type 120, 120, 90, 5, 4, 2, 20.

Expected delta: about +700 lines.

Check: C-dry. Registry test green for nine rungs. Then, on this VM:

`SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh`

Report the confirm summary lines only. A walk row that fails is a product
bug; fix it and re-run confirm once.

Revert: revert the walk commit if the registry test is red after two
attempts. Do not drop walks 1–8.

## Critique rule (pass ≥ 9)

Judge against Lesson 2 Assembly and stills `01-t2-base.jpg` (120×120×90),
`05-t2-rim-cut.jpg` (Convert + Offset 2 + Cut 20), `07-mate1-edges.jpg`
(the named edges). Cite those files. Off-10 only for HLV / display states
(P19 skip) or the 2026 R10 mutant (locked R5). A face-only mate 1 is a fail
of the rung, not an off-10.

## Standing rules

State belongs to the document/sketch, not long-lived app nodes
(`rung-08-state-sharing.md`). Snapshot after each walk step
(`side-effects.md`). Never pass `user://` / `res://` into GDExtension.
No golden `.sxp`, no film binaries, no failure-shot PNGs in git. Do not
edit `docs/plan/STATUS.md` unless the BUILD brief says so.
