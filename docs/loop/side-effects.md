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

## Snapshot tool

After every walk row the harness writes `out/state/<row>.json` via the
automation command `state_snapshot` (`SxStateSnapshot.capture` in
`game/scripts/state_snapshot.gd`). The dump is camera-independent:

- every sketch (live session + committed features): entities, all
  constraints (inferred / weak / driving / value / refs)
- dimension records (type, value, driving, text)
- features, bodies (bbox + volume), instances, mates
- active tool / mode, finish-bar contours, sweep armed
- selection, hover UV, snap, infer hint, intersection cache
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
| 6 | profile (A12) | 80 height dim missing | Full-chain dumps: no 80/60 height constraint; two extra driving 90 mm lengths on the baseline. Cause: `_center_ref_near` used `_snap_radius()` (~4 mm after fit_sketch), so a millimetre of sketch-to-screen drift treated the R60 centre as empty; pick 2 then minted line_length 90. Zoom-to-target on pick 2 (48 mm around 65,0) also hid the centre. Source: centre pick is nearer-centre-than-rim capped at 12 mm; radius callout does not steal a centre pick; automation frames the union of pending + second UV; duplicate (id,role) selection dropped. confirm-r18 A12 **80 PASS**. Cap must not `max(_snap_radius())`: that 4 mm disk steals a Ø10 rim (replan5). Exact-delta: `rung08_state_delta` `_rim_of_small_bore_is_diameter`. |
| 6 | revolve (A13) | open loop after 80; bbox 223.8 vs 224 | A12 80 is point-line on the R60 centre. 3-point R12.5 landed on the R60 free end geometrically but had no coincident (only on-line when the three clicks share a line). Solving 80 moved R60 off that join; `clip_rim_for_revolve` did not reseal. Source: `add_three_point` coincidents each end to a nearby line/arc/point vertex at 0.5 mm (`constrain_ends_to_nearby_vertices`). Walk 7 / film R15 clicks interiors farther than 0.5 mm so the chord still slides. Exact-delta: `rung08_state_delta` `_height_80_keeps_r60_closed` + `_three_point_line_ends_not_vertex_coincident`; kernel `driving 80 height keeps R60 endpoints coincident`. |
| 7 | c_head (L2) | stray 90° next to 17°; A22 bodies=0 | Full-chain N1–A22 **27/27**: L2 labels `17°` (twice) + R15, **no 90°**; A21 C **1495.6** ring **275.2**; A22 **bodies=1**. Same leftover-pair / axis-aligned 90° source as walk 6. Duplicate 17° (dim_two re-click) is leftover-but-not-fail. |
| 1 | blank (L8) | Save As types `untitled.sxpblank.sxp` | Synthetic `_cmd_type` keys do not replace a LineEdit selection. Source: `consume_save_as_suggested_name` clears untitled.sxp before the first typed char. Exact-delta: `rung08_state_delta` `_dialog_dir_keeps_save_as_name`. Blank walk **L8 PASS**. |
| 1 | blank (N17) | third Esc after HudView hide does not emit `Selection cleared` | Leftover HudView stayed live (exclusive/focus). Source: `_esc_live_menu` is the `about_to_popup` window; leftover is not live. replan16 C2 **93/0**; leftover-Esc state_delta **PASS**. Walk N17 still red after 3 tries — finding. |
| 4 | sweep | final checker 2/5 | Full-chain this HEAD **31 PASS** final **5/5** bbox 7.650×98.417 vol 6311.7. confirm-r18 2/5 was leftover from earlier path/hex; A21 is `--a15` godot-floor only. |
| 6 | A7→A12 | 80 rotates R60 (centre x 90→92.7); leftover 70 mm T-junction | A7 interior-trim of the x=30 stem `remove_entity`s the original and drops Vertical. The 70 mm remnant rotates when A12 types 80; clip_rim rebuilds R12 inside 224 mm (bbox 223.8). Source: `trim_line` copies **Vertical** onto both remnants (not Horizontal — that closed extra film C chords, n=6) and rebinds start/end coincidents. A10 `prepare_lower_stem` `sketch_remove`s the 70 mm remnant by id. Isolated N1–A15 **19/19** revolve **3/3**. confirm-r19 A12 is camera (`no active sketch camera`) at 1280×800, not this 80-gap. Exact-delta: kernel `trim vertical stem then 80 keeps R60 centre on x=90`; `rung08_state_delta` `_trim_vertical_stem_keeps_both_vertical`. |
| 7 | sketch (A18) | C pad area 21.1 not 1495; bbox xmin 22.944 | confirm-r18 C **1495.6** final **8/8**. confirm-r19 A18 Power Trim of the C mouth left only handle-west stumps `[(22.94,10),(23.93,-9.99)]`; A21 contour 3 is a 21.1 mm crumb. Same class as in-suite `film_spanner` n=2. Copying Horizontal onto trim remnants closed extra C chords (n=6) — source fix was Vertical-only; dim-pad then stole TRIM clicks — source fix Select-only pad. Confirm 1280 still eats C. Exact-delta: V-only + `_dimension_claims_click` SELECT/SMART_DIM only. Carry 1280 C-mouth to rung 9. |
| 4 | hex (A5) | Vertical popup miss at 1280×800 | Film `build/films/walk4-vertical/` (x11grab 3 fps, not in git). **008-A5.png**: status `Selected 3 sketch entities`; … More open with Mirror/Block/Split/Equal?/Parallel? — no Vertical. x11 **t50–t70**. Source: H/V only prepended when `selected.size()==2`. After that pin, film `build/films/walk4-vertical-after/008-A5.png`: Horizontal on the chip row, Vertical in … More, status `Select entities with the Sel tool first (vertical)`. The two hex vertices sit on the inscribed circle, so Select keeps 3 ents and `SketchVertical.apply` required `ids.size()==2`. Fix: apply the two endpoint roles and ignore extra self; Vertical before Horizontal on the chip row. Exact-delta: `_two_endpoints_plus_extra_still_offer_vertical` applies and point-up. Re-walk `build/films/walk4-vertical-after2/008-A5.png` A5 **PASS** `Vertical: success` point-up (A6 save-path is film `--out`). |
| 6 | A12 1280 | `sketch point is not on screen (no active sketch camera)` | Film `build/films/walk6-1280/` (confirm-class Xvfb 1280×800). **014-A11.png** leftover … More, 3 ents. x11 **t265–t270**: Line still armed, drawing along the 90 mm baseline (`_ensure_clip_stub`). **t310**: Smart Dim `pick a different circle — first pick kept`. **015-A12.png**: sketch gone, part mode, status Line. `_sketch_to_screen` returns INF when `sketch_mode.active` is false. Source: leftover Line after clip stub + 1280 camera. Fix: Select after `_ensure_clip_stub`; Select before A12 Smart Dim. Contrast `build/films/walk6-arc/` maximized 1920: **015-A12.png** closed profile with **80**; x11 **t580** Dim 80 on centre-to-line 79.9999, R60 still joined, revolve **3/3**. |
| 1 | N17 | third Esc keeps `Selected body` | Film `build/films/walk1-esc/` **016-N17.png**: no popup, status `Selected body 145fcbad`, body fills the view. x11 **t85** is L8 saved `blank.sxp` (name replace PASS; exists-FAIL is film `--out` vs `game/blank.sxp`). Third Esc has no live menu to close — 3-strike finding. |

Do not reset between tests. Fix why the state is shared (per-sketch /
per-mode), then add a delta test that the leftover path stays empty.
