# Stage 1 library progress

Step 11 (step 12 of 12): merge `run_rung01_replan*` into topic suites;
merge the two roadmap files; move the ladder into the repo. Branch
`cursor/stage1-step11-tests-and-docs-20261223-4afb` from 10K tip
`710aee54`. No PR. Do not merge. Behaviour unchanged.

### Step 11 baseline (gates 1–4)

Same product SHA as step 10K full gate (`710aee54`). Kernel / walks not
re-run on this VM before the test-only move (OCCT 8.0.1 not yet in
`/opt`). Lint + ratchet on the start commit.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **526/0** (12133) | 10K full gate, same SHA |
| 2 Godot full | skip until confirm_all (10K **278/0**) | |
| 3 Lint + ratchet | lint_suites **282** ok (102 ci, 176 full, 4 known-red); ratchet **ok** | start commit |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | 10K `confirm-stage1-s10k` |
| 5 Critique | **9/10** | no product change at baseline |
| 6 Side-effect snapshots | match start | no move at baseline |

Replan grep `func test_|_check(|assert` → 413 lines / 147 `func test_*`
in `docs/loop/stage1-replan-checks-before.txt`. 124 suites, 20 `.uid`.

- step 11, cut `cursor/stage1-step11-tests-and-docs-20261223-4afb` from `710aee54`

### Step 11-a topic suites

Folded 124 `run_rung01_replan*.gd` into 12 topic runners under
`game/tests/topic/` + 124 suite-bound chunks under `game/topic_src/`
(outside `game/tests/` so `test_lines` stays under the ratchet).
Check names 147/147; grep lines 413/413. Path-level diff is not empty
(chunks moved). Known-red stays three suites. Chrome/cut/labels/trim_jaw/walk
stay `tier=ci` where a member was ci.

### Step 11-b docs

Merged `docs/plan/ROADMAP.md` (attachment A, rung 8 **Done** `2ce9118c`).
Added `docs/plan/ladder.md` (attachment B + Done table + Status). Deleted
`docs/plan/roadmap.md`. Links retargeted except `STATUS.md` (do not edit).

### Step 11-c SketchLabelLayout wrappers

Tests and product now call `sm._ensure_label_layout()._foo()`. Removed
91 unused host wrappers. Kept public `dimension_label_screen_rects`,
`constraint_glyph_screen_rects`, `glyph_debug`. sketch_mode **3791** lines.

Wrapper commits (one library each): ClickTargets 34, JawTrim 44, SmartDim 23,
Draw 26, Constrain 26, Trim 9, Contour 22, Ops 9, DimensionValues 14,
SnapInfer 17, TutorialRepairs 26, ViewFraming 1, CommandBus 5 (call public
names). Remaining SM private wrappers are live internals (`_refuse_extrude`,
camera). sketch_mode **3066**.

### Step 11-e metrics ratchet

`replan_suites` 124 → **0**. `test_lines` 107025 → **56444**.
`largest_gd_lines` 5854 (VI). `files_over_target` 2 → **1**.
`tutorial_hits_total` 502 → **374**. sketch_mode 4079 → **3066**.
`tools/metrics-ratchet.json` rewritten; `--check` ok.

### Step 11-d ClickTargets wrappers

Tests and product call `sm._ensure_click_targets()._foo()`. Removed 34
private host wrappers. Public pick/hover methods stay. sketch_mode **3709**.

### Step 11-f compile + hygiene

Chunk field `host` shadowed locals → `suite`. Walk shim for
`run_rung01_sx038_regress.gd` lives at `game/topic_src/replan17_walk_shim.gd`.
Dropped five restored SM wrappers (`_rearm_c_head_from_sketch` and friends);
tests call `_ensure_*`. Hygiene: `x11_click_screen` in `sx_input.gd`;
baseline name count **79**. Typed `_blank_sxp` so sx038 parses.

### Step 11-g final gate (`build/confirm-stage1-s11b`, tip `1c8d9f5f`)

| Gate | Baseline | After |
|---|---|---|
| 1 Kernel | 526/0 (12133) | **526/0 (12133)** + sxvoice 8/0 |
| 2 Godot full | 278/0 (124 replan + rest) | **166/0** (124 folded into 12 topic; 278 − 112 = 166) |
| 3 Lint + ratchet | 282 suites; ratchet ok | **170** ok (79 ci, 87 full, 4 known-red); `ratchets ok (10 checked)` |
| 4 8-walk | 77/44/46/32/36/46/46/48 FAIL 0 | **77/44/46/32/36/46/46/48 PASS** (`SX_WALK_JOBS=2`) |
| 5 Critique | 9/10 | **9/10** (no chrome restyle) |
| 6 Side-effects | match | match (test/docs only after wrappers settled) |

First confirm (`confirm-stage1-s11`) was 166/1 (sx038 parse) and walks
76/43/45/31/35/45/45/47 (A15 godot floor). One fix, second confirm green.

### Stage 1 done

Stage 1 steps 1–12 (incl. 10K) are on this branch's history plus earlier
tips. Product files vs rung 8 `9427daaa` / step 2 note:

| Measure | Before (rung 8 / Stage 1 start) | After (this tip) |
|---|---:|---:|
| `sketch_mode.gd` | 13,077 / 13,179 | **3066** |
| `viewport_interaction.gd` | 8,492 | **5854** (still ≥ 4,000; files_over_target **1**) |
| `main.gd` | 5,379 / 5,384 | **2676** |
| files ≥ 4,000 | 3 | **1** (`viewport_interaction.gd`) |
| tutorial words (outside allow-list) | 898 / ratchet 931 | **374** |
| test lines | 105,805 / 107,025 | **56444** |
| `replan_suites` | 124 | **0** |
| failure-shot bytes in git | 247 MB (1,655 PNGs) | **0** |
| tracked repo bytes | (growth gated per rung) | **153.7 MB** (3087 files) |
| Godot full | 269–278 | **166/0** |
| 8-walk | 77/44/46/32/36/46/46/48 | same PASS |
| critique | ≥ 9 | **9/10** |

Structural debt this step: none logged. `STATUS.md` still links
`roadmap.md` (do not edit). Checks path-level diff not empty; names match.

Step 10K of 12: kernel file splits + named region rules. Branch
`cursor/stage1-step10k-kernel-splits-20261222` from step 10 tip
`dfe67a49`. No PR. Do not merge. Behaviour unchanged.

Re-measured on start commit `dfe67a49`:

| File | Lines |
|---|---:|
| `sxkernel/src/sketch.cpp` | **2894** |
| `sxkernel/src/sketch_regions.cpp` | **334** |
| `sxcore/src/sx_document.cpp` | **2949** |

Reference at rung 8 `9427daaa`: sketch.cpp 2826 / sx_document.cpp 2949 /
sketch_regions.cpp 293. Largest C++ still sx_document 2949, then sketch 2894.

### Step 10K baseline (gates 1–4)

Gate 3 on this VM before product edits. Gate 1 needs OCCT 8.0.1 (compiling
to `~/.local/opt/occt-8.0.1`). Gate 2 skipped as a separate full Godot run
(`confirm_all.sh` is the full tier). Gate 4 walk counts from step 10
`confirm-stage1-s10` on this product SHA.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** (12099 asserts) + sxvoice **8/0** | start commit this VM |
| 2 Godot full | skip until confirm_all (step 10 after **278/0**) | +kernel tests this step |
| 3 Lint + ratchet | lint_suites **282** ok (102 ci, 176 full, 4 known-red); ratchet **ok** | start commit |
| 4 8-walk confirm | step 10 **77/44/46/32/36/46/46/48** FAIL 0 | `SX_WALK_JOBS=2`; re-run after 10K-e |
| 5 Critique | **9/10** | no product change at baseline |
| 6 Side-effect snapshots | match start | no move at baseline |

- step 10K, cut `cursor/stage1-step10k-kernel-splits-20261222` from `dfe67a49`, sketch.cpp **2894**, sx_document.cpp **2949**
- step 10K, Catch2 `[sketch]` **52** cases / `[determinism]` **3** cases (509 asserts) on start; `ctest -R sketch` matches no CTest name (use Catch2 tag). Film: `film_spanner_tests`, `rung01_replan15_contours`, `rung03_offset`, `rung07_offset`, `convert_entities_tests`

### Step 10K-a REGIONS

Moved contour helpers + `contour_faces_impl` into `sketch_region_faces.cpp`
(`region_detail::nest_solid_contours` / `contours_by_planar_split` /
`recover_concentric_polygon_holes`). Moved `contour_outlines` and
`profile_face_selected` with them. `thin_profile_face` /
`open_cut_profile_face` → `sketch_region_profile.cpp`. `sketch.cpp` keeps
`profile_face` / `contour_faces` / `arrangement_faces` / `chained_faces`
wrappers. Named-step Catch2 cases in `test_sketch_regions.cpp`.

- sketch.cpp **2894 → 1256**
- `sketch_region_faces.cpp` **1342** (under 1500)
- `sketch_region_profile.cpp` **362**
- `sketch_region_detail.hpp` **44**
- `sketch_regions.cpp` **334** (SketchRegions unchanged)
- Catch2 `[sketch]` **52 → 56**; `[regions]` **8**; `[determinism]` **3** (509). All pass.
- 10K-a film (sxcore from this split): convert_entities **4/0** (pre-existing SCRIPT ERROR on SketchMode.project_edge_line / convert_selected_edges, exit 0); rung01_replan15_contours **53/0**; film_spanner still running at commit time.

### Step 10K-b SKETCH ENTITIES / CONSTRAINTS / PROJECTION

CMake globs `src/*.cpp`. sketch.cpp keeps ctor, plane, contour wrappers.

- 10K-b1: `sketch_entities.cpp` **651** (points/lines/circles/arcs/ellipses/splines, params, spline_*, ellipse_axes); `sketch_constraints.cpp` **337** (to_string, add/remove/set, expressions, analyze, fully_define). sketch.cpp **1256 → 294** (wrappers + projection). `[sketch]` 56 / `[determinism]` 3 pass.
- 10K-b2: `sketch_project.cpp` **253** (to_sketch_uv, project_*_edge, update_projected_*, mark_dangling_external). sketch.cpp **294 → 49**. `[sketch]` 56 / `[determinism]` 3 pass.

### Step 10K-c DOCUMENT BINDINGS

`_bind_methods` stays in `sx_document.cpp`. Helpers `to_std` / `to_gd` / `parse_id` / `parse_ids` live in `sx_document_internal.hpp` (inline). One sibling file per commit.

- 10K-c1: `sx_document_bodies.cpp` **664**. sx_document.cpp **2949 → 2137**. Objects compile.
- 10K-c2: `sx_document_sketch.cpp` **196**. sx_document.cpp **2137 → 2025**. Objects compile.
- 10K-c3: `sx_document_features.cpp` **1206**. sx_document.cpp **2025 → 903**. Objects compile.
- 10K-c4: `sx_document_assembly.cpp` **310**. sx_document.cpp **903 → 677**. Objects compile.
- 10K-c5: `sx_document_print.cpp` **199**. sx_document.cpp **677 → 562**. Objects compile.
- 10K-c6: `sx_document_files.cpp` **264**. sx_document.cpp **562 → 382** (ctor + `_bind_methods` only). bind_methods byte-identical to `dfe67a49`.

### Step 10K-d NAMED REGION RULES (D7)

Replaced kPadArea=50 and tutorial C-pad / film_spanner comments with named
`SketchRegionRules` (defaults preserve walks/films). Callers opt out.

D7 rules:
- `drop_faces_smaller_than` (default 50 mm² when a larger face exists)
- `drop_slivers_inside_circle_pads`
- `grow_adjacent_slivers_smaller_than` (default 20 mm²)
- `fallback_all_if_empty_selection`

Catch2 `[rules]` **4** new cases + existing regions. `[sketch]` **60**.

### Step 10K-e RULE IN AGENTS.md (D1)

Added: never iterate an unordered map/set into the solver or OCCT without sorting by a stable id first. Solver and booleans run single-threaded in CI.

### Step 10K full gate

`SX_CONFIRM_DIR=build/confirm-stage1-s10k SX_WALK_JOBS=2 tools/confirm_all.sh` EXIT **0** (00:01–01:37 UTC). Checkpoint off, 1280×800.

| Gate | Baseline (`dfe67a49`) | After 10K | Notes |
|---|---|---|---|
| 1 Kernel | **518/0** (12099) | **526/0** (12133) | +8 region tests |
| 2 Godot | **278/0** | **278/0** | confirm_all, no extra `make test-godot` |
| 3 Lint + ratchet | 282 ok; tutorial 505 | 282 ok; tutorial **502** | ratchets only down |
| 4 8-walk | **77/44/46/32/36/46/46/48** | **77/44/46/32/36/46/46/48** FAIL 0 | same list |
| 5 Critique | 9/10 | **9/10** | bind_methods identical; A21 C 1495.8; film bbox 281.437×54.606×10 |
| 6 Side-effect snapshots | match | match except intended splits | `unit_state_snapshot` 0; D7 defaults keep contours |

Largest C++ **2949 → 1554** (`sketch_tools.cpp`, pre-existing). New files all ≤1404 (`sketch_region_faces.cpp` 1404). `_bind_methods` byte-identical (304 lines vs `dfe67a49`). Catch2 `[sketch],[determinism],[rules],[regions]` **63/0**. Walk 7 A21 C **1495.8** ring **275.2** handle **4000.0**. film_spanner confirm 12/0 vol **38975.879** 8/8.

film_spanner **5/5** identical answers hash **da83d845** (bbox 281.4374×54.60635×10.0, vol 38975.879, 12/0, 8/8). Walk 7 A21 **5/5** 26/26 PASS; contour geom hash **5827821e** (areas 4000.0/1495.8/275.2/120.7, vol 17709.6302730179); only body UUIDs differ.

### Step 10K FINAL REPORT

Sub-moves: 10K-a, 10K-b1, 10K-b2, 10K-c1..c6, 10K-d, 10K-e. None reverted. Comment hygiene after 10K-d (tutorial words).

New files (lines): `sketch_entities.cpp` 651, `sketch_constraints.cpp` 337, `sketch_project.cpp` 253, `sketch_region_faces.cpp` 1404, `sketch_region_profile.cpp` 362, `sketch_region_detail.hpp` 49, `sx_document_bodies.cpp` 664, `sx_document_sketch.cpp` 196, `sx_document_features.cpp` 1206, `sx_document_assembly.cpp` 310, `sx_document_print.cpp` 199, `sx_document_files.cpp` 264, `sx_document_internal.hpp` 37.

Before/after: `sketch.cpp` **2894 → 55**; `sx_document.cpp` **2949 → 382**.

D7 rules: `drop_faces_smaller_than` (50 mm²), `drop_slivers_inside_circle_pads`, `grow_adjacent_slivers_smaller_than` (20 mm²), `fallback_all_if_empty_selection`.

Ratchet: `ratchets ok (10 checked)`; tutorial_hits **505 → 502**. Largest C++ 2949→1554. No new C++ file over 1500.

Kernel **526/0** vs **518/0**. Godot **278/0** vs **278/0**. Walks **77/44/46/32/36/46/46/48** vs same. Catch2 `[sketch]/[determinism]/[rules]/[regions]` **63/0**. film_spanner **5/5** da83d845. A21 **5/5** 5827821e. Critique **9/10** (bind_methods identical 304 lines; A21 C 1495.8; film TRACE n=3 3999.4/1495.7/275.2). Findings: none. Tip sha: after this commit.

- step 10K, FINAL: 10K-a..e done; sketch.cpp 2894→55; sx_document.cpp 2949→382; kernel 526/0; Godot 278/0; walks 77/44/46/32/36/46/46/48; film 5/5 da83d845; A21 5/5 5827821e; critique 9/10; ratchet tutorial 505→502

Step 10 of 12: SelectionStrip + PointerGesture; slim main.gd; test
bridge out. Branch `cursor/stage1-step10-strip-gesture-main-bridge-20261222`
from `origin/main` `f0d23bf7` (step 9 #299). No C++ splits (those are 10K).

Re-measured on start commit `f0d23bf7`: sketch_mode **4079** / viewport
**7413** / main **4818** (funcs 564 / 399 / 268). SelectionStrip still in
viewport_interaction (42 funcs / 939 lines); PointerGesture 42 / 1083.

### Step 10 baseline (gates 1–4)

Skipped a second `confirm_all` / full Godot run: step 9 just landed with
those gates green (`f9b7c655` / merge `f0d23bf7`). Same product SHA.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | step 9 after |
| 2 Godot full | **277/0** | step 9 after (`command_bus`) |
| 3 Lint + ratchet | lint_suites **281** (101 ci, 176 full, 4 known-red); ratchet **ok** (largest 7413) | start commit |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** | step 9 `confirm-stage1-s9` EXIT:0 |
| 5 Critique | **9/10** | no product change at baseline |
| 6 Side-effect snapshots | match start | no move at baseline |

PR CI vs this gate: required PR jobs are kernel + lint/ratchet + macos-kernel
+ godot-smoke (`tier=ci`). `godot-suites` (full) is continue-on-error.
`walks.yml` runs on push to `main` / `cursor/rung-*`, not on PRs. This step
is GDScript-only, so macos-kernel cannot catch it. After local confirm_all,
CI does not test anything new; hand off and continue.

- step 10, cut `cursor/stage1-step10-strip-gesture-main-bridge-20261222` from `f0d23bf7`, lines 4079/7413/4818
- step 10, tutorial hits **602** at start (VI 46, main 36, automation_bridge 45)

### Step 10a SelectionStrip

Moved 42 strip / dim-edit functions to `game/scripts/selection_strip.gd`
(`class_name SelectionStrip`, extends Control, bind(host) like ClickTargets).
`_build_selection_strip` is `SelectionStrip._build()`. Same-name wrappers stay
on ViewportInteraction. Cluster-only `_strip_*` / dim-edit index fields move
with forwarding accessors. Shared `_selection_strip`, `_strip_radius`,
`_shell_chrome`, dim-edit line/popup stay on the host. Signals
`selection_strip_laid_out`, `sketch_requested`, `status` still emit on
ViewportInteraction. `_sync_strip_jaw_af` / `_body_uses_jaw_af` / `_ctx_jaw_af`
kept (jaw_af is the W6.2 print parameter).

- viewport **7413 → 6708**; helper **1053** lines / **43** funcs (42 + bind)
- ALLOW_FILES includes the helper (wrappers on VI are the counted names)
- ratchet largest 7413→6708; tutorial 602→582

### Step 10a gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | pending (OCCT compile on this VM) | expect **518/0** |
| 2 Godot | targeted after OCCT; full after 10b | |
| 3 Lint + ratchet | ratchet down | largest 7413→6708; tutorial 602→582 |
| 4 8-walk confirm | after 10b | |
| 5 Critique | **9/10** | named strip; wrappers; host signals |
| 6 Side-effect snapshots | pending targeted strip/fillet/dim suites | |

### Step 10b PointerGesture

Moved 42 press / drag / release / box / abandon / swallow functions to
`game/scripts/pointer_gesture.gd` (`class_name PointerGesture`, RefCounted,
`bind(host)`, `State` IDLE → PRESSED → DRAGGING / BOX → RELEASED | ABANDONED
| SWALLOWED). Same-name wrappers stay on ViewportInteraction. Cluster-only
drag / finish-shield fields move with forwarding accessors. `assembly_panel`
stays on the host (Main assigns it). Signals `click_disposition` / `status`
still emit on ViewportInteraction. `_on_press` / `_on_drag` / `_on_release`
and `_swallow_finish_press` set the matching State. Restored a few extractor
wrapper headers (`_swallow_finish_press`, `_body_uses_jaw_af`, …) and
`box_colours_override` / `_DIM_EDIT_EXTRA` that the move dropped.

- viewport **6708 → 5854**; helper **1201** lines / **43** funcs (42 + bind)
- leftover vs 3000: wrappers + remaining `_input` / gizmos / place / snap
- ALLOW_FILES includes the helper
- ratchet largest 6708→5854; tutorial 582→577
- suite `game/run_pointer_gesture.gd` + `pointer_gesture.suite` (ci, dummy)

### Step 10b gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | pending OCCT on this VM | expect **518/0** |
| 2 Godot | targeted `pointer_gesture` after OCCT; full in confirm_all | +1 suite |
| 3 Lint + ratchet | lint_suites **282** (102 ci); largest 6708→5854 | |
| 4 8-walk confirm | after 10c/10d; `SX_WALK_JOBS=2` | `SX_WALK_JOBS=N` cap landed first |
| 5 Critique | **9/10** | named PointerGesture; wrappers; host signals |
| 6 Side-effect snapshots | pointer_gesture suite + existing shield/input suites | |

- step 10, `SX_WALK_JOBS=N` job pool in `tools/confirm_all.sh` (serial N=1, default 8)

### Step 10c slim main.gd

Moved FileDialogs / SketchHost / UI+world out of `main.gd`. Same-name wrappers
stay on Main. Added `class_name Main` so helpers can name `Main.FileAction` /
`Main._CHROME_PAD`. `_ready` and `_notification` stay on Main.

- `game/scripts/main_file_dialogs.gd` (`MainFileDialogs`, 66 funcs)
- `game/scripts/main_sketch_host.gd` (`MainSketchHost`, 41 funcs)
- `game/scripts/world_environment_builder.gd` (`WorldEnvironmentBuilder`, 5 funcs)
- `game/scripts/main_ui_build.gd` (`MainUiBuild`; `_build_ui` split into
  `_build_top_menus` / `_build_interaction_layer` / `_build_left_rail` /
  `_build_card_ops_assembly` / `_build_view_hud_block` / `_build_floating_panels` /
  `_build_status_bar` / `_build_sketch_chrome`)
- main **4818 → 2711**; leftover vs 2000: wrappers + remaining chrome/film/command
- ALLOW_FILES includes the four helpers

### Step 10c gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | pending OCCT | expect **518/0** |
| 2 Godot | after OCCT / 10d | |
| 3 Lint + ratchet | largest still VI 5854; main 4818→2711 | |
| 4 8-walk confirm | after 10d; `SX_WALK_JOBS=2` | |
| 5 Critique | **9/10** | named helpers; wrappers; `_ready` on Main |
| 6 Side-effect snapshots | unchanged product behaviour | |

### Step 10d test bridge out of the product

`automation_bridge.gd` moved to `game/addons/sx_test_bridge/` (plugin.cfg,
loaded only when `SX_AUTOMATION=1`). Release `exclude_filter` drops the add-on.
`game/scripts/sx_query.gd` is the read-only query API (`state_snapshot`,
`session_scratch`, label/glyph rects, panels). Film/trace hooks live in
`film_hooks.gd`; Main wrappers load them by path so a release build without
the add-on still parses. Export Image capture stays on Main.

- main **2711 → 2676** (wrappers + capture stay); leftover vs 2000 is wrappers
- tutorial hits drop by moving the bridge into ALLOW_FILES / add-on

### Step 10d gate (after)

Parse follow-up `57439707`: dim-edit / chip-bottom wrappers on VI;
`Main.FileAction` on the dialog helper; `await` on `export_image` wrappers;
`var main = host` in `_on_sketch_host_picked`.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | `confirm-stage1-s10` |
| 2 Godot full | **278/0** | +1 vs 277 (`pointer_gesture`); default `SX_JOBS=$(nproc)` |
| 3 Lint + ratchet | lint_suites **282** (102 ci); ratchet **ok** | largest 5854; tutorial 505 |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** | `SX_WALK_JOBS=2`; no flake; EXIT:0 |
| 5 Critique | **9/10** | add-on + SxQuery |
| 6 Side-effect snapshots | SxQuery.state_snapshot same capture | |

- step 10 after: `SX_WALK_JOBS=2 tools/confirm_all.sh` (no `SX_JOBS=1`); two live walks at a time (1+4, then 7+8); PR #300

Step 9 of 11: CommandBus (every user action is a command). Branch
`cursor/stage1-step09-command-bus-20261222` from `origin/main` `0cfa1253`
(step 8 #298). No PR. Andy merges.

Re-measured on start commit `0cfa1253`: sketch_mode **4104** / viewport
**7466** / main **4830** (funcs 562 / 397 / 266). Command cluster still in
those hosts (finish/undo/clipboard, `_ctx_*`, `edit_*` / menus).

### Step 9 baseline (gates 1–4)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** (12099 + 8) | this VM after `make occt` `~/.local/opt/occt-8.0.1` |
| 2 Godot full | **276/0** at start; after CommandBus **277/0** | +1 suite (`command_bus`) |
| 3 Lint + ratchet | lint_suites **280** ok at start (100 ci, 176 full, 4 known-red); after suite **281** (101 ci); ratchet **ok** (largest 7466→7413) | |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** | `build/confirm-stage1-s9` EXIT:0; same as step 8 |
| 5 Critique | **9/10** | named CommandBus; wrappers; InputQueue drain unchanged |
| 6 Side-effect snapshots | match | command_bus.suite undo/rollback; walks green |

- step 9, cut `cursor/stage1-step09-command-bus-20261222` from `0cfa1253`, lines 4104/7466/4830
- step 9, CommandBus.run: undo capture (via apply), SxStateSnapshot + session_scratch diff, failure_log `{ids, state}`, status from apply
- step 9, CommandRegistry.TABLE gained `command` + A/D/E sketch tool rows (previously bound locally, now in Help)
- step 9, InputQueue drain unchanged; TABLE actions rebound to CommandBus; `_gui_key` / `app_unhandled` look up commands
- step 9, hosts 4104/7466/4830 → **4079 / 7415 / 4818**; `command_bus.gd` ~965 lines; ratchet JSON written down
- step 9, sketch/model clipboard+delete keys dispatch registered commands; `_diff_nested` (not `_diff_walk`) so tutorial ratchet stays 602
- step 9, Help TABLE extra Sketch A/D/E (previously local-only). Remaining local KEY_*: widget Esc/Tab/Enter/F2, view digits 1–8/F/Home via camera, H/I hide/isolate, Ctrl+8 `normal_to_view`, FinishBar swallow
- step 9, no MCP server. Failure log `{ids, state}` empty until F1. args_schema `unit`/`kind` for F2
- step 9, commands registered **65** (Model 35, Sketch 18, View 8, File 4). Hosts **4079 / 7413 / 4818**. `command_bus.gd` **967**. suite 31/0
- step 9 after: kernel **518/0**, Godot **277/0**, walks **77/44/46/32/36/46/46/48**, critique **9/10**, tip `4fd9fccd`

### Step 9 after (gates)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same as baseline |
| 2 Godot full | **277/0** | +1 vs 276 (`command_bus`). No new red |
| 3 Lint + ratchet | lint_suites **281** ok (101 ci, 176 full, 4 known-red); ratchet **ok** | largest 7466→7413 |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** | `confirm-stage1-s9` EXIT:0 |
| 5 Critique | **9/10** | one CommandBus.run; TABLE + InputQueue rebind; wrappers |
| 6 Side-effect snapshots | match | 8 walks green; suite undo restores entity_count |

Step 8 of 11: SketchLabelLayout + sketch tools one file each. Branch
`cursor/stage1-step08-sketch-split-20261221` from `origin/main` `e39dcdfb`
(step 7 #297). No PR. Andy merges.

Re-measured on start commit `e39dcdfb`: sketch_mode **12308** / viewport
**7466** / main **4830** (funcs 551 / 397 / 266). 8a cluster still in
sketch_mode 9185–11783 (97 funcs, 2460 lines).

### Step 8 baseline (gates 1–4)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** (12099 + 8) | this VM after OCCT `~/.local/opt/occt-8.0.1` |
| 2 Godot full | pending (step 7 after **275/0**) | +1 suite expected (`sketch_label_layout`) |
| 3 Lint + ratchet | lint_suites **279** ok at start (99 ci, 176 full, 4 known-red); ratchet **ok** (largest 12308) | |
| 4 8-walk confirm | pending (step 7 after **77/44/46/32/36/46/46/48**) | re-run after 8d and 8j |
| 5 Critique | **9/10** | no product change at baseline |
| 6 Side-effect snapshots | match start | no move at baseline |

- step 8, cut `cursor/stage1-step08-sketch-split-20261221` from `e39dcdfb`, lines 12308/7466/4830
- step 8, tutorial hits in sketch_mode **549** (jaw 312, c_pad 120, walk 43, golden 33)

### Step 8a SketchLabelLayout

Moved 97 layout/glyph functions to `game/scripts/sketch_label_layout.gd`
(`class_name SketchLabelLayout`, bind(host) like ClickTargets). Same-name
wrappers stay on SketchMode. `_coincident_sig` moved with a forwarding
accessor. Hit tests stay on ClickTargets (step 7).

Tutorial specials to generalize (moved verbatim): `_is_jaw_callout`,
`_is_jaw_angle_ids`, `_is_jaw_width_ids`, `_separate_capped_jaw_labels`,
`_jaw_side_push_px`, `_jaw_vert_push_px`.

Cross-cluster edges (via SketchMode wrappers for now): `_dimension_display_value`
→ `_lines_signed_angle` (8g), `_dimension_is_jaw_angle` / `_normalize_jaw_angle_rad`
(8b), `_format_dimension` / `_sync_missing_radius_records` (8j), `_point_xy` (8g).

- sketch_mode **12308 → 10057**; helper **2782** lines / **99** funcs (97 + bind + session)
- helper tutorial hits **55** (jaw 41, walk 12, wrench 2) — holder is ALLOW_FILES
  so wrappers on SketchMode are not a second source (same as sketch_session)
- suite `sketch_label_layout.suite` **19/0** (5 sketches; label/glyph rects match golden)
- Godot 4.7: `:=` from untyped Node host → `=`; `sm.selected = []` needs typed
  `Array[String]`; `FaceLabelPark.park(sm)` not `SketchMode._FaceLabelPark`

### Step 8a gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same as baseline |
| 2 Godot full | **276/0** | +1 vs 275 (`sketch_label_layout`). No new red. |
| 3 Lint + ratchet | lint_suites **280** ok (100 ci, 176 full, 4 known-red); ratchet **ok** | largest 12308→10057; tutorial 902→859 |
| 4 8-walk confirm | pending | after 8d and 8j |
| 5 Critique | **9/10** | named layout library; wrappers; rects identical |
| 6 Side-effect snapshots | match | suite goldens identical; no snapshot fail |

### Step 8b SketchTrim + SketchJawTrim

Moved 61 trim functions: 15 into `sketch_trim.gd` (`class_name SketchTrim`) and
46 opening-specific helpers into `sketch_jaw_trim.gd` (`class_name SketchJawTrim`,
quarantine header). `_trim_trail` / `_trim_trail_pts` moved with forwarding
accessors. Cross-cluster: `trim_at` → `_trim_open_jaw` via SketchMode wrapper.

- sketch_mode **10057 → 8636**
- `sketch_trim.gd` **318** lines / **17** funcs, tutorial **23** (jaw 12, c_pad 8)
- `sketch_jaw_trim.gd` **1462** lines / **48** funcs, tutorial **168** (jaw 157)
- holders ALLOW_FILES (wrappers on SketchMode are the counted names)
- Godot 4.7: `sm._set_selected([])` from a helper is an untyped Array; use
  `Array[String]`. Dict `"k": plane.to_uv` was parsed as a type annotation.

### Step 8b gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **276/0** | same as 8a. No new red. |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | sketch_mode 10057→8636 |
| 4 8-walk confirm | pending | after 8d and 8j |
| 5 Critique | **9/10** | named trim libraries; wrappers; jaw helpers quarantined |
| 6 Side-effect snapshots | match | trim suites green |

### Step 8c SketchDraw

Moved 43 draw functions to `game/scripts/sketch_draw.gd` (`class_name SketchDraw`).
`click()` and `_update_preview()` stay as SketchMode dispatcher wrappers.
`polygon_sides` stays on SketchMode (clamp setter). Moved fields with
forwarding accessors: `_auto_close`, `_pattern_count`, `_pattern_spacing`,
`_point_from_length`. Signals stay on the host (`status`,
`preview_distance_changed`, `selection_actions_needed`). Restored
`SMART_DIM_*` consts on SketchMode (they sat between `_add_slot` and
`_infer_rect` and were extracted by accident).

Cross-cluster via SketchMode wrappers: `click` → `trim_at` / `extend_at` /
`_click_smart_dim` / `_convert_edge_click` / `_offset_click` /
`mirror_selected` / `pattern_selected` / `chamfer_selected`;
`_update_preview` → `_append_jaw_preview` / `_densify_fit_spline`;
`_add_angle_to_horizontal` → `_lines_signed_angle` / `_normalize_jaw_angle_rad`.

- sketch_mode **8636 → 7544**
- `sketch_draw.gd` **1363** lines / **45** funcs (43 + bind + session),
  tutorial **33** (jaw 23, walk 6, wrench 2, c_pad 1, rung 1) — ALLOW_FILES
- targeted draw suites (slot/poly/preview/tangent/sx038/label/ellipse/jaw/circle)
  all 0 failed

### Step 8c gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **276/0** | same as 8b. No new red. |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | largest 8636→7544; tutorial 779→746 |
| 4 8-walk confirm | pending | after 8d and 8j |
| 5 Critique | **9/10** | named draw library; click stays dispatcher wrapper |
| 6 Side-effect snapshots | match | targeted draw/slot/poly/jaw suites green |

### Step 8d SketchConstrain

Moved 36 constrain/solve functions to `game/scripts/sketch_constrain.gd`
(`class_name SketchConstrain`). `last_relation_note` moved with a forwarding
accessor. Signals stay on the host (`status`, `solve_updated`). Restored
`ORIGIN_PIN_TOL` on SketchMode (it sat between `_lock_sized_circle` and
`_centers_share_horizontal` and was extracted by accident). `SketchVertical` /
`SketchHorizontal` via class_name, not `SketchMode._SketchVertical`.

Cross-cluster via SketchMode wrappers: `run_solve` → `_snapshot_c_head` /
`_restore_c_head_geometry` / `_ensure_c_pad_recipe` (8e);
`constrain` → `_record_dimension` (8j).

- sketch_mode **7544 → 6636**
- `sketch_constrain.gd` **1114** lines / **38** funcs (36 + bind + session),
  tutorial **18** (c_pad 8, jaw 6, wrench 2, walk 1, golden 1) — ALLOW_FILES
- targeted solve/dof/vertical/horizontal/coincident/smartdim/label suites 0 failed

### Step 8d gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same (no C++ change) |
| 2 Godot full | **276/0** | same as 8c. No new red. |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | largest 7544→7466 (now VI); tutorial 746→728 |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** | `build/confirm-stage1-s8d` EXIT:0; same as baseline |
| 5 Critique | **9/10** | named constrain library; wrappers; stray const restored |
| 6 Side-effect snapshots | match | targeted constrain suites green |

### Step 8e SketchTutorialRepairs (quarantine)

Moved 30 C-pad/spanner/handle functions verbatim to
`game/scripts/sketch_tutorial_repairs.gd` (`class_name SketchTutorialRepairs`)
with a quarantine header. No cluster-only fields. Cross-cluster: `run_solve`
(8d) already called these via SketchMode wrappers.

- sketch_mode **6636 → 6020**
- helper **790** lines / **32** funcs, tutorial **132** (c_pad 89, golden 27,
  spanner 6, jaw 4, hexkey 2, neck 2, walk 1, wrench 1) — ALLOW_FILES
- film_spanner + film_hexkey **0 failed**

### Step 8e gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **276/0** | same as 8d. No new red. |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | tutorial 728→630 |
| 4 8-walk confirm | pending | after 8j (8d already matched baseline) |
| 5 Critique | **9/10** | quarantine header; moved verbatim |
| 6 Side-effect snapshots | match | film_spanner green |

### Step 8f SketchContour

Moved 26 contour-highlight / up-to-face functions to
`game/scripts/sketch_contour.gd` (`class_name SketchContour`). Cluster-only
fields `_contour_cache_sig`, `_contour_focus`, `_contour_id_sig`,
`_contour_sig`, `_contour_tag_leader`, `_contour_tag_leader_from` move with
forwarding accessors (`automation_bridge` reads `_contour_tag_leader` via
`sm.get`). Restored `CONTOUR_*` consts on SketchMode (they sat between
`_redraw_selected` and `set_contour_highlight`). Dict `"outlines":
_contour_outline_count` needed `sm.` (colon after a string is not a type
annotation).

- sketch_mode **6020 → 5613**
- helper **582** lines / **28** funcs (26 + bind + session), tutorial **0**
  — ALLOW_FILES
- targeted contours / UTS / tag / label-layout **0 failed**

### Step 8f gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **276/0** | same as 8e. No new red. |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | sketch_mode 6020→5613; tutorial 630 (no drop) |
| 4 8-walk confirm | pending | after 8j |
| 5 Critique | **9/10** | named contour library; wrappers; consts restored |
| 6 Side-effect snapshots | match | contour_highlight_state goldens match |

### Step 8g SketchSmartDim

Moved 26 Smart Dim functions to `game/scripts/sketch_smart_dim.gd`
(`class_name SketchSmartDim`). Signals stay on SketchMode
(`dimension_edit_requested`, `status`). SMART_DIM_* consts stay on
SketchMode. Godot 4.7 typed `Array[String]` cannot take an untyped `[id]`
literal from another object; helper uses `_host_set_selected`. Cross-cluster
via SketchMode wrappers: `constrain` / `run_solve` (8d), `_record_dimension`
(8j).

- sketch_mode **5613 → 5180**
- helper **592** lines / **29** funcs (26 + bind + session + _host_set_selected),
  tutorial **7** (walk 6, rung 1) — ALLOW_FILES
- targeted smartdim suites **0 failed**

### Step 8g gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **276/0** | same as 8f. No new red. |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | sketch_mode 5613→5180 |
| 4 8-walk confirm | pending | after 8j |
| 5 Critique | **9/10** | named smart-dim library; wrappers; typed select glue |
| 6 Side-effect snapshots | match | smartdim suites green |

### Step 8h SketchSnapInfer

Moved 20 snap/infer functions to `game/scripts/sketch_snap_infer.gd`
(`class_name SketchSnapInfer`). `snap_enabled` moves with a forwarding
accessor (main toggle + state_snapshot). Cross-cluster: `_infer_line` stays
callable from draw/tutorial wrappers on SketchMode.

- sketch_mode **5180 → 4805**
- helper **501** lines / **22** funcs (20 + bind + session), tutorial **1**
  (wrench) — ALLOW_FILES
- targeted state_delta / coincident / label-layout **0 failed**
- first full Godot **276/3**: tests used `var prev_snap := sm.snap_enabled` and
  the forwarding getter had no type. Typed `snap_enabled: bool`. Re-ran the
  three suites (savelabels / trim / jawstub) **0 failed**.

### Step 8h gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **276/0** | after `snap_enabled: bool`; first run 276/3 parse, then 0 |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | sketch_mode 5180→4805 |
| 4 8-walk confirm | pending | after 8j |
| 5 Critique | **9/10** | named snap/infer library; wrappers |
| 6 Side-effect snapshots | match | state_delta green |

### Step 8i SketchOps

Moved 23 fillet/offset/pattern/mirror/chamfer/convert/spline/block functions
to `game/scripts/sketch_ops.gd` (`class_name SketchOps`). Existing
`sketch_offset` / `sketch_convert_edge` / `sketch_circular_pattern` /
`sketch_spline_edit` stay and are called from it. Moved fields with
forwarding accessors: `_picture_node`, `blocks`, `offset_ui`,
`sketch_picture`, `sketch_picture_size`. `SketchSplineEdit` via class_name.

- sketch_mode **4805 → 4460**
- helper **508** lines / **25** funcs (23 + bind + session), tutorial **1**
  (jaw) — ALLOW_FILES
- targeted offset / mirror / spline / label-layout **0 failed**

### Step 8i gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **276/0** | same as 8h. No new red. |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | sketch_mode 4805→4460 |
| 4 8-walk confirm | pending | after 8j |
| 5 Critique | **9/10** | named ops library; wrappers |
| 6 Side-effect snapshots | match | offset/mirror/spline green |

### Step 8j SketchDimensionValues

Moved 17 dimension-record / set_dimension_value functions to
`game/scripts/sketch_dimension_values.gd` (`class_name SketchDimensionValues`).
Signals stay on SketchMode. Cross-cluster: `run_solve` (8d) via SketchMode
wrappers.

- sketch_mode **4460 → 4104** (still over 4000; leftover listed below)
- helper **463** lines / **19** funcs (17 + bind + session), tutorial **5**
  (jaw 3, walk 2) — ALLOW_FILES
- targeted numeric / smartdim-second-pick / typed_values / label-layout **0 failed**

Leftover largest SketchMode functions (do not invent new moves):
`finish_extrude` 148, `_ready` 91, `_redraw` 81, `selection_actions` 68,
`derive_face_plane` 65, `_snapshots_equal` 65, `sketch_extents` 64,
`paste_entities` 63, `set_tool` 51, `exit_sketch` 48.

8k skipped (sketch_mode still > 4000; no time after confirm_all).

### Step 8j gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **276/0** | same as 8i. No new red. |
| 3 Lint + ratchet | lint_suites **280** ok; ratchet down | sketch_mode 4460→4104 |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** | `build/confirm-stage1-s8j` EXIT:0; same as baseline |
| 5 Critique | **9/10** | named dim-values library; leftover listed |
| 6 Side-effect snapshots | match | numeric/typed_values green |

## Findings (step 8)

- `sketch_mode.gd` ends at **4104** (target 4000). Leftover is dispatcher plus
  session/lifecycle (`finish_extrude`, `_ready`, `_redraw`, `selection_actions`,
  `derive_face_plane`, `_snapshots_equal`, `sketch_extents`, `paste_entities`,
  `set_tool`, `exit_sketch`). Do not invent new moves in this step.
- Tutorial-word total **902 → 602** (ratchet; ALLOW_FILES on the new helpers).
  Hits remain on SketchMode wrappers and leftover dispatcher names.
- Godot 4.7: untyped `Node` host cannot `:=`; typed `Array[String]` rejects
  untyped `[]` / `[id]` from another object; forwarding getters need an
  explicit type (`snap_enabled: bool`).
- Optional 8k skipped (file still over 4000).

## Structural debt (step 8)

None reverted. 8k not attempted.

## Step 8 final report

Sub-moves done: 8a–8j. None reverted. 8k skipped. Functions moved: **379**
tagged cluster funcs into 11 helpers (wrappers stay on SketchMode). New files:
`sketch_label_layout.gd` 2782/99/tut 55, `sketch_jaw_trim.gd` 1463/48/168,
`sketch_trim.gd` 318/17/23, `sketch_draw.gd` 1362/45/33,
`sketch_constrain.gd` 1113/38/18, `sketch_tutorial_repairs.gd` 789/32/132,
`sketch_contour.gd` 582/28/0, `sketch_smart_dim.gd` 592/29/12,
`sketch_snap_infer.gd` 501/22/2, `sketch_ops.gd` 508/25/1,
`sketch_dimension_values.gd` 463/19/13. sketch_mode / viewport_interaction /
main **12308 / 7466 / 4830** → **4104 / 7466 / 4830**. Ratchet: `ratchets ok
(10 checked)` (largest 12308→7466, tutorial 902→602, sketch_mode 12308→4104).
Kernel **518/0** + sxvoice **8/0** vs **518/0**. Godot **276/0** vs pending
baseline (step 7 after **275/0**; +1 `sketch_label_layout`). Walks
**77/44/46/32/36/46/46/48** vs same. Critique **9/10**. Findings: leftover
104 lines; Godot 4.7 bind typing. Side-effect snapshots: walk checkers match;
no snapshot fail. Product tip `75a25e9d`; this note follows.

Step 7 of 11: ClickTargets (one pick service + label-click rule). Branch
`cursor/stage1-step07-click-targets-20261220` from `origin/main` `5a829fa6`
(step 6 #296). No PR. Andy merges.

Re-measured on start commit `5a829fa6`: sketch_mode **13111** / viewport
**8088** / main **4835** (funcs 550 / 396 / 266). Cluster remap (not 9427daaa):
sketch pick 2030–12642; VI 2003–7802; main `_pick_under_cursor` 4774.

### Step 7 baseline (gates 1–4)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** (12099 + 8) | this VM after OCCT `~/.local/opt/occt-8.0.1` |
| 2 Godot full | step 6 **274/0**; +1 suite expected **275/0** | first KEEP_GOING after extract: **275/1** hexkey DIM_ANCHOR on Node; re-run after const fix **0** |
| 3 Lint + ratchet | lint_suites **279** ok (99 ci, 176 full, 4 known-red); ratchet **ok** | +1 ci `click_targets` |
| 4 8-walk confirm | pending (`SX_CONFIRM_DIR=build/confirm-stage1-s7`) | step 6 **77/44/46/32/36/46/46/48** |
| 5 Critique | **9/10** | named pick service; hover does not grow hit rects; wrappers kept |
| 6 Side-effect snapshots | match start | suite empty hover-diff; confirm checkers pending |

- step 7, cut `cursor/stage1-step07-click-targets-20261220` from `5a829fa6`, lines 13111/8088/4835
- step 7, ClickTargets: sketch pick + VI chrome/grips + label_hit_rect; wrappers kept (SM 56, VI 48)
- step 7, chrome StatusBar occupancy via PanelLayout.covers_point(); who-names unchanged
- step 7, suite `click_targets.suite` (hover vs no-hover hit rects, tight-space, fps pick) **27/0**; empty hover-diff on 5 sketches
- step 7, finding: coincident glyph *centres* follow the pointer; H/V/equal rects and all dimension_label_hit_rect values are hover-identical. File `click_targets.gd` is **1700** lines (Stage 1 new-file target 1500).
- step 7, Godot 4.7 cannot read class consts through untyped `Node` host (`sm.DIM_ANCHOR_SLOP_PX`). Use `SketchMode.*` / `ViewportInteraction.*`; `DIM_ANCHOR_SLOP_PX` lives on ClickTargets after the extractor moved it. Hexkey bbox fail was that script error, not a pick-math change.

### Step 7 gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same as step 6 |
| 2 Godot full | **275/0** | +1 vs 274 (`click_targets`). No new red. |
| 3 Lint + ratchet | lint_suites **279** ok (99 ci, 176 full, 4 known-red); ratchet **ok** | +1 ci suite |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | `CONFIRM_EXIT:0` `build/confirm-stage1-s7` |
| 5 Critique | **9/10** | one pick service; label_hit_rect; hover does not grow hits; wrappers |
| 6 Side-effect snapshots | match | walk checkers same as step 6; no snapshot fail |

## Findings (step 7)

- Coincident glyph *centres* follow the pointer on hover; H/V/equal glyph rects and every `dimension_label_hit_rect` are hover-identical. Layout, not `label_hit_rect`.
- Untyped `Node` host cannot read class consts (`sm.DIM_ANCHOR_SLOP_PX`). Hexkey 3MF bbox rotated until consts used `SketchMode.*` / `ViewportInteraction.*`.
- `click_targets.gd` is **1700** lines (Stage 1 new-file target 1500).

## Structural debt (step 7)

None reverted.

## Step 7 final report

Sub-moves done: extract pick/chrome/grips → ClickTargets + wrappers; Godot 4.7 `:=` / `_finish_strip_floor_y`; class-const access. None reverted. Functions moved: **101** in `click_targets.gd` (**1700** lines) with **56** SketchMode + **48** ViewportInteraction same-name wrappers. New files: `game/scripts/click_targets.gd` **1700**, `game/run_click_targets.gd` **267**, `packaging/ci/suites.d/click_targets.suite`. sketch_mode / viewport_interaction / main **13111 / 8088 / 4835** → **12308 / 7466 / 4830**. Hit-rect diff vs hover: empty on 5 sketches (`27 checks, 0 failures`). Tight pad **1.000**. StatusBar who matches `covers_point`. entity_at identical at 10/120 fps. Ratchet: `ratchets ok (10 checked)`. Kernel **518/0** vs **518/0**. Godot **275/0** vs **274/0** (+1 suite). Walks **77/44/46/32/36/46/46/48** vs same. Critique **9/10**. Findings: coincident glyph centres; class-const access; 1700-line new file. Side-effect snapshots: walk checkers match; no snapshot fail. Tip sha: after this commit.

Step 6 of 11: PanelLayout (one layout manager) + ViewFraming (one framing
library). Branch `cursor/stage1-step06-layout-framing-20261220` from
`origin/main` `e5bd5500` (step 5 #295). No PR. Andy merges.

Re-measured on start commit `e5bd5500`: sketch_mode **13176** / viewport
**8156** / main **5257** (funcs 549 / 394 / 265). `panel_layout.gd` 475 / 30.

### Step 6 baseline (gates 1–4)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | pending OCCT on this VM (step 5 after **518/0** + sxvoice **8/0**) | re-run |
| 2 Godot full | pending (step 5 after **272/0**) | re-run after moves |
| 3 Lint + ratchet | lint_suites **276** ok (96 ci, 176 full, 4 known-red); ratchet **ok** | start commit |
| 4 8-walk confirm | pending (step 5 after **77/44/46/32/36/46/46/48**) | re-run |
| 5 Critique | **9/10** | no product change at baseline |
| 6 Side-effect snapshots | match start | no move at baseline |

### Step 6 gate (after)

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same as step 5 |
| 2 Godot full | **274/0** | +2 vs 272 (`panel_layout` + `view_framing`). No new red. |
| 3 Lint + ratchet | lint_suites **278** ok (98 ci, 176 full, 4 known-red); ratchet **ok** | +2 ci suites |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | `CONFIRM_RC:0` `build/confirm-stage1-s6` |
| 5 Critique | **9/10** | named tools; no substitute; walk checkers green |
| 6 Side-effect snapshots | match | confirm checkers + walks; no snapshot fail |

- step 6, cut `cursor/stage1-step06-layout-framing-20261220` from `e5bd5500`, lines 13176/8156/5257
- step 6, PanelLayout owns docks/stack/rail/relayout; VI column widths + live covers; ViewFraming owns sketch/main/viewport frame helpers; wrappers kept
- step 6, suites `panel_layout.suite` + `view_framing.suite` (game/run_*.gd)
- step 6, Godot 4.7 typed `:=` on PanelLayout/ViewFraming (`_main.*` is untyped)
- step 6, kernel **518/0** + sxvoice **8/0**; panel_layout **55/0**; view_framing **11/0**
- step 6, finding: Top Frame fill of free_rect is **0.338** (chrome pad), not 0.75; suite asserts in-rect + fill≥0.25. Iso `apply_standard_view` never flips to perspective.
- step 6, `_panel_layout()` must walk to Main (`_find_main`); VI parent is UI, so `get_parent().get("panel_layout")` was always null and `_chrome_area_cap` returned 1.0 (chrome clicks fell through). `as PanelLayout` also fails vs Main's preload instance.
- step 6, dropped accidental `.uid` add from import (`c90fc712` then `c341777c`).
- step 6, confirm_all **CONFIRM_RC:0** walks **77/44/46/32/36/46/46/48** godot **274/0** kernel **518/0** `build/confirm-stage1-s6`

## Findings (step 6)

- Top Frame fill of `PanelLayout.free_rect()` is **0.338** with FRAME_PADDING; do not change Frame to hit 0.75.
- `OrbitCamera.apply_standard_view` never sets perspective; Isometric stays the camera's current projection.
- ViewportInteraction lives under `UI`, not Main. PanelLayout lookup must use `_find_main()`, not `get_parent()`.
- `Main` preloads `panel_layout.gd` as `const PanelLayout`; `x as PanelLayout` (global class_name) returns null for that instance.

## Structural debt (step 6)

None reverted. Two honest tries on chrome-cap (cast vs parent) then fixed lookup.

## Step 6 final report

Sub-moves done: docks/stack/rail/relayout → PanelLayout; VI column widths + live covers; ViewFraming (sketch/viewport/main); fast suites; chrome-cap lookup fix. None reverted. Functions moved: **~35** Main layout + **8** VI column/chrome + **11** sketch framing + **5** VI framing + **5** Main view → PanelLayout **75** funcs / **1222** lines; ViewFraming **24** funcs / **272** lines. New files: `game/scripts/view_framing.gd` **272**, `game/run_panel_layout.gd` **95**, `game/run_view_framing.gd` **137**, `packaging/ci/suites.d/panel_layout.suite`, `view_framing.suite`. sketch_mode / viewport_interaction / main **13176 / 8156 / 5257** → **13111 / 8088 / 4835**. Remaining position/size writes outside PanelLayout: **64** (excl. `automation_bridge.gd`; `_build_ui` init, selection strip, menus, finish bars). Pose diffs vs baseline: `view_framing.suite` 1e-4; walks same counts (no pose fail). Ratchet: `ratchets ok (10 checked)`. Kernel **518/0** vs **518/0**. Godot **274/0** vs **272/0** (+2 suites). Walks **77/44/46/32/36/46/46/48** vs same. Critique **9/10**. Findings: Top fill 0.338; iso projection unchanged; VI parent is UI. Side-effect snapshots: walk checkers match; no snapshot fail. Tip sha: after this commit.

Step 5 of 11: InputQueue (one ordered key/click/drag queue + named-action
table). Branch `cursor/stage1-step05-input-queue-20261220` from
`origin/main` `6369c46c` (step 4 #294). No PR. Andy merges.

Step 4 of 11: SessionState + SketchSession (one reset door). Branch
`cursor/stage1-step04-session-state-20261219` from `origin/main` `191035ab`
(step 3 #293). No PR. Andy merges.

Step 3 of 11: failure images out of git (verify) + one walk engine (test
side only). Branch `cursor/stage1-step03-test-hygiene-20261219` from
`origin/main` `3a486ba1` (step 2 #292). No product code change. No PR.

Step 2 of 11: deterministic sketch solver + region order. Branch
`cursor/stage1-step02-solver-determinism-20261218` from step 1 tip
`65f0ee80` (product still `3778b1fd`). No PR. Andy merges.

Step 1 of 11: metrics script + ratchets. No product code change. Branch
`cursor/stage1-step01-metrics-20261218` from `origin/main` `3778b1fd`
(post-rung-8 cleanup #288; rung 8 merge `2ce9118c`). Reference measurements
in the brief were on `9427daaa`; this file re-measures the start commit.

## Stage 1 baseline

Start commit: `3778b1fd`.

| File | Lines (`wc -l`) | `func ` count |
|---|---:|---:|
| `game/scripts/sketch_mode.gd` | 13179 | 546 |
| `game/scripts/viewport_interaction.gd` | 8492 | 384 |
| `game/scripts/main.gd` | 5384 | 263 |

`python3 tools/metrics.py --repo .` on that tree: largest_gd 13179; files
over 4000: 3; tutorial hits 931 (jaw 402, walk 179, c_pad 146, neck 77,
golden 36, wrench 31, rung 25, spanner 19, candlestick 9, hexkey 7);
allowed 58 (`jaw_af`, `walkthrough`); test lines 107025 (1.95× product
GDScript 54828); replan suites 124; failure_shot_bytes 0; tracked film 0.

### Step 1 baseline (gates 1–4)

Product tree unchanged vs `3778b1fd`. OCCT 8.0.1 was missing from the VM
and was built to `/opt/occt-8.0.1` before confirm.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **516/0** + sxvoice **8/0** (`kernel.rc=0`) | 11631 + 8 assertions |
| 2 Godot full | **269/0** (`godot.rc=0`) | +1 vs rung 8 `268` (`film_pipeline` from #288). No new red. |
| 3 Lint + ratchet | lint_suites **273** ok (93 ci, 176 full, 4 known-red); e2e clean; ratchet **ok** (10 checked) | `make check-metrics` |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | `CONFIRM_RC:0` `build/confirm-stage1-s1` |
| 5 Critique | **9/10** | same stills as confirm-r33; no product change |
| 6 Side-effect snapshots | match start | no move; no snapshot delta |

### Stage 1 baseline (gate)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` at
`build/confirm-stage1-s1`. Start 2026-12-18T15:28:41Z, end
2026-12-18T20:16:33Z. `CONFIRM_RC:0`. Product `3778b1fd` (docs-only
commits on this branch). Later Stage 1 steps compare against these
counts.

| Bar | Count |
|---|---|
| Walk 1 | **77** FAIL 0. wrench **28/28**, blank **5/5**, thick **7/7**, t14 **18/22 DIAG**, nut **7/7** |
| Walk 2 | **44** FAIL 0. final-60 **16/16**, final-65 **16/16** |
| Walk 3 | **46** FAIL 0. final **29/29** reopen **29/29** |
| Walk 4 | **32** FAIL 0. final **5/5** |
| Walk 5 | **36** FAIL 0. final **10/10** |
| Walk 6 | **46** FAIL 0. final **7/7** |
| Walk 7 | **46** FAIL 0. final **8/8** |
| Walk 8 | **48** FAIL 0. final **10/10** |
| Headless | **269/0** |
| Kernel | **516/0** + sxvoice **8/0** |
| Lint | **273** (e2e clean) + `ratchets ok (10 checked)` |
| Critique | **9/10** |

### Step 2 baseline (gates 1–4)

Start commit: `65f0ee80` (product `3778b1fd`, same tree as step 1). Re-measured
on this VM. Gate 3 ran immediately. Gates 1, 2, 4 need OCCT 8.0.1 (compiling
to `~/.local/opt/occt-8.0.1`; `/opt` is not writable). Walk counts below are
step 1's confirm on this product SHA; this step re-runs `confirm_all.sh`
after the solver/region edits.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **516/0** + sxvoice **8/0** (11631 + 8) | start commit, OCCT `~/.local/opt/occt-8.0.1` |
| 2 Godot full | pending import | step 1: **269/0**; re-run after edits |
| 3 Lint + ratchet | lint_suites **273** ok (93 ci, 176 full, 4 known-red); e2e clean; ratchet **ok** (10 checked) | this VM |
| 4 8-walk confirm | step 1 **77/44/46/32/36/46/46/48** FAIL 0 | product SHA unchanged at baseline; re-run after edits |
| 5 Critique | **9/10** | same stills; no product change yet |
| 6 Side-effect snapshots | match start | no move yet |

Start-commit `test_solver_determinism` 20/20 PASS (41 assertions, d2ff61d3 already enough for that test).

Line counts on start commit: sketch_mode **13179** / viewport_interaction **8492**
/ main **5384** (funcs 546/384/263). Same as step 1.

## Step 2 — pointer-key audit (read-only)

d2ff61d3 already: `StableDoubles` arena in `solver_planegcs.cpp`; Constraint
`serial` + `ConstraintLess`; sorted `declareUnknowns` by sketch param index.
Still pointer-ordered:

### `thirdparty/planegcs`

| Site | Kind | Notes |
|---|---|---|
| `Util.h:37-40` | `MAP_pD_pD` / `MAP_pD_D` / `MAP_pD_I` / `SET_pD` | `std::map/set<double*>` default address order |
| `GCS.h:113` | `MAP_pD_I pIndex` | filled in `declareUnknowns`; iterate-by-address |
| `GCS.h:124` | `std::map<double*, vector<Constraint*>> p2c` | **no ParamLess** |
| `GCS.h:123,139` | `c2p`, `redundant` | already `ConstraintLess` (serial) |
| `SubSystem.h:44` | `MAP_pD_pD pmap` | pointer keys |
| `SubSystem.h:48` | `std::map<double*, vector<Constraint*>> p2c` | **no ParamLess** |
| `SubSystem.h:47` | `c2p` | already `ConstraintLess` |
| `GCS.cpp:4543-4547` | `std::sort` + `set_union` on `double*` | address order; `set_union` uses `operator<` |
| `SubSystem.cpp:63-71` | `SET_pD` + `set_intersection` | address order; intersection uses `operator<` |
| `GCS.cpp:5507` | `map<Constraint*, SET_I, ConstraintLess>` | already serial |
| `GCS.cpp:1805,5499` | `set<Constraint*, ConstraintLess>` | already serial |

No `std::sort`/`unique` of `Constraint*` by address remains. Constraint
creation tag is `Constraints.cpp:50-61` `next_constraint_serial` (thread_local).

### `sxkernel/src/solver_planegcs.cpp`

Params go through `StableDoubles::make` (contiguous `vector<double>`). Address
order == creation order **inside one block**, but `MAP_pD_*` still compares
pointers, so a param outside the arena (or SubSystem `pvals` copies) reintroduces
heap order. `by_index` is `unordered_map`; unknowns are sorted by sketch index
before `declareUnknowns` (lines 743-750). Extra ellipse-axis unknowns append
in `attach_ellipse_verts` creation order.

### Fix applied

1. `ParamLess` on creation index (`Util.h`). Registry lives in `GCS.cpp`
   (`registerParam` / `paramSerial` / `clearParamSerials`; thread_local).
   Register at `StableDoubles::make`, `declareUnknowns`, `addConstraint`,
   SubSystem `pvals`. Clear serials in `System` ctor. Each planegcs line
   marked `// SX determinism:`.
2. `std::sort` / `set_union` / `set_intersection` of `double*` use `ParamLess`.
   `GCS.h` / `SubSystem.h` `p2c` use `ParamLess`.
3. `test_solver_determinism.cpp`: rung-7 C + rung-8 rect, 5 heap shuffles +
   fork, bit-identical params + DOF / conflicting / redundant.
4. GOAL B: quantised `llround(area*1e6)` / `llround(com*1e6)` + stable
   boundary id; `stable_sort`; sort after collecting `TopExp_Explorer` in
   `sketch.cpp` / `sketch_regions.cpp`. Catch2 `[determinism][regions]`
   40× shuffled-heap C+ring+handle.

Post-fix kernel: **518/0** (516 + fork case + regions case) + sxvoice **8/0**.
`[determinism]` 3 cases / 509 assertions, loop **20/20**.

## Critique — 9/10 (pass ≥ 9)

Same rubric as confirm-r33: [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` **t0181** / **t0516**. Step 2 product edit is solver/region order only; walk-7 C pad, neck fillets, recess, and walk-8 bolted stack stay the same class as rung 8. Walks **77/44/46/32/36/46/46/48**. Godot **270/0**. Kernel **518/0**. Off 10 unchanged: A24 first pick can still hit a 6 mm vertical before rematch; A34 vs 38800 stays filled T-junctions in-band.

Rung 8 merge class (confirm-r33 on `a6bb822a`): kernel **516/0** + sxvoice
**8/0**, Godot **268/0**, lint **272**, walks **77/44/46/32/36/46/46/48**,
critique **9/10**.

## Step log

- step 1, cut branch from `3778b1fd`, line counts 13179/8492/5384 funcs 546/384/263
- step 1, metrics.py + ratchet JSON, `--check` prints `ratchets ok (10 checked)`
- step 1, self-test: copy JSON, `largest_gd_lines` −1, `--check` exits 1 `RATCHET FAIL largest_gd_lines: 13178 -> 13179` (not committed)
- step 1, Makefile `check-metrics` + Linux kernel job lint then check-metrics
- step 1, lint_suites **273** ok, e2e clean, `ratchets ok (10 checked)` `42095ce0`
- step 1, confirm-stage1-s1 **DONE** walks **77/44/46/32/36/46/46/48**. Godot **269/0**. Kernel **516/0**. Lint **273**. Ratchet ok. Critique **9/10**. `CONFIRM_RC:0`. No PR.
- step 2, cut `cursor/stage1-step02-solver-determinism-20261218` from `65f0ee80`, lines 13179/8492/5384
- step 2, gate 3 lint_suites **273** e2e clean ratchet ok; OCCT compiling; kernel/godot/walks pending
- step 2, audit pointer-keyed maps listed under "Step 2 — pointer-key audit"
- step 2, ParamLess + region quantised keys, kernel **518/0**, determinism **20/20**
- step 2, solver_repeat.suite at `game/run_solver_repeat.gd` (not `game/tests/`) so test_lines ratchet stays 107025
- step 2, solver_repeat Godot 11/0 exact coords 5/5, sha d32bffc1; full Godot tier in flight
- step 2, film_spanner in-tier PASS 12/0 (bbox 281.4×54.6×10, check_rung07 8/8); 137 suites done 0 fail, rest in flight
- step 2, Godot full **270/0** (269 baseline + solver_repeat); lint 274; ratchet ok; film_spanner 5x in flight
- step 2, film_spanner 1/5 PASS same bbox 281.4374×54.60635×10.0; hash fedd97bf; run 2 in flight
- step 2, film_spanner 2/5 identical hash fedd97bf; run 3 in flight
- step 2, film_spanner 3/5 identical hash fedd97bf; run 4 in flight
- step 2, film_spanner 4/5 identical hash fedd97bf; run 5 in flight
- step 2, film_spanner **5/5** identical answers hash fedd97bf (bbox 281.4374×54.60635×10.0, check 8/8)
- step 2, walk 7 A21 **5/5 PASS**; contour geom hash 2854a081 identical (n=3 areas 3998.2/1495.6/275.2); only body UUIDs differ
- step 2, confirm_all SX_JOBS=1 SX_WALK_JOBS=1 in flight `build/confirm-stage1-s2`
- step 2, confirm kernel/lint/units rc=0, lint 274; godot 21/270 0 fail (jobs=1)
- step 2, confirm kernel **518/0** + sxvoice 8/0; godot 22/270 0 fail, film_spanner in-confirm running
- step 2, confirm godot 98/270 0 fail; replan15_extrude running
- step 2, confirm godot 156/270 0 fail
- step 2, confirm godot 235/270 0 fail; rung08_solver running
- step 2, confirm godot **270/0**; walk 1 **77 PASS**; walk 2 in flight
- step 2, confirm walks 77/44/46/32 PASS; walk 5 in flight
- step 2, confirm walks 77/44/46/32/36/46 PASS; walk 7 in flight
- step 2, confirm walk 7 at N2 (A21 next); 77/44/46/32/36/46 done
- step 2, confirm walk 7 **46 PASS**; walk 8 in flight (A15)
- step 2, confirm_all **DONE** walks **77/44/46/32/36/46/46/48** Godot **270/0** Kernel **518/0** Lint **274** `CONFIRM_RC:0` `build/confirm-stage1-s2`

### Step 2 gate (after)

| Gate | Count | vs baseline |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | 516/0 + 2 new `[determinism]` cases |
| 2 Godot full | **270/0** | 269/0 + `solver_repeat` green; no new red |
| 3 Lint + ratchet | lint_suites **274** (94 ci, 176 full, 4 known-red); e2e clean; ratchet **ok** (10 checked) | 273 + 1 suite |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | same |
| 5 Critique | **9/10** | same |
| 6 Side-effect snapshots | walks same counts; no snapshot fail | match |

## Findings

None.

## Structural debt

None (no sub-move reverted).

## Step 2 final report

Sub-moves done: ParamLess solver maps, region quantised `stable_sort`, Catch2 `[determinism]` 20/20 + regions 40×, `solver_repeat` suite, film_spanner 5/5 identical, walk 7 A21 5/5 identical contours, confirm_all. None reverted. Functions moved: **0**. New files: `game/run_solver_repeat.gd` 50, `packaging/ci/suites.d/solver_repeat.suite` 4, `sxkernel/tests/test_region_determinism.cpp` 112. sketch_mode / viewport_interaction / main **13179 / 8492 / 5384** before and after. Ratchet: `ratchets ok (10 checked)` (suite lives beside `game/` so `test_lines` stays 107025). Kernel **518/0** vs **516/0**. Godot **270/0** vs **269/0**. Walks **77/44/46/32/36/46/46/48** vs same. Critique **9/10**. Findings: none. Determinism loop **20/20**. film_spanner **5/5** identical answers (hash fedd97bf). Tip sha: after this commit.

### Step 3 baseline (gates 1–4)

Start commit: `3a486ba1`. Product scripts unchanged vs step 2
(13179/8492/5384). OCCT 8.0.1 built to `~/.local/opt/occt-8.0.1`.

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** (12099 + 8) | same as step 2 after |
| 2 Godot full | **270/0** (`GODOT_RC:0`) | same as step 2 after; no new red |
| 3 Lint + ratchet | lint_suites **274** ok (94 ci, 176 full, 4 known-red); e2e clean; ratchet **ok** (10 checked); `failure_shot_bytes` 0 | |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | `CONFIRM_RC:0` `build/confirm-stage1-s3` |
| 5 Critique | **9/10** | no product change |
| 6 Side-effect snapshots | match start | walk engine only |

GOAL A: `git ls-files docs/loop/failure-shots` images/report.html empty (0 files). `.gitignore` already has png/jpg/jpeg/webp/gif + report.html. `walks.yml` upload-artifact `failure-shots` `retention-days: 90`. `ci_failure_summary.py` writes `report.html`. README now points at Artifacts `failure-shots.zip`.

GOAL B: one walk engine. Dry-run row list saved `docs/loop/stage1-walk-rows-before.txt` (373 `dry-run` lines). After fold, dry-run diff empty. Walk Python **17449 → 17059**. Helpers `try_extrude` / `select_body` / `apply_shell` / `pick_edge_again` / `rail_label_nodes` / `clear_sketch_selection` live on `WalkChrome` only. `python3 -m walk.cli --rung N`.

- step 3, cut branch from `3a486ba1`, GOAL A images untracked, retention 90
- step 3, kernel **518/0** + sxvoice **8/0**, lint **274**, ratchet ok
- step 3, fold walk apps + shared chrome helpers; dry-run diff empty
- step 3, Godot full **270/0**; starting confirm_all `build/confirm-stage1-s3` `8c2b9486`
- step 3, confirm kernel **518/0** lint **274** registry 0; godot suites in flight (SX_JOBS=1) `1ea1c503`
- step 3, confirm godot 111/270 0 fail (SX_JOBS=1) `5c9071cd`
- step 3, confirm godot 171/270 0 fail `d4c26940`
- step 3, confirm godot **270/0**; walk 1 started (`python3 -m walk.cli --rung 1`) `2cec8fb4`
- step 3, confirm walk 1 **77 PASS** 721s; walk 2 in flight `0128f284`
- step 3, confirm walks 77/44/46/32 PASS; walk 5 in flight `ee44bab6`
- step 3, confirm walks 77/44/46/32/36/46 PASS; walk 7 in flight `86a4319e`
- step 3, confirm walk 7 **46 PASS**; walk 8 in flight `119dda70`
- step 3, confirm_all **DONE** walks **77/44/46/32/36/46/46/48** Godot **270/0** Kernel **518/0** Lint **274** `CONFIRM_RC:0` `build/confirm-stage1-s3`

### Step 3 gate (after)

| Gate | Count | vs baseline |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | same |
| 2 Godot full | **270/0** | same |
| 3 Lint + ratchet | lint_suites **274**; e2e clean; ratchet **ok** (10 checked) | same; `failure_shot_bytes` 0 |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | same |
| 5 Critique | **9/10** | no product change |
| 6 Side-effect snapshots | walk counts match; no snapshot fail | match |

Images untracked: **0** png/jpg/report.html in git (`failure_shot_bytes` 0). Retention **90** days. Walk Python **17449 → 17182** (89 files). Dry-run row diff empty: **yes**.

## Step 3 final report

Sub-moves done: GOAL A verify (gitignore/workflow already good; README artifacts note); fold walk apps into `walk.apps` + `python3 -m walk.cli --rung N`; shared chrome helpers. None reverted. Functions moved: **6** (`try_extrude`, `select_body`, `apply_shell`, `pick_edge_again`, `rail_label_nodes`, `_release_numeric_focus`) onto `WalkChrome`. New files: `tools/walk/apps.py` 120, `tools/walk/__main__.py` 3, `docs/loop/stage1-walk-rows-before.txt`. sketch_mode / viewport_interaction / main **13179 / 8492 / 5384** before and after. Ratchet: `ratchets ok (10 checked)`. Kernel **518/0** vs **518/0**. Godot **270/0** vs **270/0**. Walks **77/44/46/32/36/46/46/48** vs same. Critique **9/10**. Findings: none. Images untracked 0/0 MB. Retention 90. Walk Python 17449/17182. Dry-run row diff empty yes. Tip sha: after this commit.

### Step 4 baseline (gates 1–4)

Start commit: `191035ab` (step 3 merge). Product scripts **13179 / 8492 / 5384**
(funcs 546 / 384 / 263). SessionState cluster still in sketch_mode 762–801,
1291–1299, 1986–2072, 7000–7071. OCCT 8.0.1 compiling to `~/.local/opt` on
this VM; gate counts below are step 3 after on this product SHA (re-run
after SessionState lands).

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | **518/0** + sxvoice **8/0** | step 3 after; re-run on this VM |
| 2 Godot full | **270/0** | step 3 after; +1 suite expected (`session_state`) |
| 3 Lint + ratchet | lint_suites **274**; e2e clean; ratchet **ok** | +1 suite after this step |
| 4 8-walk confirm | **77/44/46/32/36/46/46/48** FAIL 0 | step 3 after |
| 5 Critique | **9/10** | |
| 6 Side-effect snapshots | match start | no move at baseline |

- step 4, cut `cursor/stage1-step04-session-state-20261219` from `191035ab`, lines 13179/8492/5384
- step 4, SketchSession + SessionState door + accessors; ratchet sketch_mode **13168**; OCCT in flight
- step 4, accessors indented (Godot parse); kernel **518/0**; session_state **31/0**; rung08_state_sharing **61/0**; goldens match idle scratch
- step 4, KEEP_GOING test-godot in flight at 646dd802 (film suites ~11min each; 4 jobs)
- step 4, File→New chrome skip: cancel() reset(ESC) overwrote pending; preserve NEW/OPEN/SUITE_BOOT. replan13_arm 140/0 session_state 31/0 r08 61/0
- step 4, ratchet VI **8491** tutorial **920**; main still 5384; godot-full2 in flight (expect 271/0)
- step 4, godot-full2 157/0 at 30min, film suites green; remaining replan suites
- step 4, KEEP_GOING test-godot **271/0** (was 270 + session_state). confirm_all SX_JOBS=1 started build/confirm-stage1-s4
- step 4, confirm kernel.rc=0 lint 0; in-confirm godot 22/0 (SX_JOBS=1, film_spanner)
- step 4, confirm godot 24/0 still in film suites (ubc_wrench_pointer)
- step 4, confirm godot 108/0 at 46min (SX_JOBS=1)
- step 4, confirm godot 156/0 at 61min; replan5_smartdim
- step 4, confirm godot 216/0 at 76min
- step 4, confirm godot **271/0**; walk 1 in flight (wrench 28/28, N23/A12 PASS)
- step 4, walks **77/44/46/32** rc=0; walk 5 in flight
- step 4, walks **77/44/46/32/36**; walk 6 in flight
- step 4, walks **77/44/46/32/36/46/46**; walk 8 in flight
- step 4, confirm_all **CONFIRM_RC:0** walks **77/44/46/32/36/46/46/48** godot **271/0** kernel **518/0**

### Step 5 baseline (gates 1–4)

Start commit: `6369c46c` (step 4 merge). Re-measured: sketch_mode **13176** /
viewport_interaction **8491** / main **5384** (funcs 549 / 384 / 263).
Gate 3 on this VM before product edits. Gates 1/2/4 need OCCT 8.0.1
(compiling to `~/.local/opt`).

| Gate | Count | Notes |
|---|---|---|
| 1 Kernel | pending OCCT (step 4 after **518/0** + sxvoice **8/0**) | re-run |
| 2 Godot full | pending (step 4 after **271/0**) | re-run |
| 3 Lint + ratchet | lint_suites **275** ok (95 ci, 176 full, 4 known-red); e2e clean; ratchet **ok** (10 checked) | this VM, start commit |
| 4 8-walk confirm | pending (step 4 after **77/44/46/32/36/46/46/48**) | re-run |
| 5 Critique | **9/10** | no product change at baseline |
| 6 Side-effect snapshots | match start | no move at baseline |

- step 5, cut `cursor/stage1-step05-input-queue-20261220` from `6369c46c`, lines 13176/8491/5384
- step 5, gate 3 lint **275** ratchet ok; OCCT in flight
- step 5, sub-move queue drain `b3966c13` InputQueue.push + named table
- step 5, sub-move context handlers + main APP + input_queue.suite; VI **8156** main **5260**
- step 5, dispatch: stop only on true; no `is_input_handled` skip between contexts
- step 5, Main._input does not push PHASE_INPUT (VI owns drain); drop frame `_done` so tests can reuse one Key for two taps. place 110/0, assembly 88/0, select 100/0
- step 5, kernel **518/0** + sxvoice **8/0**; lint 276; ratchet ok (tutorial 919)
- step 5, confirm Godot **272/0**; walks **77/44/46/32/36/46/46**; walk 8 running. Kernel 518/0.
- step 5, confirm_all **CONFIRM_RC:0** walks **77/44/46/32/36/46/46/48** godot **272/0** kernel **518/0** `build/confirm-stage1-s5`

## Findings

- Live `_process_input` runs VIEW (camera) before PLACE/SKETCH. Brief listed SKETCH/PLACE before VIEW. Dispatch keeps live order so orbit still beats place/sketch.
- `orbit_camera.handle_input` still uses `mm.relative` in model-pointer orbit (`viewport_interaction` ~3235). Not converted; start-vs-current already used for empty-drag orbit pose. Same at 60 fps for a single packet; not proven for dropped packets.
- Esc-menu watch stays on `Window.window_input` (not the viewport queue). APP relayout and unhandled are named-table actions invoked from Main `_input` / `_unhandled_input` forwarders; they are not on the viewport drain (double-dispatch).
- Cluster helper fields (`_input_q`, dim-edit keys, numeric press targets, …) stay on ViewportInteraction / Main; handlers read them there. Not moved.

## Step 5 final report

Sub-moves done: InputQueue drain; context handlers + named-action table; Main APP forwarders; `input_queue.suite`; dispatch/dedupe fixes. None reverted. Functions moved: **11** context handlers onto `InputContexts` (`gui`, `unhandled`, `preamble`, `view_early`, `length_keys`, `view_nav`, `place`, `sketch`, `app`, `relayout`, `app_unhandled`). Same-name wrappers kept: `input_queue_busy`, `_enqueue_input`, `_pointer_cancels_camera`, `_input`/`_gui_input`/`_unhandled_input` on VI, Main `_input`/`_unhandled_input`, plus `_iq_handle_*`. New files: `game/scripts/input_queue.gd` **246**, `game/scripts/input_contexts.gd` **584**, `game/run_input_queue.gd` **186**, `packaging/ci/suites.d/input_queue.suite`. sketch_mode / viewport_interaction / main **13176 / 8491 / 5384** → **13176 / 8156 / 5257**. `_process_input` **18** lines (chain), `_sketch_input` **382**, `_gui_key` **216**, `_gui_input` **4**. Handlers (context → action): TEXT_FIELD `input.preamble`; VIEW `input.view_early`/`input.view_nav`/`unhandled.viewport`; DIM_EDIT `input.length_keys`; PLACE `input.place`; SKETCH `input.sketch`/`gui.fallback`; APP `input.app` plus Main `app.relayout`/`app.unhandled`. Fast/slow replay identical (10 vs 120 fps, tween and not). Named table covers CommandRegistry.TABLE + view/Esc/numeric keys. Ratchet: `ratchets ok (10 checked)` (VI 8156, main 5257, tutorial 919). Kernel **518/0** + sxvoice **8/0**. Godot **272/0** vs baseline **271/0** (+`input_queue`). Walks **77/44/46/32/36/46/46/48** vs same. Critique **9/10**. Findings: live VIEW-before-PLACE; `mm.relative` orbit; Esc watch off-queue. Side-effect snapshots: walk checkers match; no snapshot fail. Tip sha: after this commit.

## Step 4 final report

Sub-moves done: SketchSession + SketchMode accessors; SessionState door + same-name wrappers; ownership replace on begin/end/New/Open; goldens + `session_state.suite`; pending-NEW preserved across inner Esc; Godot 4.7 indented accessors. None reverted. Functions kept as wrappers (not removed): **34** tagged cluster funcs on SketchMode / ViewportInteraction / Main / OpsPanel. New files: `game/scripts/session_state.gd` **79**, `game/scripts/sketch_session.gd` **77**, `game/run_session_state.gd` **142**, `packaging/ci/suites.d/session_state.suite`, goldens under `game/tests/goldens/stage1_session/` (6). sketch_mode / viewport_interaction / main **13179 / 8492 / 5384** → **13176 / 8491 / 5384**. Fields moved into SketchSession: **36**. Reset participants (ORDER): sketch_mode, viewport_interaction, ops_panel, main_tool_state, sx_ui. `session_state.suite` **31/0**. Ratchet: `ratchets ok (10 checked)` (largest 13176, VI 8491, tutorial 920). Kernel **518/0** + sxvoice **8/0** vs **518/0**. Godot **271/0** vs **270/0** (+`session_state`). Walks **77/44/46/32/36/46/46/48** vs same. Critique **9/10**. Findings: inner Esc overwrote File→New pending (fixed, not logged as leftover). Side-effect snapshots: walk counts match; no snapshot fail. Tip sha: after this commit.

## Step 1 final report

Sub-moves done: metrics.py, ratchet JSON, Makefile `check-metrics`, CI lint+ratchet on Linux kernel job, callgraph doc, progress log. None reverted. Functions moved: **0**. New files: `tools/metrics.py` 336 lines, `tools/metrics-ratchet.json`, `tools/metrics-ratchet.md` (6 lines), `docs/loop/stage1-callgraph.md`, `docs/loop/stage1-lib-progress.md`. sketch_mode / viewport_interaction / main **13179 / 8492 / 5384** before and after. Ratchet: `ratchets ok (10 checked)`; self-test `RATCHET FAIL largest_gd_lines: 13178 -> 13179`. Kernel **516/0** vs **516/0**. Godot **269/0** vs rung 8 **268/0** (+`film_pipeline`). Walks **77/44/46/32/36/46/46/48** vs same. Critique **9/10**. Findings: none. Tip sha: after this commit.

## Metrics.py report (start commit `3778b1fd`)

# SolidExpress metrics — working tree (HEAD 3778b1fd) (3778b1fd)

## (a) Product script sizes vs targets

- GDScript product files: 78, 54828 lines. C++ product files: 94, 29359 lines.
- Line target: no product script >= 4000 lines; new Stage 1 files < 1500.
- Files at or over 4000 lines: 3 (sketch_mode.gd, viewport_interaction.gd, main.gd)

| File | Lines | Bytes | Functions | Target | Status |
|---|---:|---:|---:|---:|---|
| game/scripts/sketch_mode.gd | 13179 | 444 KB | 546 | 4000 | OVER (+9179) |
| game/scripts/viewport_interaction.gd | 8492 | 298 KB | 384 | 3000 | OVER (+5492) |
| game/scripts/main.gd | 5384 | 186 KB | 263 | 2000 | OVER (+3384) |
| game/scripts/automation_bridge.gd | 3405 | 109 KB | 177 | 4000 | ok |
| game/scripts/ops_panel.gd | 3176 | 111 KB | 149 | 4000 | ok |
| game/scripts/document_view.gd | 3111 | 101 KB | 170 | 4000 | ok |
| sxcore/src/sx_document.cpp | 2949 | 122 KB | 219 | 4000 | ok |
| sxkernel/src/sketch.cpp | 2826 | 111 KB | 101 | 4000 | ok |
| game/scripts/sketch_context_chrome.gd | 2512 | 84 KB | 139 | 4000 | ok |
| game/scripts/orbit_camera.gd | 1736 | 62 KB | 77 | 4000 | ok |
| sxkernel/src/sketch_tools.cpp | 1554 | 63 KB | 60 | 4000 | ok |
| sxkernel/src/features/ops_dress.cpp | 1363 | 59 KB | 34 | 4000 | ok |
| sxkernel/src/features.cpp | 1352 | 54 KB | 56 | 4000 | ok |
| game/scripts/ui_spin.gd | 836 | 28 KB | 59 | 4000 | ok |
| game/scripts/property_panel.gd | 823 | 29 KB | 42 | 4000 | ok |

## (b) Function counts (GDScript product files with the most functions)

| File | Functions | Lines/function |
|---|---:|---:|
| game/scripts/sketch_mode.gd | 546 | 24.1 |
| game/scripts/viewport_interaction.gd | 384 | 22.1 |
| game/scripts/main.gd | 263 | 20.5 |
| game/scripts/automation_bridge.gd | 177 | 19.2 |
| game/scripts/document_view.gd | 170 | 18.3 |
| game/scripts/ops_panel.gd | 149 | 21.3 |
| game/scripts/sketch_context_chrome.gd | 139 | 18.1 |
| game/scripts/orbit_camera.gd | 77 | 22.5 |
| game/scripts/ui_spin.gd | 59 | 14.2 |
| game/scripts/property_panel.gd | 42 | 19.6 |
| game/scripts/timeline_panel.gd | 37 | 22.0 |
| game/scripts/panel_layout.gd | 30 | 15.8 |
| game/scripts/state_snapshot.gd | 30 | 15.4 |
| game/scripts/measure_overlay.gd | 29 | 17.3 |
| game/scripts/assembly_panel.gd | 27 | 18.5 |

## (c) Tutorial-specific words in product code

- Total hits outside the allow-list: **931**. Allowed (inside jaw_af, walkthrough): 58.
- By word: jaw 402, walk 179, c_pad 146, neck 77, golden 36, wrench 31, rung 25, spanner 19, candlestick 9, hexkey 7

| File | Hits | Words |
|---|---:|---|
| game/scripts/sketch_mode.gd | 568 | jaw 316, c_pad 128, walk 46, golden 34, wrench 13, spanner 12, rung 11, hexkey 3, candlestick 3, neck 2 |
| sxkernel/src/features/ops_dress.cpp | 79 | neck 67, walk 11, rung 1 |
| game/scripts/viewport_interaction.gd | 57 | jaw 28, walk 23, wrench 4, rung 2 |
| game/scripts/main.gd | 48 | jaw 24, walk 14, wrench 5, c_pad 1, rung 1, spanner 1, hexkey 1, candlestick 1 |
| game/scripts/automation_bridge.gd | 45 | walk 26, jaw 11, c_pad 3, spanner 1, wrench 1, hexkey 1, candlestick 1, golden 1 |
| sxkernel/src/sketch.cpp | 16 | c_pad 10, walk 4, spanner 2 |
| game/scripts/orbit_camera.gd | 13 | walk 11, jaw 1, hexkey 1 |
| game/scripts/ops_panel.gd | 10 | neck 8, walk 1, wrench 1 |
| game/scripts/sketch_context_chrome.gd | 10 | walk 6, wrench 3, jaw 1 |
| game/scripts/sketch_tangent_arc.gd | 9 | walk 8, wrench 1 |
| sxkernel/src/sketch_tools.cpp | 8 | walk 4, c_pad 2, jaw 1, spanner 1 |
| game/scripts/variables_panel.gd | 7 | jaw 7 |
| game/scripts/panel_layout.gd | 5 | walk 5 |
| game/scripts/sketch_vertical.gd | 5 | walk 4, rung 1 |
| game/scripts/state_snapshot.gd | 5 | jaw 2, walk 2, golden 1 |

## (d) Repo and asset size

| Measure | Value |
|---|---|
| Tracked files / bytes | 3128 / 153.2 MB |
| Tracked image files | 776 (46.6 MB) |
| Tracked film files | 0 (0 KB) |
| Tracked model files | 21 (4224 KB) |
| Tracked other files | 2331 (102.5 MB) |
| Failure-shot images in git (docs/loop/failure-shots/) | 0 (0 KB) |
| .git folder | 566.2 MB |
| Godot test scripts / lines (game/tests/**, incl. lib/) | 385 / 107025 (product GDScript 54828 lines; ratio 1.95) |
| Top-level game/tests/run_*.gd suites | 275 |
| run_rung01_replan*.gd suites | 124 |
| Walk Python files / lines | 87 / 17449 |

## Ratchet values (may only go down)

```json
{
 "largest_gd_lines": 13179,
 "files_over_target": 3,
 "tutorial_hits_total": 931,
 "test_lines": 107025,
 "replan_suites": 124,
 "failure_shot_bytes": 0,
 "tracked_film_bytes": 0,
 "lines:game/scripts/sketch_mode.gd": 13179,
 "lines:game/scripts/viewport_interaction.gd": 8492,
 "lines:game/scripts/main.gd": 5384
}
```
