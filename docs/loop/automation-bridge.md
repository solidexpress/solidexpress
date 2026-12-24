# Driving a checklist walk without screenshots

The sx-041 walk used to be a vision agent: mouse clicks from screenshots, four hours, and mis-clicks whenever the left rail moved. The app now exposes a test-only automation bridge so a script can click a control by identity and read the same state the screen was standing in for.

## Turn the bridge on

The socket is closed unless the environment asks for it. The bridge is in the editor build and in release exports. Neither listens unless `SX_AUTOMATION=1`. The listener is **127.0.0.1 only**, so a shipped binary does not accept connections from another machine. That is the gate: an export can be walked when the variable is set, and it stays silent otherwise.

```bash
SX_AUTOMATION=1 SX_INPUT_TRACE=1 SX_AUTOMATION_PORT=47321 \
  tools/godot/godot --path game --resolution 1280x800

# The same variable opens the bridge in a Linux export:
SX_AUTOMATION=1 SX_INPUT_TRACE=1 \
  ./SolidExpress.x86_64 --resolution 1280x800
```

`SX_AUTOMATION_PORT` defaults to **47321**. The listener is **127.0.0.1 only**. Each command is one line of JSON; the reply is one line, and it is sent only after the UI has settled (`wait_idle`: a few rendered frames and no camera tween still running).

Pointer and key commands are real `InputEvent`s. The main window gets `Viewport.push_input` of `InputEventMouseButton`, `InputEventMouseMotion`, and `InputEventKey`. An embedded popup (File, finish-bar menus, dialogs) is clicked by pushing that same event through the parent viewport at the popup's position, which is the path Godot uses to call `Window._input_from_window` before `push_input`. A native popup uses `Input.parse_input_event` with that window's id. Nothing calls menu handlers directly, so focus, the Extrude shield, popups, hover, and `drop:shield` behave as they do for a person.

Stable ids (node meta `sx_auto`) cover the sketch rail (`rail:Circle`, `rail:Jaw`, `rail:Convert`, `rail:Offset`, `rail:Pattern`, …), finish-bar fields (`finish:Distance`, `finish:Op`, `finish:End`, `finish:Extrude`, `finish:Thickness`, `finish:Ok`), Offset panel fields (`offset:Distance`, `offset:Reverse`, `offset:Ok`), Circular Sketch Pattern fields (`pattern:Count`, `pattern:Angle`, `pattern:Ok`), Feature Mirror (`mirror:Features`, `mirror:Plane`, `mirror:Add`, `mirror:Ok`), the Shell chip (`strip:shell`), the HUD (`hud:Frame`, `hud:View`), menu buttons (`menu:File`), timeline rows and pencils (`timeline:row:sketch 1`, `timeline:pencil:sketch 1`), contour chips, and the file / discard dialogs (`dialog:Name`, `dialog:Ok`, `dialog:DiscardOk`). A click can also name a node path, a sketch-plane millimetre point, a kernel 3D point, an edge or face id, a face normal (`face_normal=[x,y,z]`, optional `plane=<mm>`), or a drawn dimension label (`dim` text or `dim_id`).

| id | control |
|---|---|
| `strip:shell` | Shell chip on a selected planar face |
| `rail:Convert` | Convert (project a face edge into the sketch) |
| `rail:Offset` | Offset Entities (distance + reverse, then a click) |
| `offset:Distance` | Offset distance field |
| `offset:Reverse` | Offset Reverse (inward for circles) |
| `offset:Ok` | Offset OK (closes the panel) |
| `pattern:Count` | Circular Sketch Pattern instance count (includes the seed) |
| `pattern:Angle` | Circular Sketch Pattern total angle (degrees) |
| `pattern:Ok` | Circular Sketch Pattern OK |
| `mirror:Features` | Feature Mirror arm (plane + timeline collector) |
| `mirror:Plane` | Feature Mirror: next click is a planar body face or origin plane |
| `mirror:Add` | Feature Mirror: add the timeline selection |
| `mirror:Ok` | Feature Mirror OK. Zero features is a refuse. |
| `variant:Circular` | Pattern tool circular variant (total instances about the origin) |
| `timeline:row:…` | Timeline feature row. Shift+click adds to the Feature Mirror collector. |
| `finish:Thickness` | Shell thickness field |
| `finish:Ok` | Shell OK |
| `finish:Op` | Extrude operation (Extrude / Cut) |
| `finish:End` | Extrude end condition |
| `hud:Section` | Section view button (opens Front / Top / Right) |
| `popup:Front` | Section plane Front (`z = 0`, normal ±Z) |
| `popup:Top` | Section plane Top (`y = 0`, normal ±Y) |
| `popup:Right` | Section plane Right (`x = 0`, normal ±X) |
| `plane=` | With `face_normal`, the aligned face whose `n·pick` is nearest this millimetre offset |
| `datum=Front\|Top\|Right` | Origin plane. Sketch-host pick starts that sketch. Feature Mirror collecting a plane sets `plane_point = origin`, `plane_normal` from `OriginPlanes.BASIS` (Front is +Z). |
| `popup:Normal To` | View menu item. Ctrl+8 runs the same re-face. Key 8 stays Bottom. |
| `state.faces[].pick` | World point on the face; `click(face=)` and `click(face_normal=)` aim here |
| `state.faces[].plane` | `n·pick` in millimetres |
| `state.section` | `{on, plane, point, normal}` — named plane and kept-half normal |
| `state.units` | Length unit of the open part. A new part is `mmgs`. No dialog and no conversion. |
| `state.kind` | `"part"` or `"assembly"`. File → New is part; `file:NewAssembly` / File → New Assembly is assembly. |
| `file:NewAssembly` | File → New Assembly. Empty shop, origin planes, `units = mmgs`, no seed box. Status `New — empty assembly…`. |
| `insert:Components` | Insert → Components… (multi-file Open). `dialog_commit` `files=[…]` inserts every listed `.sxp`. An empty path refuses. |
| `insert:NewPart` | Insert → New Part. Starts an in-context component (Edit Component on). Next origin-plane pick (Front) sketches on that part. Not the 20×20 in-context pad. |
| `edit:Component` | Toggle Edit Component off (finalize) or refuse if nothing is being edited. Banner CheckButton `edit:Component`. |
| `state.edit_component` | `{on, pending, instance, source}` — in-context New Part session. |
| `mate:Add` | Add a mate by ids: `type`, `instance_a` ("" = ground), `face_a`, `instance_b`, `face_b`, optional `offset` (default 0), `flip`, `name`. Concentric offset 0 is valid. `type=tangent` is cylinder-to-plane (axis ∥ plane, distance = radius). `type=edge_coincident` is two **linear edges** (ids in `face_a`/`face_b`); leftover slide along the edge is free until later mates. Empty `face_b` / `instance_b` refuses. Two faces must not silently take the edge type. Solves after add. Reply `mate_id` is the mate uuid (`id` is the JSON-RPC request id). |
| `mate:Solve` | Re-apply every mate (`solve_mates`). |
| `mate:Remove:<id>` | Delete one mate by uuid (`mate_id` / `state.mates[].id`, not the request id). |
| `state.instances` | Component instances: `id`, `name`, `source_body`, `source_path`, `translation`, `rotation_axis`, `rotation_angle_deg`, `fixed`. |
| `state.mates` | Mate list: `id`, `type`, `instance_a`, `face_a`, `instance_b`, `face_b`, `offset`, `flip`, `name`. |
| `instance:select:<id>` / `instance:fix:<id>` / `instance:float:<id>` | Select, Fix, or Float one instance. |
| `instance_nudge` | Translate an instance by `delta=[dx,dy,dz]`. Refuses when Fixed. |
| `instance_transform` | Set instance translation + axis/angle. Refuses when Fixed. |
| `export_body` | `export_3mf_for_body` of one source (`body`, `path`). Pin-only 3MF. |
| `state.datums` | Origin plane names (`Front`, `Top`, `Right`). |
| `state.features[].role` | Sketch pad role: `profile`, `rail`, or `unknown`. |
| `sweep:Boss` | Swept Boss. Arms profile then path picks. Ctrl+click pads still sweep. |
| `sweep:Profile` | Next pad or timeline sketch is the profile. |
| `sweep:Path` | Next pad or timeline sketch is the path (open chain). |
| `sweep:Ok` | Builds the solid. Refuses when the path is missing. |
| `variant:Tangent` | Arc flyout: Tangent Arc (host endpoint, then end). |
| `variant:Three Point` | Arc flyout: 3-point arc. |
| `menu:TemporaryAxes` | Toggle dashed revolve-axis overlay (also View → Temporary Axes). |
| `finish:Draft` | Extrude Cut draft toggle. Off is a prism. |
| `finish:DraftAngle` | Draft angle in degrees (inward when Draft is on). |

`state.faces` records are `id`, `body`, `centre`, `normal`, `area`, `screen`, `pick`, `plane`. The list is cached by document revision, camera transform, projection, and size, so `screen` is recomputed when the view moves. `pick` is a point on the face (an annular face's `centre` lies in the hole). `plane` is `n·pick`. `click(face=<id>)` and `click(face_normal=[x,y,z])` project `pick` through the camera at click time. `click(face_normal=[x,y,z])` chooses the face whose normal aligns with that direction (|dot| ≥ 0.999); if several faces share it, the one furthest along the normal is used (the outer wall). `click(face_normal=[x,y,z], plane=<mm>)` instead chooses the aligned face whose `plane` is nearest `<mm>` (`z = 30` versus `z = 55`). When that click lands within the viewport's edge tolerance, the bridge clicks the same point once more so the face is selected. The click reply includes that face's `normal`.

`state.section` is `{on, plane, point, normal}`. `plane` is `Front` / `Top` / `Right` (or `""` for the default +X AABB cut). The kept half is away from the camera at apply time, so `normal` points toward the camera. `click(hud:Section)` opens the plane popup when bodies exist; with no bodies the status is `Section: no bodies`. `click(popup:Top)` (etc.) chooses the plane while that popup is open. A second `hud:Section` click turns the section off. `K` toggles the last named plane (or the default +X cut).

`state` returns one JSON snapshot: status text, focus, armed tool, which rail buttons are lit, visible controls (path, rect, text, disabled), open popups, finish-bar fields, the DOF chip, sketch mode, timeline rows, undo/redo labels, selection, drawn dimension labels (text, rect, visible, occluded), constraint badges, contour tags, camera, section, and body bounding boxes plus the feature list. `trace` returns `[input-trace]`, `[key-trace]`, `[status-trace]`, `[popup-trace]`, and `[hover-trace]` lines since a cursor. `screenshot` writes a PNG only when a check is visual and the rects cannot answer it.

## Client

`tools/sxdrive.py` is the library and the CLI. It times out, prints the bridge error, and reconnects if the socket drops before the command is sent.

```bash
python3 tools/sxdrive.py click rail:Circle
python3 tools/sxdrive.py state --filter status,dims
python3 tools/sxdrive.py key ctrl+shift+z
python3 tools/sxdrive.py type 22.5 --delay 10
```

## sx-041 runner

`tools/walk_rung01.py` launches the app with `SX_AUTOMATION=1` and `SX_INPUT_TRACE=1`, walks the sx-041 rows in order, and judges each row from `state` and the trace log. `--app path/to/SolidExpress.x86_64` launches that export instead of the Godot editor (working directory is the binary's folder). `--resolution 1920x1200` is the window size passed through; the default is `1280x800`. It writes `WALK_LOG.md` plus `walk_report.json`, saves and exports into `--out`, and runs `tools/check_rung01.py` on those files. A clause that is only a colour or a tint is computed from drawn rects and style fills when that is enough; otherwise it is marked `needs-visual` and one screenshot is taken for it.

```bash
python3 tools/walk_rung01.py --out /tmp/sx-041
python3 tools/walk_rung01.py --rows A8,L4 --out /tmp/sx-041
python3 tools/walk_rung01.py --from N21b --out /tmp/sx-041
python3 tools/walk_rung01.py --from A16 --checkpoint --out /tmp/sx-041
```

`--rows` and `--from` rerun a subset. A full walk reloads the checklist file when the previous chunk did not end in the expected state, and prints `checkpoint-reload <file>`. The files are `blank.sxp` (chunk 2, and the live jaw rebuilt from it for chunk 3), `cut.sxp` (chunk 4), and `wrench-wip.sxp` (chunks 5 and 6). A missing `cut.sxp` or `wrench-wip.sxp` is built through the bridge from the last file that does exist, so a failed save does not skip the slot, fillet, and export rows. `--from` / `--rows` that skip the first row restore `ckpts/<prev>.sxp` or the latest chunk-start file and replay the preceding rows of that chunk; a full walk still starts empty. `--checkpoint` still reloads at later chunk boundaries. `dialog_commit` sets the file dialog's directory and name, presses its OK button, then presses the overwrite confirm's OK button, and waits until the dialog is gone. `save_path` writes the live document to a globalized OS path without the Save As dialog (walk snapshots). A row that leaves a file dialog or confirm up fails and the runner cancels it before the next row. Each row checks mode, sketch, body bbox and the finish bar first; a miss is `BLOCKED-by-<row>` instead of a cascade of failures. The runner reports product failures; it does not change them. After the 75 rows, a full walk replays the screenshot-walk sequences as `A8b-variant-walk` and `A9-variant-walk` and records whether part Ctrl+Z leaves `sketch 3` and whether that trim draws `-135°`.

The headless proof that the bridge is real input, not a private API, is `game/tests/run_automation_bridge_tests.gd` (`automation_bridge_tests` in the CI tier): a second Extrude click is `drop:shield`, Enter leaves the Distance field, and the jaw angle label is clicked on its drawn rect and edited to 45.

## Lesson 2 runner

`tools/walk_rung02.py` is the same command as `tools/walk_rung01.py` (`--rows`, `--from`, `--checkpoint`, `--a15`, `--dry-run`, `--app`, `--out`, `--resolution`, `--display`, `--no-launch`, `--godot`, `--port`) aimed at the 44-row box checklist. It runs `tools/check_rung02.py`. `--checkpoint` reloads `box.sxp` (chunk 2), `rounded.sxp` (chunk 3), `shelled.sxp` (chunk 4), or `final.sxp` (chunk 5). `state.sketch.plane` is `{origin, x, y, normal}` while a sketch is active. Export rows assert S0 first: one body whose name starts with `extrude`, `fillet`, `shell`, or `cut`, and a bbox of `100 × W × 50` ± 0.1.

```bash
python3 tools/walk_rung02.py --out /tmp/sx-rung02
python3 tools/walk_rung02.py --rows A1,A2,A3,A4,A5 --out /tmp/sx-rung02
python3 tools/walk_rung02.py --from A7 --checkpoint --out /tmp/sx-rung02
```

## Lesson 1 parts runner (rung 3)

`tools/walk_rung03.py` is the same command as `tools/walk_rung02.py` (`--rows`, `--from`, `--checkpoint`, `--a15`, `--dry-run`, `--app`, `--out`, `--resolution`, `--display`, `--no-launch`, `--godot`, `--port`) aimed at the 46-row Lesson 1 parts checklist. It runs `tools/check_rung03.py`. `--checkpoint` reloads `base.sxp` (chunk 2), `boss.sxp` (chunk 3), `cut.sxp` (chunk 4), `rounded.sxp` (chunk 5), or `final.sxp` (chunk 6). Face picks use `face_normal` with optional `plane=` for parallel faces (`z = 30` vs `z = 55`). Export rows assert S0 first: one body whose name starts with `extrude` (the body keeps its first feature's name), and a bbox of `120 × 120 × H` ± 0.1 (`H = 30` after the base, `55` after the boss). Pixel clauses project a model point and compare to `SectionPlane.CAP_COLOUR` (± 6). A26 needs `--a15` for the headless evidence tier.

```bash
python3 tools/walk_rung03.py --out /tmp/sx-rung03
python3 tools/walk_rung03.py --rows N1,A1,A2,L1,A3 --dry-run
python3 tools/walk_rung03.py --rows A1,A2,L1,A3,N2,A4,A5 --out /tmp/sx-rung03
python3 tools/walk_rung03.py --from A6 --checkpoint --out /tmp/sx-rung03 --a15
```

## Pipe section runner (rung 5)

`tools/walk_rung05.py` is the same command as `tools/walk_rung04.py` (`--rows`, `--from`, `--checkpoint`, `--a15`, `--dry-run`, `--app`, `--out`, `--resolution`, `--display`, `--no-launch`, `--godot`, `--port`) aimed at the 36-row UBC pipe-section checklist. It runs `tools/check_rung05.py`. `--checkpoint` reloads `shelled.sxp` (chunk 2), `cut.sxp` (chunk 3), or `reshell.sxp` (chunk 4). Face picks use `face_normal` with `plane=` as `n·pick` (the −Z flange at `z = −260` is `face_normal=[0,0,−1]`, `plane=260`). Circular Sketch Pattern is `rail:Pattern` then `variant:Circular`, then `pattern:Count` / `pattern:Angle` / `pattern:Ok`. Feature Mirror is `mirror:Features`, a planar face or `click(datum=Front)` for origin Front, Shift+click `timeline:row:…`, `mirror:Ok`. Two-face Shell is Shift+click both planar ends, `strip:shell`, `finish:Thickness`, `finish:Ok`. Export rows share one 3MF per stage. A25 needs `--a15` (without it: `BLOCKED-by-flag`).

```bash
python3 tools/walk_rung05.py --out /tmp/sx-rung05
python3 tools/walk_rung05.py --rows N1,A1,A2 --dry-run
python3 tools/walk_rung05.py --from A8 --checkpoint --out /tmp/sx-rung05 --a15
```

## Candlestick runner (rung 6)

`tools/walk_rung06.py` is the same command as `tools/walk_rung05.py` (`--rows`, `--from`, `--checkpoint`, `--a15`, `--dry-run`, `--app`, `--out`, `--resolution`, `--display`, `--no-launch`, `--godot`, `--port`) aimed at the 46-row Revolve & Sweep candlestick checklist. It runs `tools/check_rung06.py`. `--checkpoint` reloads `revolve.sxp` (chunk 2), `path.sxp` (chunk 3), or `sweep.sxp` (chunk 4). Ellipse is three clicks (centre, major, minor) after `rail:Ellipse`. Temporary Axes is `menu:TemporaryAxes`. Extrude Cut draft is `finish:Draft` then `finish:DraftAngle`. Arc flyout uses `variant:Tangent` / `variant:Three Point`. Export rows share one 3MF per stage. A36 needs `--a15` (without it: `BLOCKED-by-flag`).

```bash
python3 tools/walk_rung06.py --out /tmp/sx-rung06
python3 tools/walk_rung06.py --rows N1,A1,A2 --dry-run
python3 tools/walk_rung06.py --from A16 --checkpoint --out /tmp/sx-rung06 --a15
```

## Combination spanner runner (rung 7)

`tools/walk_rung07.py` is the same command as `tools/walk_rung06.py` (`--rows`, `--from`, `--checkpoint`, `--a15`, `--dry-run`, `--app`, `--out`, `--resolution`, `--display`, `--no-launch`, `--godot`, `--port`) aimed at the 46-row combination-spanner checklist. It runs `tools/check_rung07.py`. `--checkpoint` reloads `sketch.sxp` (chunk 3) or `neck.sxp` (chunk 4). `--from` / `--rows` that do not start at the first row restore the previous row's `ckpts/<row>.sxp` when that snapshot exists, otherwise the latest chunk-start file and a replay of the preceding rows of that chunk (from row 1 if no file is in `--out`). A full walk still runs every row from the start with no restores; it writes those snapshots after each PASS. Ellipse is three clicks after `rail:Ellipse`. Trim of an ellipse yields an elliptical arc. Point-on-curve coincident uses the Coincident chip on an ellipse or circle. Mirror Entities emits Symmetric. Convert of a circular arc is `rail:Convert` then an edge click (partial span → Arc). Offset of that Arc is `rail:Offset`, `offset:Distance` / `offset:Reverse` / a chain click. Feature Mirror of Fillet3 + Cut about origin Front is `mirror:Features`, `click(datum=Front)`, Shift+click `timeline:row:…`, `mirror:Ok`. Export rows share one 3MF per stage. A37 needs `--a15` (without it: `BLOCKED-by-flag`).

```bash
python3 tools/walk_rung07.py --out /tmp/sx-rung07
python3 tools/walk_rung07.py --rows N1,A1,A2 --dry-run
python3 tools/walk_rung07.py --from A21 --checkpoint --out /tmp/sx-rung07 --a15
```

## sx-042 runner rules (re-PLAN 21)

Statuses that a row judges are the `[status-trace] … kind=result text=…` lines since that row's mark (`Walk.status_since`). The live status label is only for hover hints. Every `click(screen=[x, y])` uses a bridge selector (`target=`, `model=`, `sketch=`, `edge=`, `face=`, `face_normal=`) or a position taken from `bodies[i].screen` / `project`. The only fixed offsets that remain are inside `jaw_px`, which is derived from the measured head.

**S0** is not a row. It is a clause on every export (A5, A12, N11, A13c, A14), read from bridge `bodies` before the file is written. It requires exactly one body. Wrench exports (A5, A12, N11, A13c) also require a name starting with `extrude` and a bbox of `232.5 ± 0.3` × `45 ± 0.1` × `T ± 0.01` (`T` is 10, or 14 after A13 commits). The nut export (A14) asserts only the body count. A miss is `FAIL runner-gap: stray body <name> (<volume>)`, naming the body and the row that left it, and the checker does not run. Each body record includes `volume` (mm³) from `body_volume`. N4 and N16 assert `bodies` and `timeline` are unchanged by the row.

A clause marked `headless-only` (the 2.5 s hold edge owned by `rung01_replan19_hint`) is listed in the row evidence and is not a PASS. A clause that can only pass is a runner defect.

## Runner rules R1–R10

These replace the screenshot-walker rules for sx-042. `tools/walk_rung01.py` is the walker.

1. **One command, one verdict.** The verdict is `walk_report.json` plus `WALK_LOG.md` plus the `check-*.txt` files in `--out`. A row the runner marks `PASS` is PASS.
2. **`--rows` is a diagnostic.** Verdicts come from the full run, or from `--from <row> --checkpoint`, which reloads `blank.sxp`, `cut.sxp`, `wrench-wip.sxp`, or `wrench-t14.sxp`.
3. **Statuses come from traces.** A clause that reads a status takes the `kind=result` line since the row's mark. The live label is only for a hover hint.
4. **Body guard.** Every export row (A5, A12, N11, A13c, A14) asserts one body of the right size before it writes the file. A miss is `runner-gap`, and the checker does not run.
5. **FAIL / PARTIAL / BLOCKED / runner-gap.** FAIL means a clause failed on a valid state. PARTIAL means a clause could not be evaluated. BLOCKED-by-<row> means the row's starting state is missing. BLOCKED-by-flag means A15 was asked to run the headless tier and `--a15` was not passed. runner-gap means the runner could not do what the row says.
6. **No vacuous clause.** A clause that can only pass is a defect of the runner.
7. **`headless-only` clauses** (the 2.5 s hold in N16 and N8b) are listed as `headless-only` with the suite that owns them. They are not PASS.
8. **Timing.** Waits use the bridge (`wait_idle`, `trace(since=…)`). The only sleeps a row owns are N16's 2.0–4.0 s window and A13d's 0.4 s.
9. **Engine noise.** `already connected`, `nonexistent connection`, `tree_exited`, Vulkan startup, and `status < 0 ERR_CANT_OPEN` are counted and never judged. Every other `[ERROR]` must be absent except the three intended fillet refusals (`limit 1.250`, `regenerate stopped`, `edit sketch: … open loop`).
10. **A15.** With `--a15`, the row runs `lint_rung01_e2e.py`, `lint_suites.py`, and `KEEP_GOING=1 make test-godot`, and asserts `suites: <n> run, 0 failed` with `n ≥ 204` plus the suite floors. Without `--a15` the row is `BLOCKED-by-flag`.
