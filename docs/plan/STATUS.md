# solidexpress build status

Updated by agents on every merge. **Priority / what’s next:** [ROADMAP.md](ROADMAP.md). Task definitions: [implementation-plan.md](implementation-plan.md).

## Foundation-14b-11 — OpenSCAD geometry parity pass XI (final 7)

Twisted `linear_extrude` rotates about the 2D origin with **horizontal** XY
sections at `z_k = H·k/N` (ThruSections in ≤90° chunks — not a Frenet pipe).
Hollow
tapered cup ⊕ sphere rebuilds as a 24-gon frustum with the cavity floor
raised by `r`. Clipped convex ⊕ sphere is `{a+b}` hull-sum (shoji roof
<5 s). `projection(cut)` uses section or mesh-plane loops with holes;
`projection()` flattens the largest XY-facing planar face (holes kept, never
a convex hull). Covering-box
`intersection` clips in Z. Nested `union()` under `difference()` stays
one fused body so candleStand holders are not cutters. Catch2
`[openscad][f14b11]`. Branch `cursor/f14b11-openscad-parity-11-20270101`.
`SX_WALK_JOBS=2 ./tools/confirm_all.sh` → **`CONFIRM_EXIT:0`**.

## Foundation-14b-10 — OpenSCAD geometry parity pass X

Cap explicit `$fn` faceting to `3..24` (analytic circle/cylinder above that, so
`$fn=256` snap-box cylinders stay OCCT solids). Stop wrapping the whole
document in an implicit `union()`; non-recursive module bodies of 2–32 children
still fuse (recursive dumps stay sibling features). Convex pyramid ⊕ sphere uses
`{a+b}` hull-sum. Half-space cuts clip convex leftovers at the plane. Analytic
cone ⊕ ball rebuilds as a 24-gon frustum (no silent `keep_outer`,
`HonestBoolean::usable` still gates `apply_boolean`). Catch2 `[openscad][f14b10]`.
Branch `cursor/f14b10-openscad-parity-10-20270101`.

## Foundation-14b-9 — OpenSCAD geometry parity pass IX

Cached TTF bytes/`stbtt_fontinfo` with chord-tolerance flattening; one
`MakePrism` of a `text()` glyph-face compound and AABB-disjoint union as a
compound (no per-letter `BRepAlgoAPI_Fuse`); AABB culling of multi-solid
`difference()` against an axis-aligned box tool; explicit `$fn>=3` on 2D
`circle()` / 3D `cylinder()` as regular polygons; 2D `offset()` of TTF glyph
faces (holes kept); polyline chamfer offset (no `MakeFillet2d`); vertex-rebuild
of faceted pyramids after non-uniform scale so bottom cuts sit at `z=0`. Catch2
`[openscad][f14b9]`. Branch `cursor/f14b9-openscad-parity-9-20270101`.

## Foundation-14b-8 — OpenSCAD geometry parity pass VIII

TrueType 2D `text()` (Liberation Sans Regular/Bold via vendored stb_truetype,
holes, OpenSCAD size/advance/halign/valign); transformed `$fn` pyramid
`{a+b}` Minkowski as a watertight solid; `search()` splits string matches
against table rows; `polygon(points, paths)` faces with holes;
`difference()` n-ary cut of leaf tools without pre-fusing. Catch2
`[openscad][f14b8]`. Branch `cursor/f14b8-openscad-parity-8-20270101`.
`SX_WALK_JOBS=2 ./tools/confirm_all.sh` → **`CONFIRM_EXIT:0`**.

## Foundation-14b-7 — OpenSCAD geometry parity pass VII

Flatten `union`/`group`/`for` under `hull()` so nested loops keep analytic
samples; convex Minkowski `{a+b}` for rotated/scaled cones and polyhedra
before `box_kernel`; n-ary batched cuts for Menger-style differences <10 s;
positional `text(t, size, …)` plus 2D filled glyphs and `linear_extrude(center)`;
`search()` binding in module and file scope; empty `group`/`union` branches
skipped; non-uniform `scale` via NURBS `GTransform`; 3-way extruded-text
`intersection`. Catch2 `[openscad][f14b7]`. Branch
`cursor/f14b7-openscad-parity-7-20270101`. `SX_WALK_JOBS=2 ./tools/confirm_all.sh`
→ **`CONFIRM_EXIT:0`**.

## Foundation-14b-6 — OpenSCAD geometry parity pass VI

Restore `intersection_for` / transform-bound `for` unrolling (`Old__example014`,
`for (a=[0,180]) rotate(a)`); unroll loops whose body calls a `children()`
module (`Old__example018`); keep string values for `==`/`!=` and evaluate
`str()`; fold expression `r`/`d1`/`d2` for `cylinder` + `minkowski` Z span;
scope last-assignment-wins hoist (`Parametric__candleStand`); nested list
index + `rotate(angle, axis)`; digit-leading identifiers (`8bit_polyfont`) and
`/usr/share/openscad/libraries`; robust `intersection` (no leftover cutters)
and n-ary fuse for `Old__example019` <10 s. Catch2 `[openscad][f14b6]`. Branch
`cursor/f14b6-openscad-parity-6-20270101`. `SX_WALK_JOBS=2 ./tools/confirm_all.sh`
→ **`CONFIRM_EXIT:0`**.

## Foundation-14b-5 — OpenSCAD geometry parity pass V

Module-parameter shadowing of customizer ids so `Basics__minkowski` minkowski
kernels fold to numbers; unary `+` / `lookup()` in unrolled `for` loops;
list-of-expression `for` ranges, `rot[axis]`, and `%`; positional/negative 2D
`offset()`; two-section tapered `linear_extrude(scale=…)`; non-recursive
expansion budget 64k with recursive depth 16 / 500 calls; `for_block` sequential
cut skip; fuzzy compound `intersection`; multi-face `rotate_extrude`;
`text` halign/valign. Catch2 `[openscad][f14b5]`. Nested `for` in
`difference()` unions iterations (parent boolean cuts) instead of
`cut_compound` among tools. Branch
`cursor/f14b5-openscad-parity-5-20270101`. `SX_WALK_JOBS=2 ./tools/confirm_all.sh`
→ **`CONFIRM_EXIT:0`**.

## Foundation-14b-4 — OpenSCAD geometry parity pass IV

Ten surgical importer/kernel fixes from the 67-STL audit: 2D `region_boolean`
(fuzzy planar faces) feeding extrude; vector arithmetic in primitive/transform
args and `for` loops; user-function results assigned to variables; computed
`children(i)`; `hull()` sphere/cylinder radius samples; `linear_extrude` of
every 2D child; `undef` ternary in assignments; `lookup()` + trailing commas;
clockwise `twist`; minkowski extreme-vertex `{a+b}` (`cone_chamfer` <500 ms)
and recursive-module expansion cap. Catch2 `[openscad][f14b4]`. Branch
`cursor/f14b4-openscad-parity-4-20270101`. `SX_WALK_JOBS=2 ./tools/confirm_all.sh`
→ **`CONFIRM_EXIT:0`**.

## Foundation-14b-3 — OpenSCAD geometry parity pass III

Importer/kernel: formula sanitization + CSG modifiers; `for_block` fuzzy
fallback; empty transform no-op; `$t` defaults, assignment hoist, recursive
functions, expansion budget; STL skips 2D profiles; `intersection_for`; hull
multi-var `for`; `undef` NaN logic; positional `cylinder(h,r1,r2)`; ruled
twisted extrude; convex cone minkowski hull + hollow sphere dilation.
Catch2 `[openscad][f14b3]`. Branch `cursor/f14b3-openscad-parity-3-20261231`.


## Rung 12 — needle-nose pliers (3 instances)

Pin Ø3/8"×1/2" + two identical half-lap handles on an as-built revolute `0°..30°`. Inch/fraction ExactValue (`3/8 in` = 9.525 mm, no Range snap), SelectByRule fillet chain, 32×1/32" 45° serrations, F8 spline grip, F10 `"free"` print hole + fine-detail 2-bead check, drag-to-mate on implicit connectors (Alt-drag ghost). 3-object 3MF (`xmlns:sx`). Walk 12 (`p12_*`, 10 rows). Unpatched `SX_WALK_JOBS=2 ./tools/confirm_all.sh` → **`CONFIRM_EXIT:0`**. Branch `cursor/rung-12-pliers-20261226` (not merged). Result: [`rung-12-result.md`](../loop/rung-12-result.md).

## Rung 11 — printable C-clamp (5 parts / 6 instances)

Printable C-clamp on F9 AKI + F10 Print Foundation: clamp C-frame, Tr12x3 screw, tommy bar, swivel bush, two caps. Kernel fixture `build_c_clamp` + CommandBus `clamp.build` / `feature.thread` / `clamp.dims`. Screw Coupler `1.5 mm / 360°`, bush–anvil Distance `1.0–54.0 mm`, printable ISO 60° / Tr 30° threads with `PrinterFitProfile` nut opening, `0.5×45°` chamfers, PrintChecks `thread_flank` exemption, 6-object 3MF (`xmlns:sx`, 3 basematerials). Walk 11 (`c11_*`, 9 rows). Branch `cursor/rung-11-c-clamp-20261226`.

## Rung 10 — clearance gauge → calibrated PrinterFitProfile

Maker’s Muse–style printable 5-gap clearance gauge (`0.50 / 0.40 / 0.30 / 0.20 / 0.15 mm` per side) on Foundation-10 (`PrinterFitProfile`, multi-object 3MF) + Foundation-9 AKI/`simcore` clearance. CommandBus/MCP: `print.generate_clearance_gauge`, `print.measure_gauge_gaps`, `print.calibrate_fit_profile` (`"0.25 freed"`). Walk 10 (`c10_*`, 12 rows) lives in Form / Fit Profile. Default Model workspace stays clean. Branch `cursor/rung-10-clearance-gauge-20261225`.

## Rung 7 — combination spanner (PR #280)

Shipped: 17° construction, 3-click ellipse 55 steep × 50 along 17°, Parallel jaw offsets, Mirror Entities + Symmetric, Power Trim ellipse → C and two AF-25 hexes → 12-point, Mid Plane 10 / 6, R30/R20 neck fillets (MakeFillet-first + AABB clip), Convert + Offset 5 Cut Blind 1, R3, Feature Mirror about Front, R1, 46-row walk, `check_rung07.py`. Bars: the table in [`rung-07-result.md`](../loop/rung-07-result.md). Suites **244 run + 4 known-red**.

## Spanner film (`cursor/spanner-film-20261019`)

WP8–WP9 added film `spanner` (WalkUI07 profile/boss/dress via `SpannerFixture`), `docs/howto/spanner.md`, and `run_film_spanner_tests.gd` (`tier=full`). Recess is the walk A29 Line-chain racetrack Cut Blind 1 (closed corners; no Flip Side). Poster `website/assets/screenshots/spanner.png`. No `website` object. Featured set stays 12. Film: 12 checks, 0 failures; `check_rung07` final **8/8** at bbox **281.450×54.591×10.000**. Walk 7 **46/46**. Headless **245/0**. `lint_suites: 249 suites ok (82 ci, 163 full, 4 known-red)`. Counts: [`post-rung-07-result.md`](../loop/post-rung-07-result.md).

`precision_plate` calibrated at 95 s wall (685 frames, container 22.833 s), so spanner stayed at 30 fps (1385 s wall). The WebM is VP9 1600×900 at 30 fps. Container duration 273.233 s is the unique-frame video track (8197 frames). The writer drops duplicate presents (dup=7270); Godot process-clock was 15474 frames (00:08:35:24) and the last caption ends at 08:35.567. The poster is that video track's last picture (frame 8196). Muxing the `.vtt` was retired in `sx-movies` (captions are burned in; a subtitle stream doubled player length). `quit_after` is 36000 (4800 and 12000 cut the film mid-sequence).

`spanner.webm` is not on Release `demo-movies` (this token cannot upload). It is not in `published-demos.json` or `demo-catalog.json`. `website/features.html` renders the catalog ∩ the live Release list; do not hand-write a card. WebM, VTT, and poster are on `origin/cursor/demo-artifacts-spanner` (handoff, not for merge) and `/opt/cursor/artifacts/`. No `.webm` / `.vtt` on this branch.

Pending publish:

```
gh release upload demo-movies -R solidexpress/solidexpress --clobber spanner.webm spanner.vtt
SX_MOVIES_OUT=/tmp/sx-movies SX_SKIP_UPLOAD=1 scripts/sx-publish-demo-movies spanner
```

Then a person who can upload decides whether to feature it (swap, not grow past 12). Dry-run (`SX_MOVIES_OUT=/tmp/sx-movies scripts/sx-publish-demo-movies --dry-run spanner`) wrote nothing:

```
dry-run poster: spanner → website/assets/screenshots/spanner.png
dry-run upload 4 assets to solidexpress/solidexpress@demo-movies: /tmp/sx-movies/spanner.webm website/assets/screenshots/spanner.png /tmp/sx-movies/spanner.vtt game/tests/ui_movie_manifest.json
dry-run emit curated published-demos + demo-catalog featured (append spanner)
dry-run: no gh call, no file change
```

The dry-run "append" line is the script's generic message; `emit` still writes the curated 12 because spanner has no `website` object. Do not grow `EXPECTED_COUNT`.

## Post-rung-6 cleanup (`cursor/post-rung-06-cleanup-20261018`)

Part A WP1–WP7: `CandlestickFixture`, `BooleanTarget`, `FaceLabelPark`, `ARM_CLEAR`, FilmSteps (tangent / 3-point / ellipse / sweep / draft), `SweepFuse.POLICY`, WalkUI06 split. WP11: mixin imports (`R12_BULGE`, `SxError`). Confirm: walks 77/77, 44/44, 46/46, 32/32, 36/36, 46/46; `check_rung05` 10/10; `check_rung06` 7/7; headless **236/0**. Counts: [`post-rung-06-result.md`](../loop/post-rung-06-result.md).

## Candlestick film (`cursor/candlestick-film-20261018`)

WP8–WP9 added film `candlestick` (WalkUI06 profile/path/cut via `CandlestickFixture`), `docs/howto/candlestick.md`, and `run_film_candlestick_tests.gd` (`tier=full`). Poster `website/assets/screenshots/candlestick.png`. No `website` object. Featured set stays 12. Confirm: walk 6 **46/46**; `check_rung06` 7/7; headless **237/0**; `lint_suites: 241 suites ok (79 ci, 158 full, 4 known-red)`; film 12 checks, 0 failures, bbox 304.109×220×223.998. Counts: [`post-rung-06-result.md`](../loop/post-rung-06-result.md).

`precision_plate` calibrated at 115 s wall (685 frames) for a 29.6 s film, so candlestick stayed at 30 fps (352 s wall). The WebM is VP9 1600×900 at 30 fps. Container duration 67.200 s is the unique-frame video track (2016 frames). The writer drops duplicate presents (dup=1514); Godot process-clock was 3537 frames (00:01:57:27) and the last caption ends at 01:57.667. The poster is that video track's last picture (frame 2015). Muxing the `.vtt` was retired in `sx-movies` (captions are burned in; a subtitle stream doubled player length).

`candlestick.webm` is not on Release `demo-movies` (this token cannot upload). It is not in `published-demos.json` or `demo-catalog.json`. `website/features.html` renders the catalog ∩ the live Release list; do not hand-write a card. WebM, VTT, and poster are on `origin/cursor/demo-artifacts-candlestick` (handoff, not for merge) and `/opt/cursor/artifacts/`. No `.webm` / `.vtt` on this branch.

Pending publish:

```
gh release upload demo-movies -R solidexpress/solidexpress --clobber candlestick.webm candlestick.vtt
SX_MOVIES_OUT=/tmp/sx-movies SX_SKIP_UPLOAD=1 scripts/sx-publish-demo-movies candlestick
```

Then a person who can upload decides whether to feature it (swap, not grow past 12). Dry-run (`SX_MOVIES_OUT=/tmp/sx-movies scripts/sx-publish-demo-movies --dry-run candlestick`) wrote nothing:

```
dry-run poster: candlestick → website/assets/screenshots/candlestick.png
dry-run upload 4 assets to solidexpress/solidexpress@demo-movies: /tmp/sx-movies/candlestick.webm website/assets/screenshots/candlestick.png /tmp/sx-movies/candlestick.vtt game/tests/ui_movie_manifest.json
dry-run emit curated published-demos + demo-catalog featured (append candlestick)
dry-run: no gh call, no file change
```

The dry-run "append" line is the script's generic message; `emit` still writes the curated 12 because candlestick has no `website` object. Do not grow `EXPECTED_COUNT`.

## Rung 6 — candlestick (PR #275)

Shipped: tangent-arc constraints, two-point Horizontal, temp-axis snap + silhouette dim, real ellipse, sweep default fuse, circular spine, extrude-cut draft 15° inward, survey colours/glyphs/edges/hover/planes, 46-row walk, `check_rung06.py`. Bars: the table in [`rung-06-result.md`](../loop/rung-06-result.md). Suites **236 run + 4 known-red**. spine: arc.

## Post-rung-5 cleanup (`cursor/post-rung-05-cleanup-20261016`)

WP8–WP9 added film `flanged_pipe`, `docs/howto/flanged-pipe.md`, and `run_film_flanged_pipe_tests.gd` (`tier=full`). Poster `website/assets/screenshots/flanged_pipe.png`. WP11 confirm: walks 77/77, 44/44, 46/46, 32/32, 36/36; `check_rung05` 10/10; headless **229/0**. Counts: [`post-rung-05-result.md`](../loop/post-rung-05-result.md).

`precision_plate` calibrated at 110 s wall for a 29.6 s film, so flanged_pipe stayed at 30 fps (194 s wall). The WebM is VP9 1600×900 at 30 fps. Container duration 60.800 s matches the caption timeline (last cue ends at 01:00.800). The poster is that timeline's last picture on the video track (1084 frames). The writer drops duplicate presents, so the video track ends at 36.133 s and a seek on the muxed file goes past it.

`flanged_pipe.webm` is not on Release `demo-movies` (this token cannot upload). It is not in `published-demos.json` or `demo-catalog.json`. `website/features.html` renders the catalog ∩ the live Release list; do not hand-write a card. The WebM and VTT stay outside git (`/opt/cursor/artifacts/flanged_pipe.webm` and `.vtt`).

Pending publish:

```
gh release upload demo-movies -R solidexpress/solidexpress --clobber flanged_pipe.webm flanged_pipe.vtt
SX_MOVIES_OUT=/tmp/sx-movies SX_SKIP_UPLOAD=1 scripts/sx-publish-demo-movies --feature flanged_pipe
```

Then one follow-up commit of the two JSON files (and the `website` object + `EXPECTED_COUNT`) by a person who can upload. Dry-run (`SX_MOVIES_OUT=/tmp/sx-movies scripts/sx-publish-demo-movies --dry-run --feature flanged_pipe`) wrote nothing:

```
dry-run poster: flanged_pipe → website/assets/screenshots/flanged_pipe.png
dry-run upload 4 assets to solidexpress/solidexpress@demo-movies: /tmp/sx-movies/flanged_pipe.webm website/assets/screenshots/flanged_pipe.png /tmp/sx-movies/flanged_pipe.vtt game/tests/ui_movie_manifest.json
dry-run emit curated published-demos + demo-catalog featured (append flanged_pipe)
dry-run: no gh call, no file change
```

## Website wrench film — pointer, pacing, flat backdrop (`cursor/wrench-film-polish`)

Shipped: every film click and field edit goes through `FilmActor` (pointer travels first). `FilmPresentation` owns one pacing model (travel speed, typing CPS, dwell, result pause). Scenic/HDRI stays locked off for films (`presentation_lock`). View changes (named-view keys, zoom, orbit, Look-at, sketch-plane snap) go through the same Actor: pointer first, a key pill or mouse-button glyph on the ring, camera lerped. App jumps after a click are replayed. Gate: `run_film_ubc_wrench_pointer_tests.gd` (wrench + hull loft). `loft_guide_rail` is a U-transom → oval-bow hull.

## Rung 5 — flanged pipe (PR #270)

Shipped: two-face Shell chip, Circular Sketch Pattern 8/360 about origin, Feature Mirror (fuse New, skip Shell, one body), re-shell that does not thicken +Z walls, Fillet R5 on both flange outer faces, 36-row walk, `check_rung05.py`. Bars: the table in [`rung-05-result.md`](../loop/rung-05-result.md). Suites **228 run + 4 known-red**.

## Post-rung-4 cleanup (`cursor/post-rung-04-cleanup-20261015`)

Shipped: `SketchRegions` (host-face split + click-to-index), `IntentResolver` on region pick (Cut + Through All), finish-bar contour chips hidden on a host face, wrench Trim kept (mouth cap pick parked), `SketchOffset.KINDS`, WP3 dummy `render=` + `run_tier` cache, click budget 129→92 on the wrench film, film `hexkey` + `docs/howto/hexkey.md`. Counts: `docs/loop/post-rung-04-result.md`. Confirm: walks 77/77, 44/44, 46/46, 32/32; headless 223/0.

Parked: CommandBus / stay-armed fillet, Jaw as a parametric template, mouth-cap region pick, SelectionContext carry-over, view-independent pick, HintLayer, keymap-as-data, pixel `render=viewport` (still the §9 cap-colour miss).

## Rung 4 — hex key / Swept Boss (`cursor/rung-04-20261015`)

WP1–WP9 and WP11 shipped. WP10 skipped (polyline `check_rung04.py final` already 5/5). WP12 `tools/confirm_all.sh` **met the bar**: walks 77/77, 44/44, 46/46, 32/32; `check_rung04` final 5/5; headless 221 run / 0 failed; critique **9/10**. Details: `docs/loop/rung-04-result.md`. Iso empty space stays ground: `OriginPlanes.ray_hit` uses orbit yaw/pitch (`FACE_ON`), not the pick ray.

## Rung 3 — Tutor1 (PR #252)

Shipped: origin anchor, face `pick` / `plane`, circle convert, Offset Entities, Shift+face fillet, section presets and cap, 46-row walk, `check_rung03.py`. Bars: the table in `rung-03-result.md`. Suites **213 run + 4 known-red**.

## Post-rung-3 cleanup

Part A shipped WP1, WP2, WP4, WP5. WP3 was retried and stays parked: X11 + Vulkan draws, then `rung03_section` fails because the removed-half sample is the cap colour. ★ WP6 and WP7 were not started (`roadmap.md` §9).

Part B: film `tutor1` and `docs/howto/tutor1.md` (WP8), `run_film_tutor1_tests.gd` (`tier=full`, WP9), poster `website/assets/screenshots/tutor1.png` (WP10). The movie caption bar was taking the click meant for the distance chip, so the boss stayed at the 20 mm default and the fillet radius stayed 2 mm. Captions ignore the mouse, and the typed 25 and both fillets land. `lint_suites: 218 suites ok (67 ci, 147 full, 4 known-red)` so the tier is **214 run + 4 known-red**. R5 on the green film run is 9 edges; R1.5 is 2. `check_rung03.py final` is 29/29.

The WebM is VP9 1600×900 at 30 fps. Container duration 61.800 s matches the caption timeline (last cue ends at 01:01.800). The poster is that timeline's last picture on the video track (frame 1053 of 1054). The writer drops duplicate presents, so the video track ends at 35.133 s and a seek on the muxed file goes past it. `precision_plate` calibrated at 101 s wall for a 33.4 s film, so tutor1 stayed at 30 fps (169 s wall).

`tutor1.webm` is not on Release `demo-movies` (this token cannot upload). It is not in `published-demos.json` or `demo-catalog.json`. `website/features.html` renders the catalog ∩ the live Release list; do not hand-write a card. The WebM and VTT stay outside git (`/opt/cursor/artifacts/tutor1.webm` and `.vtt`).

Pending publish:

```
gh release upload demo-movies -R solidexpress/solidexpress.github.io --clobber tutor1.webm tutor1.vtt
SX_MOVIES_OUT=/tmp/sx-movies SX_SKIP_UPLOAD=1 scripts/sx-publish-demo-movies --feature tutor1
```

Then one follow-up commit of the two JSON files, by a person who can upload. Dry-run (`SX_MOVIES_OUT=/tmp/sx-movies scripts/sx-publish-demo-movies --dry-run --feature tutor1`) wrote nothing:

```
dry-run poster: tutor1 → website/assets/screenshots/tutor1.png
dry-run upload 2 assets to solidexpress/solidexpress.github.io@demo-movies: /tmp/sx-movies/tutor1.webm /tmp/sx-movies/tutor1.vtt
dry-run published-demos → website/assets/published-demos.json (11 ids, append ['tutor1'])
dry-run demo-catalog featured append ['tutor1'] → 11 rows
dry-run: no gh call, no file change
```

`tools/confirm_all.sh`: walks 46/46, 77/77, 44/44. Checkers in `docs/loop/post-rung-03-result.md` (rung 3 final 29/29, rung 2 16/16, wrench 28/28, DIAG 18/22). Headless **214 run, 0 failed**. `EdgeScreenPick` keeps the edge under the cursor; depth wins only for a stacked twin, so the wrench neck stays vertical and Tutor1 R5 stays 9 edges. `film_tutor1_tests` is in the 214 (13 checks, `29/29`). Lint `218 suites ok (67 ci, 147 full, 4 known-red)`. Tutor1 WebM re-rendered (18,808,869 bytes, container 61.800 s); the film script did not change, so the poster is unchanged.

## Rung 2 — Lesson 2 box (PR #246)

Shipped: `PlaneBasis`, `TopoCue`, Shell chip, Convert on a face, point-line Smart Dim, bridge face identity, `Rung` descriptor, `check_rung02.py`, 44-row walk. Suites **206 run + 4 known-red**. Checker bar: `check_rung02.py` base 3/3, rounded 7/7, shell 13/13, final 16/16 at width 60 and at width 65.

## Post-rung-2 cleanup

Organization pass after rung 2, before the lesson-2 film. Behaviour unchanged. History: `git log -- docs/loop`.

Shipped Part A WP1–WP12. WP12 adds `FilmSteps` (click-only film steps) and `BoxFixture` (the 100×60×50 validation box). `film_ubc_wrench.gd` is 303 lines. That extraction is net −63 lines. Suites stay **206 run + 4 known-red** (`lint_suites: 210 suites ok (62 ci, 144 full, 4 known-red)`). No ★ work package was parked (WP4, WP7, WP10 shipped). The Revert rule fired for none. Plane-basis check count stays 76 (WP8's +6).

Part B: film `lesson2_box` and `docs/howto/lesson2-box.md` (WP13), `run_film_lesson2_box_tests.gd` (`tier=full`, WP14), poster `website/assets/screenshots/lesson2_box.png` (WP15). `lint_suites: 211 suites ok (62 ci, 145 full, 4 known-red)` so the tier is **207 run + 4 known-red**. The WebM is VP9 1600×900 at 30 fps. Container duration 67.667 s matches the caption timeline (last cue ends at 01:07.667). The poster is that timeline's last picture (`ffmpeg -sseof -0.1` on the video track): the writer drops duplicate presents, so the video track ends at 41.966 s and `-sseof` on the muxed file seeks past it. `precision_plate` calibrated at 48 s wall for a 33.4 s film, so the box render stayed at 30 fps (about 85 s wall, under the 90-minute ceiling).

`lesson2_box.webm` is not on Release `demo-movies` (this token cannot upload). It is not in `published-demos.json` or `demo-catalog.json`. `website/features.html` renders the catalog ∩ the live Release list; do not hand-write a card. The WebM and VTT stay outside git (`/opt/cursor/artifacts/lesson2_box.webm` and `.vtt`).

Pending publish:

```
gh release upload demo-movies -R solidexpress/solidexpress.github.io --clobber lesson2_box.webm lesson2_box.vtt
SX_MOVIES_OUT=/tmp/sx-movies SX_SKIP_UPLOAD=1 scripts/sx-publish-demo-movies --feature lesson2_box
```

Then a one-line follow-up commit. Dry-run (`SX_MOVIES_OUT=/tmp/sx-movies scripts/sx-publish-demo-movies --dry-run --feature lesson2_box`) wrote nothing:

```
dry-run poster: lesson2_box → website/assets/screenshots/lesson2_box.png
dry-run upload 2 assets to solidexpress/solidexpress.github.io@demo-movies: /tmp/sx-movies/lesson2_box.webm /tmp/sx-movies/lesson2_box.vtt
dry-run published-demos → website/assets/published-demos.json (10 ids, append ['lesson2_box'])
dry-run demo-catalog featured append ['lesson2_box'] → 10 rows
dry-run: no gh call, no file change
```

## Post-rung-1 cleanup

Organization pass after rung 1 on one PR. Behaviour unchanged. History: `git log -- docs/loop`.

Shipped: WP1 baseline/ledger, WP2 loop-doc purge (−22,371 lines), WP3 dead code (−381), WP4 `SxSuite` (−2,634 net), WP5 `SxInput` (−1,670 net), WP6 retire chain/walk suites (−3,537; **202 run + 4 known-red**), WP7 lint rule table, WP8 `tools/walk/` package, WP9 kernel `FeatureTypeInfo` + `kApplyHandlers`, WP10 File/WorkMode/bridge tables, WP11 `SketchGeom`, WP12 `SketchToolSpec`, WP13 CI `setup-occt` composite (kernel, macos-kernel, godot-smoke).

Parked: ranks 13–15 and the `release.yml` / `linux-test-build.yml` composite conversion — see [roadmap.md §7](roadmap.md). Suite count stays **202 run + 4 known-red** through Part A (Part B adds the wrench film suite).

WP10 pins File menu ids in `run_menu_tests.gd` (`test_file_menu_ids`, +32 checks). That line of the check-count ledger is the only intentional CP2 delta versus WP6.

Part B: film `ubc_wrench` + `run_film_ubc_wrench_tests.gd` (`tier=full`). Suites **203 run + 4 known-red**.

`ubc_wrench` is on Release `demo-movies` and in `published-demos.json` and `demo-catalog.json`.

## 0.1.7 — rung 8 (pipeline assembly)
- SolidExpress `VERSION` is 0.1.7. Rung 8 (pipeline assembly, UBC ELEC391 Exercise 4) is fully makeable (#286).

## 0.1.6 — rung 7 (combination spanner)
- SolidExpress `VERSION` is 0.1.6. Rung 7 (combination spanner, video RZB8m9li098) is fully makeable (#280).

## 0.1.5 — rung 6 (candlestick)
- SolidExpress `VERSION` is 0.1.5. Rung 6 (SolidWorks Revolve & Sweep candlestick) is fully makeable (#275).

## 0.1.4 — rung 5 (flanged pipe)
- SolidExpress `VERSION` is 0.1.4. Rung 5 (UBC ELEC391 Exercise 3 flanged pipe) is fully makeable (#270).

## 0.1.3 — rung 4 (hex key)
- SolidExpress `VERSION` is 0.1.3. Rung 4 (Pano Central hex key Swept Boss) is fully makeable (#256).

## 0.1.2 — rung 3 (Tutor1)
- SolidExpress `VERSION` is 0.1.2. Rung 3 (Learn SOLIDWORKS Lesson 1: Parts, Tutor1) is fully makeable (#252).

## 0.1.1 — rung 2 (Student Guide box)
- SolidExpress `VERSION` is 0.1.1. Rung 2 (SolidWorks Student Guide Lesson 2 box) is fully makeable (#246).

## 0.1.0 — post-rung-1 cleanup + wrench demo
- SolidExpress `VERSION` is 0.1.0: the post-rung-1 cleanup (#243) plus the UBC wrench demo video.

## 0.0.13 — rung 1 (UBC wrench)
- SolidExpress `VERSION` is 0.0.13. Rung 1 of the SolidWorks tutorial ladder (UBC wrench) is fully makeable: jaw angle label, open-jaw cut, selection/fillet picking at small window sizes, and a test-only automation bridge for checklist walks.

## View menu Orientation — sx-037 A16
- Menu-bar View → Orientation lists Front, Back, Left, Right, Top, Bottom, Isometric with shortcuts 1, 4, 6, 2, 3, 8, 7. The menu, the HUD View list, and those number keys call `OrbitCamera.apply_standard_view_id`.
- Cardinal views are orthographic and axis-aligned (Top/Bottom at ±90°, not ±89°) with the pivot on the part. A straight top view looks through the open jaw, so a click in that slot does not select; the head click is on the remaining meat. Isometric stays the angled view and uses the same framing path. An empty New document keeps the biased grid aim.
- Gate: `run_view_orientation_tests.gd` (`tier=ci`).

## sx-037 L12 — Select hover Δ, thin-line pick, Esc, stale ✕
- Select hover shows the measure ✕ with the entity's Δu/Δv. The mark clears when the pointer leaves, on F / Shift+F / HUD Frame, and on deselect or an empty-ground click (the `0.00` bound label goes with it). A shaft-line click uses a screen-pixel pick radius and still selects through a few pixels of jitter. The next Esc is `Selection cleared — Esc again exits the sketch`.
- Gate: `run_rung01_l12_measure.gd` (`tier=ci`).

## sx-037 N7 — armed rail tool shows a 3 px accent bar
- The pressed fill was the same accent as the 3 px left border, so the armed Jaw / Rect / Circle button read as a flat blue fill. The fill is now a darker accent, the border is pure accent with square corners and no blend, and a 3 px `RailAccentBar` is drawn on top inside the button (the rail scroll clips anything that uses an expand margin).
- Gate: `run_rung01_replan16_chrome.gd` C3 (left 3 px column is accent, the next pixel is not, hover is not, only one bar lit).

## Rung 1 replan 16 — sx-037 GUI walk replay
- Headless replay `run_rung01_replan17_walk.gd` drives the sx-037 checklist in order (blank, face sketch, trim/cut, slot, fillets, export, open, nut). One run: nut 7/7, blank 5/5, wrench 28/28, thick 7/7, about 29 s, `tier=ci`.
- Save re-entry no longer prints `Editing sketch` (that sentence stays on the pencil click). An idle property panel no longer takes Esc away from an armed Fillet (`Edge pick cancelled`).

## sx-036 — Esc keeps a committed sketch; Save keeps undo
- Final Esc on a sketch that already has entities calls `exit_sketch()` (`Sketch saved`). An empty sketch, including one whose only action was a dropped first point, still cancels. Select on a line does not leave a measure ✕. A dimension editor blocks measure overlays and clears any ✕ on Esc or Enter.
- Part mode: Ctrl+Shift+Z and Ctrl+Y redo (`Redo`). Ctrl+Z stays undo.
- Choosing Up To Surface arms the face row but does not eat Circle / Line / Jaw clicks. Only Pick face (`arm_face_pick`) makes the next canvas click a face pick.
- Save and Save As re-enter the same sketch on the same frame and keep the undo and redo stacks. A later timeline re-entry still starts with an empty sketch history.
- Gate: `run_rung01_sx036_esc.gd` (70 checks). Wrench walk 729 checks. Replan 15 suites stay green.

## sx-036 N12 — second Extrude click does not set jaw_af
- After a finish-bar Extrude, the selection strip was appearing on the same pixel as the Extrude button, and `AF 10` turned a second click into `jaw_af = 10 (config 10)`. The 600 ms `_ctx_jaw_af` guard expired while a soft-GL frame was still catching up.
- AF 10/12/14 now show only when the selected body has a feature whose params use `jaw_af`. Until the pointer leaves the Extrude button, a transparent shield eats a same-pixel click and the strip is nudged below that button.
- Gate: `run_rung01_n12_extrude.gd` (immediate and late second click; chips appear once a hex uses `jaw_af`). `run_rung01_replan15_extrude.gd` A3 expects the chips to stay hidden on a plain body.

## Rung 1 replan 15 — sx-035 leftovers
- Six real-input suites on main: `run_rung01_replan15_{armedkeys,contours,chain,export,extrude,strings}.gd` (+ `_chain_<stage>` only if WP3b ran). Enter in a Radius field no longer disarms Fillet / Chamfer (it applies only with edges picked); Contours chips highlight their region (`SxSketch.contour_outlines`, the only C++ change) and name it in the status; the profile-Line jaw → Up To Surface cut → slot → fillets → export chain is a regression net (headless, checker 28/28 and 7/7); Export 3MF always ends in `.3mf`; a second click at the Extrude pixel cannot hit an AF chip (600 ms guard); the chain-break status shows no entity id; key `0` says `No view for key 0 …`; `applied` is the Fillet / Chamfer success wording; a label click with Jaw armed is pinned.
- The wrench walk gained `B15.*` rows (N2, contours, export without extension, second Extrude click, key 0, `applied`, slot-floor edge lengths) **729 checks, 0 failures**; nut 7/7, wrench 28/28, thick 7/7, blank 5/5. `_press_extrude` now sends a real mouse press (the walk used to call `pressed.emit()`). The walk fails on any status containing a UUID.
- sx-036 checklist delta: N10–N14; A11d reads `applied`. Gate: the walk, the six suites, `tools/lint_rung01_e2e.py`. History: `git log -- docs/loop/rung-01-replan-15.md`.

## Rung 1 replan 15 — sx-035 leftovers (plan)
- Plan only, no product code: the sx-035 FULL GUI critique of linux-test-build `d408a8c7` scored ~6.5 / 10 and failed rung 1. Spin-outs #163–#169 are merged; this plan covers the ten leftovers. Wave A (blocks pass): WP1 Enter in a Radius field must not disarm Fillet (N2), WP2 Contours chips highlight their region (the only C++ WP), WP3 headless regression net for the A9 → A9b → A11e → A12 / A13 chain with a profile-Line cutter (conditional WP3b only if it goes red). Wave B: WP4 Export 3MF keeps `.3mf`, WP5 Extrude click / `jaw_af` status, WP6 chain-break status without ids + key `0` + `applied` wording pinned + Jaw-armed label click pinned. Wave C: WP7 walk `B15.*` rows, `_lint_replan15`, Makefile loop, UUID guard.
- Plan-only history for the sx-035 leftovers (baseline `main` `d534765c`): `git log -- docs/loop/rung-01-replan-15.md`. Found while planning: `FilmUI.click_control` sends no real mouse event (cue + `pressed.emit()`), so the walk never proved a real click on Extrude; WP7 fixes `_press_extrude`.

## sx-035 GUI L3 — Fillet strip R shows the committed radius
- Typing `10` + Tab in the selection-strip `R` field left status at `Fillet r=10.00` while the LineEdit showed `0.0 mm`: Godot formatted `10.000 mm` with the caret at the end, and the 88 px field scrolled to the suffix. A stray `100` was the walker clicking that clipped tail. Tab also moved focus onto the `AF 10` chip; arming grabbed the R field so view keys 3/4 did nothing.
- Strip `R` is now as wide as the finish-bar dim field, the committed text is compact (`10 mm`) with the caret pinned at the start, Tab/Enter return keys to the viewport, AF chips are click-focus only, and arming no longer steals the caret. A left click that is not on the focused LineEdit / its SpinBox (including wrapped strip padding) also returns the keys, so view digits still work.
- Gate: `run_rung01_replan13_radius.gd` (strip type 10 Tab), `run_rung01_replan14_focuskeys.gd` (arm then KEY_3; strip 10 Tab then KEY_4), wrench B14.5 `strip 10 Tab`.

## sx-035 N6 — HUD Frame matches key F / Shift+F
- View HUD `Frame` uses the same `frame_selection_or_all` path as `F` (selection or all) and `Shift+F` (always all). A real mouse click on the button must not steal the event as a viewport pick or recompute zoom against a stale LeftStack rect, which zoomed out further than `F` while still printing `Framed all`.
- Gate: `run_rung01_replan14_camera.gd` (HUD Frame pose == F, including Timeline open and a real `Viewport.push_input` click).

## sx-035 A11c — Fillet re-click toggles the picked edge off
- Re-clicking an already-picked Fillet edge added a second same-length edge (`44.3 mm line` twice) because nearest-id pick can return a parallel twin or seam-split UUID, and the set only toggled on exact id match.
- Pick now prefers a selected edge that shares geometry or is still within 6 mm / 1.5 mm slack of the click, and removes by string-normalized id. Esc still cancels the whole set.
- Gate: `run_rung01_replan11_fillet_ui.gd` (thin 50×5 pad, inward re-click), `run_rung01_replan12_pick.gd` (real pointer).

## sx-035 N1a / N1b — sketch dimension labels at 150 px and after Save As
- Typed circle radii (`5`, `22.5`) are driving dimensions: the chrome-field commit adds a kernel `radius` constraint and a label record. Trim also records the keep-side arc and pivot-hole radii so the face-sketch set is `20`, `45°`, `5`, `22.5` live, not only after a reload.
- Save restores the live camera pose *before* restacking labels, and a pending fit-view reassert cannot run afterwards. `keep_current_view` also holds `view_changed` restack until `reapply_dimension_records` puts the live `label_stack` values back (geometry unchanged). Parked undo `head_dims` merge with the kernel builder so a same-frame exit/begin_edit cannot drop the circle labels. Stack offsets match Label3D screen pixels; labels use `no_depth_test`.
- A click on a dimension label opens the editor even when Jaw or Trim is still armed (first glyph of `20` / `45°`). Draw tools hit the on-screen text rect only, so an armed Jaw click 2 near a typed-circle radius is not stolen.
- Gate: `run_rung01_replan14_savelabels.gd` (N1a 150 px head, N1b Save As, Jaw-armed glyph click).

## sx-035 A11a — Slot radius typing must not steal Extrude
- Unfocused digits while Slot is armed (no first centre yet) were routed to Extrude Distance because there is no single-DOF rubber-band. Typing `5` Enter set Extrude 20→5 and left Distance focused, so the later `150` never reached the c-c blank. After a typed length the strip labelled `Radius r` over the leftover 150.
- Route Slot radius (and any single-DOF preview) to the dim blank; restore the radius number after a c-c commit so the `Radius` label matches the value.
- Gate: `run_rung01_replan12_slotarm.gd` (unfocused `5` then `150`; Extrude stays 20).

## sx-035 A9 — Power Trim opens the jaw from a profile Line
- Face-sketch A9 drew a regular Line across the jaw (not Centerline). `_jaw_cutter_for_click` only accepted construction, `_longest_profile_dir` could treat that Line as a wall, and a drag on the cutter fell through to kernel trim (`Trim failed — this line has no crossing to trim at`, or `Trimmed` that collapsed the rectangle / shortened the cutter). Status never became `Trimmed open jaw`.
- Open-jaw trim now classifies the two similar-length parallel walls, accepts a profile Line that crosses their interiors, infers the shaft-side discard when the stroke starts on the cutter, and removes that Line from the profile after a successful open.
- Gate: `run_rung01_replan14_trim.gd` (real pointer drags). Construction-cutter suites `run_rung01_replan10_trim.gd`, `run_rung01_replan11_trim.gd`, `run_rung01_replan13_trim.gd` stay green.

## Rung 1 replan 14 — sx-034 leftovers
- Eight real-input suites on main: `run_rung01_replan14_{savelabels,focuskeys,ctxbar,undo,camera,railstatus,polish,trim}.gd`. WP4's only C++ is `SxSketch.snapshot()` / `restore()` (JSON through the existing sketch codec).
- The wrench walk gained `B14.1`–`B14.13` (re-verify A8 / A9 / A9b / A11a / L3 plus one real-input row per product WP, leftover 16 as the timeline-index body-name rule, leftover 18 as the DIAG note). **646 checks, 0 failures**; nut 7/7, wrench 28/28, thick 7/7.
- `check_rung01.py wrench` at T = 14 prints a `DIAG:` header; the four by-design failures are `bbox Z (thickness)`, `grip slot present at y=0,z=8.75`, `1mm fillet top outer edge`, and `1mm fillet on jaw top edge`. `thick` is the T-aware pass. Leftover 16 is closed by design (sx-035 rule 37).
- sx-035 rules 37–40: body names are timeline indices; read labels not pictures; after a commit the viewport owns the keys; undo reads the status. Gate: the walk and `tools/lint_rung01_e2e.py`. History: `git log -- docs/loop/rung-01-replan-14.md`.

## sx-034 A11a — Slot typed-length status
- Typing the centre-to-centre length after the first Slot centre printed `Length 150.0000 mm` because `click()` emitted `Slot c-c …` but did not set `last_commit_text`, so dim Enter overwrote the bar. Slot commit now stores that sentence (with ` — typed` when the length was typed). Editing the 150 label re-reads `Slot c-c … R…` instead of a bare `Dimension updated`. After the first centre the dim blank is labelled `c-c`, not `Radius r`.
- Gate: `run_rung01_replan12_status.gd`, `run_rung01_replan12_slotarm.gd` (typed 150 via dim Enter), wrench B13.1.

## sx-034 GUI L3 — Fillet Radius fields stay one number
- While Fillet is armed, the selection-strip `R` field, Modify panel Radius, and status `Fillet r=…` share `OpsPanel` as the model.
- Typing in the panel (including a soft-GL intermediate `0` on the way to `10`) commits on Tab/focus-exit and pushes strip + status; a partial digit must not latch on the strip. Typing `1.5` in the strip does the same the other way.
- Gate: `run_rung01_replan13_radius.gd`.

## sx-034 A9b — Up To Surface status depth
- Finish-bar End Up To Surface was accepted (jaw cut through, opposite face stored) but the success line echoed the leftover Blind Distance spinbox: `Extrude Up To Surface 20.0000 mm`. Checklist A9b wants `Extrude Up To Surface 10.0000 mm` (sketch at z=10 to opposite face z=0).
- `_on_sketch_finish` now reports `up_to_surface_depth()` (sketch-plane origin to the picked face along the sketch normal) and omits the Blind number when that depth cannot be measured.
- Gate: `run_rung01_replan13_uts_status.gd`; also `run_rung01_replan5_face.gd` and the wrench walk A9b row.

## sx-034 A9 — sketch Frame keeps the origin right of the left rail
- After `F` / Sketch view fit in a face sketch (jaw on the wrench head, pivot Ø20 at the part origin), the origin must sit on the canvas to the right of the labeled left rail — not under Polygon. Walk rule 28 forbids panning/zooming to dodge chrome.
- Cause: `fit_view` framed only new sketch entities (the jaw at the head) in the full window, so the origin landed ~48 px under the rail. `enter_sketch_view` did not inset for chrome.
- Fix: face-sketch extents keep (0,0) and the host body; `enter_sketch_view` fits that radius into the chrome-free canvas and pans the centre there.
- Gate: `run_rung01_replan13_frame.gd` (origin canvas-margin assertion).

## sx-033 A11d — click vs body-move
- A still LMB click-release on a selected body (Bottom view, wrench head / plate face) refines to a face. It must not emit `Moved body`.
- Cause: LMB on the selected mesh armed `_pending_body_move`; a lost/late mouse-up left `_pressed` true, so the next pointer move past 8 px committed a translate. Sub-slop wiggling during a real click also had to stay a select.
- Fix: `BODY_MOVE_SLOP` 8 px + LMB `button_mask` required to start MOVE. Hover motion after a missed up finishes as a click at the press point. Esc restores the pre-drag pose.
- Gate: `run_body_move_click_tests.gd`.

## Rung 1 A11a — Slot rail must arm from a real click
- The Slot button's tool id was already `SketchMode.Tool.SLOT` (named enum, not rail index). A press still did not arm: sketch `_input` treated Interaction hover as canvas ownership, marked the event handled, and `_sketch_input` hid Rect chips then started a LINE/RECT point. Typing 5+Enter hit `_apply_dimension` (`Select entities with the Sel tool first`).
- Viewport owns the pointer only when the event is outside SketchTools / FinishBar. `set_tool` emits `Slot — …` for every rail tool. Dim Enter before the first centre sets `slot_radius`. New face sketches reset the rail scroll and Blind/New.
- Gate: `run_rung01_replan12_slotarm.gd` (real `Viewport.push_input` at each rail button, including Slot after a canvas park). Walk A11a read-back `Slot c-c 150.0000 R5.0000 — typed`.

## Rung 1 replan 2 WP2 follow-up (typed length / wrench walk)
- `SketchMode.click` still locks a typed length over the cursor (`Polygon AF 20.0000` / `Circle r=5.0000`). It must not write the pick into `_hover` or snap an already-scaled tip: that steers a pending slot/arm onto projected model points and opens the wrench mesh.
- `finish_extrude` / `commit_at_length` pass the live hover into `click()` so snap is at the pointer; `click()` then applies `_length_override`.
- Gate: `run_rung01_wrench.gd` 163/0 and `run_rung01_replan2_commit.gd`.

## Operating protocol (current)
- Most implementation work goes to Grok background agents with exclusive, non-overlapping file sets and scratch build dirs; Fable only integrates, reviews, fixes failures, and commits.
- NO actions that require user approval: run only command shapes that auto-approve (sandboxed cmake/ctest builds; allowlisted `make test` and `tools/godot/godot --headless ...`). Subagents must never request elevated permissions — if verification is blocked in the sandbox, report it as pending for the integrator to run.

## Phase 0 — Foundation
- [x] 0.1 Repo layout + CMake superbuild + THIRD_PARTY.md (OCCT 7.9.2 system, godot-cpp master pinned to 4.7-stable API dump, PlaneGCS vendored from FreeCAD + shim headers, miniz, nlohmann/json, Catch2)
- [x] 0.2 sxkernel scaffold: Document, Body, EntityId (UUIDv4), undo/redo CommandStack; commands: AddPrimitive, DeleteBody, TranslateBody, PushPull
- [x] 0.3 Semantic card registry v1: MD generation + parsing, free-text (Aliases/Notes) preserved across regeneration
- [x] 0.4 Tessellation service (OCCT BRepMesh → raw buffers) + ArrayMesh bridge (one surface per face, edge polylines)
- [x] 0.5 Exact B-rep ray picking with stable face UUIDs (kernel + Godot `pick()`)
- [x] 0.6 `.sxp` container (miniz zip: manifest.json + breps + cards), UUID-stable round trip
- [x] 0.7 Headless Godot test runner (`game/tests/run_tests.gd`), `make test` (kernel Catch2 + Godot integration)
- [x] 0.8 Autosave (60 s timer in main.gd, revision-gated, `user://autosave.sxp`); logging via `sx::log`

Test state: `make test` → kernel 24 cases / 5373 assertions PASS; Godot integration 33 checks PASS; Phase 1 shell 33 checks PASS.

## Phase 1 — Drag-and-drop shell
- [x] 1.1 Viewport navigation: OrbitCamera (middle-drag orbit, shift+middle pan, wheel zoom, F frame), grid + axes, Z-up ModelSpace mapping kernel frame to Godot Y-up
- [x] 1.2 Primitive palette (box/cylinder/sphere/cone/torus) with Godot drag-and-drop onto viewport + click-to-insert
- [x] 1.3 Selection: click = body, second click = face; per-face highlight materials; card panel (RichTextLabel) shows semantic card of selection
- [x] 1.4 Move: drag selected body on ground plane (live preview, kernel commit on release)
- [x] 1.5 Push/pull: drag a selected face along its normal (ray-line closest-approach math), planar faces v0
- [x] 1.6 Undo/redo (Ctrl+Z/Y), delete (Del), save/load (Ctrl+S/O) wired; status bar hints
- [x] 1.7 Per-axis move constraints: face stretch arrows + ΔZ leave/approach grip; tap X/Y/Z mid body-drag to lock (full move triad gizmo still not drawn)


Key files: `game/scripts/document_view.gd` (view-model), `viewport_interaction.gd` (input), `orbit_camera.gd`, `palette_button.gd`, `main.gd` (composition root). Tests: `game/tests/run_ui_tests.gd`.

## Phase 2 — Sketching + solver
- [x] 2.1 Sketch model: Point/Line/Circle/Arc entities, 11 constraint types, stable param storage (`sx/sketch.hpp`)
- [x] 2.2 SolverBackend seam (`sx/solver.hpp`) + PlaneGCS backend (DogLeg, diagnostics: dofs/conflicting/redundant) — AI-first backend plugs in here later
- [x] 2.3 Profile→face builder (closed loop chaining of lines/arcs, circle→disk, construction geometry excluded)
- [x] 2.4 Extrude (incl. symmetric) + Revolve commands, undoable, snapshot pattern
- [x] 2.5 SxSketch GDExtension binding (entities, constraints, solve, entity_info snapshots) + `SxDocument.extrude_sketch/revolve_sketch`
- [x] 2.6 Sketch mode UI v1: sketch on ground plane or selected planar face; line-chain/rect/circle tools with live preview; toolbar with extrude distance; Esc cancel (`game/scripts/sketch_mode.gd`) — constraint toolbar + dims delivered in Phase 5 / SW parity (stale TODO removed)
- [x] 2.7 Sketch persistence: sketches embed in features.json inside .sxp (sketch_json.cpp); sketch entity cards still TODO
- [x] SW sketch parity (visual-first): compact left rail + on-canvas chips; Power Trim hover/drag; entity variants (rect/circle/arc), ellipse/slot/point/centerline; Convert/Mirror/Pattern; Smart Dim; sketch blocks + picture underlay; multi-sketch **Path** feature (no free 3D sketch). Howtos: `docs/howto/visual-sketch-tools.md`, `docs/howto/multi-sketch-merge.md`.
- [x] SW-class sketch upgrades (A–F): Midpoint/Symmetric/Fix/Diameter + driven dims; expression dims (`=w/2`) via VariableTable; definition-state / Fully Define / Analyze; associative Convert Entities; kernel Spline + PlaneGCS poles; loft guide rails. Kernel: `test_sketch_sw_upgrades.cpp`. Godot: `run_sketch_fully_defined_tests.gd`, `run_sketch_expr_dim_tests.gd`, `run_convert_entities_tests.gd`.

Test state additions: kernel [sketch]+[extrude] 14 cases; Godot sketch binding 23 checks PASS (parametric re-solve verified).

## Modeling operations (delivered by parallel agents, merged)
- [x] Booleans: BooleanCommand fuse/cut/common with keep_tool option, snapshot undo/redo ([booleans], 5 cases)
- [x] Fillet + chamfer: FilletCommand/ChamferCommand on edge id lists ([dress], 4 cases). Note: chamfer d=2 on 10mm edge removes 0.5·d²·L → volume ≈980
- [x] Interop: STEP/IGES/STL import+export in `sx/interop.hpp` ([interop], 4 cases). Quirks: StlAPI ASCIIMode() true=ASCII; IGES imports often shells not solids

Kernel suite now 51 cases / 5492 assertions.

## Phase 3 — Parametric timeline
- [x] 3.1 FeatureGraph: data-driven features (primitive/sketch/extrude/revolve/boolean/fillet/chamfer) with JSON params, stable output-body ids across regeneration, suppression, dependency protection, failure reporting naming the offending feature; persisted as features.json in .sxp; parametric edit-after-reload verified ([features], 7 cases)
- [x] 3.2 Topological naming service ([naming]): signature matching; face/edge/shell/push-pull/draft feature params store durable UUID refs (legacy map indices still load) — see [decisions.md](decisions.md) ADR-002
- [x] 3.3 Timeline UI (feature list panel, suppress/edit/rollback) + SxDocument graph bindings
- [x] 3.4 Route interactive commands through the graph: palette/sketch/extrude, fillet/chamfer, boolean, mirror/pattern/shell/offset, push-pull, draft via `graph_add_*` (direct commands remain free-body / test fallbacks) — ADR-001

## Modeling operations round 2 (parallel agents, merged)
- [x] Transforms: MirrorBody, LinearPattern, CircularPattern, RotateBody (in-place, ids preserved) ([transform], 5 cases)
- [x] Shell (open-face hollow via MakeThickSolidByJoin) + OffsetBody ([hollow], 3 cases). Note: oversized shell must use thickness ≥ half the box to reliably fail in OCCT
- [x] Measure: min_distance, closest_point (perp foot), face_midpoint, bounding_box, mass_properties (incl. inertia), edge_length, face_area, angle_between_faces ([measure])
- [x] Hover tap-measure: X snaps to corner / edge mid / surface mid; approach shows perpendicular onto near body before a second X plants (prior kept, max 2); active ✕ orange-red while driving; move magnets include real face mids

Kernel suite: 72 cases / 5678 assertions.

## Phase 3: parametric timeline
- [x] 3.1 Feature history graph (data-driven features, JSON params, embedded sketches), regeneration with stable body ids, .sxp persistence ([features], 8 cases)
- [x] 3.3 Timeline UI: TimelinePanel (rows, suppress, delete, universal JSON param editor), SxDocument graph_* bindings, palette/sketch ops routed through the graph, undoable via whole-graph GraphSnapshotCommand
- [x] 3.2 Topological naming service ([naming], 5 cases): signature matching (geom type, centroid, size, axis; normalized greedy assignment) in `sx::naming`; replace_body_shape remaps ids, regeneration reuses live bodies, cards/aliases survive parametric edits and undo/redo

## Phase 4: modeling ops in the UI
- [x] SxDocument bindings: mirror_body, linear/circular_pattern, rotate_body, shell_body, offset_body, measure_* (distance/bbox/mass/edge/face/angle)
- [x] OpsPanel (context ops on selection): fillet/chamfer all edges, mirror, patterns, offset, shell-from-face, armed two-click boolean + measure flows

Godot suites (as of round 11): integration 97, UI 223, sketch 38, sketch-tools 105, display 72 — all green. Kernel: 6480+ assertions.

## Phase 5: workflow depth
- [x] Sketch select tool + constraint toolbar (H/V/parallel/perpendicular/equal/coincident, driving dims with live PlaneGCS solve)
- [x] Revolve + cut/fuse finish modes via the graph (target = body sketched on; parametric cut depth)
- [x] Editable card aliases/notes in the panel; free text survives rebuilds (naming service)
- [x] Edge selection (pick near edge, highlight, edge card) + single-edge fillet/chamfer
- [x] Fillet/chamfer on timeline bodies recorded as parametric graph features
- [x] File menu: New/Open/Save/Save As (.sxp), STEP import/export, STL export
- [x] Standard views (1/2/3/7) + zoom-to-fit (F)
- [x] Sweep/loft kernel commands ([sweep]); datum planes/axes/points ([datum])
- [x] Mirror/pattern/shell/offset as parametric graph feature types ([featops])
- [x] Sketch arc (3-point) + polygon tools
- [x] Body rename + per-body display color (ops panel, tinted materials, .sxp persistence; rename refreshes face cards)

- [x] Sweep/loft as parametric graph feature types ([featsweep])

- [x] Display modes: shaded / shaded+edges / wireframe (W key cycles)

- [x] Draft/taper kernel command ([draft], BRepOffsetAPI_DraftAngle with undo)

- [x] Sketch corner fillet + entity offset tools ([sketchtools])

- [x] Sketch fillet/offset exposed in sketch mode (SxSketch bindings + fillet_selected/offset_selected)

- [x] Face draft in ops panel (angle spinbox, +Z pull, bbox-bottom neutral plane)

- [x] Section view: clipping plane via discard shader (set_section_plane/clear_section_plane)

- [x] Sketch construction geometry (excluded from profiles, solves normally, JSON-persisted)

- [x] Sweep/loft on the timeline from GDScript (graph_add_sweep/graph_add_loft)

- [x] Hole feature kernel command ([hole]: simple/counterbore/countersink with undo)
- [x] Construction toggle (X) + section view toggle (K) wired into the viewport
- [x] Datums stored on Document, persisted in .sxp (datums.json), bound to GDScript, drawn in viewport (no cards yet — EntityKind lacks datum kinds)

- [x] Hole as parametric graph feature ([feathole]) + ops-panel Hole row (type/diameter/depth)
- [x] Datum EntityKinds + auto-registered semantic cards (survive .sxp load)
- [x] Sketch on selected axis-aligned planar face (outward normal, cut/fuse target kept)

- [x] Variables/equations table ([variables]): "=w*2" expressions in feature params, cycles detected, .sxp-persisted with the graph
- [x] Sketch snapping: endpoint/midpoint/center + H/V axis, preview marker, toggle
- [x] Helix/spiral/polyline wire builders ([curves]) — threads/springs groundwork

- [x] Variables panel beside the timeline (add/edit/delete, undoable, regenerates)
- [x] HelixSweep parametric feature ([feathelix]) — springs, variable-driven
- [x] Live dimension annotations in sketch mode (Label3D, recomputed from solved geometry)

- [x] Timeline reorder ([featorder], dependency-validated) + inline feature rename
- [x] Sketch trim tool ([trim]): lines split/shortened at intersections, circles become arcs
- [x] WorldGizmos: origin triad + XY grid, G toggles (old main.gd grid removed)

- [x] Trim tool in sketch mode (T key), stale dimension labels pruned
- [x] ImportStep timeline base feature ([featimport]): path + index + scale, parametric
- [x] Component instances on Document ([instances]): transform placements, .sxp persisted, cascade on source delete

- [x] Instances end-to-end: GDScript bindings (add/list/remove/set_instance_transform), viewport rendering (lightened source tint), ops-panel placement, cascade cleanup on source delete
- [x] Modeled Thread graph feature ([featthread]): triangular form swept along a helix, cut or fuse on a cylindrical region
- [x] Sketch EXTEND + LINEAR PATTERN tools ([sketchtools])
- [x] AI context export includes variables/datums/instances; File > Export AI Context...; Insert menu for datum planes/axes/points; ortho/perspective toggle (key 5) — run_menu_tests.gd

Round 12 test state: kernel 176 cases / 6571 assertions; Godot: integration 97, UI 240, sketch 38, sketch-tools 105, display 72, menu 15 — all green.

## Phases 13-20 — UX parity plan (current)
See `.cursor` plan "CAD UX parity plan": 13 quick wins (README, zoom-to-cursor, file hygiene, shortcuts overlay, click-to-place fix), 14 layout hygiene (docks, auto-hide panels, collision test), 15 workflow tests + click audit, 16 selection (multi/box select, hide/isolate, context menu), 17 property panels, 18 sketch feel (inference, DOF colors, editable dims), 19 ViewCube + named views, 20 mates/appearances/threads std/drawings/configs.

Round 13 (integrated, committed):
- [x] 13: README + build docs; zoom-to-cursor; unsaved-changes guard + recent files; F1 shortcut overlay (run_help_tests 112); click-then-place with ghost preview + Esc (run_place_tests 20)
- [x] 14: context panels auto-hide when empty (selection card, timeline, variables w/ View-menu override); ops panel height clamp + scroll; 1600x900 window; layout-collision regression suite (run_layout_tests 21) — text/panel overlap checks
- [x] 15: 12-part workflow suite (run_workflow_tests 60): chamfered plate w/ corner holes, L-bracket, shell box, washer, flanged cylinder, funnel loft, bolt blank, spring, pipe elbow, ribbed plate, bearing block, pin+plate instance; gesture counts + gap notes printed per part
- [x] 16.1: multi-select (Ctrl+click bodies/faces/edges, multi-edge fillet, multi-face shell; run_select_tests 24)
- [x] 17.1/17.2: schema-driven PropertyPanel with live preview + OK/Cancel + expressions (16 feature types; run_property_tests 17)
- [x] 18 (partial): H/V + coincident inference, DOF green coloring, editable dimensions (run_infer_tests 18)
- [x] 20.1 (kernel): fixed/plane-coincident/concentric mates + solve, .sxp persisted ([mates]; run_mate_tests 15)
- [x] 20.2: material table (21 materials) w/ density-driven mass_g in measure_mass, .sxp persisted, ops-panel picker + Mass properties readout ([materials])
- [x] 20.3: ISO/UNC thread standards table ([threadstd])
- [x] 20.4: drawings MVP — HLR projections, hidden dashed lines, three-view SVG export via File menu ([drawings])
- [x] 20.5: configurations — named variable-table snapshots, activate regenerates, .sxp persisted, variables-panel switcher ([configurations])

Round 14 (integrated, committed):
- [x] 16.2/16.3: rubber-band box select (window/crossing) + hide/isolate/show-all on H/I keys (run_visibility_tests 25)
- [x] 18 (complete): sketch drag-to-edit — grab endpoints/whole/center/rim with SELECT tool, live kernel commit via new `SxSketch.set_entity_geometry` binding + re-solve so constraints hold during drags, failed solves revert (run_drag_tests 33)
- [x] 19: ViewCube-style ViewWidget (click faces/edges/corners to snap view, animated transitions) + named views on OrbitCamera, mounted top-right (run_viewcube_tests 36)
- [x] 20.1 (complete): AssemblyPanel — instance/mate lists, place/remove, armed two-click mate flow, solve; auto-hides when empty; icon buttons + tooltips (run_assembly_tests 20)
- [x] UI visual language: icon buttons with tooltips everywhere (47 SVG glyphs, run_icon_tests 13)

Round 14 test state: kernel 199 cases / 6955 assertions; Godot (20 suites): integration 97, UI 240, sketch 38, sketch-tools 105, display 72, menu 50, workflow 60, select 24, property 17, infer 18, mate 15, camera 21, help 112, place 20, layout 21, icon 13, visibility 25, viewcube 36, assembly 20, drag 33 — all green.

## Phase 28 — Voice ask bridge (round 19)
- [x] `sx::voice` deterministic interpreter (text → Intent); Catch2 `[voice]` + golden corpus ≥75% hit rate on 127 phrases
- [x] `sxvoice` optional STT stub (whisper.cpp when `SX_BUILD_VOICE=ON` + vendored tree); `SxVoiceStt` GDExtension
- [x] Hold-V `VoiceCapture` overlay (mic pulse, WAV best-effort, headless-safe); Shortcuts "V (hold)"
- [x] `VoiceExecutor` maps intents → constraints / model ops / views / queries / variables; unmatched → `user://voice/unmatched.jsonl`
- [x] Phrase corpus + GBNF: `docs/voice/` (127 phrases, `commands.gbnf`)
- [x] Godot `run_voice_tests` 29 checks

Round 19 test state: kernel 210 cases / 7043 assertions; Godot voice 29 + help 115 — key suites green.

## Usability / how-tos (post voice bridge)
- [x] Place trust: ghost sits on floor; Esc after palette arm; selection kept after commit+release; middle/wheel orbit via `_input` (works over docks)
- [x] Stack-on-face: `insert_primitive` uses floor z; place ray hits body top → stack; three boxes → height 150
- [x] How-tos: `docs/howto/place-and-orbit.md`, `stack-three-blocks.md`, `extrude-s-shape.md`, `horizontal-hole.md` + README links; `run_howto_tests.gd` mirrors goals
- [x] Place suite extended (34 checks)

## File drop / mesh import (in progress → landed)
- [x] OS `files_dropped`: STL → `ImportStl` feature (scale param) + whole-body select + HUD/property Scale; SVG → sketch picture on face/ground; STEP → `ImportStep`; `.sxp` → open
- [x] File menu Import STL; Ctrl+A select-all (sketch entities / faces / imported body as one selection)
- [x] Kernel `[featimport]` STL case; UI `test_graph_import_stl` (269 UI checks)
- [x] Edit menu: Undo/Redo/Cut/Copy/Paste/Paste Special/Select All/Delete; Ctrl+X cut (materialized clipboard); Ctrl+Shift+V paste special; sketch entity clipboard; context-menu clipboard

## Assembly ladder (SolidWorks Insert Components series)
- [x] Video 5 — multi-doc `.sxp` Insert Components: `sx::insert_sxp` deep-copies bodies from an external `.sxp`, places instances (first Fixed), records `source_path`; Insert → Components… menu + AssemblyPanel button; source bodies auto-hidden. Kernel `[insert_sxp]` + `run_insert_component_tests.gd`.
- [x] Video 6 — Fix/Float restraints: `Instance.fixed` + `set_instance_fixed` (upserts/removes Fixed mate); drag refused while Fixed; AssemblyPanel lock/unlock toggle.
- [x] Video 7 — Standard mate gap: `plane_parallel` (orientation-only; translation free) alongside existing coincident/concentric/fixed.
- [x] Video 8 — Reference geometry after insert: existing Insert → Datum Plane/Axis/Point flow verified alongside inserted components (UI test).

## Later phases
See [plan README](README.md) (where to park later ideas), [roadmap](roadmap.md) (Waves 0–4, picks A1–A20), and [landing-protocol](landing-protocol.md) (chrome + film ids). Friendliness plan (phases 21-27) + AI-first solver upgrade for unmatched voice.

**Assembly data-model note:** face-pair mates still load. Wave 0.1 adds `MateType::Fastened` plus implicit connectors (`implicit_connector`); do not add gear/cam/width onto the face-pair struct (Wave 4.10 uses connectors).

## Wave 0 — Daily-driver close (landing protocol)
- [x] 0.1 Mate connectors + Fastened (`sx/mates.hpp`, AssemblyPanel, `connector_overlay.gd`, film `fasten_bolt`)
- [x] 0.2 Extrude end conditions (`blind|through_all|to_face|to_next|symmetric`) + PropertyPanel End enum; film `extrude_through_all`
- [x] 0.3 `FeatureType::DirectEdit` history; import pull commits a timeline row; film `direct_edit_import`
- [x] 0.4 TriBall gizmo (`triball_gizmo.gd`); film `triball_hole_circle`
- [x] 0.5/0.6 Concentric/Symmetric/Midpoint/Fix/Collinear + weak dims / Relax; film `sketch_mounting_plate`
- [x] 0.7 Hole `positions[]` + strip Hole (M6); film `hole_wizard_m6`
- [x] 0.8 Variable fillet `radius2`; film `fillet_chain_pocket`
- [x] 0.9 Marking menu + overlapping pick (`marking_menu.gd`, S); film `marking_menu_pick`
- [x] 0.10 Own DXF R12 + 3MF/glTF export; film `dxf_trace_extrude`
- [x] 0.11/0.12 Import heal report + interference volume; film `heal_and_clash`

## Tier 0 — honest kernel (audit of earlier stand-ins)
Six feature cases passed their tests while standing in for the real operation
(fused boxes, whole-body offsets). Replaced with real OCCT ops in
`sx/surface_ops.hpp` + `sx/sheet_metal.hpp`, each with a `[tier0]` Catch2 case
only the real thing passes:
- [x] `Flange` sweeps a bend section with a cylindrical face; `build_flange`
  returns folded **and** flat, and they agree on material to within K vs 0.5
- [x] `Knit` sews with `BRepBuilderAPI_Sewing` (six sheets → one solid) and
  consumes the sewn bodies
- [x] `ReplaceFace` trims to a tool surface with `BRepAlgoAPI_Splitter`, honours
  the picked face, and fails by name when the tool misses
- [x] `Rib` is swept from an open sketch profile (a second leg adds material)
- [x] `Wrap` engraves along the surface (`surface_stamp`), silhouette unchanged
- [x] `Thicken` turns a surface into a solid and refuses a solid
- [x] Connector hover glyphs are fed from `_update_hover` (the overlay was
  mounted but `set_hover` was never called); AssemblyPanel shows on a body
  selection so the *first* instance is placeable

## Wave 1 — Joints + drawings (landing protocol)
- [x] 1.1 Connector joints + analytic crank-slider (`sx/joints.hpp`, film `crank_slider`)
- [x] 1.1b Joints are a product feature, not a kernel stub: `joints.json` in the
  `.sxp` (posed value included), `add_joint` / `joint_list` / `set_joint_value` /
  `solve_joints` bindings, joint types in the *same* AssemblyPanel type list as
  mates, joint rows reading the live value, and dragging a jointed part drives
  its one free DOF (screen-space projection of the axis). `apply_joint` is now
  absolute, so driving a value is repeatable and zero returns the part home.
- [x] 1.2 Snap-to-mate on drop: the connector under the cursor lights up mid-drag
  and the release creates the fastened mate on the part's own nearest connector;
  film `snap_bolt_drop`
- [x] 1.3 Exploded views: ViewHud toggle, assembled translation remembered, `.sxp` round-trip; film `explode_gearbox`
- [x] 1.4 Pattern of instance around the seed joint; film `bolt_circle_pattern`
- [x] 1.5 In-context snapshots (`sx/xref.hpp`): neighbor edits do not flow until **Update Context** on the consumer timeline row; film `context_update`
- [x] 1.6/1.7 Drawing document in `.sxp` (sheets, views, scale, title block) + live HLR in Draw mode; associative dims by naming UUIDs; film `drawing_follows_model`
- [x] 1.8 BOM table + balloons from `Document::instances()`; film `drawing_bom`
- [x] 1.6 Section / detail hatch; film `drawing_section`
- [x] 1.9 Own DXF writer + vector PDF, File menu; no new dependency
- [x] 1.10 Associative convert stores edge UUIDs; film `convert_survives_edit`
- [x] 1.11 3D sketch as a separate curve set feeding Path; film `sweep_3d_polyline`
- [x] 1.12 Rib feature + marking-menu verb; film `rib_and_wrap`

## Wave 2 — Sheet metal, frames, surfaces
- [x] 2.1 Sheet mode + K-factor flange; film `flange_box_flat`
- [x] 2.2 Split folded|flat overlay (`sheet_metal_view.gd`); film `flat_edits_folded`
- [x] 2.3 Convert thin solid → sheet metal; film `convert_thin_box`
- [x] 2.4 Flat on drawing SVG; film `flat_on_drawing`
- [x] 2.5 Frame members + cut_length; film `frame_cutlist`
- [x] 2.6 Cosmetic welds + drawing symbol; film `weld_on_sheet`
- [x] 2.7 Knit-to-solid; film `knit_to_box`
- [x] 2.8 Zebra ViewHud toggle (section shader path); film `zebra_cylinder`
- [x] 2.9 Face-local replace; film `replace_face`

## Wave 3 — Queries, cards, rules
- [x] 3.1 `type=` `created-by=` queries; film `query_hole_walls`
- [x] 3.2 Card digest sentence; film `card_digest`
- [x] 3.1 `adjacent-to=` shared-edge walk; adjacency on face cards
- [x] 3.2 Card digest sentence on the selection card
- [x] 3.3 User-feature language (`user_csink` recipe); film `user_csink`
- [x] 3.4 Intent → fastened mate (“make these flush”); film `intent_flush`
- [x] 3.5 What's Wrong popover from the FailBadge; film `whats_wrong_fillet`
- [x] 3.6 Auto-dimension chip; film `auto_define_plate`
- [x] 3.7 `if width > 100 then suppress rib`; film `rules_three_configs`
- [x] 3.8 `sxcli` links sxkernel only; `cli_bracket_step`
- [x] 3.9 Propose-on-select chips; film `propose_parallel`
- [x] Exit film `nl_four_holes`

## Wave 4 — Specialized (spike → film)
- [x] 4.3 2.5-axis pocket + own post; Cam rail; film `cam_pocket`
- [x] 4.4 Cantilever deflection scales with L cubed; Sim rail; film `fea_bracket`
- [x] 4.12 In-base catalog M6x20; film `catalog_fastener`
- [x] 4.1 Config-aware BOM; film `config_drawing`
- [x] 4.2 C2 / two-radius fillet; film `fillet_c2`
- [x] 4.5 SubD spike (fillet-all); film `subd_to_solid`
- [x] 4.6 PDM-lite version notes (`pdm.json`); film `branch_merge_sxp`
- [x] 4.7 Tube along a 3D path; film `route_tube`
- [x] 4.8 Mold core/cavity split; film `core_cavity`
- [x] 4.9 Mesh boolean volume; film `mesh_boolean`
- [x] 4.10 Gear ratio on connectors; film `gear_mate`
- [x] 4.11 PMI as a model-space dim; film `pmi_survives_regen`
- [x] 4.13 IDF board outline; film `board_in_box`

## Wave 5 — Print-first
See [print-first.md](../survey/print-first.md). Form rail = print prep.
- [x] 5.1 Wall thickness + digest; film `print_thin_wall`
- [x] 5.2 Overhang + orient-to-bed; film `print_overhang_orient` — **regressed**: `run_print_tests` orient check red as of 2026-08-14 (see "Verified baseline audit"; Wave 6.0c)
- [x] 5.3 3MF `sx:bed` metadata + `print.json` in `.sxp`

See friendliness plan (phases 21–27) + AI-first solver upgrade for unmatched voice.

## Phase 21 — Precision placement (friendliness)
- [x] 21.1 Pickable hole placement: **Place hole…** arms a pick; nearby magnets snap
  (corner → edge **Inset**, mid / face mid as-is); far clicks place freely. **Inset** defaults from
  Hole Ø + face thickness + material softness (TPU/thick > steel/thin). **Apply hole** remains face-center
- [x] 21.2 Property panel angles in degrees: revolve `angle` and circular `total_angle` display °,
  convert ↔ kernel radians (JSON storage unchanged)
- [x] 21.3 Pickable pattern / mirror: **Linear…** / **Circular…** / **Mirror…** arm edge/face picks;
  one-click Linear/Circular/Mirror keep +X / +Z / +X-face defaults
- [x] 21.4 Expose helix + thread: `graph_add_helix` / `graph_add_thread` bindings;
  Insert → Helix Spring…; Modify → Thread… on selected body
- [x] 21.5 Graph undo hygiene: `CommandStack::push_executed` so graph edits do not double-regenerate;
  push/pull stores face_point/normal fallback; modifying features no-op when target is suppressed

## Architecture hardening (2026-07-24)
- [x] ADR ledger: [decisions.md](decisions.md) (FeatureGraph SoR, UUID topology refs, non-throwing Godot boundary, opt-in async regen)
- [x] Interactive modeling routes through `graph_add_*` (mirror/pattern/shell/offset/push-pull/draft/dress-up); free-body direct commands remain fallbacks
- [x] Feature apply handlers split under `sxkernel/src/features/`; UI `CommandRegistry` + `SelectionService`; `SxMeasure` / `SxInterop` facades
- [x] CI: `.github/workflows/ci.yml` runs kernel Catch2 on Ubuntu; Godot job stubbed until `tools/godot` is provisioned
- [x] `SxDocument.set_async_regen` / `graph_regenerate_async` / `graph_async_regen_poll` spike (default off)

## Needle-nose pliers gaps (2026-07-28)
- [x] Survey: [workflow-study-needle-nose-pliers.md](../survey/workflow-study-needle-nose-pliers.md)
- [x] P0: `instance_revolute_axis` + MOVE_INSTANCE revolute drag; AssemblyPanel instance↔instance mates
- [x] P1: Extrude end conditions `blind` / `through_all` / `midplane`; thin wall + flip in sketch finish chrome → `finish_extrude`
- [x] Golden: `game/tests/run_pliers_motion_tests.gd` (jaws+pin, concentric+coincident, drag angle) — gated in `test-godot`

## Major 1c — Hole Wizard MVP (2026-07-29)
- [x] Kernel Hole `positions: [[x,y,z],...]` (prefer over single `position` when non-empty); sequential cuts
- [x] Catch2 `[feathole][holewizard]`; GDExtension `graph_add_holes` (additive)
- [x] Ops: **Hole Wizard…** multi-click → **Apply holes** / Enter; Esc cancel; single Apply/Place unchanged
- [x] Godot `run_hole_wizard_tests.gd` in `test-godot`

## Sketch leftover audit (2026-07-29)
- [x] Audit: do NOT reopen full sketch overhaul (suites green)
- [x] Thin wall + flip wired into sketch finish chrome → finish_extrude
- [x] run_pliers_motion_tests.gd added to test-godot
- Stale: STATUS 2.6 "constraint toolbar still TODO" is obsolete

## Ladder residual (see ROADMAP)
- [x] Open-profile **cut** (material-side / Flip Side, no thin wall) — half-plane tool + Flip chrome; films `open_profile_cut`
- [x] Flip Mate Alignment UI (kernel `Mate.flip` was already there) — Assembly checkbox + film `flip_mate_alignment`
- [x] Selected Contours — disjoint regions fuse as solids; **shared-edge** (circle+nose / chord) via planar split; film `selected_contours` matches SW Video 2 pliers head
- [x] Mate / instance undo via CommandStack (`AssemblySnapshotCommand`); film `assembly_undo`
- [x] Revolute joint limits (`Mate.angle_min` / `angle_max` deg) — clamp on solve + drag
- [x] Multi-doc component insert (assembly depth — landed)

## Environment notes
- System deps installed via apt: ninja-build, zip, libocct-*-dev (7.9.2), libeigen3-dev, libboost-dev
- Godot 4.7-stable binary at `tools/godot/godot` (gitignored; in CI fetched by `packaging/ci/fetch_godot.sh` from `godotengine/godot` 4.7-stable and cached via `actions/cache`)
- Build: `make build` (CMake+Ninja superbuild, ~5 min cold for godot-cpp)
- PlaneGCS builds as `libplanegcs.so` (LGPL dynamic-link compliance); not yet consumed by sxkernel (Phase 2)
- Voice STT: default stub (`SX_BUILD_VOICE=OFF`). Enable with vendored `thirdparty/whisper.cpp` + `ggml-tiny.en.bin` under `tools/whisper/` (gitignored)

## Verified baseline audit (2026-08-14, fresh clone)

Fresh Ubuntu 24.04 clone, apt OCCT 7.6.3, Godot 4.7-stable, `make build`:

- Kernel Catch2: **305 cases / 7708 assertions — all green** (matches CI, which gates only the kernel).
- Godot headless suites: **25 of 41 green; 16 red** (~35 failing checks). CI never runs these (`godot-smoke` is `if: false`), so the Waves 0–5 merge landed with them red — the merge even broke the kernel build on main until PR #12.
- [x] Fresh-checkout fix: `make build` now emits `game/bin/libplanegcs.so` beside `libsxcore.so` (RUNPATH=`$ORIGIN`). Before this, a clean clone failed *every* Godot suite with "Can't open dynamic library: libplanegcs.so", and `packaging/linux/bundle-shared-libs.sh` expected the file at exactly that path.

Failure clusters (each is a Wave 6.0 work item below):

1. **Feature-param regression** — `run_ui_tests` (7), `run_workflow_tests` (3), `run_select_tests` (1), `run_ui_button_coverage_tests` (7), `run_visual_ux_tests` (1): OpsPanel shell throws `json.exception.type_error.302 — type must be number, but is string` during regen; linear pattern, fillet radius edit, extrude cut/fuse, and Apply hole are silent no-ops. Deterministic repro: `run_ui_tests` check "shell hollowed the body". Seam to inspect: JSON feature params between `sxcore/src/sx_document.cpp` bindings and `sxkernel/src/features/` apply handlers (`num_param` accepts numbers or `=expr` strings only).
2. **Sketch regressions** — `run_sketch_tests` (closed rect loses profile role), `run_sketch_parity_tests` (spline tool commits no kernel spline), `run_sketch_expr_dim_tests` (variable edit does not regenerate, 4000 → 4000). Same merge; PR #12 fixed the build, not these.
3. **Wave 5 gate red** — `run_print_tests`: Orient does not drop the 10×10×80 box to height ≈ 10 (film `print_overhang_orient` claim).
4. **Film slate drift** — `run_film_manifest_smoke`: 5 manifest films have no script (`extrude_s_shape`, `place_and_orbit`, `loft_profiles`, `sketch_extend`, `sketch_spline_tools`); 9 more load but fail their beats (`context_update`, `explode_gearbox`, `heal_and_clash`, `rib_and_wrap`, `rules_three_configs`, `weld_on_sheet`, `convert_thin_box`, `auto_define_plate`, `propose_parallel`).
5. **Chronic small failures** (predate the merge): Alt-orbit nav_preset default (`run_howto_tests`, `run_place_tests`), DOF chip (`run_infer_tests`), icon-less "Apply holes" button (`run_icon_tests`), Esc chain help text (`run_help_tests`), pliers instance order (`run_pliers_motion_tests`), box-select arming (`run_visibility_tests`), ghost height precision (`run_place_tests`).

Green suites for the record: assembly, camera, convert-entities, display, drag, film-caption, hole-wizard, insert-component, layout, mate, measure-overlay, menu, mirror-feature, move-snap, property, sketch-fully-defined, sketch-to-3d-ui, sketch-tools, sweep-loft-solid, tests (integration), timeline-ux, ui-scroll, viewcube, voice.

## Wave 6 — print a tool this afternoon (active)

Priority owner: [ROADMAP.md §4](ROADMAP.md); chrome + films: [landing-protocol.md Wave 6](landing-protocol.md#wave-6--print-a-tool-this-afternoon). Acceptance bar: the 2026-08-14 hands-on critique of the published 0.0.4 Linux binary (shop-tools-construction-basis rubric — see the landing protocol). Code audit 2026-08-14: **none of W6.1–W6.6 exists yet** — no built-in print params in `VariableTable`, no thickness/overhang paint or bed ghost (Wave 5 shipped the text digest + orient only), no slicer hand-off, and `sx::catalog` holds fasteners only. 6.0a–e are owned by the stabilization agent; do not double-fix them.

Stabilize first — Wave 0/5 exit gates are red and the landing protocol forbids building later waves on top:

- [x] 6.0a `make build` emits `game/bin/libplanegcs.so` (fresh clones can run the app and Godot suites again)
- [ ] 6.0b Fix the feature-param + sketch regression clusters (audit items 1–2) until `run_workflow_tests` and `run_ui_tests` are green — `run_workflow_tests` is Wave 0's exit gate
- [ ] 6.0c Fix `run_print_tests` Orient (Wave 5 gate) and reconcile the film manifest (restore or drop the 5 missing films; repair the 9 failing ones)
- [x] 6.0d Enable `godot-smoke` in CI (cache the Godot 4.7-stable binary; gate at least workflow/ui/sketch/print suites) so red suites can't land silently again
- [ ] 6.0e Chronic small failures (audit item 5) — nav_preset default vs tests is a *decision*: pick FUSION or SOLIDEXPRESS and align the tests to it
- [x] 6.1 Construction chrome (from the live 0.0.4 test; part of the 6.0 gate — green before 6.2+): focused numeric fields consume digits (view keys 1/2/3/7 never fire while a spinbox/line-edit is focused); box place strip + post-place property panel show W/H/D, not Radius/Spacing/Count; Form keeps a one-click way back to create without losing the Analyze/Orient strip; Selection/Timeline/Variables/Assembly/context bars never stack undismissably; gate = extended `run_place_tests` / `run_property_tests` (type H=1.2 on a box, it sticks)
- [x] Mac-readable chrome + left stack (2026-08-15): body text is `UiScale.font(13)` (File menu size) instead of pinned 10–12 px; `LeftStack` docks palette / Modify-Name / sketch / mode rails / move Δ / card below measured TopChrome so File and Name never overlap; every body move shows a fresh ΔX/ΔY/ΔZ (layout + visual-ux suites)
- [x] 6.2 Clearance language: new documents seed `clearance=0.3`, `hole_compensation=0.2`, `layer=0.2`, `nozzle=0.4`, `jaw_af=10` (mm, editable, no dock); sketch dims accept `=jaw_af+clearance` and live-regenerate (needs 6.0b); hole Ø = nominal + `hole_compensation`; hex/slot = `jaw_af+clearance`; configs 10/12/14 switch `jaw_af` only; film `clearance_ladder` (change `clearance` 0.3→0.5, every consumer updates)
- [x] 6.3 See the print: Thickness + Overhang paint toggles on Form (zebra shader path) + bed ghost (220×220 default); threshold from `PrintSetup.min_wall`; must succeed on a 1.2 mm plate (needs 6.1); film `see_the_print` — paint auto-seeds from Analyze; Orient applies print-space preview so the part lays down
- [ ] 6.4 Open in slicer: user-registered Prusa/Orca/Bambu executable, one body per file, mm 3MF + `sx:bed` unchanged (verified on 0.0.4); film `open_in_slicer`
- [ ] 6.5 Tool catalog: open-end, hex socket, driver bit, nozzle sizes in `sx::catalog` + palette page, AF from `jaw_af`; film `catalog_hex_driver`
- [x] 6.6 Build the wrench: through cuts default through-all / Up To Surface; modeled Thread reachable in chrome (Insert or Modify → Thread; cosmetic-only is a checkbox); sketch polygon across-flats (`jaw_af`) mode; Hole Wizard reachable from place/context chrome; exit film `print_a_wrench` replays the critique (after 6.2; can parallel 6.3–6.5) — Sketch + Torus on the left rail; hex opening consumes `jaw_af+clearance`

## Construction restore (2026-08-15)
PR #28’s merge onto main dropped PR #27 construction chrome (body-only Hole Wizard,
post-place W/H/D, hex/`nominal` stamps, Form print preview). Restored on this
branch without regressing dead-chrome Cam/Sim / SxUi / `feature_ops::` work.
Gate: `run_construction_tests` + place/print/clearance/dead_chrome/ui/workflow green.

## Architecture Track A re-verify (2026-07-29)
- [x] Track A already complete: ADR-001/002 + STATUS 3.2/3.4; interactive ops use `graph_add_*` with free-body Command fallbacks
- [x] Re-checked after pliers Major 1–2: ops/voice dress-up + boolean + push-pull prefer graph when `feature_of_body` is set
- [x] Pliers MVP path green: thin extrude (open profile + flip), feature-mirror, hole wizard multi-point, `run_pliers_motion_tests` gated in `test-godot`
- Residual vs full SW jaw scripts: open-profile cut without thin — see Ladder residual + [ROADMAP.md](ROADMAP.md)
- Next architecture work is Track B (modularize) / Track C (CI hardening) — demoted vs demo ladder

## Wave 6.0c stabilization (2026-08-14)
- Film slate: dropped missing scripts from `game/tests/ui_movie_manifest.json` (scripts not present): `extrude_s_shape`, `place_and_orbit`, `loft_profiles`, `sketch_extend`, `sketch_spline_tools`.

## Configurable fillet + dock stacking (2026-08-18)
- [x] Strip Fillet always arms edge pick (never silent apply at hidden r=2); selection-strip **R** SpinBox while armed; Enter commits; oversized r re-arms and keeps the chip
- [x] Timeline fixed 260 px (`_get_minimum_size` + horizontal scroll SHOW_NEVER) so Variables sits beside it, not on the model
- [x] Degenerate sketch segments (`MIN_SEGMENT_MM` 0.5) refuse with status naming the view span
- Gate: `run_wrench_blockers_tests` (32) + `run_mechanic_blocker_tests` (24)

## Critic #36 clear + movable docks (2026-08-18)
- [x] Hole Wizard: keep points on fail; surface `last_graph_error`; reset Hex→Simple on arm; commit after fillet/chamfer
- [x] `set_variable` keeps write on regen failure (Jaw AF 14 no longer `Failed to set jaw_af`); chip grows hex
- [x] Timeline / Variables: `ChromeDock` movable title-bar drag; persist nearest corner + fx/fy; defaults bl/br clear plate center
- [x] Tiny Line release → `reject_tiny_draw` names view span; closed polygon Extrude still names a solid
- Gate: `run_mechanic_blocker_tests` (33) + `run_wrench_blockers_tests` (36)

## Critic A→L gate + dense chrome (2026-08-19)
- [x] Timeline / Variables **default off** (View → Timeline / Variables); create-then-edit flashes Timeline then hides
- [x] Tight left-column docks; Jaw AF 10/12/14 on selection strip; PropertyPanel deselect=commit (no OK); config Save via Enter
- [x] Pad tighten (`_CHROME_PAD`/`_STACK_GAP` 4); fonts unchanged
- [x] Dress-up soft-skip on lost edge UUID so Wizard / jaw_af / Extrude still regen after fillet+chamfer
- [x] Merge gate: `run_critic_walk_tests` (A→L, 33 checks)
- Gate: critic walk 33 + mechanic 33 + wrench 36 + layout 37

## Critic #38 shop surface (2026-08-19)
- [x] File → New seeds **50×50×5 Box**; flat background default (View → Scenic optional)
- [x] Timeline **never** auto-shows on feature create — only View → Timeline
- [x] Docks pinned to icon-rail left column; Assembly only when instances exist
- [x] Esc cancels PropertyPanel (`cancel_property_panel` + unhandled key); card text auto-saves (no floppy)
- [x] Wizard arms without body-first; Hex/Thread take body from face; View → Analyze print…
- Gate: `run_critic_walk_tests` (41)

## Critique blockers: Assembly / Fillet / expr (2026-08-20)
- [x] Assembly docks to **right edge** (never `offset_left=-652` mid-plate); hidden until instances; connectors alone do not open it
- [x] Timeline hard-hidden unless `show_timeline`; property panel closed with it
- [x] Strip Fillet/Chamfer: second press commits when edges selected
- [x] PropertyPanel auto-prefixes `=` on `jaw_af+clearance`-style expressions; rejection shows `last_graph_error`
- Gate: critic walk 44

## Hex place + hole drag + resize remap (2026-08-20)
- [x] Hex opening arms face+point place (snap); not body-center-only; click-to-move after place
- [x] Primitive W/H/D resize remaps hole/hex positions in the AABB
- [x] File → New forces flat background (`_sync_world_background`); scenic is View-opt-in
- [x] Insert → Hole Wizard…; Esc clears TriBall + selection card
- Gate: `run_wrench_placement_tests` (14) + critic walk 44

## CI gate: New plate + undo + auto-close (2026-08-24)
- [x] `graph_add_primitive` stamps pretty name in the same undo step (sphere undo is one step)
- [x] `run_ui_tests`: New seeds one plate; name edit accepts feature "Box"
- [x] SketchMode `set_auto_close` / `has_open_chain`; Done + Esc end chain with force-close (≥2 segments)
- [x] `graph_rename_no_undo` for hex stamp rename
- Gate: ui 275 + workflow 82 + sketch 83 + print 9 (+ sketch_tools 141)

## Wrench through-cut + hex select/move (2026-08-24)
- [x] Hex/hole place does **not** auto-arm move (pocket click selects Type/Diameter/Depth)
- [x] Move projects onto stamped entry face / hole plane — never mid-thickness (restores through-cut 3MF)
- [x] Diameter expression LineEdit; AF strip regenerates + surfaces `last_graph_error`
- [x] Flat New: metallic 0 / roughness 0.78; TriBall cancelled after select
- Gate: `run_wrench_through_tests` (19) + polish 16 + placement 17 + critic 44 + ui 275

## Website demo movies (2026-08-15)
- [x] solid.express frontpage no longer hardcodes unpublished Wave films (`snap_bolt_drop`, `triball_hole_circle`, `drawing_follows_model`, `flange_box_flat`, `print_overhang_orient`, `explode_gearbox`) — those WebMs were never on the `demo-movies` Release
- [x] Cards hydrate from the live Release ∩ `website/assets/published-demos.json` (`website/assets/demo.js`); featured copy in `demo-catalog.json`
- [x] Restored published films to the game manifest so they can be rebuilt: `pliers_motion`, `loft_guide_rail`, `precision_plate`, `sketch_tools`
- [x] `make check-website-demos` HEADs every published WebM; CI job `website-demos` gates it
- [x] WebMs are never committed — app repo and Pages git hold posters/HTML only; movies live on the Pages Release `demo-movies`
- [ ] Re-record + `make publish-demo-movies` when a display/GPU machine can run `make movies` (existing 8 WebMs stay live)

