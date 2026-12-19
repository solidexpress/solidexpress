class_name ViewportInteraction
extends Control
## Full-window overlay owning all 3D interaction: selection clicks, body
## drag-move on the ground plane, face push/pull drag, palette drops, and
## click-to-place for palette button clicks.

signal status(text: String)
signal hover_hint(text: String)
## Selection strip moved or hid. Main redocks the Timeline under the chips.
signal selection_strip_laid_out
## Emitted when click-to-place arms or disarms (main swaps left-rail chrome).
signal place_changed(active: bool)
## Request sketch-on-selection (main owns SketchMode.begin).
signal sketch_requested
## Open Paste Special dialog (main owns the offset UI).
signal paste_special_requested

var view: DocumentView
var camera: OrbitCamera
var model_space: Node3D  # kernel Z-up frame
var sketch_mode: SketchMode  # optional; when active, input goes to sketching
var sketch_chrome: SketchContextChrome  # finish-bar dim blank while sketching
var world_gizmos: WorldGizmos
var hole_preview: HolePreviewOverlay
var measure_overlay: MeasureOverlay
var transform_hud: TransformHud
var ops_panel: OpsPanel
var assembly_panel: AssemblyPanel

enum DragMode { NONE, MOVE_BODY, ROTATE_BODY, PUSH_PULL, BOX_SELECT, ORBIT_VIEW, RESIZE_BODY, MOVE_INSTANCE }
var _drag_mode := DragMode.NONE
var _drag_start_mouse := Vector2.ZERO
var _drag_start_point := Vector3.ZERO   # model-space hit point at drag start
var _drag_normal := Vector3.ZERO        # model-space face normal (push/pull)
var _drag_accum := Vector3.ZERO         # applied translation so far (move)
var _drag_pp_applied := 0.0
var _press_pos := Vector2.ZERO
var _pressed := false
## Left press landed on the Timeline or the Modify column. The matching
## release must not become a model click if the panel moves before mouse-up.
var _suppress_dock_release := false
var _last_drag_pos := Vector2.ZERO
## Empty-drag / RMB orbit: pose at press so motion is start-vs-current.
var _orbit_start_pose: Dictionary = {}
var _rmb_start_pose: Dictionary = {}
## One FIFO for viewport events. Nested push_input appends; it cannot jump
## the event currently being handled (typing cannot overtake a prior key).
var _input_q: Array = []
var _input_draining := false
## Camera pose that was on screen when the event being handled arrived.
var _input_view_snap: Dictionary = {}
## Move drag: pre-drag selection center + body node transform for live preview.
var _move_start_center := Vector3.ZERO
var _move_start_node_xform := Transform3D.IDENTITY
var _move_delta_base := Vector3.ZERO  # last kernel-committed Δ from start center
## Blender-style axis lock during a body move: tap X/Y/Z to toggle (-1 = free).
const AXIS_X := 0
const AXIS_Y := 1
const AXIS_Z := 2
var _move_axis_lock := -1
## Rotate drag about a principal axis through the selection center.
var _rotate_axis := Vector3.ZERO
var _rotate_center := Vector3.ZERO
var _rotate_start_angle := 0.0
var _rotate_angle := 0.0
var _rotate_start_node_xform := Transform3D.IDENTITY
## True when the LMB press landed on empty space (orbit / box-select candidate).
var _press_empty := false
## Screen travel accumulated during the current press (for soft click detection).
var _press_travel := 0.0
## Screen-space rubber-band rect while in BOX_SELECT (drawn via _draw).
var _box_rect := Rect2()
## Last left-press outcome (sketch tool, marquee, or why the press was dropped).
var last_click_disposition := ""
## [input-trace] lines while SX_INPUT_TRACE=1, so a headless test can read
## shift / additive without capturing stderr.
var press_trace_log: PackedStringArray = PackedStringArray()
signal click_disposition(text: String)
## Sketch Select marquee: pending until the pointer travels, then a window
## (left-to-right) or crossing (right-to-left) box.
var _sketch_box_pending := false
var _sketch_box_active := false
var _sketch_box_start := Vector2.ZERO
var _sketch_box_crossing := false
## Ctrl held on the last LMB press: empty-drag becomes rubber-band box select.
var _box_drag := false
## Shift or Ctrl held on press: additive select; empty click will not clear.
var _additive_click := false
## SELECT-tool drag-to-edit in sketch mode (begin/update/end_drag).
var _sketch_dragging := false
var _sketch_drag_moved := false
var _sketch_press_pos := Vector2.ZERO
## Unmatched left presses. A release that arrives after a newer press (the
## mouse-up of a click, delivered late under soft-GL) must not finish that
## newer press. Depth > 1 means the release closes an older press only.
var _sketch_lmb_depth := 0
var _sketch_press_frame := -1
var _sketch_release_frame := -1
## Motion with the button already down arrived before its press. The press
## that follows is the same gesture and must not restart it.
var _sketch_press_inferred := false
## A newer press replaced an open one. The next mouse-up that is still at
## the abandoned click is swallowed. A release on the new press is that
## gesture's own mouse-up and must still click or finish the box.
var _sketch_swallow_release := false
var _sketch_abandoned_pos := Vector2.INF
## Shift/Ctrl at the marquee press. The release event sometimes drops them.
var _sketch_box_additive := false
## One physical Esc must run the sketch ladder once. `_input` and `_gui_input`
## can both see the same key in a frame; the second pass would exit.
var _sketch_esc_frame: int: get: return SessionState.sketch_esc_frame; set(v): SessionState.sketch_esc_frame = v
## Digits routed to the dim blank while a single-DOF preview is up, or while
## Slot is waiting for its radius (no rubber-band yet). Kept so KEY_0 after
## KEY_2 calls focus_dim_for_typing("20") instead of replacing.
var _preview_length_typed := ""
## Last `has_single_dof_preview()` seen while seeding the dim blank. Slot
## radius "5" and the later c-c "150" are different bursts; flipping this
## drops the leftover buffer.
var _dim_keys_had_preview := false
## Digits routed to Distance while a sketch is active and the dim blank does
## not own them. KEY_5 after KEY_7 KEY_PERIOD calls focus_distance_for_typing("7.5").
var _distance_length_typed := ""
## Push/pull preview distance (wire badge while dragging).
var _pp_preview_dist := 0.0
var _pp_badge_screen := Vector2.ZERO
## Selection-aware chrome.
var _context_menu: PopupMenu
var _selection_strip: PanelContainer
var _cached_top_chrome: Control
var _layout_strip_busy := false
var _strip_layout_again := false
var _last_strip_rect := Rect2()
var _last_strip_bottom := -1.0
var _strip_x_floor := 0.0
var _left_stack_wired: Control
var _strip_fillet: Button
var _strip_chamfer: Button
var _shell_chrome: ShellChrome
var _strip_radius_box: HBoxContainer
var _strip_radius: SpinBox
var _dressup_radius_connected := false
var _strip_radius_editing := false
var _strip_focus_text := ""
var _panel_changed_while_strip_focused := false
var _strip_radius_syncing := false
var _strip_jaw_box: HBoxContainer
const POST_FINISH_CHIP_GUARD_MSEC := 600
## Left presses on the part chip row are ignored for this long after a
## sketch→part transition, and until the button is up and the pointer has
## left the Extrude rect. A double-click must not land on Hide.
const POST_FINISH_PRESS_GUARD_MSEC := 400
var _post_finish_chip_guard_until_msec := 0
var _finish_press_guard_on := false
var _finish_press_guard_until_msec := 0
var _finish_press_released := true
var _finish_press_moved := false
## Global rect of the finish-bar Extrude button (grown). Cached while the
## button is on screen so the shield still has a rect if the bar hides in
## the same signal that arms it.
var _extrude_button_rect := Rect2()
## Rect covered after the sketch commits. A second click there must not
## reach a part-mode chip or clear the selection.
var _finish_click_rect := Rect2()
var _finish_click_global := Vector2.ZERO
var _finish_click_shield_armed := false
var _finish_click_shield: Control
var _extrude_button: Control
var _strip_hide: Button
var _strip_delete: Button
var _strip_sketch: Button
var _strip_look: Button
var _strip_plane: Button
var _strip_fuse: Button
var _strip_cut: Button
var _strip_common: Button
var _strip_group: Button
var _strip_similar: Button
var _strip_hole: Button
var _strip_hole_wizard: Button
var _strip_clash: Button
var _strip_triball: Button
var connector_overlay: ConnectorOverlay
var triball: TriBallGizmo
var marking_menu: MarkingMenu
## RMB: click = context menu, drag = orbit (peer FreeCAD / SW-like).
var _rmb_pressed := false
var _rmb_press_pos := Vector2.ZERO
var _rmb_orbiting := false
## LMB on selected body: wait for travel before arming move (avoids nudge).
var _pending_body_move := false
var _pending_move_point := Vector3.ZERO
## True when the pending body-move started on the yellow lift grip.
var _pending_move_z_lock := false
## LMB on a component instance: deferred ground-plane drag; on release the
## transform commits and mates re-solve (peer "drag then snap home" feel).
var _pending_instance_move := false
var _drag_instance_id := ""
var _instance_start_xform := Transform3D.IDENTITY
var _instance_grab_point := Vector3.ZERO
## Snap-on-drop: the connector face under the cursor mid-drag (magnet target),
## and the face of the dragged part that will seat onto it.
var _snap_target_face := ""
var _snap_source_face := ""
## Spacebar orientation / named-view popup (SW Spacebar / Onshape S lite).
var _orient_popup: PopupPanel
## Click-a-dimension in-viewport editor (sketch SELECT tool).
var _dim_edit_popup: PopupPanel
var _dim_edit_line: LineEdit
var _dim_edit_index := -1
## Next digit / '.' in the dim popup replaces the current number (WP1 first-key
## rule). Armed on focus and on every left click so a same-burst caret cannot
## leave the old distance selected-off for append.
var _dim_edit_replace := false
## Characters written by the router while the popup is arming focus. The
## LineEdit caret is not reliable until focus_entered has finished.
var _dim_edit_typed := ""
var _dim_edit_seed_gen := 0
var _dim_edit_seed_seen := 0
## The same InputEvent can reach the popup LineEdit and `_input`. A second
## different key in the same millisecond must still count ("45", "00").
var _dim_edit_event_id := 0
## Bumped on click and on typed text so a pending deferred select_all cannot
## re-select the first digit and let the second key replace it.
var _dim_edit_select_gen := 0
var _last_hover_key := ""
## Numeric line under the last left press. Keys in the same frame as the
## click are routed here when focus has not landed yet.
var _press_numeric_target: LineEdit = null
## Frame of the click that aimed a digit at `_press_numeric_target`. A later
## view key (arrow click, then 3) must not be typed into that field.
var _press_numeric_frame := -1
## Frame id of the Enter that committed a numeric line. A view key pushed in
## that same frame must not be routed back into the line. The next frame may
## still seed an unfocused Distance ("14" after Enter).
var _viewport_keys_frame := -1

## Armed click-to-place kind, or "" when idle.
var _place_kind := ""
var _place_ghost: MeshInstance3D = null
## Sizes used for the place ghost / commit (W×H×D mm; see DocumentView mapping).
var place_size := Vector3(
		DocumentView.DEFAULT_PRIMITIVE_MM,
		DocumentView.DEFAULT_PRIMITIVE_MM,
		DocumentView.DEFAULT_PRIMITIVE_MM)
## After a place commit, skip the matching LMB release select (avoids clear-on-miss).
var _ignore_select_release := false
## Snap-to-grid dock (always visible; parents into `top_chrome` beside File menu).
var place_snap_enabled := true
var place_snap_mm := 0.1
## Host HBox from Main (File/Insert/View); snap bar docks as the next child.
var top_chrome: Control
var _place_snap_panel: PanelContainer
var _place_snap_check: CheckBox
var _place_snap_spin: SpinBox
## Body-move magnets: active snap guide, hover-preferred target, start AABB.
var _move_snap_active: Dictionary = {}
var _move_snap_hover_body := ""
var _move_start_bb: Dictionary = {}
## Active move plane (default = world XY). Body drag stays on this plane; the
## yellow lift grip moves along its normal. Set via View menu pick or face RMB.
var active_plane_origin := Vector3.ZERO
var active_plane_normal := Vector3(0, 0, 1)
var _active_plane_custom := false
## One-shot: next face click sets the active plane (View → Set Active Plane…).
var _picking_active_plane := false
## Set after a face-pick press so the matching release is not a sketch click.
var _up_to_face_swallow_release := false
## When the finish bar forgets to disarm, ignore further picks until
## `wants_face_pick()` goes false (a real re-arm).
var _up_to_face_pick_consumed := false
## One-shot: next face / pad / ground click starts or reopens a sketch.
var _picking_sketch_host := false

signal sketch_host_picked(kind: String, face_id: String, body_id: String, pad_fid: String)
## `additive` is true for Ctrl/Cmd+click multi-select (from the pointer event).
signal sketch_pad_clicked(fid: String, additive: bool)

## Resize-drag state (AABB corner / face-center handles).
var _resize_min := Vector3.ZERO
var _resize_max := Vector3.ZERO
var _resize_start_min := Vector3.ZERO
var _resize_start_max := Vector3.ZERO
## Per-axis: -1 = moving min face, +1 = moving max face, 0 = fixed.
var _resize_signs := Vector3.ZERO
var _resize_distance := 0.0
var _resize_axis_hint := "Δ"
## Precision field: last committed resize distance / rotate degrees.
var _precision_base := 0.0
var _precision_signs := Vector3.ZERO
var _precision_min := Vector3.ZERO
var _precision_max := Vector3.ZERO
var _precision_kind := ""  # "resize" | "rotate"
var _precision_rotate_axis := Vector3.ZERO
var _precision_rotate_center := Vector3.ZERO

const CLICK_SLOP := 12.0
## Body/instance translate needs this much screen travel while LMB is held.
## A still click or a sub-slop wiggle (sx-033 A11d) must never commit a move.
const BODY_MOVE_SLOP := 8.0
## Empty-drag travel below this is still treated as a deselect click (trackpad).
const ORBIT_CLICK_SLOP := 22.0
const HANDLE_PX := 22.0
const AXIS_HANDLE_PX := 26.0
const AXIS_LEN_FRAC := 0.35
## Grip arrows cap at this fraction of screen width (horizontal) or height (vertical).
const GRIP_SCREEN_FRAC := 0.10
## Screen-space magnet hold for grid / object snap during body move.
const SNAP_HOLD_PX := 6.0
## Tighter than approach: only when the cursor is this close (screen px) to a
## measure snap (corner / edge mid / surface mid) does the X relocate onto the
## near body. Larger misses keep the X pinned and dim to the perpendicular foot
## instead — so the perp cue appears earlier. Pixel distance scales with zoom
## and works for large models (no model-mm gate).
const MEASURE_RELOCATE_PX := 14.0
const GHOST_NAME := "PlaceGhost"
## Kernel primitive sizes used for sit-on-plane ghost offsets (half-heights).
const PLACE_HALF_Z := {
	"box": 2.5,
	"cylinder": 2.5,
	"cone": 2.5,
	"sphere": 2.5,
	"torus": 0.8,
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# anchors_and_offsets so we actually fill the viewport (preset alone can
	# leave size at 0 until a parent container lays us out — and we are not
	# in a container).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	focus_mode = Control.FOCUS_ALL
	_mount_world_gizmos()
	_mount_measure_overlay()
	_mount_wave0_chrome()
	_build_place_snap_ui()
	_build_transform_hud()
	_build_context_menu()
	_build_selection_strip()
	_wire_numeric_focus_release()
	_wire_post_finish_guard()
	_build_orient_popup()
	_build_dim_edit_popup()
	if sketch_mode != null:
		sketch_mode.dimension_edit_requested.connect(_show_dim_edit)
		# Strip hides while sketching (modal); restore it when the sketch ends.
		sketch_mode.finished.connect(func(_id: String) -> void: _refresh_selection_strip())
		sketch_mode.cancelled.connect(_refresh_selection_strip)
	if view != null:
		view.selection_changed.connect(_on_view_selection_changed)
		view.document_changed.connect(_on_view_document_changed)
	if camera != null:
		camera.view_changed.connect(_on_camera_view_changed)
	_refresh_work_grid()
	resized.connect(queue_redraw)
	set_process_input(true)
	set_process_unhandled_input(true)


func is_placing() -> bool:
	return _place_kind != ""


## File → New / Open / suite boot. Place, drags, hole markers, and the
## Modify pending pick belong to the current document, not this overlay.
func reset_document_session() -> void:
	if not SessionState.is_running():
		SessionState.reset(SessionState.effective_reason(SessionState.Reason.NEW)); return
	_disarm_place(false)
	if has_method("_disarm_finish_click_shield"):
		_disarm_finish_click_shield()
	if triball != null:
		triball.cancel()
	_drag_mode = DragMode.NONE
	_pressed = false
	_press_travel = 0.0
	_pending_body_move = false
	_pending_instance_move = false
	_sketch_box_pending = false
	_sketch_box_active = false
	_box_drag = false
	_additive_click = false
	if measure_overlay != null and measure_overlay.has_method("clear_pair"):
		measure_overlay.clear_pair()
	if has_method("clear_hole_markers"):
		clear_hole_markers()
	if _shell_chrome != null:
		_shell_chrome.cancel()


func session_scratch() -> Dictionary:
	var pending := 0
	if ops_panel != null and ops_panel.has_method("pending_kind"):
		pending = int(ops_panel.pending_kind())
	return {
		"placing": is_placing(),
		"place_kind": _place_kind,
		"drag_mode": int(_drag_mode),
		"pending": pending,
		"pressed": _pressed,
		"preview_typed": _preview_length_typed,
		"sketch_dragging": _sketch_dragging,
		"lmb_depth": _sketch_lmb_depth,
	}


func _wire_numeric_focus_release() -> void:
	if _strip_radius != null:
		SxUi.release_focus_on_commit(_strip_radius)
	gui_input.connect(_on_numeric_canvas_press)


func _wire_post_finish_guard() -> void:
	if sketch_mode == null:
		return
	sketch_mode.finished.connect(func(_id: String) -> void:
		_post_finish_chip_guard_until_msec = Time.get_ticks_msec() + POST_FINISH_CHIP_GUARD_MSEC
		_begin_finish_press_guard()
		_arm_finish_click_shield())


func _on_numeric_canvas_press(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var at := mb.global_position
	if at == Vector2.ZERO:
		at = mb.position
	# grab_focus() here runs before the rail button sees the press. That
	# releases the length field, shifts the finish bar, and the Select
	# click never lands (sx-038: Line stayed armed, Dim showed 38.76).
	if _sketch_rail_button_at(at) != null:
		return
	_release_numeric_if_press_elsewhere(at)


## Left press that is not on the focused LineEdit / its SpinBox returns the
## keys to the viewport. Strip padding is chrome (`_over_chrome`), so the
## Interaction gui_input hook never sees it — `_input` calls this too.
func _release_numeric_if_press_elsewhere(at: Vector2) -> void:
	var vp := get_viewport()
	if vp == null or not SxUi.numeric_field_focused(vp):
		return
	if _press_on_focused_numeric(at, vp.gui_get_focus_owner()):
		return
	var f := vp.gui_get_focus_owner()
	if f is LineEdit:
		SxUi.disarm_replace(f as LineEdit)
	return_viewport_keys()


func _press_on_focused_numeric(at: Vector2, f: Control) -> bool:
	if f == null:
		return false
	if f.get_global_rect().grow(1.0).has_point(at):
		return true
	var p := f.get_parent()
	if p is SpinBox and (p as Control).get_global_rect().grow(1.0).has_point(at):
		return true
	return false


## Esc right after an Extrude refusal: one ladder sentence, then the next Esc
## leaves. A focused Distance field calls this too, so that press is not spent
## only on releasing the field.
func consume_refusal_exit_ladder() -> bool:
	if sketch_mode == null or not sketch_mode.has_method("take_refusal_exit_ladder"):
		return false
	var msg: String = sketch_mode.take_refusal_exit_ladder()
	if msg == "":
		return false
	if measure_overlay != null and measure_overlay.has_anchor():
		measure_overlay.clear_pair()
	status.emit(msg)
	return true


## Esc with a first sketch anchor: drop it and print the A6 sentence once.
## The draw tool stays armed so the next click can start again. The status
## promise is recorded so the following Esc leaves the sketch instead of
## stopping on the tool-drop rung when geometry is already there.
func drop_pending_draw_esc() -> bool:
	if sketch_mode == null or not sketch_mode.has_pending_draw_point():
		return false
	if measure_overlay != null and measure_overlay.has_anchor():
		measure_overlay.clear_pair()
	sketch_mode.cancel_pending_draw()
	sketch_mode.promise_next_esc_exits()
	status.emit("First point dropped — Esc again exits the sketch")
	return true


func _emit_view_key_status(event: InputEvent) -> void:
	if not SxUi.press_accepted(event):
		return
	var ke := event as InputEventKey
	if ke.ctrl_pressed or ke.meta_pressed or ke.alt_pressed:
		return
	match ke.keycode:
		KEY_0: status.emit("No view for key 0 — use 1 2 3 4 6 7 8")
		KEY_1: status.emit("Front view")
		KEY_2: status.emit("Right view")
		KEY_3: status.emit("Top view")
		KEY_4: status.emit("Back view")
		KEY_6: status.emit("Left view")
		KEY_7: status.emit("Isometric view")
		KEY_8: status.emit("Bottom view")


## Re-evaluate the selection strip (call after entering sketch mode, which
## has no start signal of its own).
func refresh_selection_chrome() -> void:
	_refresh_selection_strip()
	_refresh_transform_hud()


func _on_camera_view_changed() -> void:
	# The work grid sheet is authored at ±50 mm until LOD runs. Zooming out to
	# a sketch leaves that sheet as a grey patch unless the step grows.
	_refresh_work_grid()
	# A hover ✕ is a pointer cue. F / Shift+F / HUD Frame move the camera
	# without a leave event, so the mark would stay at the old spot.
	if measure_overlay != null and measure_overlay.has_anchor():
		measure_overlay.clear_pair()
	# Gizmo screen projections only need a redraw when the camera moves.
	if view != null and view.selected_body != "" and _place_kind == "":
		queue_redraw()


func _refresh_work_grid() -> void:
	if world_gizmos == null or camera == null:
		return
	if camera.has_method("pixels_per_mm_at_pivot"):
		world_gizmos.refresh_lod(camera.pixels_per_mm_at_pivot())


func _build_transform_hud() -> void:
	transform_hud = TransformHud.new()
	transform_hud.name = "TransformHud"
	add_child(transform_hud)
	transform_hud.position_committed.connect(_on_hud_position)
	transform_hud.size_committed.connect(_on_hud_size)
	transform_hud.precision_committed.connect(_on_hud_precision)
	transform_hud.move_delta_committed.connect(_on_hud_move_delta)


func _build_context_menu() -> void:
	_context_menu = PopupMenu.new()
	_context_menu.name = "SelectionContext"
	add_child(_context_menu)
	_context_menu.id_pressed.connect(_on_context_id)
	UiScroll.soften_menu(_context_menu)


func _build_selection_strip() -> void:
	_selection_strip = PanelContainer.new()
	_selection_strip.name = "SelectionStrip"
	_selection_strip.visible = false
	_selection_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selection_strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(_selection_strip)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	_selection_strip.add_child(row)
	_strip_fuse = UIIcons.button("fuse", "Join", "Fuse selected bodies (primary receives the result)")
	_strip_fuse.pressed.connect(func() -> void: _ctx_boolean("fuse"))
	row.add_child(_strip_fuse)
	_strip_cut = UIIcons.button("cut", "Subtract", "Cut tool bodies from the primary selection")
	_strip_cut.pressed.connect(func() -> void: _ctx_boolean("cut"))
	row.add_child(_strip_cut)
	_strip_common = UIIcons.button("common", "Intersect", "Keep only the common volume of the selection")
	_strip_common.pressed.connect(func() -> void: _ctx_boolean("common"))
	row.add_child(_strip_common)
	_strip_group = Button.new()
	_strip_group.name = "StripGroup"
	_strip_group.text = "Group"
	_strip_group.tooltip_text = "Isolate the selection (hide everything else)"
	_strip_group.pressed.connect(_ctx_group)
	row.add_child(_strip_group)
	_strip_similar = Button.new()
	_strip_similar.name = "StripSimilar"
	_strip_similar.text = "Similar"
	_strip_similar.tooltip_text = "Add bodies with the same feature kind to the selection"
	_strip_similar.pressed.connect(_ctx_similar)
	row.add_child(_strip_similar)
	_strip_hole = Button.new()
	_strip_hole.name = "StripHole"
	_strip_hole.text = "Hole"
	_strip_hole.tooltip_text = "Hole… size / depth / through-all on the selected body"
	_strip_hole.pressed.connect(_ctx_hole)
	row.add_child(_strip_hole)
	_strip_hole_wizard = Button.new()
	_strip_hole_wizard.name = "StripHoleWizard"
	_strip_hole_wizard.text = "Hole Wizard…"
	_strip_hole_wizard.tooltip_text = "Arm Hole Wizard to multi-place holes on a face"
	_strip_hole_wizard.pressed.connect(func() -> void:
		if ops_panel != null:
			ops_panel._arm_hole_wizard())
	row.add_child(_strip_hole_wizard)
	_strip_clash = Button.new()
	_strip_clash.name = "StripClash"
	_strip_clash.text = "Clash"
	_strip_clash.tooltip_text = "Interference volume of two selected bodies"
	_strip_clash.pressed.connect(_ctx_clash)
	row.add_child(_strip_clash)
	_strip_triball = Button.new()
	_strip_triball.name = "StripTriBall"
	_strip_triball.text = "TriBall"
	_strip_triball.tooltip_text = "Rotate-copy about a ring (primary handle)"
	_strip_triball.pressed.connect(_ctx_triball)
	row.add_child(_strip_triball)
	_strip_fillet = Button.new()
	_strip_fillet.name = "StripFillet"
	_strip_fillet.text = "Fillet"
	_strip_fillet.tooltip_text = "Round edges — click edges, then Enter"
	_strip_fillet.pressed.connect(func() -> void: _ctx_fillet())
	row.add_child(_strip_fillet)
	_strip_chamfer = Button.new()
	_strip_chamfer.name = "StripChamfer"
	_strip_chamfer.text = "Chamfer"
	_strip_chamfer.tooltip_text = "Break edges — click edges, then Enter (Radius box sets the distance)"
	_strip_chamfer.pressed.connect(func() -> void: _ctx_chamfer())
	row.add_child(_strip_chamfer)
	_shell_chrome = ShellChrome.new()
	_shell_chrome.name = "ShellChrome"
	add_child(_shell_chrome)
	_shell_chrome.build(row, self)
	_shell_chrome.bind(
		func() -> DocumentView: return view,
		func() -> bool: return sketch_mode != null and sketch_mode.active)
	_shell_chrome.status.connect(func(t: String) -> void: status.emit(t))
	# Configurable fillet/chamfer size — visible while edge pick is armed.
	_strip_radius_box = HBoxContainer.new()
	_strip_radius_box.name = "StripDressupRadius"
	_strip_radius_box.visible = false
	_strip_radius_box.add_theme_constant_override("separation", 4)
	row.add_child(_strip_radius_box)
	var r_lbl := Label.new()
	r_lbl.text = "R"
	r_lbl.add_theme_font_size_override("font_size", UiScale.body())
	_strip_radius_box.add_child(r_lbl)
	_strip_radius = SpinBox.new()
	_strip_radius.name = "StripRadius"
	SxUi.configure_spin(_strip_radius, 0.05, 100.0, 0.5, 0.5)
	_strip_radius.suffix = "mm"
	# true so a trailing "." is kept (Godot only preserves it in that mode).
	# Keys are applied by compose_typed_char so the caret is not parked at 0.
	_strip_radius.update_on_text_changed = true
	# 88 px clipped "10.0 mm" to a tail that read "0.0 mm" (sx-035 L3).
	# Floor matches the finish-bar LineEdit so "10 mm" / "100 mm" stay whole.
	_strip_radius.custom_minimum_size = Vector2(UiScale.px(140), 0)
	_strip_radius.tooltip_text = "Fillet radius / Chamfer distance — edit, then Tab or Enter"
	var strip_le_fit := _strip_radius.get_line_edit()
	if strip_le_fit != null:
		strip_le_fit.custom_minimum_size = Vector2(UiScale.px(110), 0)
	_strip_radius.value_changed.connect(func(v: float) -> void:
		if _strip_radius_syncing:
			return
		# Arrow clicks focus the line before the value moves. A partial typed
		# string must not be overwritten; an arrow step must reach the panel
		# or focus-exit writes the old panel value back over the step.
		# A partial or finished type owns the characters. Push the parsed line,
		# not the spin's snapped value, and do not rewrite the line.
		if _strip_radius_editing and _strip_user_typed():
			var typing := _strip_radius.get_line_edit()
			if typing != null and SxUi.mid_entry(typing):
				_push_parsed_strip_radius()
				return
		if ops_panel != null and ops_panel.has_method("set_dressup_radius"):
			ops_panel.set_dressup_radius(v)
		# Godot's deferred editing toggle reformats the line after reveal.
		SxUi.defer_reveal_committed_spin(_strip_radius, v))
	var strip_le := _strip_radius.get_line_edit()
	SxUi.use_armed_replace_select(strip_le)
	strip_le.focus_entered.connect(func() -> void:
		if _strip_radius_syncing:
			return
		_strip_radius_editing = true
		_panel_changed_while_strip_focused = false
		# Tab onto a latched partial ("0.0" from typing 10 in the panel) must
		# not become the model. The panel value is source of truth until the
		# user types here.
		# A same-frame burst already changed the type counter. Do not put the
		# model number back over those characters.
		if not SxUi.typed_since_intent(strip_le) \
				and ops_panel != null and ops_panel.has_method("dressup_radius"):
			var model: float = ops_panel.dressup_radius()
			var parsed := _parse_strip_radius_text(strip_le.text)
			if is_nan(parsed) or not is_equal_approx(parsed, model):
				_write_strip_radius(model, true)
		if SxUi.typed_since_intent(strip_le):
			_strip_focus_text = ""
		else:
			_strip_focus_text = strip_le.text
		SxUi.arm_replace_on_focus(strip_le))
	strip_le.focus_exited.connect(func() -> void:
		SxUi.disarm_replace(strip_le)
		if _strip_radius_syncing:
			return
		_strip_radius_editing = false
		if _panel_changed_while_strip_focused:
			_sync_strip_dressup_radius()
		else:
			_commit_strip_radius()
			_sync_strip_dressup_radius()
		_panel_changed_while_strip_focused = false
		# Tab defaulted onto AF 10 / other strip chips before the gui_input
		# handler ran; pull the keys back so 3/4/6/8 still orbit.
		if _strip_focus_landed_on_chip():
			return_viewport_keys.call_deferred()
		var shown := _strip_radius.value
		SxUi.defer_reveal_committed_spin(_strip_radius, shown))
	strip_le.text_submitted.connect(func(_t: String) -> void:
		_commit_strip_radius()
		_sync_strip_dressup_radius()
		if ops_panel != null:
			ops_panel.commit_radius_field_enter()
		return_viewport_keys()
		var shown := _strip_radius.value
		SxUi.defer_reveal_committed_spin(_strip_radius, shown))
	# Tab commits the number and keeps the keys on the viewport. Default
	# focus-next lands on the AF 10 chip, which eats Enter (sets jaw_af) and
	# looks like a stray digit when the walker types again.
	strip_le.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				SxUi.claim_keyboard_focus(strip_le)
			return
		if SxUi.swallow_rejected_echo(event):
			strip_le.accept_event()
			return
		if not SxUi.press_accepted(event):
			return
		var key := event as InputEventKey
		if key.keycode == KEY_TAB:
			_commit_strip_radius()
			_sync_strip_dressup_radius()
			return_viewport_keys()
			strip_le.accept_event()
			return
		if (key.ctrl_pressed or key.meta_pressed) and not key.alt_pressed \
				and key.keycode == KEY_A:
			SxUi.claim_keyboard_focus(strip_le)
			strip_le.select_all()
			strip_le.accept_event()
			return
		var ch := SxUi.numeric_key_char(key)
		if ch == "":
			return
		if not strip_le.has_focus() or not strip_le.is_editing():
			SxUi.claim_keyboard_focus(strip_le)
		# Walk failure-shots send isometric "7" while StripR still holds "10"
		# from the previous row (N5 type_into, no Tab). "10"+"7" clamps to
		# 100 and A9 applies r=100. A complete committed number plus a digit
		# that would exceed max is a view key, not a radius edit (1+"7"=17
		# still types).
		if _strip_digit_is_view_overflow(strip_le, ch):
			return_viewport_keys()
			strip_le.accept_event()
			if camera != null:
				camera.handle_input(event, true)
			_emit_view_key_status(event)
			return
		SxUi.write_typed_text(strip_le, SxUi.compose_typed_char(strip_le, ch))
		strip_le.accept_event())
	_strip_radius_box.add_child(_strip_radius)
	SxUi.pin_fmt_mm(_strip_radius)
	SxUi.reveal_committed_spin(_strip_radius, _strip_radius.value)
	# Jaw AF quick configs — wrench path without opening Variables dock.
	_strip_jaw_box = HBoxContainer.new()
	_strip_jaw_box.name = "StripJawAF"
	_strip_jaw_box.visible = false
	_strip_jaw_box.add_theme_constant_override("separation", 2)
	row.add_child(_strip_jaw_box)
	var jaw_lbl := Label.new()
	jaw_lbl.text = "AF"
	jaw_lbl.add_theme_font_size_override("font_size", UiScale.body())
	_strip_jaw_box.add_child(jaw_lbl)
	for af_size in [10, 12, 14]:
		var jb := Button.new()
		jb.name = "StripJaw%d" % af_size
		jb.text = str(af_size)
		jb.custom_minimum_size = Vector2(32, 0)
		jb.tooltip_text = "Set jaw_af = %d (config %d)" % [af_size, af_size]
		jb.focus_mode = Control.FOCUS_CLICK
		jb.pressed.connect(_ctx_jaw_af.bind(af_size))
		_strip_jaw_box.add_child(jb)
	_strip_sketch = Button.new()
	_strip_sketch.text = "Sketch"
	_strip_sketch.tooltip_text = "Sketch on the selected face (then Extrude from the sketch bar)"
	_strip_sketch.pressed.connect(func() -> void: sketch_requested.emit())
	row.add_child(_strip_sketch)
	_strip_look = Button.new()
	_strip_look.text = "Look at"
	_strip_look.tooltip_text = "Orient the camera normal to the selected face"
	_strip_look.pressed.connect(func() -> void: _ctx_look_at())
	row.add_child(_strip_look)
	_strip_plane = Button.new()
	_strip_plane.text = "Active plane"
	_strip_plane.tooltip_text = "Use the selected flat face as the body-move plane"
	_strip_plane.pressed.connect(func() -> void: _ctx_set_active_plane())
	row.add_child(_strip_plane)
	_strip_hide = Button.new()
	_strip_hide.text = "Hide"
	_strip_hide.pressed.connect(func() -> void: _ctx_hide())
	row.add_child(_strip_hide)
	_strip_delete = Button.new()
	_strip_delete.text = "Delete"
	_strip_delete.pressed.connect(func() -> void: _ctx_delete())
	row.add_child(_strip_delete)
	_strip_click_focus(row)
	_selection_strip.visibility_changed.connect(_layout_selection_strip)
	if not resized.is_connected(_layout_selection_strip):
		resized.connect(_layout_selection_strip)
	if is_inside_tree():
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_layout_selection_strip):
			vp.size_changed.connect(_layout_selection_strip)
	for child in row.get_children():
		var c := child as Control
		if c == null:
			continue
		if not c.visibility_changed.is_connected(_layout_selection_strip):
			c.visibility_changed.connect(_layout_selection_strip)
		if not c.item_rect_changed.is_connected(_layout_selection_strip):
			c.item_rect_changed.connect(_layout_selection_strip)


func _build_orient_popup() -> void:
	_orient_popup = PopupPanel.new()
	_orient_popup.name = "OrientPopup"
	add_child(_orient_popup)
	var col := VBoxContainer.new()
	col.name = "OrientCol"
	col.add_theme_constant_override("separation", 4)
	_orient_popup.add_child(col)
	_rebuild_orient_popup()


func _rebuild_orient_popup() -> void:
	if _orient_popup == null:
		return
	var col: VBoxContainer = _orient_popup.get_node_or_null("OrientCol") as VBoxContainer
	if col == null:
		return
	for c in col.get_children():
		col.remove_child(c)
		c.queue_free()
	var title := Label.new()
	title.text = "Orientation (Space)"
	col.add_child(title)
	for entry in [
		["Front", 1], ["Back", 4], ["Right", 2], ["Left", 6], ["Top", 3], ["Bottom", 8], ["Isometric", 7],
		["Frame selection", 20], ["Frame all", 21], ["Ortho/Persp", 5],
	]:
		var b := Button.new()
		b.text = str(entry[0])
		var id: int = int(entry[1])
		b.pressed.connect(func() -> void:
			_on_orient_id(id)
			_orient_popup.hide())
		col.add_child(b)
	if camera != null:
		var named := camera.named_view_list()
		if not named.is_empty():
			col.add_child(HSeparator.new())
			var saved_lbl := Label.new()
			saved_lbl.text = "Saved views"
			saved_lbl.add_theme_font_size_override("font_size", UiScale.body())
			col.add_child(saved_lbl)
			for view_name in named:
				var nb := Button.new()
				nb.text = "Restore “%s”" % view_name
				var n := str(view_name)
				nb.pressed.connect(func() -> void:
					if camera.restore_named_view(n):
						status.emit("Restored view “%s”" % n)
					_orient_popup.hide())
				col.add_child(nb)
	# Offer a one-click path to create while palettes may be hidden (e.g. Form).
	col.add_child(HSeparator.new())
	var create_lbl := Label.new()
	create_lbl.text = "Create"
	create_lbl.add_theme_font_size_override("font_size", UiScale.body())
	col.add_child(create_lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	for entry in ["box", "cylinder", "sphere", "cone", "torus"]:
		var b := Button.new()
		b.text = entry.capitalize()
		var kind := String(entry)
		b.pressed.connect(func() -> void:
			_arm_place(kind)
			_orient_popup.hide())
		row.add_child(b)


func _build_dim_edit_popup() -> void:
	_dim_edit_popup = PopupPanel.new()
	_dim_edit_popup.name = "DimEditPopup"
	add_child(_dim_edit_popup)
	var row := HBoxContainer.new()
	_dim_edit_popup.add_child(row)
	var lbl := Label.new()
	lbl.text = "Dim:"
	row.add_child(lbl)
	_dim_edit_line = LineEdit.new()
	# Wide enough for "45.0" (and a short suffix) without scrolling the tail.
	_dim_edit_line.name = "DimEditLine"
	_dim_edit_line.custom_minimum_size = Vector2(160, 0)
	_dim_edit_line.select_all_on_focus = false
	SxUi.use_armed_replace_select(_dim_edit_line)
	_dim_edit_line.focus_entered.connect(_on_dim_edit_line_focus_entered)
	_dim_edit_line.gui_input.connect(_on_dim_edit_line_gui_input)
	_dim_edit_line.text_changed.connect(_on_dim_edit_line_text_changed)
	_dim_edit_line.text_submitted.connect(_apply_dim_edit)
	row.add_child(_dim_edit_line)
	_dim_edit_popup.popup_hide.connect(_on_dim_edit_popup_hide)


## Open the in-viewport dimension editor for dimensions[index] (SELECT click
## on the label). Enter commits + re-solves; Esc / clicking away cancels.
func _show_dim_edit(index: int) -> void:
	if sketch_mode == null or _dim_edit_popup == null:
		return
	if index < 0 or index >= sketch_mode.dimensions.size():
		return
	# A deferred re-open must not wipe digits the user already typed.
	if _dim_edit_popup.visible and _dim_edit_index == index and _dim_edit_typed != "":
		return
	_dim_edit_index = index
	_dim_edit_replace = true
	_dim_edit_typed = ""
	# The click that opens the editor hovered the label and planted an ✕.
	# Block further plants until the popup closes.
	if measure_overlay != null:
		measure_overlay.set_sketch_measure_blocked(true)
	var dim: Dictionary = sketch_mode.dimensions[index]
	_dim_edit_line.text = String.num(sketch_mode._dimension_display_value(dim), 3)
	var at := Vector2i(get_viewport().get_mouse_position()) + Vector2i(8, 8)
	var win := get_window()
	if win != null:
		at += win.position
	_dim_edit_popup.popup(Rect2i(at, Vector2i(240, 40)))
	# Focus after popup() returns so Window focus_entered / tree_exited are
	# not re-entered while the popup is still wiring those connections.
	_dim_edit_select_gen += 1
	_focus_dim_edit_line_if_gen.call_deferred(_dim_edit_select_gen)


func _dim_edit_owns_keys() -> bool:
	return _dim_edit_popup != null and _dim_edit_popup.visible


## Write one length character into the dimension editor, replacing on the
## first key after arm and appending after that. The whole string is assigned
## so a caret stuck at column 0 cannot reverse "45" into "54".
func _dim_edit_take_event(event: InputEvent) -> bool:
	if event == null:
		return true
	var id := event.get_instance_id()
	if id == _dim_edit_event_id:
		return false
	_dim_edit_event_id = id
	return true


func _apply_dim_edit_char(ch: String, event: InputEvent = null) -> void:
	if _dim_edit_line == null or ch == "":
		return
	if event != null and not _dim_edit_take_event(event):
		return
	if _dim_edit_replace or _dim_edit_typed == "":
		_dim_edit_typed = ch
	else:
		_dim_edit_typed += ch
	_dim_edit_replace = false
	_dim_edit_seed_gen += 1
	_dim_edit_select_gen += 1
	SxUi.write_typed_text(_dim_edit_line, _dim_edit_typed)
	# grab_focus without edit(). edit() lets LineEdit insert the next key
	# before this handler, and the deferred reassert then keeps only "4".
	if not _dim_edit_line.has_focus():
		_dim_edit_line.grab_focus()
	_reassert_dim_edit_text.call_deferred(_dim_edit_typed)


func _try_replace_dim_edit_key(event: InputEvent) -> bool:
	if not (SxUi.press_accepted(event) \
			and not event.ctrl_pressed and not event.meta_pressed):
		return false
	var ke := event as InputEventKey
	if ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
		if not _dim_edit_take_event(event):
			return true
		# The popup is its own window, so Enter on the main viewport does not
		# reach LineEdit.text_submitted. Commit the owned text from here.
		var text := str(_dim_edit_line.text) if _dim_edit_line != null else ""
		if _dim_edit_typed != "":
			text = _dim_edit_typed
		_apply_dim_edit(text)
		return true
	if _forward_dim_edit_shortcut(ke):
		return true
	if ke.keycode == KEY_BACKSPACE and not ke.ctrl_pressed and not ke.meta_pressed:
		_apply_dim_edit_backspace(event)
		return true
	var ch := _dim_edit_char(ke)
	if ch == "":
		return false
	if _dim_edit_line == null:
		return false
	_apply_dim_edit_char(ch, event)
	return true


func _apply_dim_edit_backspace(event: InputEvent = null) -> void:
	if _dim_edit_line == null:
		return
	if event != null and not _dim_edit_take_event(event):
		return
	var cur := _dim_edit_typed if _dim_edit_typed != "" else str(_dim_edit_line.text)
	if _dim_edit_replace:
		cur = ""
	elif cur.length() > 0:
		cur = cur.substr(0, cur.length() - 1)
	_dim_edit_replace = false
	_dim_edit_typed = cur
	_dim_edit_select_gen += 1
	SxUi.write_typed_text(_dim_edit_line, cur)


func _reassert_dim_edit_text(_expected: String) -> void:
	if _dim_edit_line == null or not is_instance_valid(_dim_edit_line):
		return
	# The call was scheduled with the first key of a burst. Later keys in
	# that same frame already extended `_dim_edit_typed`; putting the old
	# snapshot back is how "45" becomes "4".
	var text := _dim_edit_typed
	if str(_dim_edit_line.text) == text:
		_dim_edit_line.caret_column = text.length()
		_dim_edit_line.deselect()
		return
	_dim_edit_line.text = text
	_dim_edit_line.caret_column = text.length()
	_dim_edit_line.deselect()


func _focus_dim_edit_line_if_gen(gen: int) -> void:
	if gen != _dim_edit_select_gen:
		return
	if _dim_edit_line == null:
		return
	if not _dim_edit_line.has_focus():
		_dim_edit_line.grab_focus()
	_select_dim_edit_all_if_gen(gen)


func _on_dim_edit_line_focus_entered() -> void:
	# Seed writes bump the generation before grab_focus. A late focus_entered
	# must not re-arm replace or select_all the first digit.
	if _dim_edit_seed_seen != _dim_edit_seed_gen:
		_dim_edit_seed_seen = _dim_edit_seed_gen
		_dim_edit_replace = false
		return
	_dim_edit_replace = true
	_dim_edit_typed = ""
	if _dim_edit_line == null:
		return
	# Do not arm_replace_on_focus: its deferred select calls edit(), and the
	# next key is then inserted by LineEdit before this handler runs.
	_dim_edit_select_gen += 1
	_select_dim_edit_all_if_gen.call_deferred(_dim_edit_select_gen)


func _on_dim_edit_line_text_changed(_new_text: String) -> void:
	# A pending deferred select_all from the focusing click must not re-select
	# the first typed digit.
	_dim_edit_select_gen += 1


func _select_dim_edit_all_if_gen(gen: int) -> void:
	if gen != _dim_edit_select_gen:
		return
	if _dim_edit_line == null:
		return
	# Skip once a digit has replaced the value, or the next key deletes it.
	if not _dim_edit_replace and not SxUi.replace_armed(_dim_edit_line):
		return
	_dim_edit_line.select_all()


func _on_dim_edit_line_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# Every left click, including a click that finds the field already
		# focused. Arm replace so the caret that clears select_all cannot
		# make the next digit append onto the old distance.
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_dim_edit_replace = true
			_dim_edit_typed = ""
			SxUi.mark_mid_entry(_dim_edit_line, false)
			_dim_edit_select_gen += 1
			_select_dim_edit_all_if_gen.call_deferred(_dim_edit_select_gen)
		return
	if SxUi.swallow_rejected_echo(event):
		_dim_edit_line.accept_event()
		return
	if not SxUi.press_accepted(event):
		return
	var ke := event as InputEventKey
	if ke.keycode == KEY_ESCAPE:
		# One Esc closes the editor and drops any ✕ it left behind.
		_hide_dim_edit_popup()
		_dim_edit_line.accept_event()
		return
	if ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
		if _dim_edit_take_event(event):
			var text := _dim_edit_typed if _dim_edit_typed != "" else str(_dim_edit_line.text)
			_apply_dim_edit(text)
		_dim_edit_line.accept_event()
		return
	if _forward_dim_edit_shortcut(ke):
		_dim_edit_line.accept_event()
		return
	if ke.keycode == KEY_BACKSPACE and not ke.ctrl_pressed and not ke.meta_pressed:
		_apply_dim_edit_backspace(event)
		_dim_edit_line.accept_event()
		return
	var ch := _dim_edit_char(ke)
	if ch == "":
		return
	# Own every digit. edit() plus a deferred reassert of the first character
	# drops the rest of a fast "45" when the popup steals the key from _input.
	_apply_dim_edit_char(ch, event)
	_dim_edit_line.accept_event()


func _on_dim_edit_popup_hide() -> void:
	if measure_overlay == null:
		return
	measure_overlay.clear_pair()
	measure_overlay.set_sketch_measure_blocked(false)


## Close the label editor without the Godot 4.7 double disconnect of the
## parent window's focus_entered / tree_exited (embedded FLAG_POPUP hide).
func _hide_dim_edit_popup() -> void:
	_dim_edit_replace = false
	_dim_edit_typed = ""
	_dim_edit_select_gen += 1
	_dim_edit_seed_gen += 1
	if _dim_edit_line != null and is_instance_valid(_dim_edit_line):
		SxUi.release_line_now(_dim_edit_line)
	if _dim_edit_popup != null and is_instance_valid(_dim_edit_popup):
		var was_popup := _dim_edit_popup.get_flag(Window.FLAG_POPUP)
		if was_popup:
			_dim_edit_popup.set_flag(Window.FLAG_POPUP, false)
		if _dim_edit_popup.visible:
			_dim_edit_popup.hide()
		if was_popup:
			_dim_edit_popup.set_flag(Window.FLAG_POPUP, true)
	if measure_overlay != null:
		measure_overlay.clear_pair()
		measure_overlay.set_sketch_measure_blocked(false)
	return_viewport_keys()


## Undo / redo / tool keys while the label editor is open but the user has
## not typed. The popup eats the key, so main `_unhandled_input` never sees it.
func _forward_dim_edit_shortcut(ke: InputEventKey) -> bool:
	if ke == null or _dim_edit_line == null:
		return false
	if SxUi.mid_entry(_dim_edit_line):
		return false
	var redo := false
	var undo := false
	var tool := -1
	if ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
		if ke.keycode == KEY_Z:
			if ke.shift_pressed:
				redo = true
			else:
				undo = true
		elif ke.keycode == KEY_Y and not ke.shift_pressed:
			redo = true
		else:
			return false
	elif ke.ctrl_pressed or ke.meta_pressed or ke.alt_pressed:
		return false
	else:
		match ke.keycode:
			KEY_S: tool = SketchMode.Tool.SELECT
			KEY_L: tool = SketchMode.Tool.LINE
			KEY_R: tool = SketchMode.Tool.RECT
			KEY_C: tool = SketchMode.Tool.CIRCLE
			KEY_A: tool = SketchMode.Tool.ARC
			KEY_T: tool = SketchMode.Tool.TRIM
			KEY_D: tool = SketchMode.Tool.SMART_DIM
			KEY_E: tool = SketchMode.Tool.EXTEND
			_:
				return false
	if not _dim_edit_take_event(ke):
		return true
	_hide_dim_edit_popup()
	if redo:
		_status_sketch_redo()
	elif undo:
		_status_sketch_undo()
	elif sketch_mode != null and tool >= 0:
		sketch_mode.set_tool(tool as SketchMode.Tool)
	return true


func _apply_dim_edit(text: String) -> void:
	_dim_edit_replace = false
	_dim_edit_typed = ""
	if measure_overlay != null:
		measure_overlay.clear_pair()
	_hide_dim_edit_popup()
	if sketch_mode == null or _dim_edit_index < 0:
		return
	var v := text.to_float()
	if v <= 0.0:
		status.emit("Dimension must be a positive number")
		return
	var dim_index := _dim_edit_index
	# Capture the record first. set_dimension_value rebuilds labels (#154)
	# and the index may no longer be this slot's centre-to-centre dim.
	var edited: Dictionary = {}
	if dim_index < sketch_mode.dimensions.size():
		edited = (sketch_mode.dimensions[dim_index] as Dictionary).duplicate(true)
	var result: String = sketch_mode.set_dimension_value(dim_index, v)
	_dim_edit_index = -1
	if result == "failed":
		status.emit("Dimension rejected — constraints could not be satisfied")
	elif result != "":
		var slot_text := ""
		if sketch_mode.has_method("slot_cc_status_for_dim"):
			slot_text = str(sketch_mode.slot_cc_status_for_dim(dim_index))
		if slot_text == "" and sketch_mode.has_method("slot_cc_status_for_record"):
			edited["value"] = v
			slot_text = str(sketch_mode.slot_cc_status_for_record(edited))
		if slot_text != "":
			status.emit(slot_text)
		else:
			status.emit("Dimension updated")


func _build_place_snap_ui() -> void:
	# Compact bar: docks immediately right of File/Insert/View in Main's TopChrome.
	_place_snap_panel = PanelContainer.new()
	_place_snap_panel.name = "PlaceSnapBar"
	_place_snap_panel.visible = true
	_place_snap_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if top_chrome != null:
		top_chrome.add_child(_place_snap_panel)
	else:
		_place_snap_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_place_snap_panel.position = Vector2(168, 8)
		add_child(_place_snap_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_place_snap_panel.add_child(row)
	_place_snap_check = CheckBox.new()
	_place_snap_check.text = "Snap"
	_place_snap_check.tooltip_text = "Snap place / move to grid"
	_place_snap_check.add_theme_font_size_override("font_size", UiScale.body())
	_place_snap_check.button_pressed = place_snap_enabled
	_place_snap_check.toggled.connect(func(on: bool) -> void:
		place_snap_enabled = on)
	row.add_child(_place_snap_check)
	_place_snap_spin = SpinBox.new()
	_place_snap_spin.min_value = 0.01
	_place_snap_spin.max_value = 100.0
	_place_snap_spin.step = 0.01
	_place_snap_spin.value = place_snap_mm
	_place_snap_spin.suffix = "mm"
	_place_snap_spin.tooltip_text = "Grid snap resolution"
	_place_snap_spin.custom_minimum_size = Vector2(72, 0)
	_place_snap_spin.value_changed.connect(func(v: float) -> void:
		place_snap_mm = maxf(v, 0.01))
	row.add_child(_place_snap_spin)


func _snap_point(p: Vector3) -> Vector3:
	# World-axis snap (legacy / move magnets). Place uses `_snap_on_active_plane`.
	if not place_snap_enabled:
		return p
	var s := maxf(place_snap_mm, 0.01)
	return Vector3(snappedf(p.x, s), snappedf(p.y, s), snappedf(p.z, s))


## Snap in the active plane's UV, keeping the point on that plane.
func _snap_on_active_plane(p: Vector3) -> Vector3:
	var n := _active_plane_n()
	var o := active_plane_origin
	var x := _active_plane_x()
	var y := n.cross(x).normalized()
	p = p - n * (p - o).dot(n)
	if not place_snap_enabled:
		return p
	var s := maxf(place_snap_mm, 0.01)
	var u := snappedf((p - o).dot(x), s)
	var v := snappedf((p - o).dot(y), s)
	return o + x * u + y * v


## In-plane +X for the active plane (matches the white grid axes).
func _active_plane_x() -> Vector3:
	var n := _active_plane_n()
	var x := n.cross(Vector3(0, 0, 1))
	if x.length_squared() < 1e-12:
		x = Vector3.RIGHT
	else:
		x = x.normalized()
	return x


## Active-plane normal flipped so +N points toward the camera ("my side").
func _place_sit_normal() -> Vector3:
	var n := _active_plane_n()
	if camera == null or model_space == null:
		return n
	var inv: Transform3D = model_space.global_transform.affine_inverse()
	var cam_pos: Vector3 = inv * camera.global_position
	if (cam_pos - active_plane_origin).dot(n) < 0.0:
		return -n
	return n


## Half-extent along sit normal for the place ghost / insert floor offset.
func _place_half_height(kind: String) -> float:
	match kind:
		"box", "cylinder", "cone":
			return place_size.z * 0.5
		"sphere":
			return place_size.x * 0.5
		"torus":
			return place_size.y * 0.5
		_:
			return float(PLACE_HALF_Z.get(kind, 25.0))


func _show_snap_bar() -> void:
	# Dock is always visible; keep checkbox / spin in sync with state.
	if _place_snap_panel == null:
		return
	_place_snap_check.button_pressed = place_snap_enabled
	_place_snap_spin.value = place_snap_mm


func _hide_snap_bar_unless_placing() -> void:
	# Snap dock stays up; callers still invoke this after move release.
	pass


## Normalize a kernel bbox ({min,max}) to include center/size.
func _bb_with_center(bb: Dictionary) -> Dictionary:
	if bb.is_empty() or not bb.has("min") or not bb.has("max"):
		return {}
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	return {
		"min": mn,
		"max": mx,
		"center": (mn + mx) * 0.5,
		"size": mx - mn,
	}


## Center + 6 AABB face midpoints for snap matching. When `body_id` is set,
## also append real B-rep face (surface) midpoints as kind "surface".
func _aabb_snap_anchors(bb: Dictionary, body_id: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var full := _bb_with_center(bb)
	if full.is_empty():
		return out
	var mn: Vector3 = full["min"]
	var mx: Vector3 = full["max"]
	var c: Vector3 = full["center"]
	out.append({"point": c, "kind": "center", "axis": -1, "sign": 0})
	out.append({"point": Vector3(mx.x, c.y, c.z), "kind": "face", "axis": 0, "sign": 1})
	out.append({"point": Vector3(mn.x, c.y, c.z), "kind": "face", "axis": 0, "sign": -1})
	out.append({"point": Vector3(c.x, mx.y, c.z), "kind": "face", "axis": 1, "sign": 1})
	out.append({"point": Vector3(c.x, mn.y, c.z), "kind": "face", "axis": 1, "sign": -1})
	out.append({"point": Vector3(c.x, c.y, mx.z), "kind": "face", "axis": 2, "sign": 1})
	out.append({"point": Vector3(c.x, c.y, mn.z), "kind": "face", "axis": 2, "sign": -1})
	if body_id != "" and view != null and view.doc != null:
		for face_id in view.doc.get_face_ids(body_id):
			var mid: Vector3 = view.doc.face_midpoint(face_id)
			out.append({"point": mid, "kind": "surface", "axis": -1, "sign": 0})
	return out


func _snap_kind_priority(src_kind: String, dst_kind: String, src_axis: int, dst_axis: int) -> int:
	if src_kind == "center" and dst_kind == "center":
		return 0
	if src_kind == "surface" and dst_kind == "surface":
		return 1
	if src_kind == "face" and dst_kind == "face" and src_axis == dst_axis and src_axis >= 0:
		return 1
	if src_kind == "surface" or dst_kind == "surface":
		return 2
	if src_kind == "center" or dst_kind == "center":
		return 2
	return 3


## Constrain a snap candidate to the active move axis lock (Blender-style).
func _apply_axis_lock_to_snap(cand: Vector3, raw: Vector3) -> Vector3:
	match _move_axis_lock:
		AXIS_X:
			return Vector3(cand.x, 0.0, raw.z)
		AXIS_Y:
			return Vector3(0.0, cand.y, raw.z)
		AXIS_Z:
			return Vector3(raw.x, raw.y, cand.z)
		_:
			return Vector3(cand.x, cand.y, raw.z)


func _screen_delta_px(a: Vector3, b: Vector3) -> float:
	if camera == null:
		return 1e9
	var wa: Vector3 = model_space.to_global(a)
	var wb: Vector3 = model_space.to_global(b)
	if camera.is_position_behind(wa) or camera.is_position_behind(wb):
		return 1e9
	return camera.unproject_position(wa).distance_to(camera.unproject_position(wb))


## Closest AABB surface pair along `axis` (0=X,1=Y,2=Z). Returns gap segment + mm.
func _closest_surface_gap(sel_bb: Dictionary, other_bb: Dictionary, axis: int) -> Dictionary:
	var empty := {"gap_a": Vector3.ZERO, "gap_b": Vector3.ZERO, "gap_mm": 0.0}
	if sel_bb.is_empty() or other_bb.is_empty() or axis < 0 or axis > 2:
		return empty
	var smn: Vector3 = sel_bb["min"]
	var smx: Vector3 = sel_bb["max"]
	var omn: Vector3 = other_bb["min"]
	var omx: Vector3 = other_bb["max"]
	var sc: Vector3 = sel_bb["center"]
	var oc: Vector3 = other_bb["center"]
	# Lateral mid in the other two axes (overlap slab mid, else average of centers).
	var mid := Vector3(
			(sc.x + oc.x) * 0.5, (sc.y + oc.y) * 0.5, (sc.z + oc.z) * 0.5)
	for a in [0, 1, 2]:
		if a == axis:
			continue
		var s0 := smn[a]
		var s1 := smx[a]
		var o0 := omn[a]
		var o1 := omx[a]
		var lo := maxf(s0, o0)
		var hi := minf(s1, o1)
		if hi >= lo:
			mid[a] = (lo + hi) * 0.5
		else:
			mid[a] = (sc[a] + oc[a]) * 0.5
	var a_pt := mid
	var b_pt := mid
	var gap := 0.0
	if smx[axis] <= omn[axis]:
		gap = omn[axis] - smx[axis]
		a_pt[axis] = smx[axis]
		b_pt[axis] = omn[axis]
	elif omx[axis] <= smn[axis]:
		gap = smn[axis] - omx[axis]
		a_pt[axis] = omx[axis]
		b_pt[axis] = smn[axis]
	else:
		# Overlap / flush: align through shared plane at contact mid.
		var plane := (minf(smx[axis], omx[axis]) + maxf(smn[axis], omn[axis])) * 0.5
		a_pt[axis] = plane
		b_pt[axis] = plane
		gap = 0.0
	return {"gap_a": a_pt, "gap_b": b_pt, "gap_mm": gap}


func _move_snap_target_body(live_center: Vector3) -> String:
	var selected := _selected_body_ids()
	if _move_snap_hover_body != "" and not selected.has(_move_snap_hover_body):
		var hbb := _bb_with_center(view.doc.measure_bbox(_move_snap_hover_body))
		if not hbb.is_empty():
			return _move_snap_hover_body
	var best_id := ""
	var best_d := INF
	for id in view.doc.body_ids():
		if selected.has(id):
			continue
		var bb := _bb_with_center(view.doc.measure_bbox(id))
		if bb.is_empty():
			continue
		var d: float = live_center.distance_squared_to(bb["center"])
		if d < best_d:
			best_d = d
			best_id = id
	return best_id


## Primary selected body id while moving (for real face-mid snap anchors).
func _move_body_id_for_snap() -> String:
	if view == null:
		return ""
	if view.selected_body != "":
		return view.selected_body
	var ids := _selected_body_ids()
	return str(ids[0]) if not ids.is_empty() else ""


func _update_move_snap_hover(screen_pos: Vector2) -> void:
	_move_snap_hover_body = ""
	var ray := _model_ray(screen_pos)
	var hit: Dictionary = view.pick_info(ray[0], ray[1])
	if hit.is_empty():
		return
	var body := str(hit.get("body", ""))
	if body == "" or _selected_body_ids().has(body):
		return
	_move_snap_hover_body = body


## Resolve object / grid snap for a free move delta. Returns {delta, ...guide} or {}.
func _resolve_move_snap(raw_delta: Vector3) -> Dictionary:
	_move_snap_active = {}
	if _move_start_bb.is_empty():
		return {}
	var raw_center := _move_start_center + raw_delta
	var target_id := _move_snap_target_body(raw_center)
	var best: Dictionary = {}
	var best_pri := 99
	var best_err := SNAP_HOLD_PX + 1.0
	if target_id != "":
		var other_bb := _bb_with_center(view.doc.measure_bbox(target_id))
		if not other_bb.is_empty():
			var srcs := _aabb_snap_anchors(_move_start_bb, _move_body_id_for_snap())
			var dsts := _aabb_snap_anchors(other_bb, target_id)
			for src in srcs:
				for dst in dsts:
					var cand: Vector3 = dst["point"] - src["point"]
					cand = _apply_axis_lock_to_snap(cand, raw_delta)
					var err := _screen_delta_px(raw_center, _move_start_center + cand)
					if err > SNAP_HOLD_PX:
						continue
					var pri := _snap_kind_priority(
							str(src["kind"]), str(dst["kind"]),
							int(src["axis"]), int(dst["axis"]))
					if pri > best_pri or (pri == best_pri and err >= best_err):
						continue
					best_pri = pri
					best_err = err
					var gap_axis := int(dst["axis"]) if int(dst["axis"]) >= 0 \
							else (int(src["axis"]) if int(src["axis"]) >= 0 else -1)
					var live_bb := {
						"min": _move_start_bb["min"] + cand,
						"max": _move_start_bb["max"] + cand,
						"center": _move_start_bb["center"] + cand,
						"size": _move_start_bb["size"],
					}
					if gap_axis < 0:
						var sep: Vector3 = other_bb["center"] - live_bb["center"]
						if absf(sep.x) >= absf(sep.y) and absf(sep.x) >= absf(sep.z):
							gap_axis = 0
						elif absf(sep.y) >= absf(sep.z):
							gap_axis = 1
						else:
							gap_axis = 2
						# Coincident centers: pick axis with largest face-to-face gap.
						if sep.length_squared() < 1e-10:
							var best_gap := -1.0
							for ax in [0, 1, 2]:
								var g := _closest_surface_gap(live_bb, other_bb, ax)
								if float(g["gap_mm"]) > best_gap:
									best_gap = float(g["gap_mm"])
									gap_axis = ax
					var gap := _closest_surface_gap(live_bb, other_bb, gap_axis)
					best = {
						"kind": "%s→%s" % [src["kind"], dst["kind"]],
						"src": src["point"] + cand,
						"dst": dst["point"],
						"delta": cand,
						"gap_a": gap["gap_a"],
						"gap_b": gap["gap_b"],
						"gap_mm": gap["gap_mm"],
						"body": target_id,
						"priority": pri,
					}
	if not best.is_empty():
		_move_snap_active = best
		return best
	# Grid snap when no object magnet holds.
	if place_snap_enabled:
		var snapped_c := _snap_point(raw_center)
		var grid_delta := _apply_axis_lock_to_snap(snapped_c - _move_start_center, raw_delta)
		var gerr := _screen_delta_px(raw_center, _move_start_center + grid_delta)
		if gerr <= SNAP_HOLD_PX and grid_delta.distance_squared_to(raw_delta) > 1e-14:
			best = {
				"kind": "grid",
				"src": _move_start_center + grid_delta,
				"dst": _move_start_center + grid_delta,
				"delta": grid_delta,
				"gap_a": _move_start_center + grid_delta,
				"gap_b": _move_start_center + grid_delta,
				"gap_mm": 0.0,
				"body": "",
				"priority": 10,
			}
			_move_snap_active = best
			return best
	return {}


## Ground grid as a sibling of DocumentView under ModelSpace.
## (RGB origin sticks live on ViewHud / OriginTriadHud.)
func _mount_world_gizmos() -> void:
	if model_space == null:
		return
	if model_space.get_node_or_null("WorldGizmos") != null:
		world_gizmos = model_space.get_node("WorldGizmos") as WorldGizmos
		return
	world_gizmos = WorldGizmos.new()
	world_gizmos.name = "WorldGizmos"
	model_space.add_child(world_gizmos)


func _mount_wave0_chrome() -> void:
	if model_space != null and model_space.get_node_or_null("ConnectorOverlay") == null:
		connector_overlay = ConnectorOverlay.new()
		connector_overlay.name = "ConnectorOverlay"
		connector_overlay.view = view
		model_space.add_child(connector_overlay)
	elif model_space != null:
		connector_overlay = model_space.get_node("ConnectorOverlay") as ConnectorOverlay
		if connector_overlay != null:
			connector_overlay.view = view
	if model_space != null and model_space.get_node_or_null("TriBallGizmo") == null:
		triball = TriBallGizmo.new()
		triball.name = "TriBallGizmo"
		triball.view = view
		triball.status.connect(func(t: String) -> void: status.emit(t))
		triball.copy_committed.connect(_on_triball_copy)
		model_space.add_child(triball)
	elif model_space != null:
		triball = model_space.get_node("TriBallGizmo") as TriBallGizmo
	if model_space != null and model_space.get_node_or_null("HolePreviewOverlay") == null:
		hole_preview = HolePreviewOverlay.new()
		hole_preview.name = "HolePreviewOverlay"
		model_space.add_child(hole_preview)
	elif model_space != null:
		hole_preview = model_space.get_node("HolePreviewOverlay") as HolePreviewOverlay
	if get_node_or_null("MarkingMenu") == null:
		marking_menu = MarkingMenu.new()
		marking_menu.name = "MarkingMenu"
		add_child(marking_menu)
		marking_menu.verb_picked.connect(_on_marking_verb)
		marking_menu.pick_chosen.connect(_on_marking_pick)
	else:
		marking_menu = get_node("MarkingMenu") as MarkingMenu


func set_hole_markers(points: PackedVector3Array, radius_mm: float) -> void:
	if hole_preview == null:
		return
	hole_preview.set_radius(maxf(0.5, radius_mm * 0.5))
	hole_preview.set_points(points)


func clear_hole_markers() -> void:
	if hole_preview != null:
		hole_preview.clear()


func _ctx_hole() -> void:
	if ops_panel != null:
		ops_panel._prompt_hole()
		return
	status.emit("Hole: select a body")


func _ctx_clash() -> void:
	if view == null or view.selected_bodies.size() < 2:
		status.emit("Clash: select two bodies")
		return
	var v: float = view.doc.interference_volume(view.selected_bodies[0], view.selected_bodies[1])
	if v < 0.0:
		status.emit("Clash: not solids")
		return
	status.emit("Interference %.1f mm³" % v)


func _ctx_triball() -> void:
	if view == null or view.selected_body == "" or triball == null:
		status.emit("TriBall: select a body")
		return
	if triball.active:
		# Second click commits the current angle as a circular pattern.
		var n := triball._copies
		var ang := triball.current_angle()
		if absf(ang) < 1e-4:
			ang = TAU
		_on_triball_copy(n, ang)
		triball.cancel()
		return
	var bb: Dictionary = view.doc.measure_bbox(view.selected_body)
	var mn: Vector3 = bb.get("min", Vector3.ZERO)
	var mx: Vector3 = bb.get("max", Vector3.ONE)
	var mid := (mn + mx) * 0.5
	triball.begin(mid, Vector3.UP, 6)
	status.emit("TriBall — drag the ring, then click TriBall again to commit")


func _plane_hit(origin: Vector3, direction: Vector3, point: Vector3, normal: Vector3) -> Vector3:
	var n := normal.normalized() if normal.length_squared() > 1e-12 else Vector3.UP
	var d := direction.normalized() if direction.length_squared() > 1e-12 else Vector3(0, 0, -1)
	var denom := d.dot(n)
	if absf(denom) < 1e-9:
		return point
	var t := (point - origin).dot(n) / denom
	return origin + d * t


## A rib follows a sketch profile, so it needs one: the most recent sketch on
## the timeline, which is the sketch the user just drew and left.
func _ctx_rib() -> void:
	if view == null or view.selected_body == "":
		status.emit("Rib: select a body")
		return
	var info: Dictionary = view.feature_info(view.selected_body)
	var target := str(info.get("id", ""))
	if target == "":
		status.emit("Rib: body is not on the timeline")
		return
	var sketch := ""
	for f in view.doc.graph_features():
		if str(f.get("type", "")) == "sketch":
			sketch = str(f.get("id", ""))
	if sketch == "":
		status.emit("Rib: draw an open profile with Sketch first")
		return
	var hid := view.doc.graph_add_rib(target, sketch, 2.0, 8.0)
	status.emit("Rib along the sketch" if hid != "" else "Rib failed")
	view._after_mutation()


func _ctx_in_context() -> void:
	if view == null or view.selected_body == "":
		status.emit("In-context: select the neighbor body")
		return
	var ctx: String = view.doc.capture_context(view.selected_body, "Neighbor")
	if ctx == "":
		status.emit("In-context: capture failed")
		return
	var fid: String = view.doc.graph_add_in_context(ctx, 20.0, 20.0)
	status.emit("In-context pad from the neighbor" if fid != "" else "In-context pad failed")
	view._after_mutation()


func _ctx_convert_sheet() -> void:
	if view == null or view.selected_body == "":
		status.emit("Convert sheet: select a thin solid")
		return
	var info: Dictionary = view.feature_info(view.selected_body)
	var target := str(info.get("id", ""))
	if target == "":
		status.emit("Convert sheet: body is not on the timeline")
		return
	var fid: String = view.doc.graph_add_convert_sheet(target)
	status.emit("Converted to sheet metal" if fid != "" else "Convert sheet failed — not thin enough")
	view._after_mutation()


func _ctx_weld() -> void:
	if view == null or view.selected_edge == "":
		status.emit("Weld: select an edge")
		return
	var id: String = view.doc.add_weld(view.selected_edge, "fillet", 3.0)
	status.emit("Weld symbol on the sheet" if id != "" else "Weld failed")
	view._after_mutation()


func _on_triball_copy(count: int, angle_rad: float) -> void:
	if view == null or view.selected_body == "" or count < 2:
		return
	var info: Dictionary = view.feature_info(view.selected_body)
	var target := str(info.get("id", ""))
	if target == "":
		return
	var bb: Dictionary = view.doc.measure_bbox(view.selected_body)
	var mn: Vector3 = bb.get("min", Vector3.ZERO)
	var mx: Vector3 = bb.get("max", Vector3.ONE)
	var mid := (mn + mx) * 0.5
	var total := angle_rad if absf(angle_rad) > 1e-3 else TAU
	if view.doc.has_method("circular_pattern"):
		view.doc.circular_pattern(view.selected_body, mid, Vector3.UP, count, total)
	status.emit("TriBall copied %d" % count)
	view._after_mutation()


func _on_marking_verb(verb: String) -> void:
	match verb:
		"Fillet":
			_ctx_fillet()
		"Hole":
			_ctx_hole()
		"Clash":
			_ctx_clash()
		"TriBall":
			_ctx_triball()
		"Rib":
			_ctx_rib()
		"In-context pad":
			_ctx_in_context()
		"Convert sheet":
			_ctx_convert_sheet()
		"Weld":
			_ctx_weld()
		"Look at":
			_ctx_look_at()
		"Print check":
			_ctx_print_check()
		_:
			status.emit(verb)


func _on_marking_pick(entity_id: String) -> void:
	if view == null or entity_id == "":
		return
	view.select_entity(entity_id, "")
	status.emit("Picked " + entity_id.substr(0, 8))


func _open_marking_menu(screen_pos: Vector2) -> void:
	if marking_menu == null:
		return
	var verbs := PackedStringArray(["Fillet", "Hole", "TriBall", "Rib", "In-context pad", "Convert sheet", "Weld", "Print check", "Look at"])
	if view != null and view.selected_bodies.size() >= 2:
		verbs.append("Clash")
	var picks: Array = []
	if view != null and view.selected_face != "" and view.selected_body != "":
		picks.append({"id": view.selected_face, "label": "Face " + view.selected_face.substr(0, 8)})
		picks.append({"id": view.selected_body, "label": "Body " + view.selected_body.substr(0, 8)})
	marking_menu.show_for(screen_pos, verbs, picks)


func _mount_measure_overlay() -> void:
	# Lives on this Control (not ModelSpace) — drawn in screen space on top.
	if get_node_or_null("MeasureOverlay") != null:
		measure_overlay = get_node("MeasureOverlay") as MeasureOverlay
	else:
		measure_overlay = MeasureOverlay.new()
		measure_overlay.name = "MeasureOverlay"
		add_child(measure_overlay)
	measure_overlay.view = view
	measure_overlay.sketch_mode = sketch_mode
	measure_overlay.bind_sketch_session()
	if sketch_mode != null:
		if not sketch_mode.tool_changed.is_connected(_on_sketch_measure_tool_changed):
			sketch_mode.tool_changed.connect(_on_sketch_measure_tool_changed)
		if not sketch_mode.cancelled.is_connected(_on_sketch_measure_cancelled):
			sketch_mode.cancelled.connect(_on_sketch_measure_cancelled)
		if not sketch_mode.finished.is_connected(_on_sketch_measure_finished):
			sketch_mode.finished.connect(_on_sketch_measure_finished)
	if not measure_overlay.changed.is_connected(_on_measure_overlay_changed):
		measure_overlay.changed.connect(_on_measure_overlay_changed)
	measure_overlay.refresh_bounds()


func _on_sketch_measure_tool_changed(tool: int) -> void:
	_sync_view_cube_place_through()
	if measure_overlay == null:
		return
	var open := tool == SketchMode.Tool.SELECT
	measure_overlay.set_sketch_tool_gate(open)
	if not open:
		measure_overlay.clear_pair()


func _on_sketch_measure_cancelled() -> void:
	_sync_view_cube_place_through()
	if measure_overlay != null:
		measure_overlay.clear_all()
		measure_overlay.set_sketch_tool_gate(true)


func _on_sketch_measure_finished(_id: String) -> void:
	_sync_view_cube_place_through()
	if measure_overlay != null:
		measure_overlay.clear_all()
		measure_overlay.set_sketch_tool_gate(true)


func _on_measure_overlay_changed() -> void:
	queue_redraw()


func _model_ray(screen_pos: Vector2) -> Array:
	# Returns [origin, direction] in model (kernel Z-up) space.
	var world_origin := camera.project_ray_origin(screen_pos)
	var world_dir := camera.project_ray_normal(screen_pos)
	var inv: Transform3D = model_space.global_transform.affine_inverse()
	return [inv * world_origin, inv.basis * world_dir]


## Intersection of the screen ray with the model XY (ground) plane.
func ground_point(screen_pos: Vector2) -> Variant:
	return _horizontal_plane_point(screen_pos, 0.0)


## Intersection with a horizontal plane at model height `z`.
func _horizontal_plane_point(screen_pos: Vector2, z: float) -> Variant:
	return _plane_point(screen_pos, Vector3(0, 0, z), Vector3(0, 0, 1))


## Ray ∩ plane through `origin` with unit-ish `normal` (model space). Null if
## parallel or behind the camera.
func _plane_point(screen_pos: Vector2, origin: Vector3, normal: Vector3) -> Variant:
	var n := normal.normalized()
	if n.length_squared() < 1e-12:
		return null
	var ray := _model_ray(screen_pos)
	var o: Vector3 = ray[0]
	var dir: Vector3 = ray[1]
	var denom := dir.dot(n)
	if absf(denom) < 1e-9:
		return null
	var t := (origin - o).dot(n) / denom
	return null if t < 0 else o + dir * t


func active_plane_is_custom() -> bool:
	return _active_plane_custom


func reset_active_plane() -> void:
	_active_plane_custom = false
	active_plane_origin = Vector3.ZERO
	active_plane_normal = Vector3(0, 0, 1)
	_picking_active_plane = false
	_sync_grid_to_active_plane()
	status.emit("Active plane: ground (XY)")
	queue_redraw()


## Arm one-shot face pick (View → Set Active Plane…). Esc / RMB cancels.
func arm_pick_active_plane() -> void:
	if _place_kind != "":
		_disarm_place(false)
	_picking_sketch_host = false
	_picking_active_plane = true
	grab_focus()
	status.emit("Click a flat face to set the active plane (Esc to cancel)")


func cancel_pick_active_plane() -> void:
	if not _picking_active_plane:
		return
	_picking_active_plane = false
	status.emit("Set active plane cancelled")


## Arm one-shot pick for sketch host (face, yellow pad, or ground).
func arm_pick_sketch_host() -> void:
	if sketch_mode != null and sketch_mode.active:
		return
	if _place_kind != "":
		_disarm_place(false)
	_picking_active_plane = false
	_picking_sketch_host = true
	grab_focus()
	status.emit("Select a face or existing sketch (Esc to cancel)")


func cancel_pick_sketch_host() -> void:
	if not _picking_sketch_host:
		return
	_picking_sketch_host = false
	status.emit("Sketch pick cancelled")


## Named origin plane from the walk (`datum=Front`). A 3D pick at the
## plane's sample point hits the revolved solid / yellow pad first.
func try_named_sketch_datum(name: String) -> bool:
	if not _picking_sketch_host:
		return false
	if not OriginPlanes.is_origin_name(name):
		return false
	_picking_sketch_host = false
	sketch_host_picked.emit("datum", name, "", "")
	return true


## Feature Mirror plane pick: origin Front/Top/Right when the look is face-on.
func _try_mirror_origin_plane(ray: Array) -> bool:
	if ops_panel == null or not ops_panel.has_method("try_mirror_datum"):
		return false
	if ray.size() < 2:
		return false
	var datum := OriginPlanes.ray_hit(view, ray[0], ray[1])
	if datum == "":
		return false
	return bool(ops_panel.try_mirror_datum(datum))


func _chrome_wants_face_pick() -> bool:
	return sketch_chrome != null \
			and sketch_chrome.has_method("wants_face_pick") \
			and bool(sketch_chrome.wants_face_pick())


func _chrome_face_pick_explicit() -> bool:
	return sketch_chrome != null \
			and sketch_chrome.has_method("face_pick_explicit") \
			and bool(sketch_chrome.face_pick_explicit())


## Draw-tool clicks place geometry unless the user pressed Pick face.
func _sketch_draw_tool_beats_face_pick() -> bool:
	if _chrome_face_pick_explicit():
		return false
	if sketch_mode == null or not sketch_mode.active:
		return false
	return sketch_mode.tool != SketchMode.Tool.SELECT \
			and sketch_mode.tool != SketchMode.Tool.NONE


## True while the finish bar is waiting for the Up To Surface face.
func _up_to_face_pick_armed() -> bool:
	if not _chrome_wants_face_pick():
		_up_to_face_pick_consumed = false
		return false
	return not _up_to_face_pick_consumed


func _disarm_up_to_face_pick() -> void:
	if sketch_chrome != null and sketch_chrome.has_method("clear_up_to_face"):
		sketch_chrome.clear_up_to_face()
	_finish_up_to_face_gesture()


func _finish_up_to_face_gesture() -> void:
	# One-shot. If the chrome disarmed, the latch clears so a later
	# arm_face_pick is live. If it stayed armed, further clicks are ignored.
	_up_to_face_pick_consumed = true
	if not _chrome_wants_face_pick():
		_up_to_face_pick_consumed = false


func _commit_up_to_face_pick(screen_pos: Vector2) -> void:
	if view == null or sketch_chrome == null:
		return
	var ray := _model_ray(screen_pos)
	var origin: Vector3 = ray[0]
	var dir: Vector3 = ray[1]
	if dir.length_squared() < 1e-16:
		status.emit("Click a model face for Up To Surface")
		return
	dir = dir.normalized()
	# Walk through the sketch-host face (the plane we are drawing on) so a
	# click on a 10 mm block from the sketch view still reaches the bottom.
	# Also walk through side walls (normal ⟂ sketch normal) so a Front or
	# Right view click on the visible bottom face is not stolen by the near
	# vertical face. A miss stays armed and does not start a line.
	var sketch_n := Vector3.ZERO
	if sketch_mode != null and sketch_mode.active:
		sketch_n = sketch_mode.plane_normal()
		if sketch_n.length_squared() > 1e-12:
			sketch_n = sketch_n.normalized()
	for _i in range(8):
		var hit: Dictionary = view.pick_info(origin, dir)
		if hit.is_empty() or str(hit.get("face", "")) == "":
			break
		var face_id := str(hit["face"])
		var pt: Vector3 = hit["point"] if hit.get("point") is Vector3 else origin
		if _up_to_face_is_sketch_plane(face_id) \
				or _up_to_face_is_side_wall(face_id, str(hit.get("body", "")), sketch_n):
			origin = pt + dir * 0.05
			continue
		_apply_up_to_face_pick(face_id, str(hit.get("body", "")))
		return
	# Front / Right look along the sketch plane, so the bottom face is
	# edge-on and pick_info misses it. A ray that grazes that face still
	# counts — same id Opposite face would store.
	var grazed := _up_to_face_from_graze(ray[0], dir, sketch_n)
	if grazed != "":
		_apply_up_to_face_pick(grazed, _up_to_pick_body())
		return
	status.emit("Click a model face for Up To Surface")


func _apply_up_to_face_pick(face_id: String, body_id: String) -> void:
	if face_id == "":
		return
	view.select_entity(body_id, face_id)
	if sketch_chrome != null and sketch_chrome.has_method("set_up_to_face"):
		sketch_chrome.set_up_to_face(face_id)
	_finish_up_to_face_gesture()


func _up_to_pick_body() -> String:
	if view == null:
		return ""
	if sketch_mode != null and str(sketch_mode.target_fid) != "":
		if view.has_method("body_of_feature"):
			var from_target := str(view.body_of_feature(sketch_mode.target_fid))
			if from_target != "":
				return from_target
	if view.selected_body != "":
		return str(view.selected_body)
	if view.doc != null and view.doc.has_method("body_ids"):
		var ids: PackedStringArray = view.doc.body_ids()
		if ids.size() == 1:
			return str(ids[0])
	return ""


## Face the screen ray grazes: used when Front/Right looks along a planar face
## so the mesh pick only sees side walls. Prefers faces aligned with the
## sketch normal (top/bottom) whose plane the ray stays in.
func _up_to_face_from_graze(origin: Vector3, dir: Vector3, sketch_n: Vector3) -> String:
	if view == null or view.doc == null or not view.doc.has_method("get_face_ids"):
		return ""
	var body := _up_to_pick_body()
	if body == "" or dir.length_squared() < 1e-16:
		return ""
	dir = dir.normalized()
	var n := sketch_n
	if n.length_squared() > 1e-12:
		n = n.normalized()
	var best_id := ""
	var best_score := -INF
	for face_id_v in view.doc.get_face_ids(body):
		var face_id := str(face_id_v)
		if _up_to_face_is_sketch_plane(face_id):
			continue
		var mid: Variant = view.doc.face_midpoint(face_id)
		if not (mid is Vector3):
			continue
		var fn: Vector3 = view.face_normal(body, face_id) if view.has_method("face_normal") \
				else Vector3.ZERO
		if fn.length_squared() < 1e-12:
			continue
		fn = fn.normalized()
		var denom := fn.dot(dir)
		var hit_pt: Vector3
		var graze := 0.0
		if absf(denom) < 0.12:
			var plane_d := absf((origin - (mid as Vector3)).dot(fn))
			if plane_d > 1.5:
				continue
			var t: float = ((mid as Vector3) - origin).dot(dir)
			if t < -0.5:
				continue
			hit_pt = origin + dir * maxf(t, 0.0)
			graze = plane_d
		else:
			var t: float = ((mid as Vector3) - origin).dot(fn) / denom
			if t < 0.0:
				continue
			hit_pt = origin + dir * t
		var bb: Dictionary = view.doc.measure_bbox(face_id)
		if not bb.is_empty():
			var mn: Vector3 = bb["min"]
			var mx: Vector3 = bb["max"]
			var pad := 1.25
			if hit_pt.x < mn.x - pad or hit_pt.x > mx.x + pad \
					or hit_pt.y < mn.y - pad or hit_pt.y > mx.y + pad \
					or hit_pt.z < mn.z - pad or hit_pt.z > mx.z + pad:
				continue
		var align := absf(fn.dot(n)) if n.length_squared() > 1e-12 else 0.0
		var along := -((mid as Vector3) - (
				sketch_mode.plane_origin if sketch_mode != null else origin)).dot(
				n if n.length_squared() > 1e-12 else fn)
		var score := align * 1000.0 + along - graze
		if score > best_score:
			best_score = score
			best_id = face_id
	return best_id


func _up_to_face_is_side_wall(face_id: String, body_id: String, sketch_n: Vector3) -> bool:
	if face_id == "" or sketch_n.length_squared() < 1e-12 or view == null:
		return false
	if not view.has_method("face_normal"):
		return false
	var fn: Vector3 = view.face_normal(body_id, face_id)
	if fn.length_squared() < 1e-12:
		return false
	return absf(fn.normalized().dot(sketch_n)) < 0.35


func _up_to_face_is_sketch_plane(face_id: String) -> bool:
	if face_id == "":
		return false
	# The face the sketch sits on is often still selected. Up To Surface must
	# not store that host; keep walking the ray to the far face.
	if view != null and view.selected_face != "" and face_id == view.selected_face:
		return true
	if sketch_mode == null or not sketch_mode.active or view == null or view.doc == null:
		return false
	var mid: Variant = view.doc.face_midpoint(face_id)
	if not (mid is Vector3):
		return false
	var n: Vector3 = sketch_mode.plane_normal()
	if n.length_squared() < 1e-12:
		return false
	n = n.normalized()
	return absf(((mid as Vector3) - sketch_mode.plane_origin).dot(n)) <= 0.75


## Same shape as the active-plane one-shot: left click commits, right click
## or Esc cancels, and the gesture runs during an active sketch.
## Middle-button drag and Alt+left orbit leave the pick armed.
## Returns true when this event was consumed.
func _input_up_to_face_pick(event: InputEvent) -> bool:
	if event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
			and _up_to_face_swallow_release:
		_up_to_face_swallow_release = false
		get_viewport().set_input_as_handled()
		return true
	# The one-shot belongs to the sketch. After cancel or save, Esc is part
	# mode even if the finish bar forgot to disarm.
	if sketch_mode == null or not sketch_mode.active:
		return false
	if not _up_to_face_pick_armed():
		return false
	# Selecting Up To Surface shows the face row. It must not eat Circle /
	# Line / Jaw clicks. Only an explicit Pick face arms that one-shot.
	if _sketch_draw_tool_beats_face_pick():
		return false
	if event is InputEventMouse:
		var mouse_pos := (event as InputEventMouse).position
		if _over_chrome(mouse_pos) or not _viewport_owns_pointer(mouse_pos):
			return false
	if _is_orbit_event(event):
		# Camera owns middle-drag and Alt+left. Do not cancel, consume, or
		# latch `_up_to_face_pick_consumed`.
		return false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			get_viewport().set_input_as_handled()
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_up_to_face_swallow_release = true
			_commit_up_to_face_pick(mb.position)
			get_viewport().set_input_as_handled()
			return true
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_up_to_face_swallow_release = true
			_disarm_up_to_face_pick()
			status.emit("Up To Surface face pick cancelled")
			get_viewport().set_input_as_handled()
			return true
		return false
	if SxUi.press_accepted(event):
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			_disarm_up_to_face_pick()
			status.emit("Up To Surface face pick cancelled")
			get_viewport().set_input_as_handled()
			return true
	return false


## Sketch exit: the finish-bar face pick does not outlive the session.
func drop_up_to_face_pick() -> void:
	_up_to_face_pick_consumed = false
	_up_to_face_swallow_release = false
	if sketch_chrome != null and sketch_chrome.has_method("disarm_face_pick"):
		sketch_chrome.disarm_face_pick()


func _is_orbit_event(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.alt_pressed:
			return true
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
			return true
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and mm.alt_pressed:
			return true
	return false


## One Esc outside a sketch: release a focused LineEdit / SpinBox (HUD W/H/D),
## drop TriBall when the gizmo is active or visible, and clear the selection.
## Clearing the selection is what hides the rotate rings and the lift grip.
## Returns true when at least one of those did something. Sketch Esc does not
## call this.
func cancel_stack() -> bool:
	# Menu-closing Esc is the same frame as popup_hide. A later Esc (walk 1
	# N17, ~1 s after HudView hide) must still clear the selection. Do not
	# treat a leftover watched Window as "this key closed a menu".
	var main_esc := _find_main()
	if main_esc != null and main_esc.has_method("_esc_just_closed_menu") \
			and bool(main_esc._esc_just_closed_menu()):
		return true
	var acted := false
	var vp := get_viewport()
	var main_pp := _find_main()
	if _shell_chrome != null and _shell_chrome.cancel():
		status.emit("Shell cancelled")
		return true
	if main_pp != null and main_pp.has_method("cancel_property_panel") and main_pp.cancel_property_panel():
		if vp != null and _should_release_cancel_focus(vp.gui_get_focus_owner()):
			vp.gui_get_focus_owner().release_focus()
		status.emit("Edits cancelled")
		return true
	if ops_panel != null and ops_panel.cancel_pending_pick():
		clear_hole_markers()
		if vp != null and _should_release_cancel_focus(vp.gui_get_focus_owner()):
			vp.gui_get_focus_owner().release_focus()
		return true
	if main_pp != null:
		var sb = main_pp.get("sweep_boss")
		if sb != null and sb.has_method("cancel") and bool(sb.cancel()):
			return true
	if _place_kind != "":
		_disarm_place(true)
		return true
	if _cancel_modifying_drag():
		return true
	if vp != null:
		var focus := vp.gui_get_focus_owner()
		if _should_release_cancel_focus(focus):
			focus.release_focus()
			acted = true
	if triball != null and (triball.active or triball.visible):
		triball.cancel()
		status.emit("TriBall cancelled")
		acted = true
	var had_sel := view != null and (view.selected_body != "" \
			or view.selection_size() > 0 or view.selected_instance != "")
	if had_sel:
		view.clear_selection()
		var main_n := _find_main()
		if main_n != null and main_n.has_method("_update_panel_visibility"):
			main_n._update_panel_visibility()
		status.emit("Selection cleared")
		acted = true
	return acted


## Esc during a live / pending body translate restores the pre-drag pose and
## does not commit. A later click can still select the face.
func _cancel_modifying_drag() -> bool:
	if _drag_mode != DragMode.MOVE_BODY and _drag_mode != DragMode.MOVE_INSTANCE \
			and not _pending_body_move and not _pending_instance_move:
		return false
	if _drag_mode == DragMode.MOVE_BODY and view != null:
		var node := view.body_node(view.selected_body)
		if node != null:
			node.transform = _move_start_node_xform
	if _drag_mode == DragMode.MOVE_INSTANCE and view != null:
		var inode := view.instance_node(_drag_instance_id)
		if inode != null:
			inode.transform = _instance_start_xform
	_drag_mode = DragMode.NONE
	_pending_body_move = false
	_pending_instance_move = false
	_pending_move_z_lock = false
	_pressed = false
	_press_travel = 0.0
	_move_axis_lock = -1
	_drag_accum = Vector3.ZERO
	_drag_instance_id = ""
	_move_snap_active = {}
	_move_snap_hover_body = ""
	_move_start_bb = {}
	_hide_snap_bar_unless_placing()
	if transform_hud != null:
		transform_hud.hide_move_delta()
	status.emit("Move cancelled")
	queue_redraw()
	return true


## True when LMB travel is enough to start a body/instance translate.
func _body_move_gesture_ready(pos: Vector2) -> bool:
	return pos.distance_to(_press_pos) >= BODY_MOVE_SLOP


## True when this LMB release is a click (still, or a sub-dead-zone wiggle).
func _body_click_release() -> bool:
	return _press_travel < BODY_MOVE_SLOP


## True when Esc should drop focus from a LineEdit, a SpinBox, or a control
## sitting inside a SpinBox (the TransformHud W/H/D editors).
func _should_release_cancel_focus(focus: Control) -> bool:
	if focus == null or not focus.has_focus():
		return false
	if focus is LineEdit or focus is TextEdit or focus is CodeEdit or focus is SpinBox:
		return true
	var p: Node = focus
	while p != null:
		if p is SpinBox:
			return true
		p = p.get_parent()
	return false


## Distance along the (unit) ray to a solid hit; INF when the ray missed.
func _solid_hit_t(ray: Array, hit: Dictionary) -> float:
	if hit.is_empty() or not (hit.get("point") is Vector3):
		return INF
	var d: Vector3 = (ray[1] as Vector3).normalized()
	return ((hit["point"] as Vector3) - (ray[0] as Vector3)).dot(d)


func _commit_pick_sketch_host(screen_pos: Vector2) -> void:
	var ray := _model_ray(screen_pos)
	var hit: Dictionary = view.pick_info(ray[0], ray[1])
	if view.sketch_pads != null:
		var pad_fid: String = view.sketch_pads.pick_pad_visible(
				ray[0], ray[1], _solid_hit_t(ray, hit))
		if pad_fid != "":
			_picking_sketch_host = false
			sketch_host_picked.emit("pad", "", "", pad_fid)
			return
	if not hit.is_empty() and str(hit.get("face", "")) != "":
		var face_id := str(hit["face"])
		var body_id := str(hit.get("body", ""))
		view.select_entity(body_id, face_id)
		_picking_sketch_host = false
		sketch_host_picked.emit("face", face_id, body_id, "")
		return
	var datum_name := OriginPlanes.ray_hit(view, ray[0], ray[1])
	if datum_name != "":
		_picking_sketch_host = false
		sketch_host_picked.emit("datum", datum_name, "", "")
		return
	# Empty ground → XY sketch.
	if hit.is_empty() and ground_point(screen_pos) != null:
		_picking_sketch_host = false
		sketch_host_picked.emit("ground", "", "", "")
		return
	status.emit("Click a face, yellow sketch pad, or empty ground")


func _commit_pick_active_plane(screen_pos: Vector2) -> void:
	var ray := _model_ray(screen_pos)
	var hit: Dictionary = view.pick_info(ray[0], ray[1])
	if not hit.is_empty() and str(hit.get("face", "")) != "":
		var face_id := str(hit["face"])
		var body_id := str(hit.get("body", ""))
		view.select_entity(body_id, face_id)
		_set_active_plane_from_face(face_id, body_id)
		return
	# Empty ground click → back to world XY.
	if hit.is_empty() and ground_point(screen_pos) != null:
		reset_active_plane()
		return
	status.emit("Click a flat face (or empty ground) to set the active plane")


## Set the move plane from the current face selection (axis-aligned flat faces).
func set_active_plane_from_selection() -> bool:
	if view == null or view.selected_face == "" or view.selected_body == "":
		status.emit("Select a flat face first")
		return false
	return _set_active_plane_from_face(view.selected_face, view.selected_body)


func _set_active_plane_from_face(face_id: String, body_id: String) -> bool:
	var plane: Dictionary = SketchMode.derive_face_plane(
		view.doc, face_id, body_id, view.face_normal(body_id, face_id))
	if not bool(plane.get("ok", false)):
		status.emit(str(plane.get("message", "Face is not a flat axis-aligned plane")))
		return false
	_active_plane_custom = true
	active_plane_origin = plane["origin"]
	active_plane_normal = (plane["normal"] as Vector3).normalized()
	_picking_active_plane = false
	_sync_grid_to_active_plane()
	status.emit("Active plane set — " + str(plane.get("message", "")))
	queue_redraw()
	return true


func _active_plane_n() -> Vector3:
	var n := active_plane_normal.normalized()
	return n if n.length_squared() > 1e-12 else Vector3(0, 0, 1)


## Keep the white WorldGizmos grid on the active move plane.
func _sync_grid_to_active_plane() -> void:
	if world_gizmos == null:
		return
	world_gizmos.set_active_plane(active_plane_origin, _active_plane_n())


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("sx_primitive")


func _drop_data(at: Vector2, data: Variant) -> void:
	var target := _place_target(at)
	var kind: String = str(data["sx_primitive"])
	view.insert_primitive(kind, target["point"], DocumentView.default_primitive_size(kind),
			_place_sit_normal(), _active_plane_x())
	_ignore_select_release = true
	if target.get("stacked", false):
		status.emit("Stacked " + kind + " — Alt-drag or two-finger drag to orbit")
	else:
		status.emit("Inserted " + kind + " — Alt-drag or two-finger drag to orbit")
	if target.get("need_frame", false):
		camera.frame_contents()
	_refresh_transform_hud()


## Arm click-to-place for `kind` (palette button click). Does not insert yet.
func insert_at_center(kind: String) -> void:
	_arm_place(kind)


func _screen_center() -> Vector2:
	if size.x > 1.0 and size.y > 1.0:
		return size * 0.5
	return get_viewport().get_visible_rect().size * 0.5


## Offset from floor point to centered ghost along the place sit normal.
func _ghost_sit_offset(kind: String) -> Vector3:
	return _place_sit_normal() * _place_half_height(kind)


## Basis mapping model Z-up local (+X,+Y,+Z) onto the active place frame.
func _place_basis() -> Basis:
	var n := _place_sit_normal()
	var x := _active_plane_x()
	x = (x - n * x.dot(n)).normalized()
	if x.length_squared() < 1e-12:
		x = Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3(0, 0, -1)
		x = (x - n * x.dot(n)).normalized()
	var y := n.cross(x).normalized()
	return Basis(x, y, n)


## Mesh-local basis so Godot primitives (cylinder Y-up) become model Z-up.
func _ghost_mesh_basis(kind: String) -> Basis:
	if kind == "cylinder" or kind == "cone":
		# Rx(90°): mesh +Y (height) → model +Z.
		return Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	return Basis.IDENTITY


## Resolve place floor: body hit → sit there; else ray ∩ active plane.
func _place_target(screen_pos: Vector2) -> Dictionary:
	var ray := _model_ray(screen_pos)
	var hit: Dictionary = view.pick_info(ray[0], ray[1])
	if not hit.is_empty() and hit.has("point"):
		var pt: Vector3 = hit["point"]
		# Ground-plane stacking: soft-snap to the hit body's top face.
		if not _active_plane_custom:
			var body: String = str(hit.get("body", ""))
			if body != "":
				var bb: Dictionary = view.doc.measure_bbox(body)
				if not bb.is_empty():
					var mx: Vector3 = bb["max"]
					if pt.z >= float(mx.z) - 2.0:
						pt = Vector3(pt.x, pt.y, float(mx.z))
		pt = _snap_on_active_plane(pt)
		return {"point": pt, "stacked": true, "need_frame": false}
	var gp = _plane_point(screen_pos, active_plane_origin, _active_plane_n())
	if gp == null:
		return {"point": active_plane_origin, "stacked": false, "need_frame": true}
	return {"point": _snap_on_active_plane(gp), "stacked": false, "need_frame": false}


func _arm_place(kind: String) -> void:
	_free_ghost()
	view.clear_selection()
	view.clear_hover()
	_place_kind = kind
	place_size = DocumentView.default_primitive_size(kind)
	grab_focus()
	_show_snap_bar()
	var plane_hint := "active plane" if _active_plane_custom else "ground"
	status.emit("Click %s or a face to place %s (Esc to cancel)" % [plane_hint, kind])
	_place_ghost = _make_ghost(kind)
	model_space.add_child(_place_ghost)
	_update_ghost(_screen_center())
	_refresh_transform_hud()
	if world_gizmos != null:
		world_gizmos.set_grid_visible(true)
	place_changed.emit(true)


func _make_ghost(kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = GHOST_NAME
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_apply_ghost_mesh(mi, kind, place_size)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.45, 0.7, 1.0, 0.4)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	return mi


func _apply_ghost_mesh(mi: MeshInstance3D, kind: String, s: Vector3) -> void:
	# Mesh stays unrotated; `_ghost_world_xform` applies mesh→Z-up→active plane.
	mi.transform = Transform3D.IDENTITY
	var mesh: Mesh
	match kind:
		"box":
			var bm := BoxMesh.new()
			bm.size = Vector3(s.x, s.y, s.z)
			mesh = bm
		"cylinder", "cone":
			var cm := CylinderMesh.new()
			cm.top_radius = s.y * 0.5 if kind == "cone" else s.x * 0.5
			cm.bottom_radius = s.x * 0.5
			cm.height = s.z
			mesh = cm
		"sphere":
			var sm := SphereMesh.new()
			sm.radius = s.x * 0.5
			sm.height = s.x
			mesh = sm
		"torus":
			var tm := SphereMesh.new()
			tm.radius = s.y * 0.5
			tm.height = s.y
			mesh = tm
		_:
			var fallback := BoxMesh.new()
			fallback.size = s
			mesh = fallback
	mi.mesh = mesh


func _ghost_world_xform(kind: String, floor_pt: Vector3) -> Transform3D:
	var basis := _place_basis() * _ghost_mesh_basis(kind)
	return Transform3D(basis, floor_pt + _ghost_sit_offset(kind))


func _update_ghost(screen_pos: Vector2) -> void:
	if _place_ghost == null:
		return
	var target := _place_target(screen_pos)
	var floor_pt: Vector3 = target["point"]
	_place_ghost.visible = true
	_place_ghost.transform = _ghost_world_xform(_place_kind, floor_pt)
	# Don't clobber typed values while a HUD SpinBox has focus.
	if transform_hud != null and not _hud_editing():
		transform_hud.show_dims(floor_pt, place_size, true)
	_update_transport_measure(screen_pos)


## Eight corners of an AABB in model space.
func _aabb_corners(mn: Vector3, mx: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for x in [mn.x, mx.x]:
		for y in [mn.y, mx.y]:
			for z in [mn.z, mx.z]:
				out.append(Vector3(x, y, z))
	return out


## Eight corners of the place ghost AABB in model space (active-plane frame).
func _ghost_corners() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _place_ghost == null:
		return out
	var center: Vector3 = _place_ghost.position
	var half := place_size * 0.5
	var B := _place_basis()
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				out.append(center + B * Vector3(sx * half.x, sy * half.y, sz * half.z))
	return out


## Subject being placed or moved — corners used as the measure B end.
func _transport_subject_corners() -> Array[Vector3]:
	if _place_kind != "" and _place_ghost != null:
		return _ghost_corners()
	if _drag_mode == DragMode.MOVE_BODY and not _move_start_bb.is_empty():
		var mn: Vector3 = _move_start_bb["min"] + _drag_accum
		var mx: Vector3 = _move_start_bb["max"] + _drag_accum
		return _aabb_corners(mn, mx)
	# Idle selection (about to move): current bbox corners.
	if view != null and view.selected_body != "" and view.selection_size() >= 1 \
			and _drag_mode == DragMode.NONE and _place_kind == "":
		var bb := view.selection_bbox()
		if not bb.is_empty():
			return _aabb_corners(bb["min"], bb["max"])
	return []


## Bodies the measure X must not plant on (the thing being moved / selected).
func _transport_skip_bodies() -> Dictionary:
	var skip := {}
	if view == null:
		return skip
	if _drag_mode == DragMode.MOVE_BODY and view.selected_body != "":
		skip[view.selected_body] = true
	elif _place_kind == "" and view.selected_body != "":
		for b in view.selected_bodies:
			skip[str(b)] = true
		if view.selected_body != "":
			skip[view.selected_body] = true
	return skip


## Pick a solid under the cursor, skipping `skip` body ids (and hidden).
func _pick_measure_target(screen_pos: Vector2, skip: Dictionary) -> Dictionary:
	if view == null:
		return {}
	var ray := _model_ray(screen_pos)
	var o: Vector3 = ray[0]
	var d: Vector3 = ray[1]
	if d.length_squared() < 1e-12:
		return {}
	d = d.normalized()
	for _i in range(32):
		var hit: Dictionary = view.doc.pick(o, d)
		if hit.is_empty():
			return {}
		var body := str(hit.get("body", ""))
		if body != "" and not skip.has(body) and not view.hidden_bodies.has(body):
			return hit
		var pt: Vector3 = hit.get("point", o)
		o = pt + d * 0.05
	return {}


func _closest_corner_of(corners: Array[Vector3], from: Vector3) -> Variant:
	var best: Variant = null
	var best_d := INF
	for c in corners:
		var d := from.distance_squared_to(c)
		if d < best_d:
			best_d = d
			best = c
	return best


## True when `hit` is within MEASURE_RELOCATE_PX of `snap` on screen — the
## measure X relocates; otherwise dim the perpendicular foot.
func _near_measure_snap(hit: Vector3, snap: Vector3) -> bool:
	return _screen_delta_px(hit, snap) <= MEASURE_RELOCATE_PX


## Place / move / selected-body transport measure: approach another solid to
## dim the perpendicular foot from X (appears first); only when the cursor is
## within MEASURE_RELOCATE_PX of a snap (corner / mid / surface mid) does the
## X relocate onto that body.
func _update_transport_measure(screen_pos: Vector2 = Vector2.INF) -> void:
	if measure_overlay == null or view == null:
		return
	var pos := screen_pos
	if not pos.is_finite():
		pos = get_local_mouse_position()
	var skip := _transport_skip_bodies()
	var hit := _pick_measure_target(pos, skip)
	if not hit.is_empty():
		var body := str(hit.get("body", ""))
		var hit_pt: Vector3 = hit.get("point", Vector3.ZERO)
		var snap := view.closest_measure_snap(body, hit_pt)
		var near_snap := _near_measure_snap(hit_pt, snap)
		if near_snap or not measure_overlay.has_anchor():
			measure_overlay.relocate_anchor(body, snap)
			view.set_hover(body, str(hit.get("face", "")), str(hit.get("edge", "")))
			if _place_kind != "":
				status.emit("Measure X on target — move ghost to compare · click places")
			elif _drag_mode == DragMode.MOVE_BODY:
				status.emit("Measure X on target — drag to compare · release commits move")
			else:
				status.emit("Measure X on target — drag body to compare")
			return
		# X stays; dim to the perpendicular foot on the near body (earlier cue).
		view.set_hover(body, str(hit.get("face", "")), str(hit.get("edge", "")))
		var foot := view.closest_surface_point(
				body, measure_overlay.anchor_point as Vector3)
		measure_overlay.set_live_target(foot)
		status.emit("Measure — perpendicular to near body · approach snap to move X")
		return
	view.clear_hover()
	# Idle part mode: leaving the hovered body drops the ✕. Place and an
	# in-progress move still compare against the pinned mark.
	var live_measure := _place_kind != "" or _drag_mode == DragMode.MOVE_BODY \
			or _drag_mode == DragMode.MOVE_INSTANCE
	if not live_measure:
		if measure_overlay.has_anchor():
			measure_overlay.clear_pair()
		return
	if not measure_overlay.has_anchor():
		return
	var corners := _transport_subject_corners()
	if corners.is_empty():
		measure_overlay.clear_live_target()
		return
	# Live place/move ghost: dim to nearest subject corner (kernel shape lags).
	# Idle selection: prefer the true perpendicular foot onto the subject.
	var live_pose := _place_kind != "" or _drag_mode == DragMode.MOVE_BODY
	if not live_pose:
		var subj := _transport_subject_body()
		if subj != "":
			var foot2 := view.closest_surface_point(
					subj, measure_overlay.anchor_point as Vector3)
			measure_overlay.set_live_target(foot2)
			return
	var corner = _closest_corner_of(corners, measure_overlay.anchor_point as Vector3)
	if corner == null:
		measure_overlay.clear_live_target()
		return
	measure_overlay.set_live_target(corner as Vector3)


## Body id for the place ghost / move / selection subject, or "".
func _transport_subject_body() -> String:
	if _place_kind != "":
		return ""
	if view == null:
		return ""
	return view.selected_body


## @deprecated name kept for call sites — forwards to transport measure.
func _update_place_measure(screen_pos: Vector2 = Vector2.INF) -> void:
	_update_transport_measure(screen_pos)


func _closest_ghost_corner(from: Vector3) -> Variant:
	return _closest_corner_of(_ghost_corners(), from)


func _hud_editing() -> bool:
	if transform_hud == null:
		return false
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null:
		return false
	if transform_hud.is_ancestor_of(focused):
		return true
	var mp: Control = transform_hud.move_delta_panel()
	return mp != null and (mp == focused or mp.is_ancestor_of(focused))


func _free_ghost() -> void:
	if _place_ghost != null and is_instance_valid(_place_ghost):
		_place_ghost.queue_free()
	_place_ghost = null


func _disarm_place(emit_cancel: bool) -> void:
	_free_ghost()
	_place_kind = ""
	if measure_overlay != null:
		measure_overlay.clear_live_target()
	if emit_cancel:
		status.emit("Placement cancelled")
	_refresh_transform_hud()
	if world_gizmos != null and (sketch_mode == null or not sketch_mode.active):
		world_gizmos.set_grid_visible(false)
	place_changed.emit(false)


func _commit_place(screen_pos: Vector2) -> void:
	var kind := _place_kind
	var target := _place_target(screen_pos)
	_free_ghost()
	_place_kind = ""
	if measure_overlay != null:
		measure_overlay.clear_live_target()
	_ignore_select_release = true
	view.insert_primitive(kind, target["point"], place_size,
			_place_sit_normal(), _active_plane_x())
	if target.get("stacked", false):
		status.emit("Stacked %s on face — drag empty space or Alt-drag to orbit" % kind)
	else:
		status.emit("Inserted %s — drag empty space or Alt-drag to orbit" % kind)
	if target.get("need_frame", false):
		camera.frame_contents()
	_refresh_transform_hud()
	place_changed.emit(false)

func _gui_input(event: InputEvent) -> void:
	# Prefer `_input` for model pointers (works when this Control is not the
	# hovered target). Keep `_gui_input` as a fallback for headless tests and
	# for sketch which historically used Control-local events.
	# Length keys during a rubber-band must beat camera nav here too: a canvas
	# click focuses this Control, so Godot delivers the next keys to _gui_input.
	# Unfocused Distance 7.5 (no preview) uses the same gate.
	_note_numeric_press_target(event)
	if SxUi.swallow_rejected_echo(event):
		accept_event()
		return
	if SxUi.press_accepted(event):
		var early_key := event as InputEventKey
		if _consume_numeric_select_all(early_key):
			accept_event()
			return
		if _route_prefocus_numeric_key(early_key):
			accept_event()
			return
		_promote_visible_numeric_line()
	if _try_route_length_key(event):
		accept_event()
		return
	if event is InputEventKey and (_text_field_has_focus() or _sketch_keys_blocked()):
		return
	var allow_scroll := _camera_may_scroll(event)
	if camera != null and camera.is_nav_event(event, allow_scroll):
		if camera.handle_input(event, allow_scroll):
			accept_event()
		return
	# Place is owned entirely by `_input` — do not swallow `_gui_input` here.
	if _place_kind != "" or _picking_active_plane:
		return
	# Up To Surface pick before sketch clicks, same order as `_input`.
	if _input_up_to_face_pick(event):
		accept_event()
		return
	if sketch_mode != null and sketch_mode.active:
		# Dim / distance already own the key; do not re-seed a single digit.
		if event is InputEventKey and _sketch_keys_blocked():
			return
		# `_gui_input` position is local. A chip that `_input` already treated
		# as chrome must not fall through here and become a line point.
		if event is InputEventMouse:
			var gp := _pointer_viewport_pos(event as InputEventMouse)
			if _over_chrome(gp) or not _viewport_owns_pointer(gp):
				accept_event()
				return
		_sketch_input(event)
		return
	# StatusBar is IGNORE so sketch places through it (K2). `_input` drops
	# that press without marking handled, then this fallback would fillet
	# the solid behind the bar (replan15 C2). Treat off-model chrome as
	# a miss here too — but an in-progress empty-orbit / box-select must
	# keep moving when the cursor crosses the bar (visibility crossing).
	if event is InputEventMouse and not _pressed:
		var part_at := _pointer_viewport_pos(event as InputEventMouse)
		if _over_chrome(part_at) or not _viewport_owns_pointer(part_at):
			return
	if _handle_model_pointer(event):
		accept_event()


## True when the sketch FinishBar (Thin feature, End condition, …) owns focus.
## SketchContextChrome also parents Offset / chips — matching that ancestor
## swallowed Esc so Offset stayed armed (rung03) and Delete so InferHint
## stayed up (replan20 glyphs).
func _sketch_finish_bar_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus: Control = vp.gui_get_focus_owner()
	var p: Node = focus
	while p != null:
		if str(p.name) == "FinishBar":
			return true
		p = p.get_parent()
	return false


## ThinFeature / End-condition chips: Delete must not wipe the sketch.
## A leftover Dim/Distance LineEdit in that bar still lets Delete remove a
## selected entity. Offset is not under FinishBar.
func _finish_bar_swallows_edit_keys() -> bool:
	if not _sketch_finish_bar_focused():
		return false
	var vp := get_viewport()
	var focus: Control = vp.gui_get_focus_owner() if vp != null else null
	if focus is LineEdit or focus is TextEdit or focus is SpinBox:
		return false
	return true


## True when a LineEdit / TextEdit / SpinBox editor has focus — sketch hotkeys
## must not steal keystrokes from extrude distance / dimension fields.
func _sketch_keys_blocked() -> bool:
	if _dim_edit_owns_keys():
		return true
	var vp := get_viewport()
	if vp == null:
		return false
	var focus: Control = vp.gui_get_focus_owner()
	if focus == null:
		return false
	if focus is LineEdit:
		# Armed / just-opened numeric fields keep focus without a typed
		# character. S, redo, and view keys still belong to the viewport.
		if _line_is_tracked_numeric(focus as LineEdit) \
				and not SxUi.mid_entry(focus as LineEdit):
			return false
		return true
	if focus is TextEdit:
		return true
	# SpinBox focuses its internal LineEdit; also treat the SpinBox itself.
	var p: Node = focus
	while p != null:
		if p is SpinBox:
			return true
		p = p.get_parent()
	return false


## Redo / undo stay with the sketch unless the focused line already has a
## typed character. An armed or just-opened field must not swallow Ctrl+Shift+Z.
func _shortcut_blocked_by_numeric_edit(ke: InputEventKey = null) -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus: Control = vp.gui_get_focus_owner()
	if focus == null:
		return false
	if focus is LineEdit:
		var line := focus as LineEdit
		if _line_is_tracked_numeric(line):
			if SxUi.mid_entry(line):
				return true
			return ke != null and ke.keycode == KEY_Z and not ke.shift_pressed
		return true
	if focus is TextEdit or focus is CodeEdit:
		return true
	return false


func note_distance_focus_released() -> void:
	_distance_length_typed = ""


func note_dim_focus_released() -> void:
	_preview_length_typed = ""


## Circle focuses the radius blank on arm. Until the user clicks or types in
## that blank, L/D/T/C/S (and the other tool keys) still switch tools.
func _release_tool_claimed_dim_for_hotkey(ke: InputEventKey) -> bool:
	if not SxUi.press_accepted(ke) or ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed:
		return false
	match ke.keycode:
		KEY_S, KEY_L, KEY_R, KEY_C, KEY_A, KEY_T, KEY_D, KEY_E:
			pass
		_:
			return false
	if sketch_chrome == null or not sketch_chrome.has_method("tool_claimed_dim_focus"):
		return false
	if not sketch_chrome.tool_claimed_dim_focus():
		return false
	sketch_chrome.release_dim_focus()
	return true


## Cached SketchTools rail; clicks there must never be stolen as sketch canvas.
var _cached_sketch_tools: Control

func _sketch_tools_control() -> Control:
	if _cached_sketch_tools != null and is_instance_valid(_cached_sketch_tools):
		return _cached_sketch_tools
	var n := get_parent()
	if n != null:
		_cached_sketch_tools = n.find_child("SketchTools", true, false) as Control
	return _cached_sketch_tools


## True when the pointer is over the left sketch rail (any scroll offset).
func _over_sketch_rail(global_mouse: Vector2) -> bool:
	var rail := _sketch_tools_control()
	if rail == null or not rail.visible or not rail.is_visible_in_tree():
		return false
	return rail.get_global_rect().has_point(global_mouse)


## Front-most sketch-rail button under `pos`, or null. Used so a press on
## Select switches tools even when the length field owns the keyboard.
func _sketch_rail_button_at(pos: Vector2) -> Button:
	var rail := _sketch_tools_control()
	if rail == null or not rail.visible or not rail.is_visible_in_tree():
		return null
	if not rail.get_global_rect().grow(1.0).has_point(pos):
		return null
	return _front_rail_button(rail, pos)


func _front_rail_button(node: Node, pos: Vector2) -> Button:
	if node == null or not is_instance_valid(node):
		return null
	var kids := node.get_children()
	for i in range(kids.size() - 1, -1, -1):
		var hit := _front_rail_button(kids[i], pos)
		if hit != null:
			return hit
	var btn := node as Button
	if btn == null or not btn.visible or not btn.is_visible_in_tree():
		return null
	if btn.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return null
	var r := btn.get_global_rect()
	if r.get_area() < 4.0 or not r.has_point(pos):
		return null
	return btn


## Rail press: switch the tool now and drop the length field. Waiting for
## Button.pressed loses the click when that field's focus exit moves the bar.
func _activate_sketch_rail_button(btn: Button) -> void:
	if sketch_chrome != null:
		if sketch_chrome.has_method("release_dim_focus"):
			sketch_chrome.release_dim_focus()
		if sketch_chrome.has_method("release_distance_focus"):
			sketch_chrome.release_distance_focus()
	var vp := get_viewport()
	if vp != null:
		var focus: Control = vp.gui_get_focus_owner()
		if focus is LineEdit and _line_is_tracked_numeric(focus as LineEdit):
			SxUi.release_line_now(focus as LineEdit)
	if btn == null or sketch_mode == null:
		return
	if str(btn.name) == "JawTool":
		sketch_mode.start_jaw_tool()
		return
	if btn.has_meta("sx_tool"):
		sketch_mode.set_tool(int(btn.get_meta("sx_tool")) as SketchMode.Tool)


## True when model LMB/motion should run from `_input`, not blocked by chrome/docks.
func _viewport_owns_pointer(event_pos: Vector2 = Vector2.INF) -> bool:
	# Rect check first: sketch `_input` handles motion while hover is this
	# Control, which marks the event handled so GUI hover never updates onto
	# the rail. Slot (and every other rail button) then looks painted but the
	# press is a canvas click — hide_variants, LINE rubber-band, no set_tool.
	# StatusBar is IGNORE so draw tools place through it (K2 Circle), but it
	# is still chrome for part picks — an armed fillet must not take edges
	# through the bar (replan15 C2). `_over_chrome` already names StatusBar
	# in part mode. Do not also use `_pointer_off_model` here: that extra
	# TopChrome/FileMenu rect made empty-canvas `_input` at the top-left
	# miss (place_tests orbit, select empty-click) even when hover was the
	# canvas. Live FileMenu/dock clicks still drop via sibling hover below.
	if event_pos != Vector2.INF and _over_chrome(event_pos):
		return false
	var vp := get_viewport()
	if vp == null:
		return true
	var h: Control = vp.gui_get_hovered_control()
	if h == null:
		# Nothing under the cursor (or Interaction size not hit-tested) → allow
		# viewport gestures from `_input`. A left press still checks
		# `_press_blocker_name` in `_input` so a rail button is not stolen.
		return true
	if _dim_edit_owns_keys():
		var n: Node = h
		while n != null:
			if n == _dim_edit_popup or n == _dim_edit_line:
				return false
			n = n.get_parent()
	if h == self:
		return true
	# TransformHud / SelectionStrip / PlaceSnapBar are our children with STOP.
	# Stale hover or oversized rects must not swallow empty-space clicks — only
	# block when the event is actually over chrome (`_over_chrome`).
	if is_ancestor_of(h):
		if event_pos == Vector2.INF:
			return true
		return not _over_chrome(event_pos)
	# Sibling docks / palette buttons / menus own their GUI clicks. Stealing
	# them via `_input` + set_input_as_handled breaks "click Box to place".
	# Camera nav is handled earlier in `_input` and still works over docks.
	# Stale hover (toolbar / dim blank from a previous click) must not drop a
	# later canvas click whose event position is no longer on that sibling —
	# WP5 push_input parks the pointer, but headless hover can lag.
	# Hit both rect spaces: GUI picking uses the canvas transform, and a chip
	# can contain the pointer in only one of them. Missing that hit used to
	# start a line and mark the event handled, so the chip never saw it.
	if event_pos != Vector2.INF:
		if _pointer_hits_control(h, event_pos):
			return false
		return true
	return false


## Shared LMB / motion path for select, empty-orbit, and handle drags.
## Returns true when the event was consumed.
func _handle_model_pointer(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# RMB click = context menu; RMB drag = orbit (FreeCAD / peer-friendly).
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_rmb_pressed = true
				_rmb_press_pos = mb.position
				_rmb_orbiting = false
				_last_drag_pos = mb.position
				_rmb_start_pose = camera.capture_pose() if camera != null else {}
			else:
				if _rmb_pressed and not _rmb_orbiting:
					_open_context_menu(_rmb_press_pos)
				_rmb_pressed = false
				_rmb_orbiting = false
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_note_click("model-click", mb.position)
				_box_drag = mb.ctrl_pressed
				_additive_click = mb.shift_pressed or mb.ctrl_pressed
				_on_press(mb.position)
			else:
				# After place/drop, suppress the select-on-release click — but still
				# finish a real drag (empty-orbit, move, box select, push/pull).
				if _ignore_select_release and _drag_mode == DragMode.NONE:
					_ignore_select_release = false
					_pressed = false
					return true
				_ignore_select_release = false
				_on_release(mb.position)
			return true
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _rmb_pressed:
			if not _rmb_orbiting and mm.position.distance_to(_rmb_press_pos) >= CLICK_SLOP:
				_rmb_orbiting = true
				_last_drag_pos = _rmb_press_pos
				status.emit("Orbit (right-drag) — release without drag for context menu")
			if _rmb_orbiting and camera != null:
				_last_drag_pos = mm.position
				var pan := Input.is_key_pressed(KEY_SHIFT)
				if camera.has_method("drag_from_start"):
					camera.drag_from_start(_rmb_start_pose, _rmb_press_pos, mm.position, pan)
				elif pan:
					camera._pan_by(mm.relative.x, mm.relative.y)
				else:
					camera._orbit_by(mm.relative.x, mm.relative.y)
			return true
		if _pressed:
			# Real body/instance drags set the left mask. Motion after a lost
			# mouse-up (plain face click, then pointer move) must not translate.
			var no_lmb := (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0
			if no_lmb and (_pending_body_move or _pending_instance_move \
					or _drag_mode == DragMode.MOVE_BODY \
					or _drag_mode == DragMode.MOVE_INSTANCE):
				_on_release(_press_pos)
				return true
			_on_drag(mm.position)
			return true
		_update_hover(mm.position)
		return false
	return false


func _over_chrome(global_mouse: Vector2) -> bool:
	return _over_chrome_who(global_mouse) != ""


## Menu bar, status bar, docks, and the sketch rail. Rects, not the hovered
## control: headless hover lags a frame behind the event position.
## Wheel and two-finger pan stay with chrome and scrolling panels.
## Pinch and modified wheels still reach the camera (`is_nav_event`).
func _camera_may_scroll(event: InputEvent) -> bool:
	if OrbitCamera.pointer_over_scrollable_ui():
		return false
	if event is InputEventMouse and _pointer_off_model((event as InputEventMouse).position):
		return false
	return true


func _pointer_off_model(pos: Vector2) -> bool:
	if _over_chrome(pos) or _point_on_dock_panel(pos):
		return true
	var host := get_parent()
	if host == null:
		return false
	for panel_name in ["TopChrome", "StatusBar", "FileMenu"]:
		var panel := host.find_child(panel_name, true, false) as Control
		if panel == null or not panel.visible or not panel.is_visible_in_tree():
			continue
		# Status is display-only; draw tools place through it (K2 Circle).
		if panel_name == "StatusBar" and _sketch_places_point():
			continue
		if panel.get_global_rect().has_point(pos):
			return true
	return false


func _chrome_area_cap() -> float:
	var vp := get_viewport()
	var vp_area := 1.0
	if vp != null:
		var s := vp.get_visible_rect().size
		vp_area = maxf(s.x * s.y, 1.0)
	return vp_area * 0.25


func _control_block_name(node: Node) -> String:
	if node == null:
		return "rect"
	var n := str(node.name)
	return n if n != "" else "rect"


## First chrome control whose rect contains `pos`, or "" if the canvas owns it.
## `_over_chrome` is this test, so the two cannot disagree.
func _over_chrome_who(global_mouse: Vector2) -> String:
	_sync_view_cube_place_through()
	if _dim_edit_owns_keys():
		if _dim_edit_line != null:
			var lr: Rect2 = _dim_edit_line.get_global_rect()
			if lr.has_point(global_mouse):
				return _control_block_name(_dim_edit_line)
		if _dim_edit_popup != null:
			var wr := Rect2(Vector2(_dim_edit_popup.position), Vector2(_dim_edit_popup.size))
			if wr.has_point(global_mouse):
				return _control_block_name(_dim_edit_popup)
	# Ignore absurd chrome rects (headless / layout-before-size can make
	# CENTER_BOTTOM HUD cover most of a tiny viewport and freeze place/select).
	var max_area := _chrome_area_cap()
	var move_delta: Control = transform_hud.move_delta_panel() if transform_hud != null else null
	var view_hud := _named_chrome_control("ViewHud")
	var shell_panel: Control = _shell_chrome.panel() if _shell_chrome != null else null
	for ctrl in [_place_snap_panel, transform_hud, move_delta, _selection_strip, _finish_click_shield, view_hud, shell_panel]:
		if ctrl == null or not ctrl.visible:
			continue
		if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r: Rect2 = ctrl.get_global_rect()
		if r.get_area() < 4.0 or r.get_area() > max_area:
			continue
		if r.has_point(global_mouse):
			return _control_block_name(ctrl)
	# The selection strip is an IGNORE shell. Its chips (Shell, Fillet) still
	# own the pointer, including wheel, so a scroll there is not a camera zoom.
	if _selection_strip != null and _selection_strip.visible and _selection_strip.is_visible_in_tree():
		var strip_who := _tree_blocking_name(_selection_strip, global_mouse, max_area)
		if strip_who != "":
			return strip_who
	if _over_sketch_rail(global_mouse):
		var rail := _sketch_tools_control()
		return _control_block_name(rail) if rail != null else "SketchTools"
	# Every chip row, the finish bar, and the view HUD — not only VariantBar.
	# A container rect that is zero (not laid out yet) or larger than the area
	# cap used to let the Centerline chip click through as a line point.
	# IGNORE parents (the full-rect chrome, the action-bar stack) are skipped;
	# their buttons are not.
	if sketch_chrome != null and sketch_chrome.is_visible_in_tree():
		var chrome_who := _tree_blocking_name(sketch_chrome, global_mouse, max_area)
		if chrome_who != "":
			return chrome_who
	if view_hud != null and view_hud.is_visible_in_tree():
		var hud_who := _tree_blocking_name(view_hud, global_mouse, max_area)
		if hud_who != "":
			return hud_who
	# StatusBar is IGNORE so draw tools place through it. In part mode it
	# is still chrome — an armed fillet must not take edges through the bar.
	if not _sketch_places_point():
		var bar_who := _status_bar_who(global_mouse)
		if bar_who != "":
			return bar_who
	return ""


## StatusBar rect, or the bottom 30 px when the bar has not laid out yet.
func _status_bar_who(global_mouse: Vector2) -> String:
	var host := get_parent()
	if host == null:
		return ""
	var bar := host.find_child("StatusBar", true, false) as Control
	if bar == null or not bar.visible or not bar.is_visible_in_tree():
		return ""
	var r: Rect2 = bar.get_global_rect()
	if r.get_area() < 4.0:
		var vp := get_viewport()
		if vp == null:
			return ""
		var vs := vp.get_visible_rect()
		r = Rect2(Vector2(vs.position.x, vs.position.y + vs.size.y - 30.0), Vector2(vs.size.x, 30.0))
	if r.has_point(global_mouse):
		return "StatusBar"
	return ""


## True when `pos` lies on `ctrl` in either viewport space GUI and `_input` use.
## A canvas-transform rect that is far larger than the laid-out widget, or that
## does not overlap it, is a stale hover (the rail button after arming Polygon).
## Treating that rect as a hit dropped the first sketch-centre press (sx-038).
func _pointer_hits_control(ctrl: Control, pos: Vector2) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	if _hud_places_through(ctrl):
		return false
	# IGNORE shells (variant row, action stack) must not own a canvas press.
	# Their buttons still hit via the global rect below and via chrome walk.
	if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE and not (ctrl is BaseButton):
		return false
	var global_r := ctrl.get_global_rect()
	if _hit_rect_sane(global_r) and global_r.has_point(pos):
		return true
	var xf := ctrl.get_global_transform_with_canvas()
	var canvas_r := Rect2(xf.origin, xf.get_scale() * ctrl.size)
	if not _canvas_rect_trusted(global_r, canvas_r):
		return false
	return canvas_r.has_point(pos)


func _hit_rect_sane(r: Rect2) -> bool:
	var area := absf(r.get_area())
	return area >= 4.0 and area <= _chrome_area_cap()


## Canvas space is a second hit test for a chip whose global rect is stale.
## It is the same widget: reject a rect that dwarfs the global one or sits
## somewhere else entirely.
func _canvas_rect_trusted(global_r: Rect2, canvas_r: Rect2) -> bool:
	if not _hit_rect_sane(canvas_r):
		return false
	var g_area := absf(global_r.get_area())
	var c_area := absf(canvas_r.get_area())
	if g_area >= 4.0 and c_area > g_area * 2.5:
		return false
	if g_area >= 4.0 and not global_r.grow(8.0).intersects(canvas_r):
		return false
	return true


func _control_blocks_at(ctrl: Control, pos: Vector2, max_area: float) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return false
	# Full-rect IGNORE shells (SketchContextChrome, ActionBar) must not eat
	# the canvas. Buttons and STOP rows still do.
	if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE and not (ctrl is BaseButton):
		return false
	# Line places through the ViewCube / Shade / Frame the same way it
	# places through a dimension label. WP-V3's 84 px cube and the HUD
	# buttons sit on the C / jaw at the default face-sketch frame.
	if _hud_places_through(ctrl):
		return false
	# Global rect only. The canvas-transform rect used for a hovered chip
	# (`_pointer_hits_control`) is a different space; applying it to every
	# control marks canvas points as chrome.
	var r := ctrl.get_global_rect()
	var area := r.get_area()
	if area < 4.0 or area > max_area:
		return false
	return r.has_point(pos)


## Draw tools place a sketch point; overlays on the model must not drop them.
func _sketch_places_point() -> bool:
	return sketch_mode != null and sketch_mode.places_on_model()


## Cube stays IGNORE. Shade/Frame IGNORE only while a draw tool is placing.
func _sync_view_cube_place_through() -> void:
	var hud := _named_chrome_control("ViewHud") as ViewHud
	if hud == null:
		return
	hud.set_place_through(_sketch_places_point())


## Cube + Shade/Section/Zebra/Frame must not eat Line/Trim/Jaw on the model.
func _hud_places_through(ctrl: Control) -> bool:
	if ctrl == null or not _sketch_places_point():
		return false
	if ctrl is ViewWidget:
		return true
	var hud := _named_chrome_control("ViewHud") as ViewHud
	if hud == null:
		return false
	return ctrl == hud._display_btn or ctrl == hud._section_btn \
			or ctrl == hud._zebra_btn or ctrl == hud._explode_btn \
			or ctrl == hud._fit_btn


## Camera snap when the pointer is on the cube. An open sketch locks
## orientation, so the click belongs to the model (Line/Trim on the jaw).
func _try_view_cube_click(pos: Vector2) -> bool:
	if sketch_mode != null and sketch_mode.active:
		return false
	var hud := _named_chrome_control("ViewHud") as ViewHud
	if hud == null or hud.view_cube == null or not hud.view_cube.visible:
		return false
	var cube: ViewWidget = hud.view_cube
	if not cube.get_global_rect().has_point(pos):
		return false
	var xf := cube.get_global_transform_with_canvas()
	var local: Vector2 = xf.affine_inverse() * pos
	var zone := cube.zone_at(local)
	if zone == "":
		return false
	cube.click_zone(zone)
	return true

func _tree_blocking_name(node: Node, pos: Vector2, max_area: float) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	var ctrl := node as Control
	if ctrl != null:
		if not ctrl.is_visible_in_tree():
			return ""
		if _control_blocks_at(ctrl, pos, max_area):
			return _control_block_name(ctrl)
	for child in node.get_children():
		var hit := _tree_blocking_name(child, pos, max_area)
		if hit != "":
			return hit
	return ""


## Front-most palette / rail / finish control under `pos`. Used on a left
## press when hover is stale so that button still receives the click.
## The menu bar and other STOP controls stay with `_input`: empty-canvas
## orbit at the corner is not a drop.
func _press_blocker_name(pos: Vector2) -> String:
	var parent := get_parent()
	if parent == null:
		return ""
	var max_area := _chrome_area_cap()
	for root_name in ["Palette", "SketchTools"]:
		var root := parent.find_child(root_name, true, false)
		if root == null:
			continue
		var hit := _front_blocker_name(root, pos, max_area)
		if hit != "":
			return hit
	if sketch_chrome != null and is_instance_valid(sketch_chrome):
		return _front_blocker_name(sketch_chrome, pos, max_area)
	return ""


func _front_blocker_name(node: Node, pos: Vector2, max_area: float) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	var kids := node.get_children()
	for i in range(kids.size() - 1, -1, -1):
		var hit := _front_blocker_name(kids[i], pos, max_area)
		if hit != "":
			return hit
	if node == self:
		return ""
	var ctrl := node as Control
	if ctrl == null or not _control_blocks_at(ctrl, pos, max_area):
		return ""
	return _control_block_name(ctrl)


## Timeline or OpsPanel (the Modify column) contains `pos`.
func _point_on_dock_panel(pos: Vector2) -> bool:
	return _dock_panel_at(pos) != null


func _dock_panel_at(pos: Vector2) -> Control:
	var host := get_parent()
	if host == null:
		return null
	for panel_name in ["Timeline", "OpsPanel"]:
		var panel := host.find_child(panel_name, true, false) as Control
		if panel == null or not panel.visible or not panel.is_visible_in_tree():
			continue
		var rect := panel.get_global_rect()
		if rect.size.x >= 2.0 and rect.size.y >= 2.0 and rect.has_point(pos):
			return panel
	return null


func _is_left_press(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT


func _note_click(text: String, pos: Vector2, shift := false, additive := false) -> void:
	last_click_disposition = text
	click_disposition.emit(text)
	if not SxUi.trace_enabled():
		return
	# Release exports block-buffer stdout when it is a pipe, so a walker
	# `2>&1 | tee` never saw print(). printerr writes stderr, which stays
	# unbuffered under glibc even when redirected.
	var line := "[input-trace] t=%.3f press (%d,%d) %s shift=%d additive=%d" % [
		_trace_seconds(), int(pos.x), int(pos.y), text, 1 if shift else 0, 1 if additive else 0]
	press_trace_log.append(line)
	printerr(line)


func _trace_seconds() -> float:
	var host: Node = self
	while host != null:
		var ov: Variant = host.get("_clock_override_msec")
		if ov != null and int(ov) >= 0:
			return float(ov) / 1000.0
		host = host.get_parent()
	return Time.get_unix_time_from_system()


func _press_modifiers(mb: InputEventMouseButton) -> Dictionary:
	var shift := mb.shift_pressed or Input.is_key_pressed(KEY_SHIFT)
	var ctrl := mb.ctrl_pressed or Input.is_key_pressed(KEY_CTRL)
	var meta := mb.meta_pressed or Input.is_key_pressed(KEY_META)
	return {"shift": shift, "additive": shift or ctrl or meta}


func _note_press_drop(who: String, pos: Vector2) -> void:
	var shield_name := ""
	if _finish_click_shield != null and is_instance_valid(_finish_click_shield):
		shield_name = str(_finish_click_shield.name)
	if who == shield_name and shield_name != "":
		_note_click("drop:shield", pos)
	elif who != "":
		_note_click("drop:over-chrome:" + who, pos)
	else:
		var h: Control = get_viewport().gui_get_hovered_control() if get_viewport() != null else null
		var hn := str(h.name) if h != null else ""
		_note_click("drop:not-owner:" + hn, pos)


func _active_tool_key() -> String:
	if sketch_mode == null:
		return "NONE"
	var keys := SketchMode.Tool.keys()
	var idx := int(sketch_mode.tool)
	if idx < 0 or idx >= keys.size():
		return "NONE"
	return str(keys[idx])


func _emit_sketch_select_status(n: int) -> void:
	if n <= 0:
		status.emit("No sketch entities")
	elif n == 1:
		status.emit("Selected 1 sketch entity")
	else:
		status.emit("Selected %d sketch entities" % n)


func _clear_sketch_box() -> void:
	_sketch_box_pending = false
	_sketch_box_active = false
	_sketch_box_start = Vector2.ZERO
	_sketch_box_crossing = false
	_sketch_box_additive = false
	_box_rect = Rect2()
	queue_redraw()


## Drop an open press without selecting. Used when a newer press arrives
## before the previous mouse-up, and when Esc cancels a marquee.
func _sketch_release_is_stale(mb: InputEventMouseButton) -> bool:
	if not _sketch_swallow_release or _sketch_lmb_depth < 1:
		return false
	if _sketch_box_active or _sketch_dragging:
		return false
	# The new press's own mouse-up is within CLICK_SLOP of _sketch_press_pos.
	# Swallowing that left every later click open, so an empty click never
	# cleared and the next edge clicks toggled the selection off.
	if _sketch_abandoned_pos == Vector2.INF:
		return false
	var at := _pointer_viewport_pos(mb)
	return at.distance_to(_sketch_abandoned_pos) <= CLICK_SLOP


func _abandon_open_sketch_press() -> void:
	if _sketch_dragging and sketch_mode != null:
		sketch_mode.cancel_drag()
	_sketch_dragging = false
	_sketch_drag_moved = false
	_sketch_press_inferred = false
	_clear_sketch_box()


## Button-down motion that beat its press: arm Select at where that motion
## started so the first empty-canvas drag still becomes a box.
func _infer_sketch_press_from_motion(mm: InputEventMouseMotion) -> void:
	if sketch_mode == null or sketch_mode.tool != SketchMode.Tool.SELECT:
		return
	if _sketch_box_pending or _sketch_dragging or _sketch_lmb_depth > 0:
		return
	# A click's mouse-up can land before the drag motions, in the same frame,
	# and close the box. Button-down motion after that release re-arms it.
	if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
		return
	if mm.relative.length_squared() <= 0.01:
		return
	var screen := _pointer_viewport_pos(mm)
	_sketch_lmb_depth = 1
	_sketch_press_inferred = true
	_sketch_press_frame = Engine.get_process_frames()
	_begin_select_gesture(screen - mm.relative, mm.shift_pressed or mm.ctrl_pressed)


func _begin_select_gesture(screen: Vector2, additive: bool) -> void:
	_sketch_press_pos = screen
	var ray := _model_ray(screen)
	var p2 = sketch_mode.ray_to_sketch(ray[0], ray[1])
	if p2 == null:
		return
	if sketch_mode.constraint_hit(p2) == "" and sketch_mode.dimension_hit(p2) < 0 \
			and not sketch_mode.drag_hit(p2).is_empty():
		_note_click("sketch-drag:SELECT", screen)
		sketch_mode.begin_drag(p2)
		_sketch_dragging = true
	elif sketch_mode.constraint_hit(p2) == "" and sketch_mode.dimension_hit(p2) < 0 \
			and sketch_mode.entity_at(p2) == "":
		_sketch_box_pending = true
		_sketch_box_active = false
		_sketch_box_start = screen
		_sketch_box_additive = additive
		_note_click("sketch-box:SELECT", screen)
	else:
		_note_click("sketch-click:SELECT", screen)
		sketch_mode.click(p2)
		_clear_select_click_measure()


func _pointer_viewport_pos(event: InputEventMouse) -> Vector2:
	# `_input` fills both fields with viewport coordinates. `_gui_input`
	# rewrites `position` into Control-local space. Headless push_input
	# sometimes sets only `position`.
	var gp := event.global_position
	if gp == Vector2.ZERO and event.position != Vector2.ZERO:
		return event.position
	return gp


func _update_hover(screen_pos: Vector2) -> void:
	if view == null or _place_kind != "" or (_drag_mode != DragMode.NONE):
		return
	# Chrome, a dock, and empty ground all leave the part. A selected body
	# and an open sketch used to return before this, so the tan hover stayed.
	var off_model := _pointer_off_model(screen_pos) or OrbitCamera.pointer_over_scrollable_ui()
	if sketch_mode != null and sketch_mode.active:
		if off_model:
			view.clear_hover()
		return
	if off_model:
		view.clear_hover()
		hover_hint.emit("")
		_last_hover_key = ""
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		_measure_hover_miss()
		_update_connector_hover("")
		return
	var ray := _model_ray(screen_pos)
	var hit: Dictionary = view.pick_info(ray[0], ray[1])
	# Selected body (about to move): same marks as place — touch others to
	# plant X; otherwise dim to the selection's nearest corner. The face
	# under the pointer still hovers, and a miss clears that tint.
	if view.selected_body != "" and view.selection_size() >= 1:
		_update_transport_measure(screen_pos)
		if hit.is_empty():
			view.clear_hover()
			hover_hint.emit("")
			_last_hover_key = ""
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			return
		view.set_hover(str(hit.get("body", "")), str(hit.get("face", "")), str(hit.get("edge", "")))
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if _last_hover_key != "":
			hover_hint.emit("")
			_last_hover_key = ""
		return
	if hit.is_empty():
		view.clear_hover()
		_measure_hover_miss()
		_update_connector_hover("")
		hover_hint.emit("")
		_last_hover_key = ""
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	var body := str(hit.get("body", ""))
	var face := str(hit.get("face", ""))
	var edge := str(hit.get("edge", ""))
	var hit_pt: Vector3 = hit.get("point", Vector3.ZERO)
	view.set_hover(body, face, edge)
	_update_measure_hover(body, hit_pt)
	_update_connector_hover(face)
	var key := "%s|%s|%s|%.3f,%.3f,%.3f" % [body, face, edge, hit_pt.x, hit_pt.y, hit_pt.z]
	if key == _last_hover_key:
		return
	_last_hover_key = key
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if measure_overlay != null and measure_overlay.has_anchor() and not measure_overlay.following:
		hover_hint.emit("Measure — Δ to perpendicular on near body · approach snap to move X · Esc clears")
	elif edge != "":
		hover_hint.emit("Edge — click to select · Ctrl/Shift+click adds")
	elif face != "":
		hover_hint.emit("Face — click selects body first, click again for face · then Pull arrow")
	else:
		hover_hint.emit("Body — click to select · drag empty space / Alt / two-finger to orbit")


## Face of the dragged part that will seat on the drop target: the connector
## face nearest where the user grabbed it.
func _grabbed_connector_face(instance_id: String, grab_point: Vector3) -> String:
	if view == null:
		return ""
	var source := ""
	for inst in view.doc.instance_list():
		if str(inst.get("id", "")) == instance_id:
			source = str(inst.get("source_body", ""))
	if source == "":
		return ""
	var best := ""
	var best_d := 1e30
	for f in view.doc.get_face_ids(source):
		var c: Dictionary = view.doc.implicit_connector(instance_id, f)
		if c.is_empty():
			continue
		var d: float = (c.get("origin", Vector3.ZERO) as Vector3).distance_to(grab_point)
		if d < best_d:
			best_d = d
			best = f
	return best


## Light the connector under the cursor while dragging a part over it.
func _update_snap_target(pos: Vector2) -> void:
	_snap_target_face = ""
	if view == null or _snap_source_face == "":
		_update_connector_hover("")
		return
	var ray := _model_ray(pos)
	var hit: Dictionary = view.pick_info(ray[0], ray[1])
	var face := str(hit.get("face", ""))
	if face == "" or face == _snap_source_face:
		_update_connector_hover("")
		return
	if view.doc.implicit_connector("", face).is_empty():
		_update_connector_hover("")
		return
	_snap_target_face = face
	_update_connector_hover(face)


## Release over a connector: fasten the dragged part to it, the way dropping a
## bolt into a hole should behave. Returns false when there was no target.
func _snap_on_drop() -> bool:
	if _snap_target_face == "" or _snap_source_face == "" or _drag_instance_id == "":
		return false
	var mid: String = view.doc.add_mate("fastened", "", _snap_target_face, _drag_instance_id,
			_snap_source_face, 0.0, false, "Snap")
	_snap_target_face = ""
	_update_connector_hover("")
	if mid == "":
		return false
	var solved: bool = view.doc.solve_mates()
	view.refresh()
	status.emit("Snapped — fastened to the connector" if solved
			else "Snapped — solve FAILED")
	return true


## The joint driving `instance_id`, or {} when the part is free.
func _joint_for_instance(instance_id: String) -> Dictionary:
	if view == null or instance_id == "":
		return {}
	for j in view.doc.joint_list():
		if str(j.get("instance_b", "")) == instance_id:
			return j
	return {}


## Convert an instance drag into the joint's one free value: mm along the axis
## for sliders, degrees about it for revolutes. Returns false when the part has
## no joint, so the caller falls back to a free move.
func _drive_joint_from_drag(pos: Vector2) -> bool:
	var joint := _joint_for_instance(_drag_instance_id)
	if joint.is_empty():
		return false
	var frame: Dictionary = view.doc.implicit_connector("", str(joint.get("face_a", "")))
	if frame.is_empty():
		return false
	var origin: Vector3 = frame.get("origin", Vector3.ZERO)
	var axis: Vector3 = (frame.get("z_dir", Vector3.UP) as Vector3).normalized()
	# Measure the gesture against the axis as drawn on screen, so a vertical
	# slider reads a vertical drag and a hinge reads a sweep around its pin.
	var pivot := _model_to_screen(origin)
	var axis_screen := _model_to_screen(origin + axis) - pivot
	var unit := str(joint.get("unit", "mm"))
	var value := float(joint.get("value", 0.0))
	if unit == "mm":
		if axis_screen.length() < 0.5:
			return false  # axis points at the camera: nothing to drag along
		var mm_per_px := 1.0 / axis_screen.length()
		value += (pos - _press_pos).dot(axis_screen.normalized()) * mm_per_px
	else:
		var from := _press_pos - pivot
		var to := pos - pivot
		if from.length() < 4.0 or to.length() < 4.0:
			return false  # too close to the pin to read an angle
		var swept := from.angle_to(to)
		# Screen Y grows downward, and a receding axis sweeps the other way.
		if axis.dot(-camera.global_transform.basis.z) > 0.0:
			swept = -swept
		value += swept
	if not view.doc.set_joint_value(str(joint.get("id", "")), value):
		return false
	view.refresh()
	var shown := rad_to_deg(value) if unit == "deg" else value
	status.emit("%s %.1f %s" % [str(joint.get("name", "Joint")), shown, unit])
	return true


## Onshape-style: the mate frame appears on the face under the cursor, so mates
## and joints are picked from geometry rather than from a list of frames.
func _update_connector_hover(face_id: String, instance_id := "") -> void:
	if connector_overlay == null:
		return
	if face_id == "":
		connector_overlay.clear_hover()
		return
	connector_overlay.set_hover(instance_id, face_id)


func _update_measure_hover(body: String, hit_point: Vector3) -> void:
	if measure_overlay == null or view == null:
		return
	if body == "":
		measure_overlay.update_hover("", Vector3.ZERO)
		return
	# First body / still on A: X follows corner / edge mid / surface mid.
	if measure_overlay.anchor_body == "" or body == measure_overlay.anchor_body \
			or not measure_overlay.has_anchor():
		measure_overlay.update_hover(body, view.closest_measure_snap(body, hit_point))
		return
	# Approaching B: perpendicular foot from X appears first; only when the
	# cursor is within relocate tolerance of a snap does the X move onto B.
	var snap := view.closest_measure_snap(body, hit_point)
	if _near_measure_snap(hit_point, snap):
		measure_overlay.relocate_anchor(body, snap)
		return
	var foot := view.closest_surface_point(
			body, measure_overlay.anchor_point as Vector3)
	measure_overlay.update_hover(body, foot)


func _measure_hover_miss() -> void:
	if measure_overlay == null:
		return
	# Place / move keep the comparison mark. Idle hover (selected or not)
	# clears it as soon as the pointer leaves the body.
	if (_place_kind != "" or _drag_mode == DragMode.MOVE_BODY \
			or _drag_mode == DragMode.MOVE_INSTANCE) \
			and view != null and view.selected_body != "" and view.selection_size() >= 1:
		_update_transport_measure(Vector2.INF)
		return
	if measure_overlay.has_anchor():
		measure_overlay.clear_pair()


## Collect pierce points where body edges meet the active sketch plane.
func refresh_sketch_intersections() -> void:
	if sketch_mode == null or not sketch_mode.active or view == null:
		return
	var pts: Array[Vector2] = []
	var origin := sketch_mode.plane_origin
	var n := sketch_mode.plane_normal()
	var px := sketch_mode.plane_x
	var py := sketch_mode.plane_y
	if view.doc.has_method("pierce_uvs"):
		var uv: PackedVector2Array = view.doc.pierce_uvs(origin, px, py)
		for i in range(uv.size()):
			pts.append(uv[i])
		sketch_mode.intersection_points = pts
		return
	const TOL := 0.15
	for body_id in view.doc.body_ids():
		var edges: Dictionary = view.doc.get_edge_lines(body_id)
		for edge_id in edges:
			var poly: PackedVector3Array = edges[edge_id]
			if poly.size() < 2:
				continue
			# A closed rim repeats its first point. That seam, and every
			# interior sample of a coplanar polyline, is tessellation — not a
			# vertex a click should snap to. Open curves keep their real ends.
			var closed := poly[0].distance_to(poly[poly.size() - 1]) <= 0.2
			for i in range(poly.size() - 1):
				var a: Vector3 = poly[i]
				var b: Vector3 = poly[i + 1]
				var da := (a - origin).dot(n)
				var db := (b - origin).dot(n)
				if da * db < 0.0 and absf(da - db) > 1e-9:
					var t := da / (da - db)
					var hit: Vector3 = a.lerp(b, t)
					var lh := hit - origin
					pts.append(Vector2(lh.dot(px), lh.dot(py)))
			if closed:
				continue
			for end_i in [0, poly.size() - 1]:
				var v: Vector3 = poly[end_i]
				var dv := (v - origin).dot(n)
				if absf(dv) > TOL:
					continue
				var lv := v - origin
				pts.append(Vector2(lv.dot(px), lv.dot(py)))
	sketch_mode.intersection_points = pts


## Select: a dimension halo does not block a press that is already on a curve.
func _dimension_blocks_curve(p2: Vector2) -> bool:
	if sketch_mode == null:
		return false
	var hit := sketch_mode.dimension_hit(p2)
	if hit < 0:
		return false
	if sketch_mode.has_method("_dimension_claims_click"):
		return bool(sketch_mode._dimension_claims_click(p2, hit))
	return true


func _sketch_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and sketch_mode != null:
			sketch_mode.set_pointer_additive(bool(_press_modifiers(mb)["additive"]))
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			# A new canvas press starts a new length-entry; leftover-10's
			# KEY_2 KEY_0 buffer must not leak into a later focused _type_dim.
			_preview_length_typed = ""
			_distance_length_typed = ""
			# Read the dim blank before dropping focus so a typed length still
			# wins on this press. Missing typed_dim_value (WP1) keeps click().
			# Only polygon/circle: a leftover dim number must not steal a LINE
			# click (wrench shaft tangents).
			# arm_dim_replace focuses the blank and selects the spin minimum
			# (0.01). That displayed number is not a typed length;
			# commit_at_length would emit "Too short" and drop the second press.
			var typed_len: Variant = null
			var dim_replace_armed := false
			if sketch_chrome != null and sketch_mode.has_single_dof_preview() \
					and _sketch_skips_mouse_up_commit():
				dim_replace_armed = bool(sketch_chrome.get("_dim_replace_next"))
				if not dim_replace_armed and sketch_chrome.has_method("typed_dim_value"):
					typed_len = sketch_chrome.typed_dim_value()
					# Focus can already have left the blank, clearing
					# _dim_replace_next, while the line still shows the spin
					# minimum. Typed 0.1 is above that minimum.
					if _typed_len_is_spin_minimum(typed_len):
						typed_len = null
						dim_replace_armed = true
			# Drop the dim blank before the canvas consumes the click, so the
			# next key is a sketch hotkey and not another digit in the field.
			if sketch_chrome != null:
				sketch_chrome.release_dim_focus()
				if sketch_chrome.has_method("release_distance_focus"):
					sketch_chrome.release_distance_focus()
				sketch_chrome.hide_variants()
			var screen := _pointer_viewport_pos(mb)
			if sketch_mode != null:
				sketch_mode.note_pointer_screen(screen)
			# A double-click is still a press. Soft-GL delivers it immediately
			# after the previous click; it must be allowed to start a box.
			if _sketch_press_inferred and _sketch_lmb_depth >= 1:
				_sketch_press_inferred = false
				accept_event()
				return
			if _sketch_lmb_depth >= 1 \
					and screen.distance_to(_sketch_press_pos) <= 2.0 \
					and Engine.get_process_frames() == _sketch_press_frame:
				accept_event()
				return
			if _sketch_lmb_depth >= 1:
				_sketch_abandoned_pos = _sketch_press_pos
				_abandon_open_sketch_press()
				_sketch_swallow_release = true
				# The new press is the open gesture. Do not bump depth: the
				# late mouse-up of the click we just replaced is swallowed,
				# and this press stays armed for the drag.
				_sketch_lmb_depth = 1
			else:
				_sketch_lmb_depth = 1
				_sketch_swallow_release = false
				_sketch_abandoned_pos = Vector2.INF
			_sketch_press_frame = Engine.get_process_frames()
			_sketch_press_pos = screen
			var ray := _model_ray(screen)
			var p2 = sketch_mode.ray_to_sketch(ray[0], ray[1])
			if p2 != null:
				var tool_key := _active_tool_key()
				if sketch_mode.tool == SketchMode.Tool.TRIM:
					_note_click("sketch-drag:" + tool_key, mb.position)
					sketch_mode.begin_trim_drag(p2)
					_sketch_dragging = true
				elif sketch_mode.tool == SketchMode.Tool.SELECT \
						and sketch_mode.constraint_hit(p2) == "" \
						and not _dimension_blocks_curve(p2) \
						and not sketch_mode.drag_hit(p2).is_empty():
					var drag_mods := _press_modifiers(mb)
					_note_click("sketch-drag:" + tool_key, mb.position,
							bool(drag_mods["shift"]), bool(drag_mods["additive"]))
					sketch_mode.begin_drag(p2)
					_sketch_dragging = true
				elif typeof(typed_len) == TYPE_FLOAT or typeof(typed_len) == TYPE_INT:
					_note_click("sketch-click:" + tool_key, mb.position)
					sketch_mode.hover(p2)
					sketch_mode.commit_at_length(float(typed_len))
				elif sketch_mode.tool == SketchMode.Tool.SELECT \
						and sketch_mode.constraint_hit(p2) == "" \
						and not _dimension_blocks_curve(p2) \
						and sketch_mode.entity_at(p2) == "":
					_sketch_box_pending = true
					_sketch_box_active = false
					_sketch_box_start = screen
					var mods := _press_modifiers(mb)
					_sketch_box_additive = bool(mods["additive"])
					_note_click("sketch-box:SELECT", screen, bool(mods["shift"]), bool(mods["additive"]))
				else:
					# Line, Centerline, Arc, and Polygon place through a
					# label. Polygon click 1 sat under the ring 60° callout
					# (walk 7 A13 added=0). In-progress draws must too —
					# three-point Arc's third click sits under the 17°. The
					# 22 px halo stays for Select / Smart Dim. RECT/Jaw is
					# not in this list: after commit a click on `20`/`45°`
					# opens the editor.
					var dim_i := -1
					var places := sketch_mode.tool == SketchMode.Tool.LINE \
							or sketch_mode.tool == SketchMode.Tool.CENTERLINE \
							or sketch_mode.tool == SketchMode.Tool.ARC \
							or sketch_mode.tool == SketchMode.Tool.MIRROR \
							or sketch_mode.tool == SketchMode.Tool.TRIM \
							or sketch_mode.tool == SketchMode.Tool.POLYGON \
							or sketch_mode.has_pending_draw_point()
					if sketch_mode.tool != SketchMode.Tool.SELECT and not places:
						dim_i = sketch_mode.dimension_hit(p2, \
								sketch_mode.tool != SketchMode.Tool.SELECT \
								and sketch_mode.tool != SketchMode.Tool.SMART_DIM)
					if dim_i >= 0:
						_note_click("drop:dim-label:%d" % dim_i, mb.position)
					else:
						_note_click("sketch-click:" + tool_key, mb.position)
					# The armed blank can echo 0.01 into the length override.
					# That is the same untyped minimum; click() would Too-short.
					if dim_replace_armed and sketch_mode.has_length_override():
						sketch_mode.clear_length_override()
					sketch_mode.click(p2)
					_clear_select_click_measure()
					if sketch_chrome != null and sketch_chrome.has_method("arm_dim_replace") \
							and sketch_mode.has_single_dof_preview():
						var shown := sketch_mode.preview_distance()
						if sketch_mode.tool == SketchMode.Tool.SLOT:
							# c-c starts at the slot's own last centre distance,
							# never the cap radius still sitting in the blank.
							shown = sketch_mode.own_numeric() if sketch_mode.has_method("own_numeric") else -1.0
							if shown < 0.0 and sketch_chrome.has_method("clear_dim_blank"):
								sketch_chrome.clear_dim_blank()
						elif shown < 0.5:
							if sketch_mode.tool == SketchMode.Tool.CIRCLE:
								shown = sketch_mode.circle_radius
							else:
								shown = -1.0
						sketch_chrome.arm_dim_replace(shown)
						_preview_length_typed = ""
			accept_event()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _sketch_release_is_stale(mb):
			# Previous click's mouse-up. The open press keeps its box.
			_sketch_swallow_release = false
			_sketch_release_frame = Engine.get_process_frames()
			accept_event()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _sketch_lmb_depth > 1:
			# Mouse-up of an older click, arriving after the next press.
			_sketch_lmb_depth -= 1
			_sketch_release_frame = Engine.get_process_frames()
			accept_event()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _sketch_lmb_depth <= 0:
			accept_event()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _sketch_dragging:
			_sketch_lmb_depth = 0
			_sketch_swallow_release = false
			_sketch_release_frame = Engine.get_process_frames()
			_sketch_press_inferred = false
			var release_at := _pointer_viewport_pos(mb)
			var ray_up := _model_ray(release_at)
			var p2_up = sketch_mode.ray_to_sketch(ray_up[0], ray_up[1])
			var travel_up := release_at.distance_to(_sketch_press_pos)
			# A press that only jittered still has to select. Re-project the
			# press point when the release ray misses: samples a pixel apart
			# on a short wall were committing the drag and leaving the line.
			if p2_up == null:
				var ray_press := _model_ray(_sketch_press_pos)
				p2_up = sketch_mode.ray_to_sketch(ray_press[0], ray_press[1])
			if sketch_mode.tool == SketchMode.Tool.TRIM:
				sketch_mode.end_trim_drag()
			elif travel_up < CLICK_SLOP and p2_up != null:
				# Jitter on a thin line used to count as a drag, so the release
				# never selected and the next Esc left the sketch.
				# Re-hit-testing the release often lands in a face-sketch
				# region (A12 Vertical on two circles). Keep a stroke grab;
				# Shift keeps a fill grab so the second circle is added.
				sketch_mode.commit_select_drag(p2_up)
				_clear_select_click_measure()
			else:
				sketch_mode.end_drag()
			_sketch_dragging = false
			_sketch_drag_moved = false
			accept_event()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _sketch_box_pending:
			_sketch_lmb_depth = 0
			_sketch_swallow_release = false
			_sketch_release_frame = Engine.get_process_frames()
			_sketch_press_inferred = false
			var end := _pointer_viewport_pos(mb)
			var travel_box := end.distance_to(_sketch_box_start)
			# Motions can be coalesced away. A release far from the press is
			# still a box, on the first try.
			if travel_box >= CLICK_SLOP:
				_sketch_box_active = true
			if _sketch_box_active:
				_box_rect = Rect2(_sketch_box_start, end - _sketch_box_start).abs()
				_sketch_box_crossing = end.x < _sketch_box_start.x
				var additive := _sketch_box_additive or mb.shift_pressed or mb.ctrl_pressed \
						or mb.meta_pressed or Input.is_key_pressed(KEY_SHIFT) \
						or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
				var n_box := sketch_mode.select_in_screen_rect(_box_rect, _sketch_box_crossing, additive)
				_emit_sketch_select_status(n_box)
			else:
				var ray_box := _model_ray(end)
				var p2_box = sketch_mode.ray_to_sketch(ray_box[0], ray_box[1])
				if p2_box != null:
					sketch_mode.click(p2_box)
					_clear_select_click_measure()
			_clear_sketch_box()
			accept_event()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _sketch_dragging:
			_sketch_lmb_depth = 0
			_sketch_swallow_release = false
			_sketch_release_frame = Engine.get_process_frames()
			_sketch_press_inferred = false
			# Drag-draw completion only when the pointer moved — pure click-click
			# must not double-fire the same anchor (zero-length segment).
			if sketch_mode.has_pending_draw_point():
				var travel := mb.position.distance_to(_sketch_press_pos)
				var ray_up2 := _model_ray(mb.position)
				var p2_up2 = sketch_mode.ray_to_sketch(ray_up2[0], ray_up2[1])
				# A stationary release is the first click of a two-click tool.
				# Leave the anchor in place. reject_tiny_draw (WP2) is only for
				# a second point that actually moved, and only by a hair.
				# Polygon and circle commit on a second press (or Enter), not
				# mouse-up — a shaky release must not bake the pointer length.
				# Line drag-draw is unchanged.
				if p2_up2 != null and travel >= CLICK_SLOP \
						and not _sketch_skips_mouse_up_commit():
					sketch_mode.click(p2_up2)
					_clear_select_click_measure()
			accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			sketch_mode.end_chain()
			accept_event()
		if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and sketch_mode != null:
			sketch_mode.set_pointer_additive(false)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		_infer_sketch_press_from_motion(motion)
		if _sketch_box_pending:
			var box_at := _pointer_viewport_pos(motion)
			if box_at.distance_to(_sketch_box_start) >= CLICK_SLOP:
				_sketch_box_active = true
			if _sketch_box_active:
				_box_rect = Rect2(_sketch_box_start, box_at - _sketch_box_start).abs()
				_sketch_box_crossing = box_at.x < _sketch_box_start.x
				queue_redraw()
		if sketch_mode != null:
			sketch_mode.note_pointer_screen(_pointer_viewport_pos(motion))
		var ray := _model_ray(event.position)
		var p2 = sketch_mode.ray_to_sketch(ray[0], ray[1])
		if p2 != null:
			if _sketch_dragging:
				_sketch_drag_moved = true
				if sketch_mode.tool == SketchMode.Tool.TRIM:
					sketch_mode.update_trim_drag(p2)
				else:
					sketch_mode.update_drag(p2)
			else:
				sketch_mode.hover(p2)
				_update_sketch_measure(p2)
		else:
			if measure_overlay != null:
				measure_overlay.update_sketch_hover("", Vector3.ZERO)
	elif event is InputEventKey and event.pressed and event.ctrl_pressed:
		if _shortcut_blocked_by_numeric_edit(event as InputEventKey):
			return
		var ke := event as InputEventKey
		match ke.keycode:
			KEY_A:
				var n := sketch_mode.select_all_entities()
				_emit_sketch_select_status(n)
				accept_event()
			KEY_C:
				var nc := sketch_mode.copy_selected_entities()
				status.emit("Copied %d sketch entities" % nc if nc > 0 else "Nothing to copy")
				accept_event()
			KEY_X:
				var nx := sketch_mode.cut_selected_entities()
				status.emit("Cut %d sketch entities" % nx if nx > 0 else "Nothing to cut")
				accept_event()
			KEY_V:
				var made: Array = sketch_mode.paste_entities()
				status.emit("Pasted %d sketch entities" % made.size() if not made.is_empty() else "Clipboard empty")
				accept_event()
			KEY_S:
				var main_n := _find_main()
				if main_n != null and main_n.has_method("_save_current"):
					main_n._save_current()
					accept_event()
			KEY_Z, KEY_Y:
				if _gui_key(ke):
					accept_event()
			KEY_8:
				var main_n := _find_main()
				if main_n != null and main_n.has_method("normal_to_view"):
					main_n.normal_to_view()
					accept_event()
	elif event is InputEventKey and event.pressed and not event.ctrl_pressed:
		var ke := event as InputEventKey
		# Digits / decimal: dim blank (preview, or Slot radius) else Distance.
		if _is_length_type_key(ke) and _try_route_length_key(event):
			accept_event()
			return
		# FinishBar / ThinFeature taking focus must not Delete the sketch or
		# Esc-exit it. Zoom-to-target can park a dim label under that chrome;
		# a walk then hits FinishBar and Delete used to wipe the profile.
		# When sketch entities are selected, Delete is the user's pick (walk 1
		# A4 shaft lines) — only swallow the empty-selection wipe.
		if _finish_bar_swallows_edit_keys():
			if ke.keycode == KEY_ESCAPE:
				var owner := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
				if owner != null:
					owner.release_focus()
				accept_event()
				return
			if ke.keycode == KEY_DELETE or ke.keycode == KEY_BACKSPACE:
				if sketch_mode.selected.is_empty() and sketch_mode.selected_constraint == "":
					accept_event()
					return
				return_viewport_keys()
		match ke.keycode:
			KEY_S: sketch_mode.set_tool(SketchMode.Tool.SELECT)
			KEY_L: sketch_mode.set_tool(SketchMode.Tool.LINE)
			KEY_R: sketch_mode.set_tool(SketchMode.Tool.RECT)
			KEY_C: sketch_mode.set_tool(SketchMode.Tool.CIRCLE)
			KEY_A: sketch_mode.set_tool(SketchMode.Tool.ARC)
			KEY_T: sketch_mode.set_tool(SketchMode.Tool.TRIM)
			KEY_D: sketch_mode.set_tool(SketchMode.Tool.SMART_DIM)
			KEY_E: sketch_mode.set_tool(SketchMode.Tool.EXTEND)
			KEY_X: sketch_mode.toggle_construction_selected()
			KEY_DELETE, KEY_BACKSPACE:
				if not sketch_mode.delete_selected_constraint():
					var n: int = sketch_mode.delete_selected_entities()
					if n == 0:
						status.emit("Nothing to delete")
					else:
						status.emit("Deleted %d" % n)
			KEY_ESCAPE:
				if _sketch_box_active:
					_sketch_lmb_depth = 0
					_clear_sketch_box()
					accept_event()
					return
				if _sketch_box_pending:
					_sketch_lmb_depth = 0
					_clear_sketch_box()
				if not _consume_sketch_esc():
					pass
				elif consume_refusal_exit_ladder():
					pass
				elif drop_pending_draw_esc():
					pass
				elif measure_overlay != null and measure_overlay.has_anchor():
					measure_overlay.clear_pair()
					status.emit("Measure cleared")
				elif sketch_mode.has_length_override():
					sketch_mode.clear_length_override()
					status.emit("Length unlock")
				elif sketch_mode.has_open_chain():
					sketch_mode.end_chain()
					status.emit("Chain ended")
				elif sketch_mode.has_pending_dim_pick():
					sketch_mode.cancel_pending_dim_pick()
					status.emit("Smart Dim pick dropped — Esc again exits the sketch")
				else:
					var kept := sketch_mode.esc_keep_sketch()
					if kept != "":
						status.emit(kept)
					elif _sketch_has_committed_geometry():
						# Leave the session the way Exit Sketch does. Cancelling
						# here threw away a committed Jaw (A8b).
						sketch_mode.exit_sketch()
					else:
						sketch_mode.cancel()
		accept_event()


## True the first time this frame handles sketch Esc.
func _consume_sketch_esc() -> bool:
	var frame := Engine.get_process_frames()
	if _sketch_esc_frame == frame:
		return false
	_sketch_esc_frame = frame
	return true


## True when `parsed` is the dim spin's minimum (the untyped blank), not a
## number the user entered. 0.1 is above that minimum.
func _typed_len_is_spin_minimum(parsed: Variant) -> bool:
	if typeof(parsed) != TYPE_FLOAT and typeof(parsed) != TYPE_INT:
		return false
	if sketch_chrome == null:
		return false
	var spin: SpinBox = sketch_chrome.get("_dim_spin") as SpinBox
	if spin == null:
		return false
	return is_equal_approx(float(parsed), spin.min_value)


## Polygon, circle, and multi-click rectangles (Jaw / three-point / parallelogram):
## each pick is a press, not the mouse-up that ends the previous click. A shaky
## click-2 release must not become Jaw click 3 (zero-width commit).
func _sketch_skips_mouse_up_commit() -> bool:
	if sketch_mode == null:
		return false
	if sketch_mode.tool == SketchMode.Tool.POLYGON \
			or sketch_mode.tool == SketchMode.Tool.CIRCLE:
		return true
	if sketch_mode.tool == SketchMode.Tool.RECT:
		var v := sketch_mode.tool_variant
		return v == "center_three_point" or v == "three_point" \
				or v == "parallelogram"
	return false


## Label editor accepts a leading minus so "-5" stays one token and the
## positive-number check can refuse it. Preview and Distance stay digit-only.
const _DIM_EDIT_EXTRA := {
	KEY_MINUS: "-",
	KEY_KP_SUBTRACT: "-",
}


func _dim_edit_char(ke: InputEventKey) -> String:
	var seed := _length_type_seed(ke)
	if seed != "":
		return seed
	return str(_DIM_EDIT_EXTRA.get(ke.keycode, ""))


func _is_length_type_key(ke: InputEventKey) -> bool:
	match ke.keycode:
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			return true
		KEY_KP_0, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, \
				KEY_KP_7, KEY_KP_8, KEY_KP_9:
			return true
		KEY_PERIOD, KEY_KP_PERIOD:
			return true
		_:
			return false


func _length_type_seed(ke: InputEventKey) -> String:
	match ke.keycode:
		KEY_0, KEY_KP_0: return "0"
		KEY_1, KEY_KP_1: return "1"
		KEY_2, KEY_KP_2: return "2"
		KEY_3, KEY_KP_3: return "3"
		KEY_4, KEY_KP_4: return "4"
		KEY_5, KEY_KP_5: return "5"
		KEY_6, KEY_KP_6: return "6"
		KEY_7, KEY_KP_7: return "7"
		KEY_8, KEY_KP_8: return "8"
		KEY_9, KEY_KP_9: return "9"
		KEY_PERIOD, KEY_KP_PERIOD: return "."
		_: return ""


## A Select click selects geometry. The hover that preceded it must not leave
## a measure ✕, or the next Esc is spent on "Measure cleared".
func _clear_select_click_measure() -> void:
	if sketch_mode == null or sketch_mode.tool != SketchMode.Tool.SELECT:
		return
	if _dim_edit_owns_keys():
		return
	if measure_overlay != null and not measure_overlay.sketch_measure_blocked:
		measure_overlay.clear_pair()


## True when the open sketch already has committed entities. Esc then saves
## them. An empty sketch (including a dropped first point) still cancels.
func _sketch_has_committed_geometry() -> bool:
	return sketch_mode != null and sketch_mode.sketch != null \
			and not sketch_mode.sketch.entity_ids().is_empty()


func _update_sketch_measure(pos2: Vector2) -> void:
	if measure_overlay == null or sketch_mode == null:
		return
	if _dim_edit_owns_keys() or measure_overlay.sketch_measure_blocked:
		measure_overlay.clear_pair()
		return
	if sketch_mode.tool != SketchMode.Tool.SELECT:
		return
	var eid: String = sketch_mode._nearest_entity_at(pos2)
	if eid == "":
		# Also try pierce points as measure anchors.
		var best_d := SketchMode.PICK_TOLERANCE
		var best_pt: Variant = null
		for ip in sketch_mode.intersection_points:
			var d: float = pos2.distance_to(ip)
			if d < best_d:
				best_d = d
				best_pt = ip
		if best_pt != null:
			measure_overlay.update_sketch_hover("pierce", sketch_mode.to_model(best_pt))
		else:
			measure_overlay.update_sketch_hover("", Vector3.ZERO)
		return
	var mark2: Vector2 = sketch_mode.closest_on_entity(eid, pos2)
	measure_overlay.update_sketch_hover(eid, sketch_mode.to_model(mark2))


func _on_press(pos: Vector2) -> void:
	_pressed = true
	_press_pos = pos
	_last_drag_pos = pos
	_orbit_start_pose = camera.capture_pose() if camera != null else {}
	_press_travel = 0.0
	_drag_mode = DragMode.NONE
	_box_rect = Rect2()
	_pp_preview_dist = 0.0
	_pending_body_move = false
	_pending_instance_move = false
	_pending_move_z_lock = false
	_move_axis_lock = -1
	grab_focus()
	view.clear_hover()

	var ray := _model_ray(pos)
	var hit: Dictionary = view.pick_info(ray[0], ray[1])
	_press_empty = hit.is_empty()
	# A through-hole has no surface. Treat that ray as a hit so release
	# reaches select_ray instead of clearing the selection.
	if _press_empty and view != null and view.hole_feature_along_ray(ray[0], ray[1]) != "":
		_press_empty = false

	# TriBall ring drag only when the press is on the ring the user armed.
	# A face or edge click must still select — the gizmo used to eat it.
	if triball != null and triball.active:
		var tpt: Vector3 = hit["point"] if not hit.is_empty() \
				else _plane_hit(ray[0], ray[1], triball.origin, triball.axis)
		if _press_hits_triball_ring(tpt):
			triball.begin_drag(tpt)
			_press_empty = false
			return

	# Armed Hole Wizard / fillet / chamfer picks: do NOT start push-pull or
	# body-move. Those gestures ate face/edge clicks so the wizard never counted
	# points and chamfer pick never accumulated edges.
	if ops_panel != null and ops_panel.consumes_viewport_pick():
		_press_empty = hit.is_empty()
		return

	# Shift/Ctrl+click is additive selection only — never arms a move/push drag.
	# Ctrl+empty-drag becomes a rubber-band box select in _on_drag.
	if _additive_click:
		return

	# Component instances aren't in the kernel pick — prefer whichever is
	# closer along the ray so an instance in front of a body is grabbable.
	var ihit: Dictionary = view.pick_instance(ray[0], ray[1])
	if not ihit.is_empty() \
			and (hit.is_empty() or float(ihit["distance"]) < float(hit["distance"])):
		var iid: String = ihit["id"]
		if view.selected_instance != iid:
			view.select_instance(iid)
		# Mate-armed: the click is a face pick, not a drag (fixed or floating).
		if assembly_panel != null and assembly_panel.mate_armed():
			assembly_panel.offer_instance_face(iid, str(ihit.get("face", "")))
			_press_empty = false
			return
		# Fixed restraint (SolidWorks Fix): select but do not arm a drag.
		var inst_fixed := false
		for inst in view.doc.instance_list():
			if str(inst.get("id", "")) == iid:
				inst_fixed = bool(inst.get("fixed", false))
				break
		if not inst_fixed:
			_pending_instance_move = true
			_drag_instance_id = iid
			_instance_grab_point = ihit["point"]
			_snap_source_face = _grabbed_connector_face(iid, ihit["point"])
			_snap_target_face = ""
			var inode := view.instance_node(iid)
			_instance_start_xform = inode.transform if inode != null else Transform3D.IDENTITY
		_press_empty = false
		return

	var hit_selected := (not hit.is_empty() and view.selected_body != ""
			and str(hit.get("body", "")) == view.selected_body)

	# Body mesh itself is the move grip. Defer MOVE until past BODY_MOVE_SLOP
	# so a still click or a sub-slop wiggle still drill-selects (face/edge).
	if hit_selected:
		_drag_start_mouse = pos
		_drag_start_point = hit["point"]
		_press_empty = false
		if view.selected_face != "" and hit["face"] == view.selected_face:
			_drag_mode = DragMode.PUSH_PULL
			_drag_normal = view.selected_face_normal()
			_drag_pp_applied = 0.0
			queue_redraw()
		else:
			_pending_body_move = true
			_pending_move_point = hit["point"]
			_pending_move_z_lock = false
			queue_redraw()
		return

	var rotate_handle := _pick_rotate_grip(pos)
	if not rotate_handle.is_empty():
		_begin_rotate(rotate_handle, pos)
		_press_empty = false
		return
	var pp_handle := _pick_push_pull_handle(pos)
	if not pp_handle.is_empty():
		_drag_mode = DragMode.PUSH_PULL
		_drag_normal = pp_handle["normal"]
		_drag_pp_applied = 0.0
		_drag_start_mouse = pos
		_drag_start_point = pp_handle["point"]
		_press_empty = false
		queue_redraw()
		return
	# Leave/approach-plane lift (all bodies) — before face stretch so the
	# tip wins over the outward face arrow on primitives.
	var z_grip := _pick_z_move_grip(pos)
	if not z_grip.is_empty():
		# Same click-vs-drag gate as the body mesh: a tap on the lift must
		# not start a translate (Esc still cancels a real held drag).
		_pending_body_move = true
		_pending_move_point = z_grip["point"]
		_pending_move_z_lock = true
		_press_empty = false
		status.emit("Move lift — drag to leave / approach the active plane")
		return
	var resize_handle := _pick_resize_handle(pos)
	if not resize_handle.is_empty():
		_begin_resize(resize_handle, pos)
		_press_empty = false
		return

	# Empty space: drag will orbit the camera (plain click clears selection).
	if _press_empty:
		return


func _begin_move_body(pos: Vector2, hit_point: Vector3) -> void:
	_drag_mode = DragMode.MOVE_BODY
	_drag_accum = Vector3.ZERO
	_move_delta_base = Vector3.ZERO
	_move_snap_active = {}
	_move_snap_hover_body = ""
	_drag_start_mouse = pos
	_drag_start_point = hit_point
	var bb := view.selection_bbox()
	_move_start_bb = _bb_with_center(bb) if not bb.is_empty() else {}
	_move_start_center = _move_start_bb["center"] if not _move_start_bb.is_empty() else hit_point
	var node := view.body_node(view.selected_body)
	_move_start_node_xform = node.transform if node != null else Transform3D.IDENTITY
	_show_snap_bar()
	if transform_hud != null:
		transform_hud.hide_precision()
		transform_hud.set_move_delta(Vector3.ZERO)
	queue_redraw()


func _begin_rotate(handle: Dictionary, pos: Vector2) -> void:
	_drag_mode = DragMode.ROTATE_BODY
	_rotate_axis = handle["axis"]
	_rotate_center = handle["center"]
	_rotate_angle = 0.0
	_rotate_start_angle = _angle_about_axis(pos, _rotate_axis, _rotate_center)
	var node := view.body_node(view.selected_body)
	_rotate_start_node_xform = node.transform if node != null else Transform3D.IDENTITY
	_drag_start_mouse = pos
	if transform_hud != null:
		transform_hud.hide_move_delta()
		transform_hud.hide_precision()
	queue_redraw()


func _begin_resize(handle: Dictionary, pos: Vector2) -> void:
	_drag_mode = DragMode.RESIZE_BODY
	_drag_start_mouse = pos
	_drag_start_point = handle["point"]
	_resize_signs = handle["signs"]
	_resize_start_min = handle["min"]
	_resize_start_max = handle["max"]
	_resize_min = _resize_start_min
	_resize_max = _resize_start_max
	_resize_distance = 0.0
	_resize_axis_hint = str(handle.get("hint", "Δ"))
	# Radial grips on cyl/cone/sphere grow Ø about the axis — not a one-sided AABB slide.
	if _coupled_resize_axes(_resize_signs).size() >= 2:
		_resize_axis_hint = "ΔØ"
	if transform_hud != null:
		transform_hud.hide_move_delta()
		transform_hud.hide_precision()
	queue_redraw()


func _on_drag(pos: Vector2) -> void:
	_press_travel = maxf(_press_travel, pos.distance_to(_press_pos))
	if triball != null and triball.active and triball._dragging:
		var ray := _model_ray(pos)
		var hit: Dictionary = view.pick_info(ray[0], ray[1])
		var tpt: Vector3 = hit["point"] if not hit.is_empty() \
				else _plane_hit(ray[0], ray[1], triball.origin, triball.axis)
		triball.update_drag(tpt)
		return
	# Body-move dead zone is BODY_MOVE_SLOP (8 px), tighter than orbit slop.
	if _pending_body_move and _drag_mode == DragMode.NONE:
		if not _body_move_gesture_ready(pos):
			return
		_pending_body_move = false
		_begin_move_body(_press_pos, _pending_move_point)
		if _pending_move_z_lock:
			_move_axis_lock = AXIS_Z
			_pending_move_z_lock = false
	if _pending_instance_move and _drag_mode == DragMode.NONE:
		if not _body_move_gesture_ready(pos):
			return
		_pending_instance_move = false
		_drag_mode = DragMode.MOVE_INSTANCE
	# Orbit still uses the larger CLICK_SLOP; a body-move already armed above
	# must apply the live delta even between 8 and 12 px.
	if _drag_mode == DragMode.NONE and pos.distance_to(_press_pos) < CLICK_SLOP:
		return
	# Empty-space drag: orbit (or pan when sketch orientation is locked).
	# Ctrl+empty-drag: rubber-band box select.
	if _drag_mode == DragMode.NONE and _press_empty and _place_kind == "":
		_drag_mode = DragMode.BOX_SELECT if _box_drag else DragMode.ORBIT_VIEW
		# Orbit from the press origin so the first post-slop frame applies real delta.
		_last_drag_pos = _press_pos
	match _drag_mode:
		DragMode.ORBIT_VIEW:
			_last_drag_pos = pos
			if camera != null:
				var pan := Input.is_key_pressed(KEY_SHIFT) or camera.sketch_orientation_locked
				if camera.has_method("drag_from_start"):
					camera.drag_from_start(_orbit_start_pose, _press_pos, pos, pan)
				else:
					var rel := pos - _press_pos
					if pan:
						camera.apply_pose(_orbit_start_pose)
						camera._pan_by(rel.x, rel.y)
					else:
						camera.apply_pose(_orbit_start_pose)
						camera._orbit_by(rel.x, rel.y)
				if pan:
					if camera.sketch_orientation_locked:
						status.emit("Pan (sketch view locked) — zoom with wheel")
					else:
						status.emit("Pan — release Shift to orbit")
				else:
					status.emit("Orbit (empty drag) — two-finger drag or Alt-drag also orbit")
		DragMode.BOX_SELECT:
			_box_rect = Rect2(_press_pos, pos - _press_pos).abs()
			queue_redraw()
		DragMode.MOVE_BODY:
			# Drag on the active plane; Z-lock (lift grip or tap Z) moves along
			# the plane normal; typed HUD can still hop off-plane otherwise.
			_last_drag_pos = pos
			var target: Vector3
			var plane_n := _active_plane_n()
			if _move_axis_lock == AXIS_Z:
				var ray := _model_ray(pos)
				var o: Vector3 = ray[0]
				var d: Vector3 = ray[1]
				var cross_dn := d.cross(plane_n)
				var denom := cross_dn.length_squared()
				if denom < 1e-12:
					return
				var dist := (o - _drag_start_point).dot(cross_dn.cross(d)) / denom
				var planar := _drag_accum - plane_n * _drag_accum.dot(plane_n)
				target = planar + plane_n * dist
			else:
				var gp = _plane_point(pos, _drag_start_point, plane_n)
				var gp0 = _plane_point(_drag_start_mouse, _drag_start_point, plane_n)
				if gp == null or gp0 == null:
					return
				target = gp - gp0
				match _move_axis_lock:
					AXIS_X: target.y = 0.0
					AXIS_Y: target.x = 0.0
				# Preserve typed / prior hop along the plane normal.
				var along := _drag_accum.dot(plane_n)
				target = target - plane_n * target.dot(plane_n) + plane_n * along
			_update_move_snap_hover(pos)
			var snap := _resolve_move_snap(target)
			if not snap.is_empty():
				target = snap["delta"]
			else:
				_move_snap_active = {}
			_apply_live_move(target)
			_update_transport_measure(pos)
			var lock_hint := ""
			match _move_axis_lock:
				AXIS_X: lock_hint = " [X locked]"
				AXIS_Y: lock_hint = " [Y locked]"
				AXIS_Z: lock_hint = " [lift locked]"
			var snap_hint := ""
			if not _move_snap_active.is_empty():
				snap_hint = " [snap %s]" % str(_move_snap_active.get("kind", ""))
			if measure_overlay == null or not measure_overlay.is_showing_pair():
				status.emit("Move Δ (%.2f, %.2f, %.2f)%s%s — tap X/Y/Z to lock axis" \
						% [target.x, target.y, target.z, lock_hint, snap_hint])
			queue_redraw()
		DragMode.ROTATE_BODY:
			var ang := _angle_about_axis(pos, _rotate_axis, _rotate_center)
			_rotate_angle = wrapf(ang - _rotate_start_angle, -PI, PI)
			_apply_live_rotate(_rotate_angle)
			status.emit("Rotate %s: %.1f°" % [_axis_label(_rotate_axis),
					rad_to_deg(_rotate_angle)])
			queue_redraw()
		DragMode.PUSH_PULL:
			var d := _push_pull_distance(pos)
			_pp_preview_dist = d
			var tip := _drag_start_point + _drag_normal * d
			_pp_badge_screen = _model_to_screen(tip)
			status.emit("Push/pull: %.1f mm (release to apply)" % d)
			queue_redraw()
		DragMode.RESIZE_BODY:
			_update_resize_drag(pos)
			queue_redraw()
		DragMode.MOVE_INSTANCE:
			# Live preview on the grabbed instance's horizontal plane.
			var plane_z := _instance_grab_point.z
			var gp = _horizontal_plane_point(pos, plane_z)
			var gp0 = _horizontal_plane_point(_press_pos, plane_z)
			if gp == null or gp0 == null:
				return
			var delta: Vector3 = gp - gp0
			var inode := view.instance_node(_drag_instance_id)
			if inode != null:
				inode.transform = Transform3D(_instance_start_xform.basis,
						_instance_start_xform.origin + delta)
			# Magnet: a connector under the cursor lights up and claims the drop.
			_update_snap_target(pos)
			if _snap_target_face != "":
				status.emit("Release to fasten onto the highlighted connector")
			else:
				status.emit("Move instance Δ (%.1f, %.1f) — release re-solves mates"
						% [delta.x, delta.y])


## Window (left-to-right) is blue; crossing (right-to-left) differs by the fill.
## The edge is the same blue in both. `_draw` and the automation bridge both
## read this so the colours cannot drift.
var box_colours_override: Variant = null


func box_colours(crossing: bool) -> Dictionary:
	if box_colours_override is Dictionary:
		return box_colours_override
	var fill := Color(0.35, 0.6, 0.95, 0.18)
	var edge := Color(0.35, 0.6, 0.95, 0.85)
	if crossing:
		fill = Color(0.35, 0.85, 0.45, 0.18)
	return {"fill": fill, "edge": edge}


func _draw() -> void:
	if (_drag_mode == DragMode.BOX_SELECT or _sketch_box_active) and _box_rect.size != Vector2.ZERO:
		var cols: Dictionary = box_colours(_sketch_box_active and _sketch_box_crossing)
		draw_rect(_box_rect, cols["fill"], true)
		draw_rect(_box_rect, cols["edge"], false, 1.0)
	_draw_selection_gizmos()
	if _drag_mode == DragMode.PUSH_PULL and absf(_pp_preview_dist) > 1e-3:
		_draw_push_pull_preview()
	# Measure chrome last so it sits above other 2D/3D viewport chrome.
	_draw_measure_overlay()


## True while a body/face mod or camera drag is active.
func _is_modifying() -> bool:
	return _drag_mode != DragMode.NONE or _pending_body_move or _pending_instance_move


## Measure chrome stays up during place and body move (same marks); other mods hide it.
func _hide_measure_chrome() -> bool:
	if _place_kind != "":
		return false
	if _drag_mode == DragMode.MOVE_BODY or _pending_body_move:
		return false
	if _drag_mode != DragMode.NONE or _pending_instance_move:
		return true
	return false


## Screen-space measure dims: fixed size (~1/40 viewport height), always on top.
## Hidden during stretch/rotate/pull/orbit; kept during place and body move.
func _draw_measure_overlay() -> void:
	if measure_overlay == null or camera == null or model_space == null:
		return
	if _hide_measure_chrome():
		return
	if measure_overlay.sketch_mode != null and measure_overlay.sketch_mode.active \
			and not measure_overlay.sketch_gate_open:
		return
	var font_px := maxi(int(round(size.y * MeasureOverlay.SCREEN_FRAC)), 10)
	var mark_half := float(font_px) * 0.45
	var tick := float(font_px) * 0.28
	var line_w := maxf(font_px * 0.08, 1.25)
	var font := ThemeDB.fallback_font

	for seg in measure_overlay.segments:
		var a := _model_to_screen(seg["a"])
		var b := _model_to_screen(seg["b"])
		var col: Color = seg["color"]
		if camera.is_position_behind(model_space.to_global(seg["a"])) \
				and camera.is_position_behind(model_space.to_global(seg["b"])):
			continue
		draw_line(a, b, col, line_w, true)
		var ab := b - a
		if ab.length_squared() > 1.0:
			var n := Vector2(-ab.y, ab.x).normalized() * tick
			draw_line(a - n, a + n, col, line_w, true)
			draw_line(b - n, b + n, col, line_w, true)

	for m in measure_overlay.marks:
		var p: Vector3 = m["p"]
		if camera.is_position_behind(model_space.to_global(p)):
			continue
		var s := _model_to_screen(p)
		var col2: Color = m["color"]
		draw_line(s + Vector2(-mark_half, -mark_half), s + Vector2(mark_half, mark_half),
				col2, line_w * 1.35, true)
		draw_line(s + Vector2(-mark_half, mark_half), s + Vector2(mark_half, -mark_half),
				col2, line_w * 1.35, true)

	# Project labels, then push overlapping plates apart in screen space.
	var plates: Array = []  # {rect, text, color}
	for lab in measure_overlay.labels:
		var lp: Vector3 = lab["p"]
		if camera.is_position_behind(model_space.to_global(lp)):
			continue
		var sp := _model_to_screen(lp)
		var text: String = lab["text"]
		var col3: Color = lab["color"]
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px)
		var pad := Vector2(font_px * 0.22, font_px * 0.12)
		var rect := Rect2(sp - Vector2(tw.x * 0.5, tw.y * 0.65) - pad, tw + pad * 2.0)
		# Prefer a stable order (diagonal first, then Δx/Δy/Δz) so nudges are predictable.
		var rank: int = int(lab.get("rank", 9))
		plates.append({"rect": rect, "text": text, "color": col3, "rank": rank})
	plates.sort_custom(func(a, b): return int(a["rank"]) < int(b["rank"]))
	var placed: Array[Rect2] = []
	var step := float(font_px) * 0.95
	for plate in plates:
		var rect: Rect2 = plate["rect"]
		for _i in range(16):
			var clash := false
			for other in placed:
				if rect.grow(3.0).intersects(other):
					clash = true
					break
			if not clash:
				break
			rect.position.y += step
			# Alternate sideways after a few vertical steps so stacks fan out.
			if _i == 4 or _i == 9:
				rect.position.x += step * (1.0 if (_i % 2) == 0 else -1.0)
		placed.append(rect)
		draw_rect(rect, Color(0.06, 0.07, 0.09, 0.72), true)
		draw_string(font, rect.position + Vector2(rect.size.x * 0.5 - font.get_string_size(
				plate["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x * 0.5,
				font_px * 0.78),
				plate["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, plate["color"])


func _clear_box_band() -> void:
	_box_rect = Rect2()
	if _drag_mode == DragMode.BOX_SELECT:
		_drag_mode = DragMode.NONE
	queue_redraw()


## Stored rotation of an instance as [axis: Vector3, angle_deg: float].
func _instance_rotation(instance_id: String) -> Array:
	for inst in view.doc.instance_list():
		if str(inst["id"]) == instance_id:
			return [inst["rotation_axis"], inst["rotation_angle_deg"]]
	return [Vector3(0, 0, 1), 0.0]


func _push_pull_distance(pos: Vector2) -> float:
	# Distance along the face normal: closest approach between the screen ray
	# and the line (start_point, normal).
	var ray := _model_ray(pos)
	var o: Vector3 = ray[0]
	var d: Vector3 = ray[1]
	var p := _drag_start_point
	var n := _drag_normal
	var cross_dn := d.cross(n)
	var denom := cross_dn.length_squared()
	if denom < 1e-12:
		return 0.0
	return (o - p).dot(cross_dn.cross(d)) / denom


func _on_release(pos: Vector2) -> void:
	# Duplicate / late mouse-up after a lost-up was already finished as a click.
	if not _pressed:
		return
	_pressed = false
	_press_travel = maxf(_press_travel, pos.distance_to(_press_pos))
	if triball != null and triball.active and triball._dragging:
		triball.end_drag()
		_box_drag = false
		_additive_click = false
		_press_empty = false
		_press_travel = 0.0
		return
	# Trackpads often jitter past a few pixels during a "click". Treat small travel
	# as a click for select / deselect; real empty-orbit needs more motion.
	var was_click := _press_travel < CLICK_SLOP
	match _drag_mode:
		DragMode.ORBIT_VIEW:
			_drag_mode = DragMode.NONE
			var keep_additive := _additive_click
			_box_drag = false
			_additive_click = false
			_press_empty = false
			# Empty-space travel below ORBIT_CLICK_SLOP is still a deselect
			# click (trackpad jitter); a real tumble keeps selection like peers.
			if _press_travel < ORBIT_CLICK_SLOP and not keep_additive:
				view.clear_selection()
				# Deselect keeps a live PropertyPanel preview (no OK). Do not
				# shout Selection cleared over that keep (walk 1 A13: click-away
				# after typing 14).
				if not _commit_property_panel_on_deselect():
					status.emit("Selection cleared")
			_press_travel = 0.0
			return
		DragMode.BOX_SELECT:
			_box_rect = Rect2(_press_pos, pos - _press_pos).abs()
			view.select_in_rect(_box_rect, camera, model_space, _additive_click)
			if view.selection_size() > 1:
				status.emit("%d selected" % view.selection_size())
			elif view.selection_size() == 1:
				status.emit("Selected body " + view.selected_body.left(8))
			else:
				status.emit("Selection cleared")
			_clear_box_band()
			_box_drag = false
			_additive_click = false
			_press_travel = 0.0
			return
		DragMode.MOVE_BODY:
			if not _body_click_release() and _drag_accum.length() > 1e-6:
				# Reset live preview, then commit absolute Δ from pre-drag pose.
				var node := view.body_node(view.selected_body)
				if node != null:
					node.transform = _move_start_node_xform
				if view.move_selected(_drag_accum):
					_move_delta_base = _drag_accum
					status.emit("Moved body")
					if transform_hud != null:
						transform_hud.show_move_delta(_drag_accum)
				else:
					status.emit("Move failed")
			elif view.selected_body != "":
				view.refresh()
				if transform_hud != null:
					transform_hud.hide_move_delta()
			_drag_mode = DragMode.NONE
			_move_snap_active = {}
			_move_snap_hover_body = ""
			_move_start_bb = {}
			_hide_snap_bar_unless_placing()
			_box_drag = false
			_additive_click = false
			_refresh_transform_hud()
			# Resume idle transport measure against the committed pose.
			if measure_overlay != null:
				_update_transport_measure(pos)
			queue_redraw()
			_press_travel = 0.0
			return
		DragMode.ROTATE_BODY:
			if not was_click and absf(_rotate_angle) > 1e-4:
				var node_r := view.body_node(view.selected_body)
				if node_r != null:
					node_r.transform = _rotate_start_node_xform
				if view.rotate_selected(_rotate_center, _rotate_axis, _rotate_angle):
					status.emit("Rotated %.1f° about %s" % [
							rad_to_deg(_rotate_angle), _axis_label(_rotate_axis)])
					_precision_kind = "rotate"
					_precision_rotate_axis = _rotate_axis
					_precision_rotate_center = _rotate_center
					_show_precision_after_drag(rad_to_deg(_rotate_angle),
							"Δ° %s" % _axis_label(_rotate_axis), "°")
				else:
					status.emit("Rotate failed")
			elif view.selected_body != "":
				view.refresh()
			_drag_mode = DragMode.NONE
			_box_drag = false
			_additive_click = false
			_refresh_transform_hud()
			queue_redraw()
			_press_travel = 0.0
			return
		DragMode.PUSH_PULL:
			# A still click on the selected face is drill-select, not a push.
			# Near an edge (2.5 mm) that becomes the edge; otherwise the face stays.
			if was_click:
				var edge_ray := _model_ray(_press_pos)
				var edge_hit: Dictionary = view.pick_info(edge_ray[0], edge_ray[1])
				if not edge_hit.is_empty():
					var edge_id := view.edge_near_point(str(edge_hit.get("body", "")), \
							edge_hit.get("point", Vector3.ZERO), 2.5, camera)
					if edge_id != "" and edge_id != view.selected_edge:
						view.select_edge(str(edge_hit.get("body", "")), edge_id)
						status.emit("Selected edge " + edge_id.left(8))
						_pp_preview_dist = 0.0
						_drag_mode = DragMode.NONE
						_box_drag = false
						_additive_click = false
						_press_empty = false
						_press_travel = 0.0
						_refresh_transform_hud()
						queue_redraw()
						return
				_pp_preview_dist = 0.0
				_drag_mode = DragMode.NONE
				_box_drag = false
				_additive_click = false
				_press_empty = false
				_press_travel = 0.0
				queue_redraw()
				return
			var dist := _push_pull_distance(pos)
			if absf(dist) > 1e-3:
				if view.push_pull_selected(dist):
					status.emit("Push/pull %.1f mm applied" % dist)
					_show_precision_after_drag(dist, "Δ push")
				else:
					status.emit("Push/pull failed (planar faces only for now)")
			_pp_preview_dist = 0.0
			_drag_mode = DragMode.NONE
			_box_drag = false
			_additive_click = false
			_refresh_transform_hud()
			queue_redraw()
			_press_travel = 0.0
			return
		DragMode.RESIZE_BODY:
			if not was_click and absf(_resize_distance) > 1e-3:
				_commit_resize()
			_drag_mode = DragMode.NONE
			_box_drag = false
			_additive_click = false
			queue_redraw()
			_press_travel = 0.0
			return
		DragMode.MOVE_INSTANCE:
			var inode := view.instance_node(_drag_instance_id)
			var inst_click := was_click or _body_click_release()
			# Dropped on a connector: fasten there instead of leaving it loose.
			if not inst_click and inode != null and _snap_on_drop():
				_drag_mode = DragMode.NONE
				_drag_instance_id = ""
				_box_drag = false
				_additive_click = false
				_press_travel = 0.0
				return
			# A jointed part has one degree of freedom; the drag drives it.
			if not inst_click and inode != null and _drive_joint_from_drag(pos):
				_drag_mode = DragMode.NONE
				_drag_instance_id = ""
				_box_drag = false
				_additive_click = false
				_press_travel = 0.0
				return
			if not inst_click and inode != null:
				var rot := _instance_rotation(_drag_instance_id)
				if view.doc.set_instance_transform(_drag_instance_id,
						inode.transform.origin, rot[0], rot[1]):
					# Peer feel: drop the instance, then mates pull it home.
					var had_mates: bool = view.doc.mate_list().size() > 0
					var solved: bool = view.doc.solve_mates() if had_mates else true
					view.refresh()
					if had_mates:
						status.emit("Instance moved — mates re-solved" if solved
								else "Instance moved — mate solve FAILED")
					else:
						status.emit("Instance moved")
				else:
					inode.transform = _instance_start_xform
					status.emit("Move instance failed")
			_drag_mode = DragMode.NONE
			_drag_instance_id = ""
			_box_drag = false
			_additive_click = false
			_press_travel = 0.0
			return
	# Press landed on an instance but never travelled: keep it selected.
	if _pending_instance_move:
		_pending_instance_move = false
		_drag_mode = DragMode.NONE
		_box_drag = false
		_additive_click = false
		_press_empty = false
		_press_travel = 0.0
		status.emit("Instance selected — drag to move (mates re-solve on release)")
		return
	# No drag gesture was armed (or pending move never started): resolve selection.
	_pending_body_move = false
	_drag_mode = DragMode.NONE
	# Pads sit on faces — prefer a pad hit even when the body ray is non-empty,
	# otherwise face-hosted pads are unclickable under the solid.
	# An armed fillet/chamfer/hole pick must hit the solid, not reopen the pad.
	if was_click and _click_hits_pad():
		return
	var armed_pick := ops_panel != null and ops_panel.consumes_viewport_pick()
	if _press_empty and not armed_pick:
		if not _additive_click:
			view.clear_selection()
			if not _commit_property_panel_on_deselect():
				status.emit("Selection cleared")
			_box_drag = false
			_additive_click = false
			_press_empty = false
			_press_travel = 0.0
			return
	# Prefer the press ray so a tiny slide off the body still selects it.
	var ray := _model_ray(_press_pos)
	# Armed geometry picks (Hole Wizard / Fillet edges / …) must NOT go through
	# select_ray face-refine — that clears accumulated edges mid-pick. An empty
	# press while armed keeps the set (silhouette pick or a named miss).
	if armed_pick:
		# Front sits inside a mid-plane solid. Face-on origin-plane hits win
		# over the body so Feature Mirror can take the Front datum.
		if _try_mirror_origin_plane(ray):
			_box_drag = false
			_additive_click = false
			_press_empty = false
			_press_travel = 0.0
			return
		var hit: Dictionary = view.pick_info(ray[0], ray[1])
		if not hit.is_empty():
			ops_panel.handle_viewport_pick(
				str(hit.get("body", "")), str(hit.get("face", "")),
				hit.get("point", Vector3.ZERO) as Vector3, _additive_click)
		else:
			ops_panel.handle_viewport_miss(_press_pos, get_viewport().get_camera_3d())
		_box_drag = false
		_additive_click = false
		_press_empty = false
		_press_travel = 0.0
		return
	if view.select_ray(ray[0], ray[1], _additive_click):
		if view.selection_size() > 1:
			status.emit("%d selected" % view.selection_size())
		else:
			var level := "body"
			var picked_id := view.selected_body
			if view.selected_edge != "":
				level = "edge"
				picked_id = view.selected_edge
			elif view.selected_face != "":
				level = "face"
				picked_id = view.selected_face
			status.emit("Selected %s %s" % [level, picked_id.left(8)])
	elif not _additive_click:
		# Deselect keeps PropertyPanel live-preview edits (no OK button).
		if not _commit_property_panel_on_deselect():
			status.emit("Selection cleared")
	_box_drag = false
	_additive_click = false
	_press_empty = false
	_press_travel = 0.0


## Ctrl/Cmd (or Shift) click on a sketch pad selects it for Merge sketches.
## A plain click never reopens a sketch — it falls through to body/face
## selection. An armed fillet/chamfer/hole pick must hit the solid instead.
## Returns true when the click was consumed by a pad.
func _click_hits_pad() -> bool:
	if not _additive_click:
		return false
	var armed_pick := ops_panel != null and ops_panel.consumes_viewport_pick()
	if armed_pick or view.sketch_pads == null:
		return false
	if sketch_mode != null and sketch_mode.active:
		return false
	var pad_ray := _model_ray(_press_pos)
	var pad_hit: Dictionary = view.pick_info(pad_ray[0], pad_ray[1])
	var pad_fid: String = view.sketch_pads.pick_pad_visible(
			pad_ray[0], pad_ray[1], _solid_hit_t(pad_ray, pad_hit), true)
	if pad_fid == "":
		return false
	sketch_pad_clicked.emit(pad_fid, _additive_click)
	_box_drag = false
	_additive_click = false
	_press_empty = false
	_press_travel = 0.0
	return true


## True when a live PropertyPanel preview was kept (panel was open).
func _commit_property_panel_on_deselect() -> bool:
	var main_n: Node = _find_main()
	if main_n == null or main_n.timeline == null:
		return false
	var pp = main_n.timeline.property_panel
	if pp == null or not pp.visible:
		return false
	pp.dismiss_keep_preview()
	return true


func _sync_dof_after_part_history() -> void:
	var main_n := _find_main()
	if main_n != null and main_n.has_method("_sync_dof_after_part_history"):
		main_n._sync_dof_after_part_history()


func _status_sketch_undo() -> void:
	var label := sketch_mode.undo()
	status.emit("Nothing to undo" if label == "" else "Undo: " + label)


func _status_sketch_redo() -> void:
	var label := sketch_mode.redo()
	status.emit("Nothing to redo" if label == "" else "Redo: " + label)


func _gui_key(event: InputEventKey) -> bool:
	if not event.pressed:
		return false
	# Digits / view keys must not fire while a spinbox or line edit has focus
	# (Wave 6.1 — typing H=1.2 must stick).
	if SxUi.numeric_field_focused(get_viewport()) \
			and not event.ctrl_pressed and not event.meta_pressed:
		match event.keycode:
			KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, \
			KEY_PERIOD, KEY_MINUS, KEY_W, KEY_H, KEY_D, KEY_F, KEY_X, KEY_Y, KEY_Z, \
			KEY_K, KEY_G, KEY_S, KEY_I, KEY_SPACE:
				return false
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			# A Radius / other numeric field owns Enter: commit the number,
			# do not apply the armed fillet. Viewport focus is what applies.
			if SxUi.numeric_field_focused(get_viewport()):
				return false
			if ops_panel != null and ops_panel.try_commit_pending():
				return true
		KEY_ESCAPE:
			# Sketch Esc is handled in _sketch_input; do not steal it.
			if sketch_mode != null and sketch_mode.active:
				return false
			if ops_panel != null and ops_panel.cancel_pending_pick():
				clear_hole_markers()
				return true
			var main_n := _find_main()
			# PropertyPanel: Esc cancels — also via main.cancel_property_panel.
			if main_n != null and main_n.has_method("cancel_property_panel") \
					and main_n.cancel_property_panel():
				status.emit("Edits cancelled")
				return true
			# Measure pair is its own layer and must not also drop the selection.
			if measure_overlay != null and measure_overlay.has_anchor():
				measure_overlay.clear_pair()
				status.emit("")
				return true
			# One Esc drops a focused field, an armed TriBall, and the selection.
			if cancel_stack():
				get_viewport().set_input_as_handled()
				return true
			# Dismiss Timeline / Variables when visible (user-toggled).
			if main_n != null:
				var hid := false
				if main_n.get("show_timeline") == true:
					main_n.show_timeline = false
					hid = true
				if main_n.get("show_variables") == true:
					main_n.show_variables = false
					hid = true
				if hid:
					if main_n.has_method("_sync_view_menu_checks"):
						main_n._sync_view_menu_checks()
					main_n._update_panel_visibility()
					status.emit("Panels hidden (View ▸ Timeline / Variables to show)")
					return true
			# Temporary HUD overlays only. Persistent W/H/D stays until
			# selection clears (or place cancels via `_input`). PR #31 moved
			# Δ-move into its own panel — dismiss that / precision, not dims.
			if transform_hud != null:
				if transform_hud._precision_row.visible:
					transform_hud.hide_precision()
					return true
				if transform_hud.is_move_delta_visible() or transform_hud._move_row.visible:
					transform_hud.hide_move_delta()
					return true
			if _orient_popup != null and _orient_popup.visible:
				_orient_popup.hide()
				return true
			if _drag_mode == DragMode.BOX_SELECT or (_pressed and _press_empty and _box_rect.size != Vector2.ZERO):
				_pressed = false
				_clear_box_band()
				_box_drag = false
				_additive_click = false
				_press_empty = false
				status.emit("")
				return true
			if _place_kind != "":
				_disarm_place(true)
				return true
			if _picking_active_plane:
				cancel_pick_active_plane()
				return true
			return false
		KEY_DELETE, KEY_BACKSPACE:
			return _delete_selection()
		KEY_C:
			if event.ctrl_pressed:
				var n := view.copy_selection()
				if n > 0:
					status.emit("Copied %d" % n if n > 1 else "Copied")
				else:
					status.emit("Copy needs a selection")
				return true
		KEY_X:
			if event.ctrl_pressed:
				var n := view.cut_selection()
				if n > 0:
					status.emit("Cut %d" % n if n > 1 else "Cut")
				else:
					status.emit("Nothing to cut")
				_refresh_transform_hud()
				_refresh_selection_strip()
				return true
		KEY_A:
			if event.ctrl_pressed or event.meta_pressed:
				# A focused spin / line edit owns Ctrl+A (select its text).
				if SxUi.numeric_field_focused(get_viewport()) or _text_field_has_focus():
					return false
				return _select_all()
		KEY_V:
			if event.ctrl_pressed:
				if event.shift_pressed:
					paste_special_requested.emit()
					return true
				var made: Array = view.paste_clipboard()
				if made.is_empty():
					status.emit("Clipboard empty")
				else:
					status.emit("Pasted %d" % made.size() if made.size() > 1 else "Pasted")
				_refresh_transform_hud()
				_refresh_selection_strip()
				return true
		KEY_Z:
			if event.ctrl_pressed:
				if _shortcut_blocked_by_numeric_edit(event):
					return false
				if sketch_mode != null and sketch_mode.active:
					if event.shift_pressed:
						_status_sketch_redo()
					else:
						_status_sketch_undo()
					return true
				if event.shift_pressed:
					view.redo()
					_sync_dof_after_part_history()
					status.emit("Redo")
				else:
					view.undo()
					_sync_dof_after_part_history()
					status.emit("Undo")
				return true
		KEY_Y:
			if event.ctrl_pressed:
				if _shortcut_blocked_by_numeric_edit():
					return false
				if sketch_mode != null and sketch_mode.active:
					_status_sketch_redo()
					return true
				view.redo()
				_sync_dof_after_part_history()
				status.emit("Redo")
				return true
		KEY_W:
			if not event.ctrl_pressed:
				var mode: int = view.cycle_display_mode()
				status.emit("Display: " + ["Shaded", "Shaded + Edges", "Wireframe"][mode])
				return true
		KEY_K:
			if not event.ctrl_pressed:
				toggle_section()
				return true
		KEY_G:
			if not event.ctrl_pressed and world_gizmos != null:
				world_gizmos.set_grid_visible(not world_gizmos.grid_visible)
				status.emit("Grid " + ("on" if world_gizmos.grid_visible else "off"))
				return true
		KEY_H:
			if not event.ctrl_pressed:
				if event.shift_pressed:
					view.unhide_all()
					status.emit("All shown")
				else:
					var ids := _selected_body_ids()
					for id in ids:
						view.set_body_hidden(id, true)
					status.emit("%d hidden" % ids.size())
				return true
		KEY_I:
			if not event.ctrl_pressed:
				var ids := _selected_body_ids()
				view.isolate(ids)
				status.emit("All shown" if ids.is_empty() else "Isolated")
				return true
		KEY_S:
			if not event.ctrl_pressed and _place_kind == "" \
					and (sketch_mode == null or not sketch_mode.active):
				_open_marking_menu(get_global_mouse_position())
				return true
		KEY_SPACE:
			# SolidWorks Spacebar / Onshape S-lite: orientation + named views.
			if not event.ctrl_pressed and _place_kind == "" \
					and (sketch_mode == null or not sketch_mode.active):
				_show_orient_popup()
				return true
		KEY_O:
			# Hole shortcuts (command_registry). Ctrl+O is File→Open on main;
			# Ctrl+Shift+O arms Hole Wizard.
			if sketch_mode != null and sketch_mode.active:
				return false
			if ops_panel == null:
				return false
			if event.ctrl_pressed and event.shift_pressed:
				ops_panel._arm_hole_wizard()
				return true
			if event.ctrl_pressed:
				return false
			if event.shift_pressed:
				ops_panel._arm_hole()
				return true
			return ops_panel._apply_hole()
	return false


## Unique body ids from the current selection (bodies / face+edge owners).
func _selected_body_ids() -> Array:
	var ids: Array = []
	for b in view.selected_bodies:
		if not ids.has(b):
			ids.append(b)
	if view.selected_body != "" and not ids.has(view.selected_body):
		ids.append(view.selected_body)
	return ids


## Ctrl+A: select all faces on the primary body (one big surface selection),
## or every body when nothing is selected. Import meshes stay one body selection
## (scale stays available) — that *is* "select all" for an STL drop.
func _select_all() -> bool:
	if sketch_mode != null and sketch_mode.active:
		var n := sketch_mode.select_all_entities()
		_emit_sketch_select_status(n)
		return true
	if view.selected_body != "":
		if view.is_import_body(view.selected_body):
			view.select_entity(view.selected_body, "")
			status.emit("Selected imported body")
			_refresh_transform_hud()
			_refresh_selection_strip()
			return true
		var n := view.select_all_faces(view.selected_body)
		if n > 0:
			status.emit("Selected all %d faces" % n)
			_refresh_transform_hud()
			_refresh_selection_strip()
			return true
		view.select_entity(view.selected_body, "")
		status.emit("Selected body")
		_refresh_transform_hud()
		return true
	var n2 := view.select_all_bodies()
	status.emit("Selected %d bodies" % n2 if n2 > 0 else "Nothing to select")
	_refresh_transform_hud()
	_refresh_selection_strip()
	return true


func _on_view_selection_changed(_body: String, _face: String) -> void:
	_refresh_transform_hud()
	_refresh_selection_strip()
	# Empty-ground click and deselect both come through here. A hover ✕
	# on the head rim and a leftover 0.00 bound label must not survive.
	if measure_overlay != null:
		measure_overlay.clear_pair()
	queue_redraw()


func _on_view_document_changed() -> void:
	_refresh_transform_hud()
	_refresh_selection_strip()
	if measure_overlay != null:
		measure_overlay.clear_all()
		measure_overlay.refresh_bounds()
	queue_redraw()


func _apply_live_move(delta: Vector3) -> void:
	_drag_accum = delta
	var node := view.body_node(view.selected_body)
	if node != null:
		node.transform = _move_start_node_xform.translated(delta)
	if transform_hud != null:
		transform_hud.set_move_delta(delta)


func _apply_live_rotate(angle: float) -> void:
	var node := view.body_node(view.selected_body)
	if node == null:
		return
	var R := Basis(_rotate_axis.normalized(), angle)
	var c := _rotate_center
	var origin0: Vector3 = _rotate_start_node_xform.origin
	var basis0: Basis = _rotate_start_node_xform.basis
	node.transform = Transform3D(R * basis0, c + R * (origin0 - c))


func _refresh_transform_hud() -> void:
	if transform_hud == null:
		return
	if sketch_mode != null and sketch_mode.active:
		transform_hud.hide_dims()
		transform_hud.hide_precision()
		transform_hud.hide_move_delta()
		return
	if _place_kind != "":
		var center := _screen_center()
		var target := _place_target(center)
		# Place keeps absolute X/Y/Z + W×H×D blanks for typed fine-tune.
		transform_hud.show_dims(target["point"], place_size, true)
		return
	# Idle selection: keep W×H×D for primitives / imports so a placed box
	# stays editable. Move/stretch blanks stay up on their own.
	if view.selected_body == "" or view.selection_size() != 1:
		transform_hud.hide_dims()
		transform_hud.hide_precision()
		transform_hud.hide_move_delta()
		return
	var bb := view.selection_bbox()
	if bb.is_empty():
		transform_hud.hide_dims()
		return
	if view.is_scalable_body(view.selected_body):
		transform_hud.show_dims(bb["center"], bb["size"], true)
		return
	transform_hud.hide_dims()
	transform_hud.set_values(bb["center"], bb["size"], false)


func _on_hud_position(pos: Vector3) -> void:
	if _place_kind != "":
		# Jump the ghost floor to the typed position (on the active plane).
		if _place_ghost != null:
			_place_ghost.transform = _ghost_world_xform(_place_kind, _snap_on_active_plane(pos))
			_update_place_measure(_screen_center())
		return
	if view.selected_body == "":
		return
	var bb := view.selection_bbox()
	if bb.is_empty():
		return
	var delta: Vector3 = pos - bb["center"]
	if delta.length() < 1e-6:
		return
	view.move_selected(delta)
	_refresh_transform_hud()


func _on_hud_size(size: Vector3) -> void:
	if _place_kind != "":
		# Keep the ghost's floor contact while rebuilding the mesh.
		var floor_pt := active_plane_origin
		if _place_ghost != null:
			floor_pt = _place_ghost.position - _ghost_sit_offset(_place_kind)
		place_size = size
		if _place_ghost != null:
			_apply_ghost_mesh(_place_ghost, _place_kind, place_size)
			_place_ghost.transform = _ghost_world_xform(_place_kind, floor_pt)
			_update_place_measure(_screen_center())
		return
	if view.selected_body == "":
		return
	if view.is_import_body(view.selected_body):
		_apply_import_hud_size(size)
		return
	if not view.is_primitive_body(view.selected_body):
		return
	var bb := view.selection_bbox()
	if bb.is_empty():
		return
	size = _equalize_hud_size_for_primitive(view.selected_body, size)
	var center: Vector3 = bb["center"]
	var half := size * 0.5
	if view.resize_primitive_aabb(view.selected_body, center - half, center + half):
		status.emit("Size → %.1f × %.1f × %.1f" % [size.x, size.y, size.z])
	_refresh_transform_hud()


## Map a HUD size edit onto uniform import scale (max-extent ratio).
func _apply_import_hud_size(size: Vector3) -> void:
	var bb := view.selection_bbox()
	if bb.is_empty():
		return
	var old: Vector3 = bb["size"]
	var old_ext := maxf(old.x, maxf(old.y, old.z))
	var new_ext := maxf(size.x, maxf(size.y, size.z))
	if old_ext < 1e-6 or new_ext < 1e-6:
		return
	var params := view.feature_params(view.selected_body)
	var cur := float(params.get("scale", 1.0))
	var next := cur * (new_ext / old_ext)
	if absf(next - cur) < 1e-9:
		return
	if view.set_import_scale(view.selected_body, next):
		status.emit("Scale → %.4g" % next)
	_refresh_transform_hud()


## Cylinder/cone need equal radial AABB sides; sphere is isotropic.
func _equalize_hud_size_for_primitive(body_id: String, size: Vector3) -> Vector3:
	var params := view.feature_params(body_id)
	var kind := str(params.get("kind", "box"))
	if kind == "sphere":
		var d := maxf(size.x, maxf(size.y, size.z))
		return Vector3(d, d, d)
	if kind != "cylinder" and kind != "cone":
		return size
	var z := DocumentView._param_vec3(params, "z_dir", Vector3(0, 0, 1))
	var axis := DocumentView._dominant_axis(z)
	var a := (axis + 1) % 3
	var b := (axis + 2) % 3
	var diam := maxf(size[a], size[b])
	size[a] = diam
	size[b] = diam
	return size


func _on_hud_move_delta(delta: Vector3) -> void:
	if view.selected_body == "":
		return
	if _drag_mode == DragMode.MOVE_BODY:
		# Typed ΔZ hops off-plane while mouse still drives XY.
		_apply_live_move(delta)
		return
	# Post-drag refine: apply correction past the last committed Δ.
	var corr := delta - _move_delta_base
	if corr.length() < 1e-6:
		return
	if view.move_selected(corr):
		_move_delta_base = delta
		status.emit("Move Δ → (%.2f, %.2f, %.2f)" % [delta.x, delta.y, delta.z])
	_refresh_transform_hud()
	if transform_hud != null:
		transform_hud.set_move_delta(delta)


func _on_hud_precision(distance: float) -> void:
	if view.selected_body == "":
		return
	if _precision_kind == "rotate":
		var wanted := deg_to_rad(distance)
		var corr := wanted - deg_to_rad(_precision_base)
		if absf(corr) < 1e-6:
			return
		if view.rotate_selected(_precision_rotate_center, _precision_rotate_axis, corr):
			_precision_base = distance
			status.emit("Rotated to %.2f°" % distance)
		_refresh_transform_hud()
		return
	if not view.is_primitive_body(view.selected_body):
		return
	_apply_precision_resize(distance)


func _apply_precision_resize(distance: float) -> void:
	_resize_start_min = _precision_min
	_resize_start_max = _precision_max
	_resize_signs = _precision_signs
	_apply_resize_delta(distance)
	var mn := _resize_min
	var mx := _resize_max
	for axis in range(3):
		if mx[axis] - mn[axis] < 0.1:
			status.emit("Size too small")
			return
	if view.resize_primitive_aabb(view.selected_body, mn, mx):
		_precision_base = distance
		status.emit("Resized to Δ %.2f mm" % distance)
	_refresh_transform_hud()


func _show_precision_after_drag(distance: float, hint: String, unit := "mm") -> void:
	_precision_base = distance
	if transform_hud == null:
		return
	transform_hud.show_precision(distance, hint, unit)


func _model_to_screen(model_pt: Vector3) -> Vector2:
	var world: Vector3 = model_space.to_global(model_pt)
	return camera.unproject_position(world)


## Pick an AABB face stretch handle near `screen_pos` (primitives only).
## Pick points sit just outside each face so a grab can miss the mesh
## (body hits always XY-move — see `_on_press`).
func _pick_resize_handle(screen_pos: Vector2) -> Dictionary:
	if view.selected_body == "" or not view.is_primitive_body(view.selected_body):
		return {}
	if view.selection_size() != 1:
		return {}
	var bb := view.selection_bbox()
	if bb.is_empty():
		return {}
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var pad := maxf(maxf(bb["size"].x, bb["size"].y), bb["size"].z) * 0.06 + 2.0
	var best := {}
	var best_d := HANDLE_PX
	var face_handles := [
		{"point": Vector3(mx.x, (mn.y + mx.y) * 0.5, (mn.z + mx.z) * 0.5),
			"signs": Vector3(1, 0, 0), "hint": "ΔX"},
		{"point": Vector3(mn.x, (mn.y + mx.y) * 0.5, (mn.z + mx.z) * 0.5),
			"signs": Vector3(-1, 0, 0), "hint": "ΔX"},
		{"point": Vector3((mn.x + mx.x) * 0.5, mx.y, (mn.z + mx.z) * 0.5),
			"signs": Vector3(0, 1, 0), "hint": "ΔY"},
		{"point": Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5),
			"signs": Vector3(0, -1, 0), "hint": "ΔY"},
		{"point": Vector3((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mx.z),
			"signs": Vector3(0, 0, 1), "hint": "ΔZ"},
		{"point": Vector3((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z),
			"signs": Vector3(0, 0, -1), "hint": "ΔZ"},
	]
	for h in face_handles:
		var signs: Vector3 = h["signs"]
		var tip_guess: Vector3 = h["point"] + signs * maxf(pad * 3.0, 8.0)
		var pick_pt: Vector3 = _screen_capped_tip(h["point"], tip_guess)
		var d: float = _model_to_screen(pick_pt).distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = h
	if best.is_empty():
		return {}
	best["min"] = mn
	best["max"] = mx
	return best


## Lift grip along the active-plane normal. Base is inset into the solid so
## the yellow elevator clears the blue outward stretch chevron on that face.
## Tip length is screen-capped so the grip never dwarfs the selection.
func _z_move_grip_anchor() -> Dictionary:
	if view == null or view.selected_body == "" or view.selection_size() != 1:
		return {}
	if view.selected_face != "" or view.selected_instance != "":
		return {}
	var bb := view.selection_bbox()
	if bb.is_empty():
		return {}
	var c: Vector3 = bb["center"]
	var half: Vector3 = bb["size"] * 0.5
	var n := _active_plane_n()
	# AABB support distance along ±n (L1 of |half| weighted by |n|).
	var extent_n := absf(half.x * n.x) + absf(half.y * n.y) + absf(half.z * n.z)
	# Sit ~45% of the way from center to the outer face — inside the solid.
	var inset_from_face := extent_n * 0.55
	var base := c + n * (extent_n - inset_from_face)
	var tip_guess := base + n * maxf(_axis_len() * 0.9, 18.0)
	var tip := _screen_capped_tip(base, tip_guess)
	return {"point": tip, "center": c, "base": base, "normal": n}


func _pick_z_move_grip(screen_pos: Vector2) -> Dictionary:
	var h := _z_move_grip_anchor()
	if h.is_empty():
		return {}
	# Prefer tip, but also accept the mid “lift” plate so a short grip is easy.
	var tip_d: float = _model_to_screen(h["point"]).distance_to(screen_pos)
	var mid: Vector3 = (h["base"] as Vector3).lerp(h["point"], 0.55)
	var mid_d: float = _model_to_screen(mid).distance_to(screen_pos)
	if minf(tip_d, mid_d) > AXIS_HANDLE_PX:
		return {}
	return h


## Shorten `tip` along base→tip so screen length ≤ GRIP_SCREEN_FRAC of the
## viewport dimension matching the arrow's dominant screen direction.
func _screen_capped_tip(base_m: Vector3, tip_m: Vector3) -> Vector3:
	if camera == null or model_space == null:
		return tip_m
	var base_s := _model_to_screen(base_m)
	var tip_s := _model_to_screen(tip_m)
	var delta_s := tip_s - base_s
	var len_s := delta_s.length()
	if len_s < 1.0:
		return tip_m
	var vp := get_viewport().get_visible_rect().size
	if vp.x < 2.0 or vp.y < 2.0:
		vp = size if size.x > 2.0 else Vector2(1280, 720)
	# Direction they point: vertical → screen height; horizontal → screen width.
	var limit := GRIP_SCREEN_FRAC * (vp.y if absf(delta_s.y) >= absf(delta_s.x) else vp.x)
	if len_s <= limit:
		return tip_m
	return base_m.lerp(tip_m, limit / len_s)


## AABB axes that must grow, together, when `signs` is a radial/sphere grip.
## Empty → ordinary one-sided face stretch (boxes, cylinder length, etc.).
func _coupled_resize_axes(signs: Vector3) -> PackedInt32Array:
	if view == null or view.selected_body == "" or not view.is_primitive_body(view.selected_body):
		return PackedInt32Array()
	var params := view.feature_params(view.selected_body)
	var kind := str(params.get("kind", "box"))
	if kind == "sphere":
		return PackedInt32Array([0, 1, 2])
	if kind != "cylinder" and kind != "cone":
		return PackedInt32Array()
	var z := DocumentView._param_vec3(params, "z_dir", Vector3(0, 0, 1))
	var height_axis := DocumentView._dominant_axis(z)
	var drag_axis := -1
	for i in range(3):
		if absf(signs[i]) > 0.5:
			drag_axis = i
			break
	if drag_axis < 0 or drag_axis == height_axis:
		return PackedInt32Array()
	var out := PackedInt32Array()
	for i in range(3):
		if i != height_axis:
			out.append(i)
	return out


## Apply outward face travel `dist` (mm) onto `_resize_min`/`_resize_max`.
## Radial cyl/cone/sphere grips expand diameter about the start center.
func _apply_resize_delta(dist: float) -> void:
	_resize_distance = dist
	_resize_min = _resize_start_min
	_resize_max = _resize_start_max
	var coupled := _coupled_resize_axes(_resize_signs)
	if coupled.size() >= 2:
		var center := (_resize_start_min + _resize_start_max) * 0.5
		var start_size := _resize_start_max - _resize_start_min
		var start_diam := start_size[coupled[0]]
		for i in range(1, coupled.size()):
			start_diam = maxf(start_diam, start_size[coupled[i]])
		var new_diam := maxf(0.1, start_diam + dist)
		for ai in coupled:
			_resize_min[ai] = center[ai] - new_diam * 0.5
			_resize_max[ai] = center[ai] + new_diam * 0.5
		return
	var signs := _resize_signs
	var axis := Vector3(signs.x, signs.y, signs.z).normalized()
	var delta_vec := axis * dist
	for ai in range(3):
		var s: float = signs[ai]
		if absf(s) < 0.5:
			continue
		if s > 0.0:
			_resize_max[ai] = _resize_start_max[ai] + delta_vec[ai]
		else:
			_resize_min[ai] = _resize_start_min[ai] + delta_vec[ai]
		if _resize_max[ai] - _resize_min[ai] < 0.1:
			if s > 0.0:
				_resize_max[ai] = _resize_min[ai] + 0.1
			else:
				_resize_min[ai] = _resize_max[ai] - 0.1


func _update_resize_drag(screen_pos: Vector2) -> void:
	var ray := _model_ray(screen_pos)
	var o: Vector3 = ray[0]
	var d: Vector3 = ray[1]
	# Face stretch is always single-axis (outward normal).
	var signs := _resize_signs
	var axis := Vector3(signs.x, signs.y, signs.z).normalized()
	var cross_dn := d.cross(axis)
	var denom := cross_dn.length_squared()
	if denom < 1e-12:
		return
	var dist := (o - _drag_start_point).dot(cross_dn.cross(d)) / denom
	_apply_resize_delta(dist)
	if transform_hud != null:
		transform_hud.set_precision(_resize_distance, _resize_axis_hint)
	status.emit("Resize: %.1f mm" % _resize_distance)


func _commit_resize() -> void:
	var body := view.selected_body
	if body == "" or not view.is_primitive_body(body):
		status.emit("Resize needs a primitive body")
		return
	_precision_min = _resize_start_min
	_precision_max = _resize_start_max
	_precision_signs = _resize_signs
	_precision_kind = "resize"
	if view.resize_primitive_aabb(body, _resize_min, _resize_max):
		status.emit("Resized %.1f mm" % _resize_distance)
		_show_precision_after_drag(_resize_distance, _resize_axis_hint)
	else:
		status.emit("Resize failed")
	_refresh_transform_hud()


## Midpoint of all bodies' combined AABB (model space), or ZERO if empty.
func _bodies_aabb_center() -> Vector3:
	var first := true
	var united_min := Vector3.ZERO
	var united_max := Vector3.ZERO
	for id in view.doc.body_ids():
		var bb: Dictionary = view.doc.measure_bbox(id)
		if bb.is_empty():
			continue
		var mn: Vector3 = bb["min"]
		var mx: Vector3 = bb["max"]
		if first:
			united_min = mn
			united_max = mx
			first = false
		else:
			united_min = united_min.min(mn)
			united_max = united_max.max(mx)
	if first:
		return Vector3.ZERO
	return (united_min + united_max) * 0.5


## Toggle section-view. With a last named plane, restore it; otherwise the
## default +X cut through the AABB centre (K with no plane chosen).
func toggle_section() -> void:
	if view.section_enabled:
		view.clear_section_plane()
		status.emit("Section view off")
		return
	var plane_name := str(view.section_plane_name)
	if plane_name != "" and not SectionPlane.preset(plane_name).is_empty():
		apply_section_plane(plane_name)
		return
	var center := _bodies_aabb_center()
	view.section_plane_name = ""
	view.set_section_plane(center, Vector3(1, 0, 0))
	status.emit("Section view on")


## Named preset from the HUD popup (Front / Top / Right).
func apply_section_plane(plane_name: String) -> void:
	if view.doc != null and view.doc.body_ids().is_empty():
		status.emit("Section: no bodies")
		return
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else Vector3(100, 100, 100)
	var state := SectionPlane.apply(view, cam_pos, plane_name)
	if state.is_empty():
		status.emit("Section: unknown plane")
		return
	view.section_plane_name = plane_name
	status.emit("Section %s" % plane_name)


func _dim_line_edit() -> LineEdit:
	if sketch_chrome == null:
		return null
	var spin: Node = sketch_chrome.find_child("DimSpin", true, false)
	if not (spin is SpinBox):
		return null
	return (spin as SpinBox).get_line_edit()


func _distance_line_edit() -> LineEdit:
	if sketch_chrome == null:
		return null
	var spin: Node = sketch_chrome.find_child("DistanceSpin", true, false)
	if not (spin is SpinBox):
		return null
	return (spin as SpinBox).get_line_edit()


## Dim-blank digits (rubber-band length, Slot radius) beat Extrude Distance.
## Runs before OrbitCamera so KEY_1/2/3/5/7 cannot steal 7.5 while sketching.
func _try_route_length_key(event: InputEvent) -> bool:
	# Enter just handed the keys to the viewport. A same-frame "3" is Top view,
	# not another digit in the field we released.
	if _viewport_keys_held():
		return false
	# The in-sketch dimension popup owns digits while it is open — do not seed
	# the finish-bar dim blank or Distance with the same KEY_2 KEY_0 KEY_0.
	if _dim_edit_owns_keys():
		return _try_replace_dim_edit_key(event)
	# Distance is editing after click / Tab, so LineEdit would insert the key
	# and this signal path would never see it. Own the character first.
	if _try_own_focused_distance_key(event):
		return true
	if _try_consume_preview_length_key(event):
		return true
	if _try_append_focused_dim_length_key(event):
		return true
	if _try_consume_distance_length_key(event):
		return true
	if _try_append_focused_distance_length_key(event):
		return true
	return false


func _try_consume_preview_length_key(event: InputEvent) -> bool:
	if sketch_mode == null or not sketch_mode.wants_dim_length_keys():
		_preview_length_typed = ""
		_dim_keys_had_preview = false
		return false
	if not (SxUi.press_accepted(event) \
			and not event.ctrl_pressed and not event.meta_pressed):
		return false
	var ke := event as InputEventKey
	if not _is_length_type_key(ke):
		return false
	# A focused dim / distance / HUD field types the digit itself. Do not
	# replace that string with a one-key seed (wrench `_type_dim` clicks the
	# blank first). The second KEY_0 of an unfocused KEY_2 KEY_0 pair is
	# appended in `_unhandled_input` when the LineEdit never eats it.
	var seed := _length_type_seed(ke)
	if _text_field_has_focus() or _sketch_keys_blocked():
		var dim_edit := _dim_line_edit()
		if dim_edit != null and dim_edit.has_focus() and sketch_chrome != null \
				and sketch_chrome.has_method("replace_dim_with_char") \
				and sketch_chrome.replace_dim_with_char(seed):
			_preview_length_typed = seed
			_dim_keys_had_preview = sketch_mode.has_single_dof_preview()
			return true
		return false
	var preview := sketch_mode.has_single_dof_preview()
	if preview != _dim_keys_had_preview:
		_preview_length_typed = ""
		_dim_keys_had_preview = preview
	if _preview_length_typed.is_empty():
		_preview_length_typed = seed
	else:
		_preview_length_typed += seed
	if sketch_chrome != null:
		sketch_chrome.focus_dim_for_typing(_preview_length_typed)
	return true


func _try_append_focused_dim_length_key(event: InputEvent) -> bool:
	if not (SxUi.press_accepted(event) \
			and not event.ctrl_pressed and not event.meta_pressed):
		return false
	var ke := event as InputEventKey
	if sketch_mode == null or not sketch_mode.wants_dim_length_keys() \
			or not _is_length_type_key(ke) \
			or _preview_length_typed.is_empty():
		return false
	var edit := _dim_line_edit()
	if edit == null or not edit.has_focus():
		return false
	var seed := _length_type_seed(ke)
	if seed.is_empty():
		return false
	# Only continue a leftover-10 seed started while the blank was unfocused.
	# Wrench `_type_dim` clicks the blank first, so the buffer is empty and
	# the LineEdit keeps the keys even if this unhandled path also fires.
	_preview_length_typed += seed
	if sketch_chrome != null:
		sketch_chrome.focus_dim_for_typing(_preview_length_typed)
	return true


func _try_consume_distance_length_key(event: InputEvent) -> bool:
	if sketch_mode == null or not sketch_mode.active \
			or sketch_mode.wants_dim_length_keys():
		_distance_length_typed = ""
		return false
	if not (SxUi.press_accepted(event) \
			and not event.ctrl_pressed and not event.meta_pressed):
		return false
	var ke := event as InputEventKey
	if not _is_length_type_key(ke):
		return false
	if _text_field_has_focus() or _sketch_keys_blocked():
		return false
	var seed := _length_type_seed(ke)
	if _distance_length_typed.is_empty():
		_distance_length_typed = seed
	else:
		_distance_length_typed += seed
	if sketch_chrome != null:
		if sketch_chrome.has_method("focus_distance_for_typing"):
			sketch_chrome.focus_distance_for_typing(_distance_length_typed)
	return true


func _try_own_focused_distance_key(event: InputEvent) -> bool:
	if not (SxUi.press_accepted(event) \
			and not event.ctrl_pressed and not event.meta_pressed):
		return false
	var ke := event as InputEventKey
	if not _is_length_type_key(ke):
		return false
	var edit := _distance_line_edit()
	if edit == null or not edit.has_focus():
		return false
	# An unfocused burst already seeded this string. The next keys extend
	# that seed; owning them here would append to the previous commit.
	if not _distance_length_typed.is_empty():
		return false
	if sketch_chrome == null or not sketch_chrome.has_method("apply_distance_typed_char"):
		return false
	var ch := _length_type_seed(ke)
	if ch.is_empty():
		return false
	# This burst is the field's, not a leftover unfocused seed.
	_distance_length_typed = ""
	sketch_chrome.apply_distance_typed_char(ch)
	return true


func _try_append_focused_distance_length_key(event: InputEvent) -> bool:
	if not (SxUi.press_accepted(event) \
			and not event.ctrl_pressed and not event.meta_pressed):
		return false
	var ke := event as InputEventKey
	if sketch_mode == null or not sketch_mode.active \
			or sketch_mode.wants_dim_length_keys() \
			or not _is_length_type_key(ke) \
			or _distance_length_typed.is_empty():
		return false
	var edit := _distance_line_edit()
	if edit == null or not edit.has_focus():
		return false
	var seed := _length_type_seed(ke)
	if seed.is_empty():
		return false
	_distance_length_typed += seed
	if sketch_chrome != null and sketch_chrome.has_method("focus_distance_for_typing"):
		sketch_chrome.focus_distance_for_typing(_distance_length_typed)
	return true


func _unhandled_input(event: InputEvent) -> void:
	# Headless Viewport.push_input with no GUI focus owner never reaches
	# _input/_gui_input on this Control; leftover 10 still has to seed the blank.
	if _try_route_length_key(event):
		get_viewport().set_input_as_handled()
		return
	# Camera nav before the face pick so a headless middle-drag orbits
	# instead of falling through as an unhandled button.
	var allow_scroll := _camera_may_scroll(event)
	if camera != null:
		var block_nav := false
		if event is InputEventKey:
			block_nav = _nav_blocked_by_text()
		if not block_nav and camera.is_nav_event(event, allow_scroll):
			if camera.handle_input(event, allow_scroll):
				_emit_view_key_status(event)
				get_viewport().set_input_as_handled()
				return
	if _input_up_to_face_pick(event):
		return


func _trace_key_press(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not SxUi.trace_enabled():
		return
	var accepted := SxUi.press_accepted(k) if k.pressed else false
	var focus := ""
	var vp := get_viewport()
	var owner: Node = vp.gui_get_focus_owner() if vp != null else null
	if owner != null:
		focus = str(owner.get_path())
	var line := "[key-trace] t=%.3f key=%s unicode=%d pressed=%d echo=%d accepted=%d focus=%s" % [
		_trace_seconds(),
		OS.get_keycode_string(k.keycode),
		int(k.unicode),
		1 if k.pressed else 0,
		1 if k.echo else 0,
		1 if accepted else 0,
		focus,
	]
	printerr(line)
	SxUi.key_trace_log.append(line)


func _note_numeric_press_target(event: InputEvent) -> void:
	if not _is_left_press(event):
		return
	var mb := event as InputEventMouseButton
	var at := mb.global_position
	if at == Vector2.ZERO:
		at = mb.position
	var hit: LineEdit = null
	for line in _numeric_lines():
		if line == null or not is_instance_valid(line) or not line.is_visible_in_tree():
			continue
		if line.get_global_rect().grow(3.0).has_point(at):
			hit = line
			break
		var parent := line.get_parent()
		if parent is SpinBox and (parent as Control).get_global_rect().grow(3.0).has_point(at):
			hit = line
			break
	_press_numeric_target = hit
	_press_numeric_frame = Engine.get_process_frames() if hit != null else -1
	if hit != null:
		SxUi.note_focus_intent(hit)


## A digit that arrives in the same frame as the click, before the line owns
## focus, is typed into that line. It must not become a view key.
func _route_prefocus_numeric_key(ke: InputEventKey) -> bool:
	if _viewport_keys_held():
		return false
	if _press_numeric_frame != Engine.get_process_frames():
		return false
	if ke == null or _text_field_has_focus():
		return false
	if ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed:
		return false
	var ch := SxUi.numeric_key_char(ke)
	if ch == "":
		return false
	var line := _press_numeric_target
	if line == null or not is_instance_valid(line) or not line.is_visible_in_tree():
		return false
	SxUi.claim_keyboard_focus(line)
	var next := SxUi.compose_typed_char(line, ch)
	SxUi.write_typed_text(line, next)
	var parent := line.get_parent()
	if parent is SpinBox:
		var spin := parent as SpinBox
		var body := next.strip_edges().replace("mm", "").replace("MM", "").strip_edges()
		if body.is_valid_float():
			spin.set_value_no_signal(clampf(float(body), spin.min_value, spin.max_value))
	return true


func input_queue_busy() -> bool:
	return _input_draining or not _input_q.is_empty()


func _pointer_cancels_camera(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP \
				or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			return false
		return mb.pressed
	if event is InputEventMouseMotion:
		return (event as InputEventMouseMotion).button_mask != 0
	if event is InputEventScreenDrag:
		return true
	return false


func _enqueue_input(event: InputEvent) -> void:
	var pose := {}
	if camera != null and camera.has_method("capture_pose"):
		pose = camera.capture_pose()
	if _pointer_cancels_camera(event) and camera != null and camera.has_method("cancel_pose_tween"):
		camera.cancel_pose_tween()
	_input_q.append({"event": event, "pose": pose})
	if _input_draining:
		return
	_input_draining = true
	while not _input_q.is_empty():
		var item: Dictionary = _input_q.pop_front()
		_input_view_snap = item.get("pose", {})
		_process_input(item["event"])
	_input_draining = false
	_input_view_snap = {}


func _input(event: InputEvent) -> void:
	_enqueue_input(event)


func _process_input(event: InputEvent) -> void:
	_trace_key_press(event)
	_note_numeric_press_target(event)
	if SxUi.swallow_rejected_echo(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and _commit_enter_on_focused_numeric(event as InputEventKey):
		return
	if sketch_mode != null and sketch_mode.active:
		_remember_extrude_rect()
	_track_finish_press_guard(event)
	if _swallow_finish_press(event):
		get_viewport().set_input_as_handled()
		return
	_note_finish_press_outside(event)
	# Motion onto the menu bar or a dock never reaches `_gui_input`, so the
	# hover tint has to clear from here. The canvas path still uses `_gui_input`.
	if event is InputEventMouseMotion and _place_kind == "" and _drag_mode == DragMode.NONE \
			and not _pressed:
		var hover_mm := event as InputEventMouseMotion
		var hover_pos := hover_mm.position
		if hover_pos == Vector2.ZERO:
			hover_pos = hover_mm.global_position
		if _pointer_off_model(hover_pos):
			_update_hover(hover_pos)
	# Strip / other STOP children swallow gui_input; still give the viewport
	# the keys when the press is not on the focused numeric field.
	_on_numeric_canvas_press(event)
	if SxUi.press_accepted(event):
		var early := event as InputEventKey
		if _consume_numeric_select_all(early):
			return
		# Click and keys in one frame: the line may not own focus yet.
		if _route_prefocus_numeric_key(early):
			get_viewport().set_input_as_handled()
			return
		# A field can still show a selection after focus was stolen. Put the
		# keyboard back before camera / select-all see the key.
		_promote_visible_numeric_line()
	# Camera first — before Control STOP panels so orbit works over docks, and
	# before place so Alt+drag / two-finger pan don't commit a solid.
	# Never steal wheel / two-finger pan from ScrollContainers; pinch always zooms.
	var allow_scroll := _camera_may_scroll(event)
	# Magnify must never fall through place/sketch even if scroll gating diffs.
	if event is InputEventMagnifyGesture and camera != null:
		if camera.handle_input(event, true):
			get_viewport().set_input_as_handled()
			return
	# Enter in this frame released a numeric line. A view key is the camera's
	# even while a sketch has orientation locked (that lock is what made "3"
	# a no-op after Distance Enter). The lock is restored so the sketch view
	# is not left orbitable.
	if _viewport_keys_held() and camera != null and event is InputEventKey \
			and SxUi.press_accepted(event):
		var vk := event as InputEventKey
		var was_locked := camera.sketch_orientation_locked
		camera.sketch_orientation_locked = false
		var took := camera.is_nav_event(vk, allow_scroll) and camera.handle_input(vk, allow_scroll)
		camera.sketch_orientation_locked = was_locked
		if took:
			_emit_view_key_status(vk)
			get_viewport().set_input_as_handled()
			return
	# Length keys during a single-DOF rubber-band seed the dim blank before
	# OrbitCamera claims 1/2/3/5/7 as standard views. With no preview they
	# seed Distance (unfocused 7.5). Same seed _sketch_input already uses.
	if _try_route_length_key(event):
		get_viewport().set_input_as_handled()
		return
	# Suppress camera nav keys while a text edit control owns focus so digits
	# (1/2/3/7) type into numeric fields (e.g. TransformHud / PropertyPanel).
	if camera != null:
		var block_nav := false
		if event is InputEventKey:
			block_nav = _nav_blocked_by_text()
		if not block_nav and camera.is_nav_event(event, allow_scroll):
			if camera.handle_input(event, allow_scroll):
				_emit_view_key_status(event)
				get_viewport().set_input_as_handled()
				return
	# Place mode uses viewport mouse coords so ghost/commit work even when the
	# cursor is "over" a sibling Control or Interaction fails hit-tests.
	if _place_kind != "" and sketch_mode != null and sketch_mode.active:
		_disarm_place(false)
	# One-shot: click a flat face to set the active move plane.
	if _picking_active_plane:
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			var mouse_pos := (event as InputEventMouse).position
			if _over_chrome(mouse_pos):
				return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if not mb.pressed:
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.alt_pressed:
				_commit_pick_active_plane(mb.position)
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				cancel_pick_active_plane()
				get_viewport().set_input_as_handled()
				return
		if SxUi.press_accepted(event):
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				cancel_pick_active_plane()
				get_viewport().set_input_as_handled()
				return
		return
	# One-shot: pick face / yellow pad / ground to start or reopen a sketch.
	if _picking_sketch_host:
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			var mouse_pos2 := (event as InputEventMouse).position
			if _over_chrome(mouse_pos2):
				return
		if event is InputEventMouseButton:
			var mb2 := event as InputEventMouseButton
			if not mb2.pressed:
				get_viewport().set_input_as_handled()
				return
			if mb2.button_index == MOUSE_BUTTON_LEFT and not mb2.alt_pressed:
				_commit_pick_sketch_host(mb2.position)
				get_viewport().set_input_as_handled()
				return
			if mb2.button_index == MOUSE_BUTTON_RIGHT:
				cancel_pick_sketch_host()
				get_viewport().set_input_as_handled()
				return
		if SxUi.press_accepted(event):
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				cancel_pick_sketch_host()
				get_viewport().set_input_as_handled()
				return
		return
	if _input_up_to_face_pick(event):
		return
	if _place_kind != "":
		# Don't steal clicks aimed at the snap / transform chrome.
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			var mouse_pos := (event as InputEventMouse).position
			if _over_chrome(mouse_pos):
				return
		if event is InputEventMouseMotion:
			# event.position is viewport coords in _input (not Control-local).
			_update_ghost((event as InputEventMouseMotion).position)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if not mb.pressed:
				if _ignore_select_release and mb.button_index == MOUSE_BUTTON_LEFT:
					_ignore_select_release = false
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.alt_pressed:
				_commit_place(mb.position)
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				_disarm_place(true)
				get_viewport().set_input_as_handled()
				return
		if SxUi.press_accepted(event):
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				_disarm_place(true)
				get_viewport().set_input_as_handled()
				return
		return

	# Sketch: same `_input` ownership so it works if Interaction isn't hovered.
	# Do not steal clicks aimed at the sketch toolbar / docks / spinboxes —
	# Fusion/Onshape chrome owns the pointer there. `_over_chrome` includes
	# the rail by rect so a stale Interaction hover cannot eat Slot.
	if sketch_mode != null and sketch_mode.active:
		if event is InputEventMouse:
			var mouse_pos := (event as InputEventMouse).position
			var left_press := _is_left_press(event)
			if left_press:
				var rail_at := mouse_pos
				if event is InputEventMouseButton:
					var rail_gp := (event as InputEventMouseButton).global_position
					if rail_gp != Vector2.ZERO:
						rail_at = rail_gp
				var rail_btn := _sketch_rail_button_at(rail_at)
				if rail_btn != null:
					# Switch before Button.pressed. A focused Dim field used
					# to eat the first Select click and keep Line armed.
					_activate_sketch_rail_button(rail_btn)
					_note_press_drop(str(rail_btn.name), mouse_pos)
					return
				var cube_at := rail_at
				if _try_view_cube_click(cube_at):
					get_viewport().set_input_as_handled()
					return
			var who := _over_chrome_who(mouse_pos)
			if who == "" and left_press:
				who = _press_blocker_name(mouse_pos)
			if who != "" or not _viewport_owns_pointer(mouse_pos):
				if left_press:
					_note_press_drop(who, mouse_pos)
				return
			_sketch_input(event)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed:
			# Tab moves focus. Swallowing it here kept the Extrude Distance
			# field from ever gaining focus that way, so the first key could
			# not replace its value.
			var ke_tab := event as InputEventKey
			if ke_tab.keycode == KEY_TAB and not ke_tab.ctrl_pressed \
					and not ke_tab.alt_pressed and not ke_tab.meta_pressed:
				return
			if _sketch_keys_blocked() and not _release_tool_claimed_dim_for_hotkey(event as InputEventKey):
				return
			var ke_len := event as InputEventKey
			# A focused length field that has not been typed in yet must still
			# receive digits. Falling into _sketch_input would accept the key
			# and the LineEdit would never see it.
			if ke_len != null and SxUi.press_accepted(ke_len) and not ke_len.ctrl_pressed \
					and not ke_len.meta_pressed and _focused_tracked_numeric() != null \
					and (_is_length_type_key(ke_len) \
						or ke_len.keycode == KEY_ENTER or ke_len.keycode == KEY_KP_ENTER \
						or ke_len.keycode == KEY_ESCAPE):
				return
			_sketch_input(event)
			get_viewport().set_input_as_handled()
			return

	# Select / empty-orbit / handles — also via `_input` so they work when
	# Interaction has size 0 or is under another Control for hit-testing.
	# Keep capturing motion/release after a press even if the cursor drifts
	# over a dock edge.
	var event_pos := Vector2.INF
	if event is InputEventMouse:
		event_pos = (event as InputEventMouse).position
	# A press that started on the Timeline (or the Modify column) keeps its
	# release. Otherwise the mouse-up, now over empty plate, is a model click
	# and the row button never sees it.
	if event is InputEventMouseButton:
		var dock_up := event as InputEventMouseButton
		if not dock_up.pressed and dock_up.button_index == MOUSE_BUTTON_LEFT \
				and _suppress_dock_release:
			_suppress_dock_release = false
			return
	if _is_left_press(event) and not _pressed:
		if _try_view_cube_click(event_pos):
			get_viewport().set_input_as_handled()
			return
		var who2 := _over_chrome_who(event_pos)
		if who2 == "":
			who2 = _press_blocker_name(event_pos)
		if who2 != "" or not _viewport_owns_pointer(event_pos):
			if _point_on_dock_panel(event_pos):
				_suppress_dock_release = true
			_note_press_drop(who2, event_pos)
			return
	if _pressed or _viewport_owns_pointer(event_pos):
		if _handle_model_pointer(event):
			get_viewport().set_input_as_handled()
			return

	# Tap X / Y / Z mid body-move to lock the drag to that axis (tap again to free).
	# Handled here (not _gui_key) so it works regardless of Control focus.
	# Plain Z only — Ctrl+Z still reaches undo via _gui_key when not dragging.
	if SxUi.press_accepted(event) \
			and not event.ctrl_pressed and _drag_mode == DragMode.MOVE_BODY:
		var kc := (event as InputEventKey).keycode
		var axis := -1
		match kc:
			KEY_X: axis = AXIS_X
			KEY_Y: axis = AXIS_Y
			KEY_Z: axis = AXIS_Z
		if axis >= 0:
			_move_axis_lock = -1 if _move_axis_lock == axis else axis
			_on_drag(_last_drag_pos)  # re-apply preview under the new lock
			queue_redraw()
			get_viewport().set_input_as_handled()
			return

	if SxUi.press_accepted(event):
		var ke := event as InputEventKey
		var sketching := sketch_mode != null and sketch_mode.active
		# Outside a sketch, Esc clears the focused field, TriBall, and the
		# selection together — even when focus sits on a strip button or spin.
		# Sketch Esc stays in `_sketch_input` (this branch is not reached).
		if ke.keycode == KEY_ESCAPE and not sketching:
			cancel_stack()
			get_viewport().set_input_as_handled()
			return
		# Ctrl+A in a numeric field selects that field's text, not the scene.
		if ke.keycode == KEY_A and (ke.ctrl_pressed or ke.meta_pressed) \
				and not ke.alt_pressed \
				and (SxUi.numeric_field_focused(get_viewport()) or _text_field_has_focus()):
			return
		# View shortcuts belong to the model. A HUD button that took focus on
		# click (Section, Shell) must not swallow K or Delete. A text field
		# still owns its keys.
		if not _text_field_has_focus() and _gui_key(ke):
			get_viewport().set_input_as_handled()


## True when a LineEdit / TextEdit (incl. SpinBox inner edit) owns focus.
func _text_field_has_focus() -> bool:
	if _dim_edit_line != null and _dim_edit_line.has_focus():
		return true
	var vp := get_viewport()
	if vp == null:
		return false
	var f := vp.gui_get_focus_owner()
	return f is LineEdit or f is TextEdit or f is CodeEdit


## View keys (1/2/3/6/7/…) belong to the camera unless a text field is
## actually taking digits. A tracked radius line that is not mid-entry
## keeps focus; swallowing 2/6 there left corner picks on the previous side.
func _nav_blocked_by_text() -> bool:
	if _sketch_keys_blocked():
		return true
	if not _text_field_has_focus():
		return false
	var owner := get_viewport().gui_get_focus_owner()
	if owner is LineEdit and _line_is_tracked_numeric(owner as LineEdit):
		var line := owner as LineEdit
		# A click armed replace, or a digit already landed: the field owns
		# 0–8. Focus left behind with no replace arm still lets 2/6 orbit.
		if SxUi.replace_armed(line) or SxUi.mid_entry(line) or line.has_selection():
			return true
		return false
	return true


## Ctrl+A selects the numeric field's text. A selection drawn without keyboard
## focus used to fall through and select every face (and disarm Fillet).
func _consume_numeric_select_all(ke: InputEventKey) -> bool:
	if ke == null or ke.keycode != KEY_A:
		return false
	if not (ke.ctrl_pressed or ke.meta_pressed) or ke.alt_pressed:
		return false
	var vp := get_viewport()
	var owner: Control = vp.gui_get_focus_owner() if vp != null else null
	if owner is LineEdit:
		var line := owner as LineEdit
		line.select_all()
		if _line_is_tracked_numeric(line):
			SxUi.arm_replace_on_focus(line)
		if line == _distance_line_edit() and sketch_chrome != null \
				and sketch_chrome.has_method("note_distance_select_all"):
			sketch_chrome.note_distance_select_all()
		if vp != null:
			vp.set_input_as_handled()
		return true
	var armed := _armed_numeric_line()
	if armed == null and _press_numeric_frame == Engine.get_process_frames():
		armed = _press_numeric_target
	if armed == null or not is_instance_valid(armed):
		return false
	SxUi.claim_keyboard_focus(armed)
	armed.select_all()
	SxUi.arm_replace_on_focus(armed)
	if vp != null:
		vp.set_input_as_handled()
	return true


## If a numeric line is showing a selection / replace-arm but does not own
## the keyboard, grab it before this key reaches the camera.
func _promote_visible_numeric_line() -> void:
	if _viewport_keys_held():
		return
	var vp := get_viewport()
	if vp != null and vp.gui_get_focus_owner() is LineEdit:
		return
	var line := _armed_numeric_line()
	if line == null and _press_numeric_frame == Engine.get_process_frames():
		line = _press_numeric_target
	if line == null or not is_instance_valid(line):
		return
	if line.has_focus() and line.is_editing():
		return
	SxUi.claim_keyboard_focus(line)


func _armed_numeric_line() -> LineEdit:
	var armed: LineEdit = null
	for line in _numeric_lines():
		if line == null or not is_instance_valid(line) or not line.is_visible_in_tree():
			continue
		if SxUi.replace_armed(line) or line.has_selection():
			armed = line
	return armed


func _line_is_tracked_numeric(line: LineEdit) -> bool:
	for candidate in _numeric_lines():
		if candidate == line:
			return true
	return false


func _focused_tracked_numeric() -> LineEdit:
	var vp := get_viewport()
	if vp == null:
		return null
	var focus: Control = vp.gui_get_focus_owner()
	if focus is LineEdit and _line_is_tracked_numeric(focus as LineEdit):
		return focus as LineEdit
	return null


func _numeric_lines() -> Array[LineEdit]:
	var out: Array[LineEdit] = []
	if _strip_radius != null:
		var strip := _strip_radius.get_line_edit()
		if strip != null:
			out.append(strip)
	if ops_panel != null and ops_panel._radius_spin != null:
		var panel := ops_panel._radius_spin.get_line_edit()
		if panel != null:
			out.append(panel)
	var dim := _dim_line_edit()
	if dim != null:
		out.append(dim)
	var dist := _distance_line_edit()
	if dist != null:
		out.append(dist)
	if _dim_edit_line != null:
		out.append(_dim_edit_line)
	return out


## Delete selected bodies / instance. Returns false when there was nothing to delete.
func _delete_selection() -> bool:
	if view == null:
		return false
	if view.selected_instance != "":
		if view.doc.remove_instance(view.selected_instance):
			view.refresh()
			status.emit("Instance removed")
			return true
		return false
	var n := view.selection_size()
	if n <= 0 and view.selected_body == "":
		return false
	if view.delete_selected():
		status.emit("Deleted %d" % n if n > 1 else "Deleted body")
		return true
	status.emit("Cannot delete (later features depend on it)")
	return false


# --- selection chrome (strip + RMB) ---

func _refresh_selection_strip() -> void:
	if _selection_strip == null:
		return
	var has_instance := view != null and view.selected_instance != ""
	var has := (view != null and view.selected_body != "") or has_instance
	# Sketch mode is modal: its toolbar takes the top-center slot, and the
	# strip's body verbs don't apply while sketching.
	var sketching := sketch_mode != null and sketch_mode.active
	# The shield sits on the old Extrude button. A new sketch puts that button
	# back; drop the shield so the finish bar can be clicked.
	if sketching:
		_disarm_finish_click_shield()
	_selection_strip.visible = has and _place_kind == "" and not sketching
	_selection_strip.mouse_filter = Control.MOUSE_FILTER_STOP if _selection_strip.visible \
			else Control.MOUSE_FILTER_IGNORE
	if _shell_chrome != null:
		_shell_chrome.sync()
	if not has:
		return
	# Instances get a slim strip: Delete only (modeling ops act on bodies).
	var multi_body := not has_instance and view.selected_bodies.size() >= 2 \
			and view.selected_face == ""
	_strip_fuse.visible = multi_body
	_strip_cut.visible = multi_body
	_strip_common.visible = multi_body
	_strip_group.visible = not has_instance and view.selection_size() > 0
	_strip_similar.visible = not has_instance and view.selected_body != ""
	_strip_fillet.visible = not has_instance
	_strip_chamfer.visible = not has_instance
	_sync_strip_dressup_radius()
	_sync_strip_jaw_af()
	_strip_hole.visible = not has_instance
	_strip_hole_wizard.visible = not has_instance
	_strip_clash.visible = multi_body
	_strip_triball.visible = not has_instance
	_strip_sketch.visible = not has_instance and view.selected_face != ""
	_strip_look.visible = not has_instance and view.selected_face != ""
	_strip_plane.visible = not has_instance and view.selected_face != ""
	_strip_hide.visible = not has_instance
	_strip_delete.visible = true
	_layout_selection_strip()
	call_deferred("_layout_selection_strip")


func selection_strip_global_rect() -> Rect2:
	if _selection_strip == null or not _selection_strip.visible:
		return Rect2()
	return _selection_strip.get_global_rect()


## Bottom of the part chip row in viewport pixels, including a wrapped second
## line and any panel shadow drawn outside the control rect. -1 when hidden.
func selection_strip_content_bottom() -> float:
	if _selection_strip == null or not _selection_strip.visible:
		return -1.0
	var bottom := _control_visual_end_y(_selection_strip)
	var row := _selection_strip_row()
	if row == null:
		return bottom
	for child in row.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		var r := c.get_global_rect()
		if r.size.x < 1.0 or r.size.y < 1.0:
			continue
		bottom = maxf(bottom, r.end.y)
	return bottom


func _control_visual_end_y(ctrl: Control) -> float:
	var end_y := ctrl.get_global_rect().end.y
	var sb := ctrl.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		end_y += (sb as StyleBoxFlat).expand_margin_bottom
	return end_y


## Left-anchor SelectionStrip below the menu row and wrap it inside the window.
func _layout_selection_strip() -> void:
	if _selection_strip == null:
		return
	if _layout_strip_busy:
		_strip_layout_again = true
		return
	if not _selection_strip.visible:
		if _last_strip_rect != Rect2() or _last_strip_bottom >= 0.0:
			_last_strip_rect = Rect2()
			_last_strip_bottom = -1.0
			selection_strip_laid_out.emit()
		return
	_layout_strip_busy = true
	_strip_layout_again = false
	var x_fixed := _selection_strip_x_fixed()
	var y_fixed := _finish_click_strip_y(_selection_strip_y_fixed())
	var vp_w := size.x
	if get_viewport() != null:
		vp_w = get_viewport().get_visible_rect().size.x
	var max_w := maxf(32.0, vp_w - x_fixed - 8.0)
	var content_w := _selection_strip_content_width()
	var w := minf(content_w, max_w)
	_selection_strip.position = Vector2(x_fixed, y_fixed)
	_selection_strip.custom_minimum_size = Vector2(w, 0.0)
	_selection_strip.size.x = w
	var row := _selection_strip_row()
	if row != null:
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.custom_minimum_size.x = 0.0
	_selection_strip.reset_size()
	if _selection_strip.size.x > w + 0.5:
		_selection_strip.size.x = w
	var pad_v := _selection_strip_panel_pad_v()
	var inner_w := maxf(8.0, w - _selection_strip_panel_pad_h())
	var wrapped_h := _selection_strip_wrapped_height(inner_w) + pad_v
	var h := maxf(_selection_strip.size.y, wrapped_h)
	_selection_strip.size = Vector2(w, h)
	_fit_selection_strip_to_chips()
	_layout_strip_busy = false
	if _strip_layout_again:
		_layout_selection_strip()
	_sync_chip_mouse_under_extrude()
	var r := selection_strip_global_rect()
	var bottom := selection_strip_content_bottom()
	if r != _last_strip_rect or not is_equal_approx(bottom, _last_strip_bottom):
		_last_strip_rect = r
		_last_strip_bottom = bottom
		selection_strip_laid_out.emit()


## Grow the strip so a wrapped HFlow line is inside the panel, not drawn
## past the rect the Timeline uses as the chip-row bottom.
func _fit_selection_strip_to_chips() -> void:
	if _selection_strip == null:
		return
	var row := _selection_strip_row()
	if row == null:
		return
	_selection_strip.notification(Container.NOTIFICATION_SORT_CHILDREN)
	row.notification(Container.NOTIFICATION_SORT_CHILDREN)
	var pad_bottom := 0.0
	var sb := _selection_strip.get_theme_stylebox("panel")
	if sb != null:
		pad_bottom = sb.get_margin(SIDE_BOTTOM)
	var origin_y := _selection_strip.get_global_rect().position.y
	var chips_bottom := origin_y
	for child in row.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		var cr := c.get_global_rect()
		if cr.size.y < 1.0:
			continue
		chips_bottom = maxf(chips_bottom, cr.end.y)
	var inner_w := maxf(8.0, _selection_strip.size.x - _selection_strip_panel_pad_h())
	var wrapped := _selection_strip_wrapped_height(inner_w) + _selection_strip_panel_pad_v()
	var want := maxf(wrapped, chips_bottom - origin_y + pad_bottom)
	if want > _selection_strip.size.y + 0.5:
		_selection_strip.size.y = want
		_selection_strip.notification(Container.NOTIFICATION_SORT_CHILDREN)
		row.notification(Container.NOTIFICATION_SORT_CHILDREN)


func _selection_strip_row() -> Container:
	if _selection_strip == null:
		return null
	for child in _selection_strip.get_children():
		if child is Container:
			return child as Container
	return null


func _selection_strip_x_fixed() -> float:
	_ensure_left_stack_layout_wire()
	var x_fixed := ChromeDock.rail_right
	var left_stack := _named_chrome_control("LeftStack")
	if left_stack != null:
		var lr := _rect_in_this(left_stack)
		# Largest column width any selection state yields (Modify min 230,
		# plus hidden CardPanel / face-ops rows). Never a function of the
		# strip's own content, so Fillet/Chamfer stay put across states.
		var stack_w := _left_stack_column_width(left_stack)
		x_fixed = maxf(x_fixed, lr.position.x + stack_w + 8.0)
	_strip_x_floor = maxf(_strip_x_floor, x_fixed)
	return _strip_x_floor


func _left_stack_column_width(left_stack: Control) -> float:
	# Model-mode column only: Palette / CardPanel / OpsPanel (and whatever is
	# already visible). Skip hidden sketch / Cam / Sim / MoveDelta chrome so
	# x_fixed is LeftStack+8, not an unused toolbar. HBox rows inside Modify
	# (including hidden face-ops) are summed so the first body layout already
	# uses the widest state. When that walk is still wider than the live
	# size, add 8 px of PanelContainer theme chrome that combined_min misses
	# until the first real layout (280 → 322).
	var walked := 230.0
	for child in left_stack.get_children():
		var c := child as Control
		if c == null:
			continue
		var n := String(c.name)
		if not c.visible and n != "CardPanel" and n != "OpsPanel" and n != "Palette":
			continue
		walked = maxf(walked, _control_column_width(c, 0))
	var stack_w := maxf(left_stack.size.x, walked)
	if walked > left_stack.size.x + 0.5:
		stack_w = maxf(stack_w, walked + 8.0)
	return stack_w


func _control_column_width(c: Control, depth: int) -> float:
	if c == null or depth > 10:
		return 0.0
	# Pre-layout budget: mins and children only. Live size is max()'d on
	# LeftStack so we do not add the +8 chrome pad on top of an already
	# laid-out 322 px panel.
	var w := maxf(c.custom_minimum_size.x, c.get_combined_minimum_size().x)
	if c is HBoxContainer:
		var box := c as HBoxContainer
		var sep := float(box.get_theme_constant("separation"))
		var sum := 0.0
		var n := 0
		for child in box.get_children():
			var g := child as Control
			if g == null:
				continue
			if n > 0:
				sum += sep
			sum += _control_column_width(g, depth + 1)
			n += 1
		w = maxf(w, sum)
	else:
		for child in c.get_children():
			var g := child as Control
			if g == null:
				continue
			w = maxf(w, _control_column_width(g, depth + 1))
	return w


func _ensure_left_stack_layout_wire() -> void:
	var left_stack := _named_chrome_control("LeftStack")
	if left_stack == null:
		return
	if left_stack != _left_stack_wired:
		if _left_stack_wired != null:
			if _left_stack_wired.resized.is_connected(_layout_selection_strip):
				_left_stack_wired.resized.disconnect(_layout_selection_strip)
			if _left_stack_wired.minimum_size_changed.is_connected(_layout_selection_strip):
				_left_stack_wired.minimum_size_changed.disconnect(_layout_selection_strip)
		_left_stack_wired = left_stack
		if not left_stack.resized.is_connected(_layout_selection_strip):
			left_stack.resized.connect(_layout_selection_strip)
		if not left_stack.minimum_size_changed.is_connected(_layout_selection_strip):
			left_stack.minimum_size_changed.connect(_layout_selection_strip)
	for child in left_stack.get_children():
		var c := child as Control
		if c == null:
			continue
		if not c.resized.is_connected(_layout_selection_strip):
			c.resized.connect(_layout_selection_strip)
		if not c.minimum_size_changed.is_connected(_layout_selection_strip):
			c.minimum_size_changed.connect(_layout_selection_strip)


func _selection_strip_y_fixed() -> float:
	var y_fixed := ChromeDock.top_inset
	var tc := _cached_top_chrome_node()
	if tc != null and tc.visible:
		var tr := _rect_in_this(tc)
		y_fixed = maxf(y_fixed, tr.end.y + 4.0)
	return y_fixed


func _cached_top_chrome_node() -> Control:
	if _cached_top_chrome != null and is_instance_valid(_cached_top_chrome):
		return _cached_top_chrome
	_cached_top_chrome = _named_chrome_control("TopChrome")
	return _cached_top_chrome


func _named_chrome_control(n: String) -> Control:
	if not is_inside_tree():
		return null
	return get_tree().root.find_child(n, true, false) as Control


func _rect_in_this(ctrl: Control) -> Rect2:
	var g := ctrl.get_global_rect()
	return Rect2(g.position - get_global_rect().position, g.size)


func _selection_strip_content_width() -> float:
	var row := _selection_strip_row()
	if row == null:
		return 1.0
	var h_sep := float(row.get_theme_constant("h_separation"))
	if h_sep <= 0.0:
		h_sep = 6.0
	var sum := 0.0
	var n := 0
	for child in row.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		var cw := c.get_combined_minimum_size().x
		if cw <= 0.0:
			cw = maxf(c.size.x, c.custom_minimum_size.x)
		if n > 0:
			sum += h_sep
		sum += cw
		n += 1
	return maxf(1.0, sum + _selection_strip_panel_pad_h())


func _selection_strip_wrapped_height(inner_w: float) -> float:
	var row := _selection_strip_row()
	if row == null:
		return 0.0
	var h_sep := float(row.get_theme_constant("h_separation"))
	var v_sep := float(row.get_theme_constant("v_separation"))
	if h_sep <= 0.0:
		h_sep = 6.0
	if v_sep <= 0.0:
		v_sep = 4.0
	var x := 0.0
	var row_h := 0.0
	var total := 0.0
	var rows := 0
	for child in row.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		var cs := c.get_combined_minimum_size()
		if cs.x <= 0.0:
			cs.x = maxf(c.size.x, 1.0)
		if cs.y <= 0.0:
			cs.y = maxf(c.size.y, 1.0)
		if x > 0.0 and x + h_sep + cs.x > inner_w + 0.5:
			if rows > 0:
				total += v_sep
			total += row_h
			rows += 1
			x = 0.0
			row_h = 0.0
		if x > 0.0:
			x += h_sep
		x += cs.x
		row_h = maxf(row_h, cs.y)
	if row_h > 0.0:
		if rows > 0:
			total += v_sep
		total += row_h
	return total


func _selection_strip_panel_pad_h() -> float:
	if _selection_strip == null:
		return 0.0
	var sb := _selection_strip.get_theme_stylebox("panel")
	if sb == null:
		return 0.0
	return sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)


func _selection_strip_panel_pad_v() -> float:
	if _selection_strip == null:
		return 0.0
	var sb := _selection_strip.get_theme_stylebox("panel")
	if sb == null:
		return 0.0
	return sb.get_margin(SIDE_TOP) + sb.get_margin(SIDE_BOTTOM)


func _open_context_menu(screen_pos: Vector2) -> void:
	if _context_menu == null:
		return
	_context_menu.clear()
	var has := view != null and view.selected_body != ""
	if has:
		_context_menu.add_item("Fillet", 1)
		_context_menu.add_item("Chamfer", 16)
		if view.selected_face != "":
			_context_menu.add_item("Sketch on face…", 2)
			_context_menu.add_item("Set as active plane", 8)
			_context_menu.add_item("Look at face", 6)
			_context_menu.add_item("Push/Pull (drag orange arrow)", 7)
		_context_menu.add_item("Hide", 3)
		_context_menu.add_item("Isolate", 4)
		_context_menu.add_separator()
		_context_menu.add_item("Cut", 20)
		_context_menu.add_item("Copy", 21)
		_context_menu.add_item("Paste", 22)
		_context_menu.add_item("Paste Special…", 23)
		_context_menu.add_separator()
		_context_menu.add_item("Delete", 5)
		_context_menu.add_item("Fit selection", 12)
	else:
		_context_menu.add_item("Set Active Plane… (click face)", 14)
		if _active_plane_custom:
			_context_menu.add_item("Reset Active Plane (ground)", 15)
		if view.has_clipboard():
			_context_menu.add_item("Paste", 22)
			_context_menu.add_item("Paste Special…", 23)
			_context_menu.add_separator()
		_context_menu.add_item("Fit all", 10)
		_context_menu.add_item("Unhide all", 11)
		_context_menu.add_item("Orientation… (Space)", 13)
	var global_pos := get_global_transform_with_canvas() * screen_pos
	_context_menu.position = Vector2i(global_pos)
	_context_menu.popup()


func _on_context_id(id: int) -> void:
	match id:
		1: _ctx_fillet()
		16: _ctx_chamfer()
		2: sketch_requested.emit()
		3: _ctx_hide()
		4: _ctx_isolate()
		5: _ctx_delete()
		6: _ctx_look_at()
		7:
			status.emit("Drag the orange Pull arrow on the face to push/pull")
		8: _ctx_set_active_plane()
		10:
			if camera != null:
				camera.frame_contents()
		11:
			view.unhide_all()
			status.emit("All shown")
		12:
			if camera != null:
				camera.frame_selection_or_all(false)
		20:
			var n := view.cut_selection()
			status.emit("Cut %d" % n if n > 1 else ("Cut" if n == 1 else "Nothing to cut"))
			_refresh_transform_hud()
			_refresh_selection_strip()
		21:
			var nc := view.copy_selection()
			status.emit("Copied %d" % nc if nc > 1 else ("Copied" if nc == 1 else "Copy needs a selection"))
		22:
			var made: Array = view.paste_clipboard()
			status.emit("Pasted %d" % made.size() if made.size() > 1 else ("Pasted" if not made.is_empty() else "Clipboard empty"))
			_refresh_transform_hud()
			_refresh_selection_strip()
		23:
			paste_special_requested.emit()
		13:
			_show_orient_popup()
		14:
			arm_pick_active_plane()
		15:
			reset_active_plane()


func _ctx_set_active_plane() -> void:
	set_active_plane_from_selection()


func apply_shell_thickness(mm: float) -> void:
	if _shell_chrome != null:
		_shell_chrome.apply_mm(mm)


func _ctx_fillet() -> void:
	if ops_panel != null:
		ops_panel.arm_or_apply_fillet()
		_sync_strip_dressup_radius()
	else:
		status.emit("Fillet: open Modify panel")


func _ctx_chamfer() -> void:
	if ops_panel != null:
		ops_panel.arm_or_apply_chamfer()
		_sync_strip_dressup_radius()
	else:
		status.emit("Chamfer: open Modify panel")


## After a strip/panel radius commit, the viewport owns 3/4/6/8. Tab must not
## land on AF chips; arming must not leave the caret in R.
## gui_release_focus runs first: grab_focus during the LineEdit's own Enter
## is undone when that control finishes the key, so a same-frame "3" still
## types into the field.
func _viewport_keys_held() -> bool:
	return _viewport_keys_frame == Engine.get_process_frames()


func return_viewport_keys() -> void:
	# The click that focused the field must not keep catching later digits
	# once the viewport owns the keys (Tab / Enter, then key 3 → Top view).
	_press_numeric_target = null
	var main_n := _find_main()
	if main_n != null:
		var dlg = main_n.get("file_dialog")
		if dlg is FileDialog and (dlg as FileDialog).visible:
			# Save As / Export own the name LineEdit. Zoom-to-target must not
			# steal that selection (walk 1 L8 typed untitled.sxpblank.sxp).
			return
	var vp := get_viewport()
	if vp != null:
		var owner := vp.gui_get_focus_owner()
		if owner is LineEdit:
			SxUi.note_edit_released(owner as LineEdit)
		vp.gui_release_focus()
	grab_focus()


## Enter on a tracked numeric line commits that line and moves the keys here
## before LineEdit sees the key. A same-frame view key then hits the viewport.
func _commit_enter_on_focused_numeric(ke: InputEventKey) -> bool:
	if ke == null or not ke.pressed or ke.echo:
		return false
	if ke.keycode != KEY_ENTER and ke.keycode != KEY_KP_ENTER:
		return false
	if ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed:
		return false
	var line := _focused_tracked_numeric()
	if line == null or not is_instance_valid(line):
		return false
	var strip_le := _strip_radius.get_line_edit() if _strip_radius != null else null
	var panel_le: LineEdit = null
	if ops_panel != null and ops_panel._radius_spin != null:
		panel_le = ops_panel._radius_spin.get_line_edit()
	var dist_le := _distance_line_edit()
	if line == strip_le:
		_commit_strip_radius()
		_sync_strip_dressup_radius()
		if ops_panel != null:
			ops_panel.commit_radius_field_enter()
	elif panel_le != null and line == panel_le:
		if ops_panel.has_method("_commit_panel_radius"):
			ops_panel._commit_panel_radius()
		ops_panel.commit_radius_field_enter()
	elif dist_le != null and line == dist_le and sketch_chrome != null \
			and sketch_chrome.has_method("_on_distance_text_submitted"):
		sketch_chrome._on_distance_text_submitted(line.text)
	elif line == _dim_edit_line:
		var text := _dim_edit_typed if _dim_edit_typed != "" else str(line.text)
		_apply_dim_edit(text)
	else:
		return false
	SxUi.release_line_now(line)
	_press_numeric_target = null
	_viewport_keys_frame = Engine.get_process_frames()
	return_viewport_keys()
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()
	return true


func _strip_focus_landed_on_chip() -> bool:
	var vp := get_viewport()
	if vp == null or _selection_strip == null:
		return false
	var f := vp.gui_get_focus_owner()
	if f == null or f == self:
		return false
	if not _selection_strip.is_ancestor_of(f):
		return false
	return f is Button


## Strip chips are clicked, not tab-stops. FOCUS_ALL on AF 10 stole Tab from R.
func _strip_click_focus(n: Node) -> void:
	if n is Button:
		(n as Button).focus_mode = Control.FOCUS_CLICK
	for c in n.get_children():
		_strip_click_focus(c)


func _on_dressup_armed_changed(armed: bool, _is_fillet: bool) -> void:
	_ensure_dressup_radius_connected()
	_sync_strip_dressup_radius()
	# Do not grab the R field. N2 / rule 39: after arming, view keys 3/4/6/8
	# must still work; the walker clicks the field when they want to type.
	if armed:
		return_viewport_keys()


func _ensure_dressup_radius_connected() -> void:
	if _dressup_radius_connected or ops_panel == null:
		return
	if ops_panel.has_signal("dressup_radius_changed"):
		ops_panel.dressup_radius_changed.connect(_on_dressup_radius_changed)
		_dressup_radius_connected = true


func _on_dressup_radius_changed(v: float) -> void:
	if _strip_radius == null:
		return
	# Only skip when the user is mid-typing in the strip. A latched partial
	# ("0.0" vs panel 10) is not a user edit — overwrite it.
	# An echo of the number just parsed from this line is the same edit.
	if _strip_line_focused() and _strip_user_typed():
		if _typed_strip_disagrees(v):
			_panel_changed_while_strip_focused = true
		return
	_write_strip_radius(v)


## True when `v` is not the number currently typed in the strip.
## A matching echo must not make commit throw the line away.
func _typed_strip_disagrees(v: float) -> bool:
	var typed := _parsed_strip_radius()
	if is_nan(typed) or _strip_radius == null:
		return true
	var clamped := clampf(typed, _strip_radius.min_value, _strip_radius.max_value)
	return not is_equal_approx(clamped, v)


func _parsed_strip_radius() -> float:
	if _strip_radius == null:
		return NAN
	var le := _strip_radius.get_line_edit()
	if le == null:
		return NAN
	return _parse_strip_radius_text(le.text)


## The typed line is the radius. The spin's `.value` can be a step snap
## (1.5 → 1.53 was a later digit, but a snap must not land either).
func _push_parsed_strip_radius() -> void:
	if ops_panel == null or not ops_panel.has_method("set_dressup_radius"):
		return
	var parsed := _parsed_strip_radius()
	if is_nan(parsed) or _strip_radius == null:
		return
	var clamped := clampf(parsed, _strip_radius.min_value, _strip_radius.max_value)
	if ops_panel.has_method("dressup_radius") \
			and is_equal_approx(ops_panel.dressup_radius(), clamped):
		return
	ops_panel.set_dressup_radius(clamped)


func _parse_strip_radius_text(text: String) -> float:
	var t := text.strip_edges().replace("mm", "").replace("MM", "").strip_edges()
	if t.is_empty() or t == "." or t == "-" or not t.is_valid_float():
		return NAN
	return float(t)


## True when appending `ch` would clamp past max while the line already
## equals the committed dressup radius (view-key leftover, not typing 17).
func _strip_digit_is_view_overflow(le: LineEdit, ch: String) -> bool:
	if le == null or ch.is_empty() or _strip_radius == null:
		return false
	# Only camera digits (1–4, 6–8). 0/5/9 still type so echo "200" can
	# reach the line (replan19_keys); 7 from failure-shot iso does not.
	if not "1234678".contains(ch):
		return false
	# A replace-on-focus / selection is a new number (7 → 7), not 107.
	if SxUi.replace_armed(le) or le.has_selection():
		return false
	var next_val := _parse_strip_radius_text(str(le.text) + ch)
	if is_nan(next_val) or next_val <= _strip_radius.max_value + 1e-6:
		return false
	var current := _parsed_strip_radius()
	if is_nan(current):
		return false
	if ops_panel == null or not ops_panel.has_method("dressup_radius"):
		return false
	return is_equal_approx(current, ops_panel.dressup_radius())


func _strip_line_focused() -> bool:
	if _strip_radius == null:
		return false
	var le := _strip_radius.get_line_edit()
	return le != null and le.has_focus()


func _strip_user_typed() -> bool:
	if _strip_radius == null:
		return false
	var le := _strip_radius.get_line_edit()
	if le == null:
		return false
	return le.text != _strip_focus_text


func _write_strip_radius(v: float, force := false) -> void:
	if _strip_radius == null:
		return
	var le := _strip_radius.get_line_edit()
	if not force and le != null and le.has_focus() and _strip_user_typed():
		return
	_strip_radius_syncing = true
	SxUi.reveal_committed_spin(_strip_radius, v)
	if le != null:
		_strip_focus_text = le.text
	_strip_radius_syncing = false


func _commit_strip_radius() -> void:
	if _strip_radius == null or ops_panel == null:
		return
	var armed := ops_panel._pending == OpsPanel.Pending.FILLET_EDGES \
			or ops_panel._pending == OpsPanel.Pending.CHAMFER_EDGES
	if not armed:
		return
	# Unfocused leftover LineEdit (box dim 100, or view-key 107 clamped)
	# must not overwrite the panel value the walker already typed (N5=10).
	if not _strip_line_focused() or _panel_changed_while_strip_focused \
			or not _strip_user_typed():
		if ops_panel.has_method("dressup_radius"):
			_write_strip_radius(ops_panel.dressup_radius())
		return
	var le := _strip_radius.get_line_edit()
	var parsed := NAN
	if le != null:
		parsed = _parse_strip_radius_text(le.text)
	if is_nan(parsed):
		if ops_panel.has_method("dressup_radius"):
			_write_strip_radius(ops_panel.dressup_radius())
		return
	var was_editing := _strip_radius_editing
	_strip_radius_editing = false
	var clamped := clampf(parsed, _strip_radius.min_value, _strip_radius.max_value)
	SxUi.reveal_committed_spin(_strip_radius, clamped)
	if ops_panel.has_method("set_dressup_radius"):
		ops_panel.set_dressup_radius(clamped)
	_strip_radius_editing = was_editing
	if le != null:
		_strip_focus_text = le.text


func _sync_strip_dressup_radius() -> void:
	_ensure_dressup_radius_connected()
	if _strip_radius_box == null:
		return
	var armed := false
	if ops_panel != null:
		armed = ops_panel._pending == OpsPanel.Pending.FILLET_EDGES \
				or ops_panel._pending == OpsPanel.Pending.CHAMFER_EDGES
	_strip_radius_box.visible = armed
	if _strip_radius == null:
		return
	if armed:
		# Typed 1 / 1.5 / 10 must not snap to the arrow step.
		_strip_radius.min_value = 0.05
		_strip_radius.max_value = 100.0
		_strip_radius.custom_arrow_step = 0.5
		_strip_radius.step = 0.001
	if not armed:
		return
	if _strip_line_focused() and _strip_user_typed():
		if ops_panel != null and ops_panel.has_method("dressup_radius") \
				and _typed_strip_disagrees(ops_panel.dressup_radius()):
			_panel_changed_while_strip_focused = true
		return
	if ops_panel != null and ops_panel.has_method("dressup_radius"):
		_write_strip_radius(ops_panel.dressup_radius())
		var le := _strip_radius.get_line_edit()
		if le != null:
			_strip_focus_text = le.text
			SxUi.pin_line_start(le)


func _sync_strip_jaw_af() -> void:
	if _strip_jaw_box == null:
		return
	# AF 10/12/14 only when this body actually drives jaw_af (a hex opening).
	# A plain extrude has the seeded variable and no jaw, so the chips stay hidden.
	_strip_jaw_box.visible = view != null and view.selected_instance == "" \
			and _body_uses_jaw_af(view.selected_body)


## True when a feature of `body_id` stores a `jaw_af` expression (hex diameter).
func _body_uses_jaw_af(body_id: String) -> bool:
	if view == null or view.doc == null or body_id == "" \
			or not view.doc.has_method("graph_features"):
		return false
	var own := {}
	var feats: Array = view.doc.graph_features()
	for f in feats:
		if str(f.get("output_body", "")) == body_id:
			var fid := str(f.get("id", ""))
			if fid != "":
				own[fid] = true
	for f in feats:
		var params := str(f.get("params", ""))
		if not params.contains("jaw_af"):
			continue
		if own.has(str(f.get("id", ""))):
			return true
		if str(f.get("output_body", "")) == body_id:
			return true
		var parsed = JSON.parse_string(params)
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		for key in ["target", "blank", "tool", "a", "b", "body"]:
			var id := str(parsed.get(key, ""))
			if id != "" and own.has(id):
				return true
	return false


func _ensure_finish_click_shield() -> Control:
	if _finish_click_shield != null and is_instance_valid(_finish_click_shield):
		return _finish_click_shield
	var shield := Control.new()
	shield.name = "FinishClickShield"
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	shield.focus_mode = Control.FOCUS_NONE
	shield.visible = false
	shield.z_index = 20
	shield.gui_input.connect(func(_ev: InputEvent) -> void:
		shield.accept_event())
	add_child(shield)
	_finish_click_shield = shield
	return shield


func _visible_extrude_button() -> Control:
	if _extrude_button != null and is_instance_valid(_extrude_button):
		if _extrude_button.is_visible_in_tree():
			return _extrude_button
		return null
	if not is_inside_tree():
		return null
	_extrude_button = get_tree().root.find_child("ExtrudeButton", true, false) as Control
	if _extrude_button != null and _extrude_button.is_visible_in_tree():
		return _extrude_button
	return null


## Last on-screen Extrude button rect. The finish bar may already be hidden
## by the time a later handler runs; the press that committed is enough.
func _remember_extrude_rect() -> void:
	var btn := _visible_extrude_button()
	if btn == null:
		return
	var rect := btn.get_global_rect().grow(4.0)
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	_extrude_button_rect = rect


func _begin_finish_press_guard() -> void:
	_remember_extrude_rect()
	_finish_press_guard_on = true
	_finish_press_guard_until_msec = Time.get_ticks_msec() + POST_FINISH_PRESS_GUARD_MSEC
	# finished fires on the Extrude button's release, so that click is already up.
	_finish_press_released = true
	_finish_press_moved = false


## True while a left press on the part chip row must not run a chip action.
## Holds for ~400 ms and until the pointer has been released outside the
## Extrude rect, so a second press in the same gesture cannot hit Hide.
func _part_chip_guard_active() -> bool:
	if not _finish_press_guard_on:
		return false
	if Time.get_ticks_msec() < _finish_press_guard_until_msec:
		return true
	return not _finish_press_released or not _finish_press_moved


func _press_on_part_chip_row(at: Vector2) -> bool:
	if _selection_strip == null or not _selection_strip.visible:
		return false
	var r := _selection_strip.get_global_rect()
	if r.get_area() < 4.0 or r.get_area() > _chrome_area_cap():
		return false
	return r.has_point(at)


func _track_finish_press_guard(event: InputEvent) -> void:
	if not _finish_press_guard_on:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_finish_press_released = not (event as InputEventMouseButton).pressed
		return
	if event is InputEventMouseMotion and _finish_click_rect.size.x >= 2.0:
		var at := _pointer_viewport_pos(event as InputEventMouse)
		if not _finish_click_rect.has_point(at):
			_finish_press_moved = true


## Eat a left press that would repeat the Extrude click onto the part chips.
func _swallow_finish_press(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not _finish_click_shield_armed and not _part_chip_guard_active():
		return false
	var at := _pointer_viewport_pos(mb)
	var on_extrude := _finish_click_shield_armed and _finish_click_rect.size.x >= 2.0 \
			and _finish_click_rect.has_point(at)
	# Whole chip row only while the pointer is still on the Extrude rect.
	# A motion onto Fillet (or any other chip) is a new gesture and must land.
	var on_row := _part_chip_guard_active() and not _finish_press_moved \
			and _press_on_part_chip_row(at)
	if not on_extrude and not on_row:
		return false
	if mb.pressed:
		_note_click("drop:shield", at)
	return true


## A later click that is not the Extrude follow-up ends the dead zone.
func _note_finish_press_outside(event: InputEvent) -> void:
	if not _finish_click_shield_armed or not _is_left_press(event):
		return
	var at := _pointer_viewport_pos(event as InputEventMouse)
	if _finish_click_rect.size.x >= 2.0 and _finish_click_rect.has_point(at):
		return
	# A chip press ends the shield after the click is delivered. The row y
	# stays where the post-Extrude layout put it.
	if _press_on_part_chip_row(at):
		call_deferred("_disarm_finish_click_shield")
		return
	# Menu bar, popup, status bar, HUD, docks. A File / View press must not
	# drop the shield: that relayout used to park the chip row on the Extrude
	# pixel. A rail tool still disarms (sketch start).
	if _sketch_rail_button_at(at) == null and _shield_press_is_chrome(at):
		return
	call_deferred("_disarm_finish_click_shield")


## Cover the Extrude button so a same-pixel follow-up is eaten, and keep the
## part chip row off that rect. Motion inside or away from the button does
## not drop the cover: sx-038's second click comes back to the same pixel
## after the pointer has moved. A new sketch, or a left press elsewhere,
## drops it.
func _arm_finish_click_shield() -> void:
	if not is_inside_tree():
		return
	_remember_extrude_rect()
	var rect := _extrude_button_rect
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		# No rect to hold. The chip-row window is the 400 ms timer only.
		_finish_press_moved = true
		return
	_finish_click_rect = rect
	_finish_click_global = rect.get_center()
	_finish_click_shield_armed = true
	var shield := _ensure_finish_click_shield()
	var origin := get_global_rect().position
	shield.position = rect.position - origin
	shield.size = rect.size
	shield.visible = true
	move_child(shield, get_child_count() - 1)
	if _finish_click_rect.size.y >= 2.0:
		_finish_strip_floor_y = _finish_click_rect.end.y - get_global_rect().position.y + 6.0
	_layout_selection_strip()


func _disarm_finish_click_shield() -> void:
	if not _finish_click_shield_armed and not _finish_press_guard_on \
			and (_finish_click_shield == null or not _finish_click_shield.visible):
		return
	_finish_click_shield_armed = false
	_finish_press_guard_on = false
	_finish_press_guard_until_msec = 0
	_finish_press_released = true
	_finish_press_moved = true
	_finish_click_rect = Rect2()
	if _finish_click_shield != null and is_instance_valid(_finish_click_shield):
		_finish_click_shield.visible = false
	_sync_chip_mouse_under_extrude()
	# The chip-row y was settled when the shield armed. Laying out again
	# pulls the row back onto the Extrude pixel.


func _shield_press_is_chrome(at: Vector2) -> bool:
	if _over_chrome(at):
		return true
	var tree := get_tree()
	if tree == null:
		return false
	for node_name in ["FileMenu", "StatusBar", "Timeline", "OpsPanel", "Palette", "CardPanel"]:
		var ctrl := tree.root.find_child(node_name, true, false) as Control
		if ctrl != null and ctrl.is_visible_in_tree() and ctrl.get_global_rect().has_point(at):
			return true
	return _popup_contains_point(tree.root, at)


func _popup_contains_point(node: Node, at: Vector2) -> bool:
	if node == null:
		return false
	if node is PopupMenu or node is PopupPanel:
		var pop := node as Window
		if pop.visible:
			var rect := Rect2(Vector2(pop.position), Vector2(pop.size))
			if rect.has_point(at):
				return true
	for child in node.get_children():
		if _popup_contains_point(child, at):
			return true
	return false


## Chip-row top, in Interaction space, settled when the Extrude shield arms.
## Later layouts (including disarm) keep this floor so the row cannot jump
## back onto the Extrude pixel.
var _finish_strip_floor_y := -1.0


## While the shield is up, the chip row starts below the Extrude button so
## Hide (and every other state-changing chip) is not on that pixel. The floor
## stays after disarm: a File-menu press used to clear it and park the row
## on that pixel.
func _finish_click_strip_y(y_natural: float) -> float:
	if _finish_strip_floor_y >= 0.0:
		return maxf(y_natural, _finish_strip_floor_y)
	if not _finish_click_shield_armed or _selection_strip == null:
		return y_natural
	if _finish_click_rect.size.y < 2.0:
		return y_natural
	var floor_y := _finish_click_rect.end.y - get_global_rect().position.y + 6.0
	return maxf(y_natural, floor_y)


## A chip that still intersects the Extrude rect cannot take a click.
func _sync_chip_mouse_under_extrude() -> void:
	if _selection_strip == null:
		return
	var block := _finish_click_shield_armed and _finish_click_rect.size.x >= 2.0
	_set_chip_mouse_under_extrude(_selection_strip, block)


func _set_chip_mouse_under_extrude(node: Node, block: bool) -> void:
	if node is BaseButton:
		var b := node as BaseButton
		var hit := block and b.get_global_rect().intersects(_finish_click_rect)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE if hit else Control.MOUSE_FILTER_STOP
	for child in node.get_children():
		_set_chip_mouse_under_extrude(child, block)


func _ctx_jaw_af(size: int) -> void:
	if Time.get_ticks_msec() < _post_finish_chip_guard_until_msec:
		return
	if view == null or view.doc == null:
		status.emit("Failed to set jaw_af")
		return
	if not view.doc.set_variable("jaw_af", str(size)):
		status.emit("Failed to set jaw_af")
		return
	var fitted := true
	if ops_panel != null and ops_panel.has_method("reclamp_hex_openings"):
		fitted = ops_panel.reclamp_hex_openings()
	if fitted:
		view.doc.save_configuration(str(size))
		view.doc.activate_configuration(str(size))
	view.graph_changed()
	view.refresh()
	view.document_changed.emit()
	var err := ""
	if view.doc.has_method("last_graph_error"):
		err = str(view.doc.last_graph_error())
	if err != "":
		status.emit("jaw_af = %d (config %d) — regenerate: %s" % [size, size, err])
	else:
		status.emit("jaw_af = %d (config %d)" % [size, size])


func _press_hits_triball_ring(pt: Vector3) -> bool:
	if triball == null or not triball.active:
		return false
	var axis: Vector3 = triball.axis.normalized() if triball.axis.length_squared() > 1e-12 else Vector3.UP
	var radial: Vector3 = pt - triball.origin
	var along: float = radial.dot(axis)
	radial = radial - axis * along
	var rlen := radial.length()
	# Ring radius matches TriBallGizmo._rebuild (12 mm), with a grab slop.
	if absf(along) <= 4.0 and absf(rlen - 12.0) <= 4.0:
		return true
	if rlen <= 4.0 and along >= -2.0 and along <= 16.0:
		return true
	return false


func _find_main() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method("_update_panel_visibility") and n.get("timeline") != null:
			return n
		n = n.get_parent()
	return null


func _ctx_group() -> void:
	var ids := _selected_body_ids()
	if ids.is_empty():
		status.emit("Group: select one or more bodies")
		return
	view.isolate(ids)
	status.emit("Isolated %d body(s)" % ids.size())
	_refresh_selection_strip()


func _ctx_similar() -> void:
	var n: int = view.select_similar()
	status.emit("Similar: %d body(s) selected" % n if n > 0 else "Similar: nothing matched")
	_refresh_transform_hud()
	_refresh_selection_strip()


## Instant pairwise boolean: primary keeps the result; other selected bodies
## are tools (consumed). Chains left→right when more than two are selected.
func _ctx_boolean(op: String) -> void:
	if view == null or view.selected_bodies.size() < 2:
		status.emit("%s needs two or more bodies selected" % op.capitalize())
		return
	var primary: String = view.selected_body
	if primary == "":
		primary = str(view.selected_bodies[view.selected_bodies.size() - 1])
	var tools: Array = []
	for id in view.selected_bodies:
		if str(id) != primary:
			tools.append(str(id))
	var ok_count := 0
	for tool in tools:
		if view.boolean_bodies(primary, tool, op):
			ok_count += 1
		else:
			status.emit("Boolean %s failed on tool %s" % [op, str(tool).left(8)])
			view.select_entity(primary, "")
			return
	view.select_entity(primary, "")
	status.emit("Boolean %s applied (%d tool%s)" % [
			op, ok_count, "" if ok_count == 1 else "s"])


func _ctx_hide() -> void:
	var ids := _selected_body_ids()
	if ids.is_empty():
		# After a hide the selection is cleared — second Hide restores.
		if view != null and not view.hidden_bodies.is_empty():
			view.unhide_all()
			status.emit("All shown")
		else:
			status.emit("Hide: select a body")
		return
	# Toggle: if every selected body is already hidden, unhide them.
	var all_hidden := true
	for id in ids:
		if not view.hidden_bodies.has(id):
			all_hidden = false
			break
	if all_hidden:
		for id in ids:
			view.set_body_hidden(id, false)
		status.emit("%d shown" % ids.size())
	else:
		for id in ids:
			view.set_body_hidden(id, true)
		status.emit("%d hidden — Hide again or View ▸ Unhide all to restore" % ids.size())


func _ctx_isolate() -> void:
	view.isolate(_selected_body_ids())
	status.emit("Isolated")


func _ctx_delete() -> void:
	_delete_selection()


func _ctx_print_check() -> void:
	if view == null or view.doc == null:
		status.emit("Print check: no document")
		return
	var r: Dictionary = view.doc.print_analyze(view.selected_body)
	status.emit(str(r.get("digest", "Print check")))


func _ctx_look_at() -> void:
	if camera == null or view == null or view.selected_face == "":
		status.emit("Select a face first")
		return
	var n := view.selected_face_normal()
	camera.look_along_model_normal(n)
	status.emit("Look at face")


func _show_orient_popup() -> void:
	if _orient_popup == null:
		return
	_rebuild_orient_popup()
	var center := get_viewport().get_visible_rect().get_center()
	_orient_popup.popup(Rect2i(Vector2i(center) - Vector2i(80, 120), Vector2i(180, 320)))


func _on_orient_id(id: int) -> void:
	if camera == null:
		return
	var orient_id := {
		1: "front", 2: "right", 3: "top", 4: "back",
		6: "left", 7: "iso", 8: "bottom",
	}
	if orient_id.has(id):
		var vid := str(orient_id[id])
		camera.apply_standard_view_id(vid)
		var spec := OrbitCamera.standard_view_by_id(vid)
		if not spec.is_empty():
			status.emit("%s view" % str(spec["label"]))
		return
	match id:
		5:
			camera.toggle_projection()
			status.emit("Projection toggled")
		20:
			camera.frame_selection_or_all(false)
		21:
			camera.frame_selection_or_all(true)


# --- on-canvas gizmos ---

func _axis_label(axis: Vector3) -> String:
	if absf(axis.x) > 0.5:
		return "X"
	if absf(axis.y) > 0.5:
		return "Y"
	return "Z"


func _selection_center() -> Vector3:
	var bb := view.selection_bbox()
	if bb.is_empty():
		return Vector3.ZERO
	return bb["center"]


func _axis_len() -> float:
	var bb := view.selection_bbox()
	if bb.is_empty():
		return 40.0
	var s: Vector3 = bb["size"]
	return maxf(maxf(s.x, s.y), s.z) * AXIS_LEN_FRAC + 12.0


## Radius that clears the selection AABB corners with a small pad (not _axis_len —
## that includes a large fixed offset meant for lift/stretch grips).
func _rotate_radius() -> float:
	var bb := view.selection_bbox()
	if bb.is_empty():
		return 20.0
	var s: Vector3 = bb["size"]
	# Half-diagonal of the AABB — rings sit just outside the solid.
	return maxf(s.length() * 0.5 * 1.08, 2.0)


## Rotation grips: three arcs about principal axes through the selection center.
func _rotate_grips() -> Array:
	if view == null or view.selected_body == "" or view.selected_face != "":
		return []
	if view.selection_size() != 1:
		return []
	var c := _selection_center()
	var r := _rotate_radius()
	return [
		{"axis": Vector3.RIGHT, "center": c, "radius": r, "color": Color(0.9, 0.25, 0.2)},
		{"axis": Vector3.UP, "center": c, "radius": r, "color": Color(0.25, 0.85, 0.3)},
		{"axis": Vector3(0, 0, 1), "center": c, "radius": r, "color": Color(0.3, 0.55, 1.0)},
	]


func _circle_frame(axis: Vector3) -> Array:
	# Orthonormal u,v spanning the plane perpendicular to axis.
	var a := axis.normalized()
	var u := a.cross(Vector3.UP)
	if u.length_squared() < 1e-8:
		u = a.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := a.cross(u).normalized()
	return [u, v]


func _angle_about_axis(screen_pos: Vector2, axis: Vector3, center: Vector3) -> float:
	var hit = _plane_point_along_axis(screen_pos, axis, center)
	if hit == null:
		return 0.0
	var frame: Array = _circle_frame(axis)
	var d: Vector3 = hit - center
	return atan2(d.dot(frame[1]), d.dot(frame[0]))


func _plane_point_along_axis(screen_pos: Vector2, axis: Vector3, center: Vector3) -> Variant:
	var ray := _model_ray(screen_pos)
	var o: Vector3 = ray[0]
	var d: Vector3 = ray[1]
	var n := axis.normalized()
	var denom := d.dot(n)
	if absf(denom) < 1e-9:
		return null
	var t := (center - o).dot(n) / denom
	if t < 0.0:
		return null
	return o + d * t


## Screen-space pick targets: the four angle ticks on each rotate ring
## (not the whole arc — full-circle sampling stole empty-space clicks).
func _rotate_tick_points(g: Dictionary) -> Array:
	var frame: Array = _circle_frame(g["axis"])
	var u: Vector3 = frame[0]
	var v: Vector3 = frame[1]
	var c: Vector3 = g["center"]
	var r: float = g["radius"]
	var pts: Array = []
	for i in range(4):
		var ang := TAU * 0.25 * float(i)
		pts.append(c + (u * cos(ang) + v * sin(ang)) * r)
	return pts


func _pick_rotate_grip(screen_pos: Vector2) -> Dictionary:
	var best := {}
	var best_d := AXIS_HANDLE_PX
	for g in _rotate_grips():
		for pt in _rotate_tick_points(g):
			var d: float = _model_to_screen(pt).distance_to(screen_pos)
			if d < best_d:
				best_d = d
				best = g
	return best


func _face_pull_anchor() -> Dictionary:
	if view == null or view.selected_face == "" or view.selected_body == "":
		return {}
	var n := view.selected_face_normal()
	if n.length_squared() < 1e-8:
		return {}
	n = n.normalized()
	var bb := view.selection_bbox()
	if bb.is_empty():
		return {}
	var c: Vector3 = bb["center"]
	var half: Vector3 = bb["size"] * 0.5
	var anchor := c + Vector3(
		n.x * half.x if absf(n.x) > 0.5 else 0.0,
		n.y * half.y if absf(n.y) > 0.5 else 0.0,
		n.z * half.z if absf(n.z) > 0.5 else 0.0)
	var tip := _screen_capped_tip(anchor, anchor + n * maxf(_axis_len() * 0.8, 20.0))
	return {"point": tip, "anchor": anchor, "normal": n}


func _pick_push_pull_handle(screen_pos: Vector2) -> Dictionary:
	var h := _face_pull_anchor()
	if h.is_empty():
		return {}
	if _model_to_screen(h["point"]).distance_to(screen_pos) > AXIS_HANDLE_PX:
		return {}
	return h


func _draw_selection_gizmos() -> void:
	if view == null or view.selected_body == "" or _place_kind != "":
		return
	if camera == null or model_space == null:
		return
	# Orbit / box-select: no mod chrome.
	if _drag_mode == DragMode.ORBIT_VIEW or _drag_mode == DragMode.BOX_SELECT:
		return

	# Active mod: only that mod's controls (minimalism).
	match _drag_mode:
		DragMode.RESIZE_BODY:
			_draw_active_stretch_only()
			return
		DragMode.ROTATE_BODY:
			for g in _rotate_grips():
				if (g["axis"] as Vector3).distance_squared_to(_rotate_axis) < 1e-8:
					_draw_rotate_arc(g)
			return
		DragMode.MOVE_BODY, DragMode.MOVE_INSTANCE:
			_draw_move_feedback()
			return
		DragMode.PUSH_PULL:
			_draw_pull_handle()
			return

	# Idle: full affordance set for the current selection.
	_draw_idle_stretch_grips()
	var z_grip := _z_move_grip_anchor()
	if not z_grip.is_empty():
		_draw_lift_grip(_model_to_screen(z_grip["base"]), _model_to_screen(z_grip["point"]))
	if _active_plane_custom and view.selection_size() >= 1:
		_draw_active_plane_hint()
	for g in _rotate_grips():
		_draw_rotate_arc(g)
	_draw_pull_handle()


func _draw_idle_stretch_grips() -> void:
	if not view.is_primitive_body(view.selected_body) or view.selection_size() != 1:
		return
	var bb := view.selection_bbox()
	if bb.is_empty():
		return
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var pad := maxf(maxf(bb["size"].x, bb["size"].y), bb["size"].z) * 0.06 + 2.0
	var faces: Array[Dictionary] = [
		{"p": Vector3(mx.x, (mn.y + mx.y) * 0.5, (mn.z + mx.z) * 0.5), "n": Vector3(1, 0, 0)},
		{"p": Vector3(mn.x, (mn.y + mx.y) * 0.5, (mn.z + mx.z) * 0.5), "n": Vector3(-1, 0, 0)},
		{"p": Vector3((mn.x + mx.x) * 0.5, mx.y, (mn.z + mx.z) * 0.5), "n": Vector3(0, 1, 0)},
		{"p": Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5), "n": Vector3(0, -1, 0)},
		{"p": Vector3((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mx.z), "n": Vector3(0, 0, 1)},
		{"p": Vector3((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z), "n": Vector3(0, 0, -1)},
	]
	var stretch_col := Color(0.25, 0.75, 1.0, 0.95)
	for f in faces:
		var tip_m := _screen_capped_tip(f["p"], f["p"] + f["n"] * maxf(pad * 3.0, 8.0))
		_draw_stretch_arrow(_model_to_screen(f["p"]), _model_to_screen(tip_m), stretch_col)


## Only the stretch face being dragged (hides rotate / other stretches / pull).
func _draw_active_stretch_only() -> void:
	if not view.is_primitive_body(view.selected_body):
		return
	var bb := view.selection_bbox()
	if bb.is_empty():
		return
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var pad := maxf(maxf(bb["size"].x, bb["size"].y), bb["size"].z) * 0.06 + 2.0
	var s := _resize_signs
	var p := Vector3(
		mx.x if s.x > 0.0 else (mn.x if s.x < 0.0 else (mn.x + mx.x) * 0.5),
		mx.y if s.y > 0.0 else (mn.y if s.y < 0.0 else (mn.y + mx.y) * 0.5),
		mx.z if s.z > 0.0 else (mn.z if s.z < 0.0 else (mn.z + mx.z) * 0.5))
	var n := Vector3(signf(s.x), signf(s.y), signf(s.z))
	if n.length_squared() < 1e-8:
		return
	n = n.normalized()
	var tip_m := _screen_capped_tip(p, p + n * maxf(pad * 3.0, 8.0))
	_draw_stretch_arrow(_model_to_screen(p), _model_to_screen(tip_m), Color(0.25, 0.75, 1.0, 0.95))


func _draw_move_feedback() -> void:
	if _drag_mode != DragMode.MOVE_BODY:
		return
	if _drag_accum.length() > 1e-4:
		var old_s := _model_to_screen(_move_start_center)
		var new_s := _model_to_screen(_move_start_center + _drag_accum)
		draw_line(old_s, new_s, Color(1.0, 0.85, 0.2, 0.9), 1.5)
		_draw_center_mark(old_s, Color(0.85, 0.85, 0.9, 0.95))
		_draw_center_mark(new_s, Color(1.0, 0.75, 0.15, 0.95))
		draw_string(ThemeDB.fallback_font, old_s + Vector2(8, -8), "old",
				HORIZONTAL_ALIGNMENT_LEFT, -1, UiScale.body(), Color(0.85, 0.85, 0.9))
		draw_string(ThemeDB.fallback_font, new_s + Vector2(8, -8), "new",
				HORIZONTAL_ALIGNMENT_LEFT, -1, UiScale.body(), Color(1.0, 0.75, 0.15))
	if not _move_snap_active.is_empty():
		_draw_move_snap_guide()
	if _move_axis_lock >= 0:
		_draw_move_lock_axis()


func _draw_pull_handle() -> void:
	var pull := _face_pull_anchor()
	if pull.is_empty():
		return
	var a: Vector2 = _model_to_screen(pull["anchor"])
	var t: Vector2 = _model_to_screen(pull["point"])
	var col2 := Color(1.0, 0.76, 0.03, 0.95)
	_draw_stretch_arrow(a, t, col2)
	draw_string(ThemeDB.fallback_font, t + Vector2(8, -8), "Pull", HORIZONTAL_ALIGNMENT_LEFT, -1, UiScale.body(), col2)


## Stretch / pull: single chevron pointing away from the face.
func _draw_stretch_arrow(base: Vector2, tip: Vector2, color: Color) -> void:
	var delta := tip - base
	if delta.length_squared() < 9.0:
		draw_circle(tip, 4.0, color)
		return
	var dir := delta.normalized()
	var shaft_end := tip - dir * 7.0
	draw_line(base, shaft_end, color, 2.0)
	var perp := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([
		tip, tip - dir * 8.0 + perp * 5.0, tip - dir * 8.0 - perp * 5.0,
	]), color)


## Lift / approach plane: double-headed along the shaft with a mid “floor plate”.
## Visually distinct from stretch chevrons.
func _draw_lift_grip(base: Vector2, tip: Vector2) -> void:
	var col := Color(1.0, 0.82, 0.2, 0.95)
	var delta := tip - base
	if delta.length_squared() < 16.0:
		tip = base + Vector2(0, -28)
		delta = tip - base
	var dir := delta.normalized()
	var perp := Vector2(-dir.y, dir.x)
	var mid := base.lerp(tip, 0.55)
	# Shaft
	draw_line(base + dir * 6.0, tip - dir * 6.0, col, 2.5)
	# Up and down heads
	draw_colored_polygon(PackedVector2Array([
		tip, tip - dir * 9.0 + perp * 5.5, tip - dir * 9.0 - perp * 5.5,
	]), col)
	draw_colored_polygon(PackedVector2Array([
		base, base + dir * 9.0 + perp * 5.5, base + dir * 9.0 - perp * 5.5,
	]), col)
	# Mid plate = “active plane” cue (horizontal bar + small square).
	var plate := 9.0
	draw_line(mid - perp * plate, mid + perp * plate, Color(0.95, 0.95, 0.98, 0.95), 2.5)
	draw_rect(Rect2(mid - Vector2(4, 4), Vector2(8, 8)), col, false, 1.5)
	draw_string(ThemeDB.fallback_font, tip + perp * 8.0 + Vector2(2, -4), "lift",
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiScale.body(), col)


## Screen-space outline of the active move plane near the selection.
func _draw_active_plane_hint() -> void:
	var bb := view.selection_bbox()
	if bb.is_empty():
		return
	var c: Vector3 = bb["center"]
	var n := _active_plane_n()
	# Project center onto the plane (keeps the hint on the chosen face height).
	var origin := active_plane_origin
	c = c - n * (c - origin).dot(n)
	var x := n.cross(Vector3(0, 0, 1))
	if x.length_squared() < 1e-12:
		x = Vector3(1, 0, 0)
	else:
		x = x.normalized()
	var y := n.cross(x).normalized()
	var half := maxf(maxf(bb["size"].x, bb["size"].y), bb["size"].z) * 0.55 + 4.0
	var corners: Array[Vector3] = [
		c + (x + y) * half,
		c + (x - y) * half,
		c + (-x - y) * half,
		c + (-x + y) * half,
	]
	var col := Color(1.0, 0.82, 0.25, 0.55)
	for i in range(4):
		var a := _model_to_screen(corners[i])
		var b := _model_to_screen(corners[(i + 1) % 4])
		draw_dashed_line(a, b, col, 1.5, 6.0, true)


func _draw_center_mark(screen: Vector2, color: Color) -> void:
	draw_circle(screen, 4.0, color)
	draw_line(screen + Vector2(-8, 0), screen + Vector2(8, 0), color, 1.5)
	draw_line(screen + Vector2(0, -8), screen + Vector2(0, 8), color, 1.5)


## Dotted snap guide: source→target anchors + gap length between closest surfaces.
func _draw_move_snap_guide() -> void:
	if _move_snap_active.is_empty():
		return
	var col := Color(0.35, 0.9, 0.85, 0.95)
	var src: Vector3 = _move_snap_active["src"]
	var dst: Vector3 = _move_snap_active["dst"]
	var a := _model_to_screen(src)
	var b := _model_to_screen(dst)
	if a.distance_squared_to(b) > 1.0:
		draw_dashed_line(a, b, col, 1.5, 5.0, true)
	else:
		draw_circle(a, 3.5, col)
	_draw_center_mark(a, col)
	_draw_center_mark(b, col)
	var gap_a: Vector3 = _move_snap_active.get("gap_a", src)
	var gap_b: Vector3 = _move_snap_active.get("gap_b", dst)
	var gap_mm: float = float(_move_snap_active.get("gap_mm", 0.0))
	var ga := _model_to_screen(gap_a)
	var gb := _model_to_screen(gap_b)
	if gap_mm > 1e-3 and ga.distance_squared_to(gb) > 1.0:
		var gap_col := Color(0.95, 0.85, 0.35, 0.95)
		draw_dashed_line(ga, gb, gap_col, 1.25, 4.0, true)
		var mid := ga.lerp(gb, 0.5)
		draw_string(ThemeDB.fallback_font, mid + Vector2(6, -6),
				"%.2f mm" % gap_mm, HORIZONTAL_ALIGNMENT_LEFT, -1, UiScale.body(), gap_col)
	elif str(_move_snap_active.get("kind", "")) != "grid":
		var mid2 := a.lerp(b, 0.5)
		var label := "0 mm" if gap_mm <= 1e-3 else ("%.2f mm" % gap_mm)
		draw_string(ThemeDB.fallback_font, mid2 + Vector2(6, -6), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, UiScale.body(), col)


## Highlight the locked principal axis (or active-plane normal for lift) through
## the live move center.
func _draw_move_lock_axis() -> void:
	var dir := Vector3.ZERO
	var col := Color(1, 1, 1, 0.95)
	match _move_axis_lock:
		AXIS_X:
			dir = Vector3(1, 0, 0)
			col = Color(0.95, 0.25, 0.22, 0.95)
		AXIS_Y:
			dir = Vector3(0, 1, 0)
			col = Color(0.3, 0.85, 0.3, 0.95)
		AXIS_Z:
			dir = _active_plane_n()
			col = Color(1.0, 0.82, 0.2, 0.95)
		_:
			return
	var c := _move_start_center + _drag_accum
	var half := maxf(_axis_len() * 1.2, 25.0)
	var a := _model_to_screen(c - dir * half)
	var b := _model_to_screen(c + dir * half)
	draw_line(a, b, col, 2.5)
	_draw_center_mark(_model_to_screen(c), col)


func _draw_rotate_arc(g: Dictionary) -> void:
	var frame: Array = _circle_frame(g["axis"])
	var u: Vector3 = frame[0]
	var v: Vector3 = frame[1]
	var c: Vector3 = g["center"]
	var r: float = g["radius"]
	var col: Color = g["color"]
	const SEGS := 48
	var prev := Vector2.ZERO
	for i in range(SEGS + 1):
		var ang := TAU * float(i) / float(SEGS)
		var pt: Vector3 = c + (u * cos(ang) + v * sin(ang)) * r
		var sp := _model_to_screen(pt)
		if i > 0:
			draw_line(prev, sp, col, 2.0)
		prev = sp
	# Grip ticks at 90° intervals.
	for i in range(4):
		var ang2 := TAU * 0.25 * float(i)
		var tick: Vector3 = c + (u * cos(ang2) + v * sin(ang2)) * r
		var ts := _model_to_screen(tick)
		draw_circle(ts, 4.0, col)
		draw_circle(ts, 4.0, Color(1, 1, 1, 0.65))


func _draw_push_pull_preview() -> void:
	var tip := _drag_start_point + _drag_normal * _pp_preview_dist
	var a := _model_to_screen(_drag_start_point)
	var t := _model_to_screen(tip)
	draw_line(a, t, Color(1.0, 0.72, 0.2, 0.95), 2.5)
	draw_circle(t, 5.0, Color(1.0, 0.72, 0.2))
	var label := "%.1f mm" % _pp_preview_dist
	var pos := _pp_badge_screen + Vector2(10, -18)
	draw_rect(Rect2(pos - Vector2(4, 2), Vector2(70, 18)), Color(0.12, 0.14, 0.18, 0.85), true)
	draw_string(ThemeDB.fallback_font, pos + Vector2(2, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiScale.body(), Color(1, 0.9, 0.6))
