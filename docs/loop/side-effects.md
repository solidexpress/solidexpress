# Side effects — leftover state after a walk step

Checkpoint mode can pass a section by loading a known-good `.sxp`. The
full-chain walk inherits whatever the previous step left on long-lived
nodes and in the sketch graph. This file is the ledger: expected delta
vs leftover.

## Low-fps film (Andy, Dec 12)

Unexpected walk deltas are filmed **before** product edits. Set
`SX_WALK_FILM_DIR` so the harness writes `NNN-<row>.png` after every row
(automation `screenshot`). Pair that with a 2–4 fps x11grab of the walk
window (`ffmpeg -f x11grab -framerate 3`). Cite frame / PNG numbers here.
Keep films out of git (`build/films/`, `*.webm`).

## Failure shots (Andy, Dec 13)

Every FAIL in any walk or confirm run is recaptured as images Andy can
read. `tools/walk/harness.py` `run_row` screenshots **before** the row
**without** moving the camera (key 7 in `begin` hid walk 1 N17's leaked
Top-ortho view — `docs/loop/repro/walk1-N17-esc.md`). It grabs the
display at 3 fps during the row, then on FAIL writes:

`docs/loop/failure-shots/<walk>-<row>-<short>/{before.png,after.png,f###.png}`

plus a `README.md` (step / expected / happened / state-snapshot diff /
cause) and regenerates [`docs/loop/failure-shots/INDEX.md`](failure-shots/INDEX.md).
Frames are ≤20, downscaled to ~960 px wide. `frame_geometry` (sketch AABB
or isometric + zoom extents in part mode) runs in `finish` **after** the
row so diagnosis shots show the solid, without making the row pass.
Look-rows that flush no x11grab frame still get f001/f002 copied from
before/after. Godot-floor rows skip the x11grab (the miss is a suite
count, not a viewport click). Disable with `SX_FAILURE_SHOTS=0`. Judge
walk 1 N17 with shots off until the aim/status/camera source is green.

## Walks CI (Andy, Dec 13)

`.github/workflows/walks.yml` is a **separate** non-required check (not
`ci.yml`, no `needs: kernel`). It runs `tools/confirm_all.sh` at
1280×800 under Xvfb on push to `main` and `cursor/rung-*`, plus
`workflow_dispatch`. Job timeout 300 min; confirm_all step 270 min plus
GNU `timeout` 4h. On any miss it uploads `docs/loop/failure-shots/` as
the `failure-shots` artifact and writes `$GITHUB_STEP_SUMMARY` (expected
vs happened, before/after thumbs). Open `report.html` in the zip for
side-by-side PNGs. Docs-only pushes are ignored so a progress note does
not re-queue the run.

## Snapshot tool

After every walk row the harness writes `out/state/<row>.json` via the
automation command `state_snapshot` (`SxStateSnapshot.capture` in
`game/scripts/state_snapshot.gd`). The dump includes the camera
(projection, yaw, pitch, size, target) so a Top-ortho leak is visible;
`canonicalize` drops it for goldens:

- every sketch (live session + committed features): entities, all
  constraints (inferred / weak / driving / value / refs)
- dimension records (type, value, driving, text)
- features, bodies (bbox + volume), instances, mates
- active tool / mode, finish-bar contours, sweep armed
- selection, hover UV, snap, infer hint, intersection cache
- camera (projection / yaw / pitch / size / target)
- `session_scratch` on SketchMode / ViewportInteraction / Main
- undo/redo depths, SxUi echo-burst memo

Python:

```bash
python3 -m state_snapshot dump build/walk6/state/A12.json
python3 -m state_snapshot diff build/walk6/state/A11.json build/walk6/state/A12.json
python3 -m state_snapshot boundary live.json golden.json   # id-stripped
```

Canonical form (`tools/state_snapshot/dump.py`) replaces entity ids with
geometry signatures so a live section can be compared to File→Open of
that section’s golden.

Walks always dump. Isolation tests call `SxStateSnapshot.capture(main)`
and assert the operation’s delta is exactly the expected prefixes in
`tools/state_snapshot/expected.py`.

## Ledger (walk operations)

| Op | Expected delta | Leftover if present |
|----|----------------|---------------------|
| line / arc | +entity, inferred coincident/H/V/tangent on the new geom, tool_points, undo+1 | extra perpendicular/90° on a **typed** angle line; Fix-pin on 3-point ends |
| dimension | +driving constraint + dim record; geometry of that entity | other dims deleted; new 90°; C-pad golden rewrite |
| coincident / H / V | +that constraint; solve may move endpoints | inferred 90°; origin Fix on a construction CL |
| trim | entity split/open; constraints remapped | C-pad restore onto the wrong fid; angle-datum tagging a profile line |
| extrude / cut / sweep | +feature +body; sketch session ends | armed sweep/fillet/place; leftover finish contours |
| finish sketch | commit feature; `session_scratch` idle; origin **vertex** Fix only | whole-line Fix; hovered infer hint; parked length override |
| Esc | tool none, selection empty, infer hidden, preview buffer empty | C-pad hold; place_kind; `_preview_length_typed`; echo KEY_0 |
| Delete | selected entity/dim gone | FinishBar swallowing a sketch delete; leftover dim editor |
| undo | stack-1, geometry of last op reversed | stale `_angle_datum_lines` ids |
| mode switch | tool/scratch of the **new** mode only | previous mode’s pending pick / Radius meta |
| checkpoint load | whole document replaced; scratch idle | previous sketch’s C-pad golden / tool_points |

A leftover is any dump path not covered by that row’s expected prefixes.

## Boundary leaks (full chain vs golden)

First divergence per walk names the source. Recorded as they are found:

| Walk | Boundary | Live vs golden | Source fix |
|------|----------|----------------|------------|
| film | sketch_front_c mouth | n=0 pad, elliptical_arc sa=4.40 ea=7.63 (~185°) | Origin pin held centre (≤0.5 mm) so Dim 20 no longer translated the C; mouth trim then hit. Jaw solid hits <2; merge used H/17° CLs through the origin as cutters. Remaining was a semicircle; jaws+R15 did not close (TRACE after C sketch n=0). Source: skip construction lines through the ellipse centre; count jaw ends within 3 mm as cutters. `repair_c_mouth` replaces a leftover remaining that is not A_C. Film fails if pad missing after trim. Exact-delta: `axis construction CLs are not C-mouth cutters` + `origin-pinned film C mouth trim keeps the 1495 pad`. |
| 6 | profile (A12) | 80 height dim missing | Full-chain dumps: no 80/60 height constraint; two extra driving 90 mm lengths on the baseline. Cause: `_center_ref_near` used `_snap_radius()` (~4 mm after fit_sketch), so a millimetre of sketch-to-screen drift treated the R60 centre as empty; pick 2 then minted line_length 90. Zoom-to-target on pick 2 (48 mm around 65,0) also hid the centre. Source: centre pick is nearer-centre-than-rim capped at 12 mm; radius callout does not steal a centre pick; automation frames the union of pending + second UV; duplicate (id,role) selection dropped. confirm-r18 A12 **80 PASS**. Cap must not `max(_snap_radius())`: that 4 mm disk steals a Ø10 rim (replan5). Exact-delta: `rung08_state_delta` `_rim_of_small_bore_is_diameter`. |
| 6 | revolve (A13) | open loop after 80; bbox 223.8 vs 224 | A12 80 is point-line on the R60 centre. 3-point R12.5 landed on the R60 free end geometrically but had no coincident (only on-line when the three clicks share a line). Solving 80 moved R60 off that join; `clip_rim_for_revolve` did not reseal. Source: `add_three_point` coincidents each end to a nearby line/arc/point vertex at 0.5 mm (`constrain_ends_to_nearby_vertices`). Walk 7 / film R15 clicks interiors farther than 0.5 mm so the chord still slides. Exact-delta: `rung08_state_delta` `_height_80_keeps_r60_closed` + `_three_point_line_ends_not_vertex_coincident`; kernel `driving 80 height keeps R60 endpoints coincident`. |
| 7 | c_head (L2) | stray 90° next to 17°; A22 bodies=0 | Full-chain N1–A22 **27/27**: L2 labels `17°` (twice) + R15, **no 90°**; A21 C **1495.6** ring **275.2**; A22 **bodies=1**. Same leftover-pair / axis-aligned 90° source as walk 6. Duplicate 17° (dim_two re-click) is leftover-but-not-fail. |
| 1 | blank (L8) | Save As types `untitled.sxpblank.sxp` | Synthetic `_cmd_type` keys do not replace a LineEdit selection. Source: `consume_save_as_suggested_name` clears untitled.sxp before the first typed char. Exact-delta: `rung08_state_delta` `_dialog_dir_keeps_save_as_name`. Blank walk **L8 PASS**. |
| 1 | blank (N17) | third Esc after HudView hide does not emit `Selection cleared` | Spy repro (`docs/loop/repro/walk1-N17-esc.md`): not Esc depth. A5 leaves Top ortho; L11 zooms to 48 mm; `_body_aim` picked an edge-on side wall so the click deselected; empty `status.emit("")` left stale `Selected body`. Failure-shot key 7 in `begin` masked it. Source: ortho depth + skip edge-on + pick-ray verify; clear status on emptying deselect; iso on leaving Top/Bottom sketch; camera in `state_snapshot`; N17 asserts `selection.bodies`; `frame_geometry` only in `finish`. Judge with `SX_FAILURE_SHOTS=0`. Exact-delta: `run_n17_aim.gd`. |
| 4 | sweep | final checker 2/5 | Full-chain this HEAD **31 PASS** final **5/5** bbox 7.650×98.417 vol 6311.7. confirm-r18 2/5 was leftover from earlier path/hex; A21 is `--a15` godot-floor only. |
| 6 | A7→A12 | 80 rotates R60 (centre x 90→92.7); leftover 70 mm T-junction | A7 interior-trim of the x=30 stem `remove_entity`s the original and drops Vertical. The 70 mm remnant rotates when A12 types 80; clip_rim rebuilds R12 inside 224 mm (bbox 223.8). Source: `trim_line` copies **Vertical** onto both remnants (not Horizontal — that closed extra film C chords, n=6) and rebinds start/end coincidents. A10 `prepare_lower_stem` `sketch_remove`s the 70 mm remnant by id. Isolated N1–A15 **19/19** revolve **3/3**. confirm-r19 A12 is camera (`no active sketch camera`) at 1280×800, not this 80-gap. Exact-delta: kernel `trim vertical stem then 80 keeps R60 centre on x=90`; `rung08_state_delta` `_trim_vertical_stem_keeps_both_vertical`. |
| 7 | sketch (A18) | C pad area 21.1 not 1495; bbox xmin 22.944 | confirm-r18 C **1495.6**. confirm-r19 A18 lefts `[(22.94,10),(23.93,-9.99)]` but contour 3 is a **21.1** crumb. Film `walk7-full-a18/` **006-A4.png**: ellipse three-clicks at the same pixel (777,405) after 48 mm zoom-to-target. **012-A10.png**: C jammed under the 3-row FinishBar; `sketch-drag:TRIM` at canvas centre mapped through `ellipse_param` of an interior point and kept the short west sector. Retry `walk7-retry-a18/` **006-A4** real ellipse below FinishBar; **012-A10** open C; A18 lefts 22.94/23.93, remaining arc sa=2.04 ea=7.38 **unchanged**. Saved `sketch.sxp` still nested **21.063** (bbox 47.9×39.9 at (−1, 7.3)) while planar split had **1495.8**. Closing the Ø33 AF hex (6th side) nested a 21 mm² sliver; that sliver classified the 1495 COM as inside nested so `nest_plus_split_outers` skipped the real pad. Source: skip nested faces < 50 mm² as filters; a smaller nested face cannot hide a larger split pad. Interior trim refuse + FinishBar canvas stay. Vertical remnant copy for walk 6 A7 is unchanged. Exact-delta: kernel `closed AF hex outline does not collapse the C pad to 21 mm2` + `interior pick does not Power Trim the C into a 21 mm2 crumb`; `rung08_state_delta` `_trim_c_mouth_not_interior`. film `_c_mouth_trimmed` requires A_C ~1495, not merely `elliptical_arc`. Film after hex-nest fix (`1a8857a1` framing): C mouth opened (`ellipse=0 arc=1`) then handle overflow at (18, ±10) left n=5 **4000 / 589.7 / 585.4 / 427.1 / 275.2** — C split at y=±10, bbox xmin **22.9** vol **26749**, R30 `fillet failed`. Source: untrimmed (18→ring) lines / interior west remnants restored as `_c_head_row_is_west` (mid x<80). Fix: do not freeze y=±10 horizontal remnants; drop interior chords; overflow miss kernel-trims the handle line (picker skips C at x>5). Exact-delta: kernel `handle overflow trim does not split the C pad into 589/427`; `rung08_state_delta` `_handle_overflow_trim_keeps_c_pad`. |
| 4 | hex (A5) | Vertical popup miss at 1280×800 | Film `build/films/walk4-vertical/` (x11grab 3 fps, not in git). **008-A5.png**: status `Selected 3 sketch entities`; … More open with Mirror/Block/Split/Equal?/Parallel? — no Vertical. x11 **t50–t70**. Source: H/V only prepended when `selected.size()==2`. After that pin, film `build/films/walk4-vertical-after/008-A5.png`: Horizontal on the chip row, Vertical in … More, status `Select entities with the Sel tool first (vertical)`. The two hex vertices sit on the inscribed circle, so Select keeps 3 ents and `SketchVertical.apply` required `ids.size()==2`. Fix: apply the two endpoint roles and ignore extra self; Vertical before Horizontal on the chip row. Exact-delta: `_two_endpoints_plus_extra_still_offer_vertical` applies and point-up. Re-walk `build/films/walk4-vertical-after2/008-A5.png` A5 **PASS** `Vertical: success` point-up (A6 save-path is film `--out`). |
| 6 | A12 1280 | `sketch point is not on screen (no active sketch camera)` | Film `build/films/walk6-1280-a12/` (3 fps x11grab, not in git). After Select-after-clip-stub: **t0435** types Dim 80 (`centre-to-flat 79.9998`); **t0450** label 80 on the closed profile. **t0375–t0470** Revolve and Done paint on the same pixels at 1280. **t0474** accidental body `revolve 2` 224 mm; **t0477** `Deleted body`. Source: FinishEndRow overflow. Fix: Revolve+Done on `FinishCommitRow`. Same 1280 chrome also covered sketch picks (walk 7 **012-A10**): live `top_chrome_bottom()` insets the fit canvas; zoom-to-target skips when the UV is already on that canvas. Contrast `build/films/walk6-arc/` 1920 **t580** Dim 80, revolve **3/3**. |
| 1 | N17 | third Esc keeps `Selected body` | Film `build/films/walk1-esc/` **016-N17.png** plus Spy probe `docs/loop/repro/walk1-N17-esc.md`: click never selected (edge-on aim + stale status). Source as the blank (N17) row above. |
| 7 | A18 confirm-r20 | C **1495.8** kept (r19 crumb **21.1**) | confirm-r20 A18 **PASS** xmin **22.944**; A21 contours C **1495.8** + ring **275.2** + strip **3998.2**. Hex-nest skip <50 mm² + y=±10 remnant not frozen + overflow line-only trim. Isolated `_handle_overflow_trim_keeps_c_pad` C **1495.8**. In-suite `film_spanner` still n=2 **4000.1 / 275.2** (golden path, 3 film tries). Final vol **38540** (band 38782 ±0.5%). |
| 4 | A5 confirm-r20 | Vertical at 1280 | confirm-r20 A5 **PASS** at Xvfb 1280×800; **31 FAIL 1** (A21 floor) final **5/5**. Film `walk4-vertical-after2/008-A5.png`. |
| 6 | A12 confirm-r20 | 80 at 1280 | confirm-r20 A12 **80 PASS** labels `20 220 90 20 40 10 60 12.5 12.5 80`. Film `walk6-1280-a12/` **t0435**. Isolated 1280 film `walk6-1280-a13/` **015-A12.png** / **017-A13.png**: A13 revolved (bbox 224) but A12 had a leftover overlapping x=30 stem + extra 12.5. `_drop_duplicate_stems` now drops interval-overlap (not exact AABB); `_weld_r20_to_stem` welds any R20 end on x=30 (centre y=145 skipped the old y≈130 gate). A13 dump `entities-a13.json` frame. |
| 5 | A12 confirm-r20 | Vertical popup miss at 1280 | Film `build/films/walk5-1280-a12/015-A12.png` (x11grab 3 fps): status **Selected 1 sketch entity** (Ø130); … More **Mirror/Block/Split** — no Vertical. Shift-click on Ø10 missed: skip-yank treated the hole as already on-canvas (~14 px). Source: `_sketch_pick_already_fat` — skip 48 mm yank only when the entity’s screen radius ≥ 16 px; two circle centres still offer Vertical with an extra selected. Exact-delta: `_two_circles_plus_extra_still_offer_vertical` + `_small_hole_on_flange_fit_is_not_fat`. |
| 1 | A4/A8r/A9 confirm-r20 | line-2 / Jaw / first trim | Film `walk1-1280-a9/` **008-A4.png**: Select on, shaft under H/⊥, `line 2=FAIL: No sketch entities`. **022-A8r.png**: Jaw lit, Zebra highlighted, status Face, click 3 at head+48 mm on ViewHud. **029-A9.png**: first trim start on Zebra (`Trim — drag across`); second trim y=+10 `Trimmed open jaw`. Source: `_sketch_pick_already_fat` returned true for lines so skip-yank left the y=+10 shaft under glyphs; `sketch_fit_canvas_rect` right inset was 24 px so the Ø45 head sat under Zebra; Zebra/Explode stayed STOP while Jaw/Trim placed. Fix: only fat circle/arc skip yank; ViewHud column insets the fit canvas; Zebra/Explode place through with Shade/Frame. Isolated after-fix `walk1-1280-a9-after/` A4/A8r/A9 **PASS** (N17 leftover Esc still). Exact-delta: `_shaft_line_at_blank_fit_is_not_fat` + `_view_hud_clears_sketch_canvas_at_1280`. |
| 1 | two-circle chips | Shaft Lines in … More | Prepending Vertical for n_circ≥2 hid Shaft Lines on the 1280 chip row (replan19/20/sx038 `Shaft Lines chip is visible`). Walk 1 A4 already opened … More. Product: two circles put Shaft Lines before Vertical so Construction Delete Shaft Lines stay on the open row; Vertical remains offered (walk 5 … More). Exact-delta: `_two_circles_keep_shaft_lines_on_chip_row`. |
| 8 | state_sharing C-pad | closed ellipse golden=0 | `_capture_c_pad_golden` only snapshots an open `elliptical_arc` (Power Trim mouth). Isolation now adds that arc, not a closed ellipse. |
| 1 | K2 Circle | drop:not-owner:StatusBar | FilmUI canvas click at UV (6,−14) landed on StatusBar (STOP). StatusBar is display-only: IGNORE + place-through while a draw tool is placing. |
| 1 | replan15 C2 | StatusBar click picked 4 box edges | StatusBar is IGNORE so `_input` drops the press without marking handled; `_gui_input` then filleted the solid behind the bar. `_over_chrome_who` now names StatusBar in part mode (place-through still skips it while `_sketch_places_point()`). Isolated `run_rung01_replan15_armedkeys` **116/0**. |
| 3 | fillet_face / automation cut | vol 316546 vs 372702 | Click-radius [30,0] after 48 mm yank snapped onto the Ø70 boss. Tests type 30 (walk rule). |
| 8 | sweep R=2 profile | no contours | `nest_plus_split_outers` 50 mm² floor dropped the only face (~12.6). Floor applies only when a ≥50 mm² pad exists (C 1495 vs 21 sliver). Exact-delta: kernel `contour_faces keeps a small closed disk under 50 mm2`. |
| 8 | loft spline frustum | vol 33195 vs 5498 | Catmull wrap of the closed 8-pt profile yields **2** contours (hull bbox ±20.7 containing the intended disk). `apply_loft` ThruSectioned the largest OuterWire. Source: drop a chained face whose bbox fully contains another, then loft the largest remainder. `run_sweep_loft_solid_tests` **30/0** vol **5410** (~5498). |
| 1 | replan20 jaw 20/45° | labels overlap after ViewHud inset | `_park_labels_outside_host_face` walked 20/45° back onto one rect after the ViewHud canvas squeeze (film walk 1 **022-A8r**). Source: `_jaw_vert_push_px` when the right slide does not fit; separate again after park. J4 5° **219.1** px of H (still on canvas) — test 200→240. `run_rung01_replan20_jaw` **219/0**. |
| 4 | hex (rung04_vertical) | one vertex Vertical rotated the AF hex | `SketchVertical.apply` fell through to “this line is vertical” when a single endpoint was selected. Refuse unless two endpoints (or two centres / a whole line). Isolated `run_rung04_vertical` **12/0**. |
| 3 | offset callout | Ø59.9999 not Ø60 | Diameter label used six decimals of 2×r. Snap display to 0.001 mm. Isolated `run_rung03_offset` **61/0**. |
| 1 | replan16 V3 | far slot `5` 37 mm off AABB | `_open_label_glyph_gap` walked the far cap `5` +98 px / 37 mm off the stadium. Slot-cap radii already skip overlap stacking; they now skip glyph-gap too and start each restack at clamp 0. Canvas clamp still runs so a head-zoom wrench `5` stays on screen. |
| films | loft_guide_rail | Line start y=941 on 1600×900 | Empty face sketch fitted only the host AABB (origin at a corner). U keel UV y=-13 sat 41 px below the canvas. Working square around origin + FilmUI frames an off-screen sketch UV before the click. |
| 2 | A9 fillet | r=100 leftover (limit 30) | confirm-r22: N5 typed 10 into StripR and left it focused. Failure-shot `frame_geometry` sent isometric **7** (`last_accepted_code` 55) so "10"+"7" clamped to 100. Status before A9 was r=10.00. Source: StripR does not append a digit that would exceed max when the line already equals the committed radius (view key, not typing 17); unfocused LineEdit cannot overwrite the panel on apply; `view_key` Tabs first; N5/N8 Tab after type. Exact-delta: `rung08_state_delta` `_view_key_does_not_inflate_strip_radius`. |
| 1 | empty click / orbit | `_viewport_owns_pointer` false on canvas | C2 StatusBar chrome also used `_pointer_off_model` (TopChrome/FileMenu) so empty `_input` at the top-left missed (place_tests ORBIT, select empty-click). Source: `_viewport_owns_pointer` uses `_over_chrome` (StatusBar in part mode) not the extra FileMenu rect. Live dock clicks still drop via sibling hover. `_gui_input` keeps an in-progress box-select when the cursor crosses StatusBar (visibility crossing). |
| 1 | wrench `5` | label x=−702 after head re-draw | `_clamp_dimension_labels_into_view` replaced `label_clamp` with this frame's screen-delta, treating an already-clamped rect as unclamped. Source: add the delta to the existing clamp. |
| 7 | A24 R30 | `graph_add_fillet failed` limit 26 at (22.944, 10) | confirm-r22/r23: 6 mm crotch + a second Z-edge that missed `XY_ALIGN` 0.2 mixed-refused before the 112° void-wedge. Source: `XY_ALIGN_MM` 1.0; drop over-limit extras then wedge; walk `fillet_z_edges` catches `SxError` so UI retry runs. Exact-delta: Catch2 `R30 mixed neck plus a long plate edge still wedges the neck`. |
| 7 | A24 r24 full-chain | n=2 PASS, no fillet feature, vol 41698 | Isolated iso-walk7 same product wedged dv +972. Full-chain: tessellated crotch XY drift >1 mm → `!neck` refuse; UI retry returned on bbox_y + 2 ids ([7-A26-neck](failure-shots/7-A26-neck/) f001: R30 armed, Timeline no fillet, sharp C crotch). Source: `XY_ALIGN_MM` 3.0; `fillet_z_edges` requires a new fillet feature. Exact-delta: Catch2 `R30 mixed neck plus a long plate edge still wedges the neck`; walk `fillet_z_edges` requires a new fillet feature. |

Do not reset between tests. Fix why the state is shared (per-sketch /
per-mode), then add a delta test that the leftover path stays empty.
| 3 | L7 cap-colour | `[29,32,41]` background | 3e6e521c stopped short Timeline (3 rows, height < 45%) from eating the left, so iso+F parked WALL_POINT under Timeline ([3-L7-cap-colour](failure-shots/3-L7-cap-colour/) f001). Source: `_compute_free` names Timeline on the left like LeftStack; Assembly still does not eat the whole bottom. |
| 8 | A37 floor | Assembly on ViewHud | Assembly and ViewHud both PRESET_BOTTOM_RIGHT (8-A37). Source: one `PanelLayout` stacks BR by priority; Assembly collapses or hops when the column is full. |
| 1 | N21b 8-of-9 | status under wall samples | StatusBar ate wall clicks (1-N21b). Source: free rect insets StatusBar; `wall_screen_points` skips panel-covered samples; Frame/fit uses the free rect. |
| films | sketch_front_c Dim 20 | ellipse centre (0,0)→(−16, +1) | Solver order was heap-keyed (planegcs maps by pointer); after StableDoubles the float was deterministic. Nothing pinned the ellipse: Fix on ellipse `center` returned an id but `locked` was empty and the solver skipped it. Source: first ellipse click at origin coincidents to an origin point (SketchOriginAnchor `ellipse`); Fix snapshots cx,cy and CoordinateX/Y holds. Exact-delta: Catch2 `fix on ellipse center holds against a translating jaw dim`; film `_ellipse_centre_held` ≤0.5 mm after every dimension. |
| 7 | A4 ellipse | entities=`['line']` centre (99,99) | 3e6e521c `sketch_fit_canvas_rect` returned `free_rect` without FinishBar, so the three clicks sat on Done/Dim (f004 empty, f006 2 tool_points diagonal rubber-band, never 3). Source: free_rect top starts at `ChromeDock.top_inset`; canvas still insets `top_chrome_bottom`. Exact-delta: `rung08_state_delta` `_finish_bar_clears_sketch_canvas_at_1280`. |
| 5 | A12 Vertical | `chip:Vertical` not found | Ø10/+Y pick sat under FinishBar after the same skip ([5-A12-vertical-skip](failure-shots/5-A12-vertical-skip/) f010 Smart Dim, after: no selection, More has no Vertical). Same FinishBar inset. Pattern 8 n=0 because selection was empty. |
| 6 | A4 sketch | no active sketch camera | tangent_arc landed (f010 quarter arc, still in sketch). `clear_sketch_selection` empty click at bbox.ymax+25 hit **Done** → Exit Sketch; next sketch UV died. f015 Sketch + `Framed all`. Same FinishBar inset. |
| 1 | A13 commit-14 | preview 14 then `Selection cleared` | Empty click-away after typing 14 deselected via ORBIT_CLICK_SLOP and shouted over the keep ([1-A13-commit-14](failure-shots/1-A13-commit-14/) f010 panel open Distance=14, f018 Selection cleared). Source: deselect-keep (`_commit_property_panel_on_deselect`) stays quiet. Distance still 14. |
| Frame / films | Ø20 y=-175 after F | free_rect height 392/800 | Corner Assembly/ViewHud ate the whole bottom band; Frame panned twice. Source: `_compute_free` only band-subtracts full-span chrome; `frame_sketch_rect` pans once. Isolated replan13_frame + hexkey + camera **0** fail. |
| 2 | L6 labels | dim labels overlap | Labels clamped to the chrome-free rect (`_label_safe_screen_rect` ∩ `PanelLayout.free_rect`). |
| HUD | visual_ux BR anchors | apply_rect PRESET_TOP_LEFT | PanelLayout moved ViewHud as a float, dropping PRESET_BOTTOM_RIGHT (visual_ux 5 HUD fails). Source: ViewHud is edge chrome — reserve, do not move. Isolated visual_ux **147/0**, panel_layout **27/0** BR anchors. |
| 8 | property panel | W field built, panel.visible=false | Timeline `set_layout_collapsed` hid an open editor. Source: `_select_feature` expands first; collapse refuses while the panel is visible. Isolated property_tests **17/0** at 1280. |
| 3 | origin_anchor ellipse | label 0 has a position | `_dimension_label_pos2` treated ellipse as neither line nor circle. Source: major-axis label for ellipse / elliptical_arc. Isolated origin_anchor **140/0**. |
| 3 | L7 cap-colour after Timeline-left | F `Framed selection` size 529 sample [29,32,41] | Leftover extrude-2 selection + F zoomed out so the 1 mm shell wall is ~1 px (f010 postage-stamp on the right). Source: `frame_target(model=WALL_POINT, pan_only=true)` keeps iso zoom and pans the wall into `free_rect`. |
| 3 | L7 cap after pan_only | iso3-l7 PASS [158,168,184] Y-span 226; full-chain FAIL [29,32,41] same Y-span, outline x 557→743 | pan_only moved the camera; SectionCap screen AABBs keyed only on revision/plane so the overlay stayed put and WALL_POINT sampled the discarded cut (after.png: 3D U aligned, sample bg). Recapture F then size 529. Source: cache 3D tris, reproject every frame. Exact-delta: `run_rung03_section` `_assert_cap_follows_pan`. |
| 1 | L8 / A9c save | `blank.sxp` landed in `game/` | confirm-r30: FileDialog joined a relative `--out` (`build/confirm-r30/walk1`) onto the Godot project dir. Source: `Walk.out` / `SX_CONFIRM_DIR` resolve to an absolute filesystem path before `dialog_dir`. Exact-delta: `test_walk_out_resolves_relative_away_from_game`. |
| films | sketch_front_c Dim 17 | C pad n=0 ellipse=0 arc=1 after mouth trim | Film `build/films/film-spanner-c/` (3 fps x11grab + click shots, not in git). **clicks/22.png**: only the 17° callout; CLs through origin; typing into DimSpin mm. **clicks/23.png**: status `distance: success`; leftover 17 mm start-to-start yanked the 17° CL off origin (~4 mm). **clicks/55.png**: Mirror pair second, status `No sketch entities`, selected=[] — axis_17()=world(40,0) missed the drifted CL. After Mirror lines=1; mouth trim leftover ~338° with one jaw+R15 (TRACE n=0). Solver 40/40 bit-identical; ellipse-centre Fix held. Source: DimSpin on two non-parallel lines is degrees (`apply_chrome_dimension`); construction CL through origin gets `point_on_line` (`pin_line_through_origin`). Exact-delta: `rung08_state_delta` `_typed_17_on_angle_pair_does_not_mint_mm_distance`; origin_anchor `construction CL through origin`; Catch2 `origin-pinned 17deg CL stays through origin under a 17mm start dim`. After that pin, TRACE after Dim 17 kept the CL through origin and Mirror made two jaws; Dim 20 then minted start-to-start 20 mm on leftover [CL, jaw] (JAW_OFF already 12.5). Mouth trim n=1 **1594.5**; `repair_c_mouth` replaced remaining → **664.1**. Source: leftover pair with a driving offset does not confirm again — Smart Dim on one line is length. Exact-delta: `_leftover_offset_pair_smartdim_is_line_length`. After both: TRACE after mouth trim **n=1 area=1495.7** ellipse=0 arc=1 lines=2; checker **8/8**. |
