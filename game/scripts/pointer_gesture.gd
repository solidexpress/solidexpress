class_name PointerGesture
extends RefCounted
## Pointer press / drag / release / box / abandon / swallow. ViewportInteraction keeps same-name wrappers and emits click_disposition / status.

var host: Node
var handle_system: HandleSystem

var _drag_pp_applied := 0.0
var _drag_start_mouse := Vector2.ZERO
var _extrude_button: Control
var _extrude_button_rect := Rect2()
var _finish_click_global := Vector2.ZERO
var _finish_click_rect := Rect2()
var _finish_click_shield_armed := false
var _finish_press_guard_on := false
var _finish_press_guard_until_msec := 0
var _finish_press_moved := false
var _finish_press_released := true
var _finish_strip_floor_y := -1.0
var _instance_grab_point := Vector3.ZERO
var _instance_start_xform := Transform3D.IDENTITY
var _orbit_start_pose: Dictionary = {}
var _pending_move_point := Vector3.ZERO
var _pending_move_z_lock := false
var _rotate_angle := 0.0
var _rotate_start_angle := 0.0
var box_colours_override: Variant = null
var last_click_disposition := ""
var press_trace_log: PackedStringArray = PackedStringArray()

## IDLE → PRESSED → DRAGGING / BOX → RELEASED | ABANDONED | SWALLOWED
enum State { IDLE, PRESSED, DRAGGING, BOX, RELEASED, ABANDONED, SWALLOWED }
var state := State.IDLE


func bind(node: Node) -> void:
	host = node
	if handle_system == null:
		handle_system = HandleSystem.new()
		handle_system.bind(node)


func handles() -> HandleSystem:
	if handle_system == null:
		handle_system = HandleSystem.new()
		handle_system.bind(host)
	return handle_system


func _wire_post_finish_guard() -> void:
	var vi = host
	if vi.sketch_mode == null:
		return
	vi.sketch_mode.finished.connect(func(_id: String) -> void:
		vi._post_finish_chip_guard_until_msec = Time.get_ticks_msec() + ViewportInteraction.POST_FINISH_CHIP_GUARD_MSEC
		_begin_finish_press_guard()
		_arm_finish_click_shield())

## One Esc outside a sketch: release a focused LineEdit / SpinBox (HUD W/H/D),
## drop TriBall when the gizmo is active or visible, and clear the selection.
## Clearing the selection is what hides the rotate rings and the lift grip.
## Returns true when at least one of those did something. Sketch Esc does not
## call this.
func cancel_stack() -> bool:
	var vi = host
	# Menu-closing Esc is the same frame as popup_hide. A later Esc (walk 1
	# N17, ~1 s after HudView hide) must still clear the selection. Do not
	# treat a leftover watched Window as "this key closed a menu".
	var main_esc = vi._find_main()
	if main_esc != null and main_esc.has_method("_esc_just_closed_menu") \
			and bool(main_esc._esc_just_closed_menu()):
		return true
	var acted = false
	var vp = vi.get_viewport()
	var main_pp = vi._find_main()
	if vi._shell_chrome != null and vi._shell_chrome.cancel():
		vi.status.emit("Shell cancelled")
		return true
	if main_pp != null and main_pp.has_method("cancel_property_panel") and main_pp.cancel_property_panel():
		if vp != null and vi._should_release_cancel_focus(vp.gui_get_focus_owner()):
			vp.gui_get_focus_owner().release_focus()
		vi.status.emit("Edits cancelled")
		return true
	if vi.ops_panel != null and vi.ops_panel.cancel_pending_pick():
		vi.clear_hole_markers()
		if vp != null and vi._should_release_cancel_focus(vp.gui_get_focus_owner()):
			vp.gui_get_focus_owner().release_focus()
		return true
	if main_pp != null:
		var sb = main_pp.get("sweep_boss")
		if sb != null and sb.has_method("cancel") and bool(sb.cancel()):
			return true
	if vi._place_kind != "":
		vi._disarm_place(true)
		return true
	if _cancel_modifying_drag():
		return true
	if vp != null:
		var focus = vp.gui_get_focus_owner()
		if vi._should_release_cancel_focus(focus):
			focus.release_focus()
			acted = true
	if vi.triball != null and (vi.triball.active or vi.triball.visible):
		vi.triball.cancel()
		vi.status.emit("TriBall cancelled")
		acted = true
	if handles().busy():
		handles().cancel()
		acted = true
	var had_sel = vi.view != null and (vi.view.selected_body != "" \
			or vi.view.selection_size() > 0 or vi.view.selected_instance != "")
	if had_sel:
		vi.view.clear_selection()
		var main_n = vi._find_main()
		if main_n != null and main_n.has_method("_update_panel_visibility"):
			main_n._update_panel_visibility()
		vi.status.emit("Selection cleared")
		acted = true
	return acted


## Esc during a live / pending body translate restores the pre-drag pose and
## does not commit. A later click can still select the face.
func _cancel_modifying_drag() -> bool:
	var vi = host
	if vi._drag_mode != ViewportInteraction.DragMode.MOVE_BODY and vi._drag_mode != ViewportInteraction.DragMode.MOVE_INSTANCE \
			and not vi._pending_body_move and not vi._pending_instance_move:
		return false
	if vi._drag_mode == ViewportInteraction.DragMode.MOVE_BODY and vi.view != null:
		var node = vi.view.body_node(vi.view.selected_body)
		if node != null:
			node.transform = vi._move_start_node_xform
	if vi._drag_mode == ViewportInteraction.DragMode.MOVE_INSTANCE and vi.view != null:
		var inode = vi.view.instance_node(vi._drag_instance_id)
		if inode != null:
			inode.transform = _instance_start_xform
	vi._drag_mode = ViewportInteraction.DragMode.NONE
	vi._pending_body_move = false
	vi._pending_instance_move = false
	_pending_move_z_lock = false
	vi._pressed = false
	vi._press_travel = 0.0
	vi._move_axis_lock = -1
	vi._drag_accum = Vector3.ZERO
	vi._drag_instance_id = ""
	vi._move_snap_active = {}
	vi._move_snap_hover_body = ""
	vi._move_start_bb = {}
	vi._hide_snap_bar_unless_placing()
	if vi.transform_hud != null:
		vi.transform_hud.hide_move_delta()
	vi.status.emit("Move cancelled")
	vi.queue_redraw()
	return true


## True when LMB travel is enough to start a body/instance translate.
func _body_move_gesture_ready(pos: Vector2) -> bool:
	var vi = host
	return pos.distance_to(vi._press_pos) >= vi.BODY_MOVE_SLOP


## True when this LMB release is a click (still, or a sub-dead-zone wiggle).
func _body_click_release() -> bool:
	var vi = host
	return vi._press_travel < vi.BODY_MOVE_SLOP


## True when Esc should drop focus from a LineEdit, a SpinBox, or a control
## sitting inside a SpinBox (the TransformHud W/H/D editors).

func _is_left_press(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT

func _note_click(text: String, pos: Vector2, shift := false, additive := false) -> void:
	var vi = host
	last_click_disposition = text
	vi.click_disposition.emit(text)
	if not SxUi.trace_enabled():
		return
	# Release exports block-buffer stdout when it is a pipe, so a walker
	# `2>&1 | tee` never saw print(). printerr writes stderr, which stays
	# unbuffered under glibc even when redirected.
	var line = "[input-trace] t=%.3f press (%d,%d) %s shift=%d additive=%d" % [
		vi._trace_seconds(), int(pos.x), int(pos.y), text, 1 if shift else 0, 1 if additive else 0]
	press_trace_log.append(line)
	printerr(line)

func _press_modifiers(mb: InputEventMouseButton) -> Dictionary:
	var shift := mb.shift_pressed or Input.is_key_pressed(KEY_SHIFT)
	var ctrl := mb.ctrl_pressed or Input.is_key_pressed(KEY_CTRL)
	var meta := mb.meta_pressed or Input.is_key_pressed(KEY_META)
	return {"shift": shift, "additive": shift or ctrl or meta}

func _note_press_drop(who: String, pos: Vector2) -> void:
	var vi = host
	var shield_name = ""
	if vi._finish_click_shield != null and is_instance_valid(vi._finish_click_shield):
		shield_name = str(vi._finish_click_shield.name)
	if who == shield_name and shield_name != "":
		_note_click("drop:shield", pos)
	elif who != "":
		_note_click("drop:over-chrome:" + who, pos)
	else:
		var h: Control = vi.get_viewport().gui_get_hovered_control() if vi.get_viewport() != null else null
		var hn = str(h.name) if h != null else ""
		_note_click("drop:not-owner:" + hn, pos)

func _active_tool_key() -> String:
	var vi = host
	if vi.sketch_mode == null:
		return "NONE"
	var keys = SketchMode.Tool.keys()
	var idx = int(vi.sketch_mode.tool)
	if idx < 0 or idx >= keys.size():
		return "NONE"
	return str(keys[idx])

func _emit_sketch_select_status(n: int) -> void:
	var vi = host
	if n <= 0:
		vi.status.emit("No sketch entities")
	elif n == 1:
		vi.status.emit("Selected 1 sketch entity")
	else:
		vi.status.emit("Selected %d sketch entities" % n)

func _clear_sketch_box() -> void:
	var vi = host
	vi._sketch_box_pending = false
	vi._sketch_box_active = false
	vi._sketch_box_start = Vector2.ZERO
	vi._sketch_box_crossing = false
	vi._sketch_box_additive = false
	vi._box_rect = Rect2()
	vi.queue_redraw()


## Drop an open press without selecting. Used when a newer press arrives
## before the previous mouse-up, and when Esc cancels a marquee.
func _sketch_release_is_stale(mb: InputEventMouseButton) -> bool:
	var vi = host
	if not vi._sketch_swallow_release or vi._sketch_lmb_depth < 1:
		return false
	if vi._sketch_box_active or vi._sketch_dragging:
		return false
	# The new press's own mouse-up is within CLICK_SLOP of _sketch_press_pos.
	# Swallowing that left every later click open, so an empty click never
	# cleared and the next edge clicks toggled the selection off.
	if vi._sketch_abandoned_pos == Vector2.INF:
		return false
	var at = vi._pointer_viewport_pos(mb)
	return at.distance_to(vi._sketch_abandoned_pos) <= ViewportInteraction.CLICK_SLOP

func _abandon_open_sketch_press() -> void:
	var vi = host
	state = State.ABANDONED
	if vi._sketch_dragging and vi.sketch_mode != null:
		vi.sketch_mode.cancel_drag()
	vi._sketch_dragging = false
	vi._sketch_drag_moved = false
	vi._sketch_press_inferred = false
	_clear_sketch_box()


## Button-down motion that beat its press: arm Select at where that motion
## started so the first empty-canvas drag still becomes a box.
func _infer_sketch_press_from_motion(mm: InputEventMouseMotion) -> void:
	var vi = host
	if vi.sketch_mode == null or vi.sketch_mode.tool != SketchMode.Tool.SELECT:
		return
	if vi._sketch_box_pending or vi._sketch_dragging or vi._sketch_lmb_depth > 0:
		return
	# A click's mouse-up can land before the drag motions, in the same frame,
	# and close the box. Button-down motion after that release re-arms it.
	if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
		return
	if mm.relative.length_squared() <= 0.01:
		return
	var screen = vi._pointer_viewport_pos(mm)
	vi._sketch_lmb_depth = 1
	vi._sketch_press_inferred = true
	vi._sketch_press_frame = Engine.get_process_frames()
	_begin_select_gesture(screen - mm.relative, mm.shift_pressed or mm.ctrl_pressed)

func _begin_select_gesture(screen: Vector2, additive: bool) -> void:
	var vi = host
	vi._sketch_press_pos = screen
	var ray = vi._model_ray(screen)
	var p2 = vi.sketch_mode.ray_to_sketch(ray[0], ray[1])
	if p2 == null:
		return
	if vi.sketch_mode.constraint_hit(p2) == "" and vi.sketch_mode.dimension_hit(p2) < 0 \
			and not vi.sketch_mode.drag_hit(p2).is_empty():
		_note_click("sketch-drag:SELECT", screen)
		vi.sketch_mode.begin_drag(p2)
		vi._sketch_dragging = true
	elif vi.sketch_mode.constraint_hit(p2) == "" and vi.sketch_mode.dimension_hit(p2) < 0 \
			and vi.sketch_mode.entity_at(p2) == "":
		vi._sketch_box_pending = true
		vi._sketch_box_active = false
		vi._sketch_box_start = screen
		vi._sketch_box_additive = additive
		_note_click("sketch-box:SELECT", screen)
	else:
		_note_click("sketch-click:SELECT", screen)
		vi.sketch_mode.click(p2)
		_clear_select_click_measure()

## Polygon, circle, and multi-click rectangles (Jaw / three-point / parallelogram):
## each pick is a press, not the mouse-up that ends the previous click. A shaky
## click-2 release must not become Jaw click 3 (zero-width commit).
func _sketch_skips_mouse_up_commit() -> bool:
	var vi = host
	if vi.sketch_mode == null:
		return false
	if vi.sketch_mode.tool == SketchMode.Tool.POLYGON \
			or vi.sketch_mode.tool == SketchMode.Tool.CIRCLE:
		return true
	if vi.sketch_mode.tool == SketchMode.Tool.RECT:
		var v = vi.sketch_mode.tool_variant
		return v == "center_three_point" or v == "three_point" \
				or v == "parallelogram"
	return false


## A Select click selects geometry. The hover that preceded it must not leave
## a measure ✕, or the next Esc is spent on "Measure cleared".
func _clear_select_click_measure() -> void:
	var vi = host
	if vi.sketch_mode == null or vi.sketch_mode.tool != SketchMode.Tool.SELECT:
		return
	if vi._dim_edit_owns_keys():
		return
	if vi.measure_overlay != null and not vi.measure_overlay.sketch_measure_blocked:
		vi.measure_overlay.clear_pair()


## True when the open sketch already has committed entities. Esc then saves
## them. An empty sketch (including a dropped first point) still cancels.

func _on_press(pos: Vector2) -> void:
	var vi = host
	state = State.PRESSED
	vi._pressed = true
	vi._press_pos = pos
	vi._last_drag_pos = pos
	_orbit_start_pose = vi.camera.capture_pose() if vi.camera != null else {}
	vi._press_travel = 0.0
	vi._drag_mode = ViewportInteraction.DragMode.NONE
	vi._box_rect = Rect2()
	vi._pp_preview_dist = 0.0
	vi._pending_body_move = false
	vi._pending_instance_move = false
	_pending_move_z_lock = false
	vi._move_axis_lock = -1
	vi.grab_focus()
	vi.view.clear_hover()

	var ray = vi._model_ray(pos)
	var hit: Dictionary = vi.view.pick_info(ray[0], ray[1])
	vi._press_empty = hit.is_empty()
	# A through-hole has no surface. Treat that ray as a hit so release
	# reaches select_ray instead of clearing the selection.
	if vi._press_empty and vi.view != null and vi.view.hole_feature_along_ray(ray[0], ray[1]) != "":
		vi._press_empty = false

	# TriBall ring drag only when the press is on the ring the user armed.
	# A face or edge click must still select — the gizmo used to eat it.
	if vi.triball != null and vi.triball.active:
		var tpt: Vector3 = hit["point"] if not hit.is_empty() \
				else vi._plane_hit(ray[0], ray[1], vi.triball.origin, vi.triball.axis)
		if vi._press_hits_triball_ring(tpt):
			vi.triball.begin_drag(tpt)
			vi._press_empty = false
			return

	# Armed Hole Wizard / fillet / chamfer picks: do NOT start push-pull or
	# body-move. Those gestures ate face/edge clicks so the wizard never counted
	# points and chamfer pick never accumulated edges.
	if vi.ops_panel != null and vi.ops_panel.consumes_viewport_pick():
		vi._press_empty = hit.is_empty()
		return

	# Component instances aren't in the kernel pick — prefer whichever is
	# closer along the ray so an instance in front of a body is grabbable.
	var ihit: Dictionary = vi.view.pick_instance(ray[0], ray[1])
	if not ihit.is_empty() \
			and (hit.is_empty() or float(ihit["distance"]) < float(hit["distance"])):
		var iid: String = ihit["id"]
		if vi.view.selected_instance != iid:
			vi.view.select_instance(iid)
		# Mate-armed: the click is a face pick, not a drag (fixed or floating).
		if vi.assembly_panel != null and vi.assembly_panel.mate_armed():
			vi.view.last_pick_point = ihit.get("point", vi.view.last_pick_point)
			vi.assembly_panel.offer_instance_pick(iid, str(ihit.get("face", "")),
					ihit.get("point", Vector3.ZERO))
			vi._press_empty = false
			return
		# Ctrl-drag copies the instance (Stream 2 M4); then the copy is dragged.
		var ctrl_copy := Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
		if ctrl_copy:
			var main_n = vi._find_main()
			var bus = main_n._ensure_command_bus() if main_n != null and main_n.has_method("_ensure_command_bus") else null
			if bus != null:
				var copied: Dictionary = bus.run("assembly.copy_instance", {"instance": iid})
				if bool(copied.get("ok", false)):
					var nid := str(copied.get("instance", copied.get("result", {}).get("instance", "")))
					if nid == "" and copied.get("result") is Dictionary:
						nid = str(copied["result"].get("instance", ""))
					if nid != "":
						iid = nid
						vi.view.select_instance(iid)
		# Fixed restraint (SolidWorks Fix): select but do not arm a drag.
		var inst_fixed = false
		for inst in vi.view.doc.instance_list():
			if str(inst.get("id", "")) == iid:
				inst_fixed = bool(inst.get("fixed", false))
				break
		if not inst_fixed:
			vi._pending_instance_move = true
			vi._drag_instance_id = iid
			_instance_grab_point = ihit["point"]
			vi._snap_source_face = vi._grabbed_connector_face(iid, ihit["point"])
			vi._snap_target_face = ""
			var inode = vi.view.instance_node(iid)
			_instance_start_xform = inode.transform if inode != null else Transform3D.IDENTITY
		vi._press_empty = false
		return

	# Shift/Ctrl+click is additive selection only — never arms a move/push drag.
	# Ctrl+empty-drag becomes a rubber-band box select in _on_drag.
	if vi._additive_click:
		return

	var hit_selected = (not hit.is_empty() and vi.view.selected_body != ""
			and str(hit.get("body", "")) == vi.view.selected_body)

	# Body mesh itself is the move grip. Defer MOVE until past BODY_MOVE_SLOP
	# so a still click or a sub-slop wiggle still drill-selects (face/edge).
	if hit_selected:
		_drag_start_mouse = pos
		vi._drag_start_point = hit["point"]
		vi._press_empty = false
		if vi.view.selected_face != "" and hit["face"] == vi.view.selected_face:
			vi._drag_mode = ViewportInteraction.DragMode.PUSH_PULL
			vi._drag_normal = vi.view.selected_face_normal()
			_drag_pp_applied = 0.0
			vi.queue_redraw()
		else:
			vi._pending_body_move = true
			_pending_move_point = hit["point"]
			_pending_move_z_lock = false
			vi.queue_redraw()
		return

	var hs = handles()
	if hs.pill_hit(pos):
		hs.open_exact()
		vi._press_empty = false
		return
	var hpick: Dictionary = hs.pick(pos)
	if not hpick.is_empty():
		var q = vi._ensure_input_queue() if vi.has_method("_ensure_input_queue") else null
		hs.begin_drag(hpick, pos, q.last_item if q != null else {})
		vi._press_empty = false
		return
	var rotate_handle = vi._pick_rotate_grip(pos)
	if not rotate_handle.is_empty():
		_begin_rotate(rotate_handle, pos)
		vi._press_empty = false
		return
	var pp_handle = vi._pick_push_pull_handle(pos)
	if not pp_handle.is_empty():
		vi._drag_mode = ViewportInteraction.DragMode.PUSH_PULL
		vi._drag_normal = pp_handle["normal"]
		_drag_pp_applied = 0.0
		_drag_start_mouse = pos
		vi._drag_start_point = pp_handle["point"]
		vi._press_empty = false
		vi.queue_redraw()
		return
	# Leave/approach-plane lift (all bodies) — before face stretch so the
	# tip wins over the outward face arrow on primitives.
	var z_grip = vi._pick_z_move_grip(pos)
	if not z_grip.is_empty():
		# Same click-vs-drag gate as the body mesh: a tap on the lift must
		# not start a translate (Esc still cancels a real held drag).
		vi._pending_body_move = true
		_pending_move_point = z_grip["point"]
		_pending_move_z_lock = true
		vi._press_empty = false
		vi.status.emit("Move lift — drag to leave / approach the active plane")
		return
	var resize_handle = vi._pick_resize_handle(pos)
	if not resize_handle.is_empty():
		_begin_resize(resize_handle, pos)
		vi._press_empty = false
		return

	# Empty space: drag will orbit the camera (plain click clears selection).
	if vi._press_empty:
		return

func _begin_move_body(pos: Vector2, hit_point: Vector3) -> void:
	var vi = host
	vi._drag_mode = ViewportInteraction.DragMode.MOVE_BODY
	vi._drag_accum = Vector3.ZERO
	vi._move_delta_base = Vector3.ZERO
	vi._move_snap_active = {}
	vi._move_snap_hover_body = ""
	_drag_start_mouse = pos
	vi._drag_start_point = hit_point
	var bb = vi.view.selection_bbox()
	vi._move_start_bb = vi._bb_with_center(bb) if not bb.is_empty() else {}
	vi._move_start_center = vi._move_start_bb["center"] if not vi._move_start_bb.is_empty() else hit_point
	var node = vi.view.body_node(vi.view.selected_body)
	vi._move_start_node_xform = node.transform if node != null else Transform3D.IDENTITY
	vi._show_snap_bar()
	if vi.transform_hud != null:
		vi.transform_hud.hide_precision()
		vi.transform_hud.set_move_delta(Vector3.ZERO)
	vi.queue_redraw()

func _begin_rotate(handle: Dictionary, pos: Vector2) -> void:
	var vi = host
	vi._drag_mode = ViewportInteraction.DragMode.ROTATE_BODY
	vi._rotate_axis = handle["axis"]
	vi._rotate_center = handle["center"]
	_rotate_angle = 0.0
	_rotate_start_angle = vi._angle_about_axis(pos, vi._rotate_axis, vi._rotate_center)
	var node = vi.view.body_node(vi.view.selected_body)
	vi._rotate_start_node_xform = node.transform if node != null else Transform3D.IDENTITY
	_drag_start_mouse = pos
	if vi.transform_hud != null:
		vi.transform_hud.hide_move_delta()
		vi.transform_hud.hide_precision()
	vi.queue_redraw()

func _begin_resize(handle: Dictionary, pos: Vector2) -> void:
	var vi = host
	vi._drag_mode = ViewportInteraction.DragMode.RESIZE_BODY
	_drag_start_mouse = pos
	vi._drag_start_point = handle["point"]
	vi._resize_signs = handle["signs"]
	vi._resize_start_min = handle["min"]
	vi._resize_start_max = handle["max"]
	vi._resize_min = vi._resize_start_min
	vi._resize_max = vi._resize_start_max
	vi._resize_distance = 0.0
	vi._resize_axis_hint = str(handle.get("hint", "Δ"))
	# Radial grips on cyl/cone/sphere grow Ø about the axis — not a one-sided AABB slide.
	if vi._coupled_resize_axes(vi._resize_signs).size() >= 2:
		vi._resize_axis_hint = "ΔØ"
	if vi.transform_hud != null:
		vi.transform_hud.hide_move_delta()
		vi.transform_hud.hide_precision()
	vi.queue_redraw()

func _on_drag(pos: Vector2) -> void:
	var vi = host
	if vi._drag_mode == ViewportInteraction.DragMode.BOX_SELECT or vi._sketch_box_active:
		state = State.BOX
	else:
		state = State.DRAGGING
	vi._press_travel = maxf(vi._press_travel, pos.distance_to(vi._press_pos))
	var hs_drag = handles()
	if hs_drag.busy():
		var q_drag = vi._ensure_input_queue() if vi.has_method("_ensure_input_queue") else null
		hs_drag.update_drag(pos, q_drag.last_item if q_drag != null else {})
		return
	if vi.triball != null and vi.triball.active and vi.triball._dragging:
		var ray = vi._model_ray(pos)
		var hit: Dictionary = vi.view.pick_info(ray[0], ray[1])
		var tpt: Vector3 = hit["point"] if not hit.is_empty() \
				else vi._plane_hit(ray[0], ray[1], vi.triball.origin, vi.triball.axis)
		vi.triball.update_drag(tpt)
		return
	# Body-move dead zone is BODY_MOVE_SLOP (8 px), tighter than orbit slop.
	if vi._pending_body_move and vi._drag_mode == ViewportInteraction.DragMode.NONE:
		if not _body_move_gesture_ready(pos):
			return
		vi._pending_body_move = false
		_begin_move_body(vi._press_pos, _pending_move_point)
		if _pending_move_z_lock:
			vi._move_axis_lock = ViewportInteraction.AXIS_Z
			_pending_move_z_lock = false
	if vi._pending_instance_move and vi._drag_mode == ViewportInteraction.DragMode.NONE:
		if not _body_move_gesture_ready(pos):
			return
		vi._pending_instance_move = false
		vi._drag_mode = ViewportInteraction.DragMode.MOVE_INSTANCE
	# Orbit still uses the larger CLICK_SLOP; a body-move already armed above
	# must apply the live delta even between 8 and 12 px.
	if vi._drag_mode == ViewportInteraction.DragMode.NONE and pos.distance_to(vi._press_pos) < ViewportInteraction.CLICK_SLOP:
		return
	# Empty-space drag: orbit (or pan when sketch orientation is locked).
	# Ctrl+empty-drag: rubber-band box select.
	if vi._drag_mode == ViewportInteraction.DragMode.NONE and vi._press_empty and vi._place_kind == "":
		vi._drag_mode = ViewportInteraction.DragMode.BOX_SELECT if vi._box_drag else ViewportInteraction.DragMode.ORBIT_VIEW
		# Orbit from the press origin so the first post-slop frame applies real delta.
		vi._last_drag_pos = vi._press_pos
	match vi._drag_mode:
		ViewportInteraction.DragMode.ORBIT_VIEW:
			vi._last_drag_pos = pos
			if vi.camera != null:
				var pan = Input.is_key_pressed(KEY_SHIFT) or vi.camera.sketch_orientation_locked
				if vi.camera.has_method("drag_from_start"):
					vi.camera.drag_from_start(_orbit_start_pose, vi._press_pos, pos, pan)
				else:
					var rel = pos - vi._press_pos
					if pan:
						vi.camera.apply_pose(_orbit_start_pose)
						vi.camera._pan_by(rel.x, rel.y)
					else:
						vi.camera.apply_pose(_orbit_start_pose)
						vi.camera._orbit_by(rel.x, rel.y)
				if pan:
					if vi.camera.sketch_orientation_locked:
						vi.status.emit("Pan (sketch view locked) — zoom with wheel")
					else:
						vi.status.emit("Pan — release Shift to orbit")
				else:
					vi.status.emit("Orbit (empty drag) — two-finger drag or Alt-drag also orbit")
		ViewportInteraction.DragMode.BOX_SELECT:
			vi._box_rect = Rect2(vi._press_pos, pos - vi._press_pos).abs()
			vi.queue_redraw()
		ViewportInteraction.DragMode.MOVE_BODY:
			# Drag on the active plane; Z-lock (lift grip or tap Z) moves along
			# the plane normal; typed HUD can still hop off-plane otherwise.
			vi._last_drag_pos = pos
			var target: Vector3
			var plane_n = vi._active_plane_n()
			if vi._move_axis_lock == ViewportInteraction.AXIS_Z:
				var ray = vi._model_ray(pos)
				var o: Vector3 = ray[0]
				var d: Vector3 = ray[1]
				var cross_dn = d.cross(plane_n)
				var denom = cross_dn.length_squared()
				if denom < 1e-12:
					return
				var dist = (o - vi._drag_start_point).dot(cross_dn.cross(d)) / denom
				var planar = vi._drag_accum - plane_n * vi._drag_accum.dot(plane_n)
				target = planar + plane_n * dist
			else:
				var gp = vi._plane_point(pos, vi._drag_start_point, plane_n)
				var gp0 = vi._plane_point(_drag_start_mouse, vi._drag_start_point, plane_n)
				if gp == null or gp0 == null:
					return
				target = gp - gp0
				match vi._move_axis_lock:
					ViewportInteraction.AXIS_X: target.y = 0.0
					ViewportInteraction.AXIS_Y: target.x = 0.0
				# Preserve typed / prior hop along the plane normal.
				var along = vi._drag_accum.dot(plane_n)
				target = target - plane_n * target.dot(plane_n) + plane_n * along
			vi._update_move_snap_hover(pos)
			var snap = vi._resolve_move_snap(target)
			if not snap.is_empty():
				target = snap["delta"]
			else:
				vi._move_snap_active = {}
			var mstep = DragRuler.step_from_camera(vi.camera)
			target = Vector3(
					DragRuler.snap_value(target.x, mstep),
					DragRuler.snap_value(target.y, mstep),
					DragRuler.snap_value(target.z, mstep))
			vi._apply_live_move(target)
			vi._update_transport_measure(pos)
			var lock_hint = ""
			match vi._move_axis_lock:
				ViewportInteraction.AXIS_X: lock_hint = " [X locked]"
				ViewportInteraction.AXIS_Y: lock_hint = " [Y locked]"
				ViewportInteraction.AXIS_Z: lock_hint = " [lift locked]"
			var snap_hint = ""
			if not vi._move_snap_active.is_empty():
				snap_hint = " [snap %s]" % str(vi._move_snap_active.get("kind", ""))
			if vi.measure_overlay == null or not vi.measure_overlay.is_showing_pair():
				vi.status.emit("Move Δ (%.2f, %.2f, %.2f)%s%s — tap X/Y/Z to lock axis" \
						% [target.x, target.y, target.z, lock_hint, snap_hint])
			vi.queue_redraw()
		ViewportInteraction.DragMode.ROTATE_BODY:
			var ang = vi._angle_about_axis(pos, vi._rotate_axis, vi._rotate_center)
			_rotate_angle = wrapf(ang - _rotate_start_angle, -PI, PI)
			var deg = rad_to_deg(_rotate_angle)
			var astep = DragRuler.step_from_camera(vi.camera, true)
			deg = DragRuler.snap_value(deg, astep)
			_rotate_angle = deg_to_rad(deg)
			vi._apply_live_rotate(_rotate_angle)
			vi.status.emit("Rotate %s: %s" % [vi._axis_label(vi._rotate_axis),
					DragRuler.format_deg(deg, astep)])
			vi.queue_redraw()
		ViewportInteraction.DragMode.PUSH_PULL:
			var d = vi._push_pull_distance(pos)
			var step = DragRuler.step_from_camera(vi.camera)
			d = DragRuler.snap_value(d, step)
			vi._pp_preview_dist = d
			var tip = vi._drag_start_point + vi._drag_normal * d
			vi._pp_badge_screen = vi._model_to_screen(tip)
			vi.status.emit("Press-Pull %s (release to apply)" % DragRuler.format_mm(d, step))
			vi.queue_redraw()
		ViewportInteraction.DragMode.RESIZE_BODY:
			vi._update_resize_drag(pos)
			vi.queue_redraw()
		ViewportInteraction.DragMode.MOVE_INSTANCE:
			# Live preview on the grabbed instance's horizontal plane.
			var plane_z = _instance_grab_point.z
			var gp = vi._horizontal_plane_point(pos, plane_z)
			var gp0 = vi._horizontal_plane_point(vi._press_pos, plane_z)
			if gp == null or gp0 == null:
				return
			var delta: Vector3 = gp - gp0
			var inode = vi.view.instance_node(vi._drag_instance_id)
			if inode != null:
				inode.transform = Transform3D(_instance_start_xform.basis,
						_instance_start_xform.origin + delta)
			# Magnet: a connector under the cursor lights up and claims the drop.
			vi._update_snap_target(pos)
			var alt := Input.is_key_pressed(KEY_ALT)
			if vi.connector_overlay != null and vi.connector_overlay.has_method("set_ghost"):
				if alt and vi._snap_target_face != "":
					vi.connector_overlay.set_ghost(vi._drag_instance_id, vi._snap_source_face,
							vi._snap_target_face)
				else:
					vi.connector_overlay.clear_ghost()
			if alt and vi._snap_target_face != "":
				vi.status.emit("Alt-drag — release to mate onto the highlighted connector")
			elif vi._snap_target_face != "":
				vi.status.emit("Release to fasten onto the highlighted connector")
			else:
				vi.status.emit("Move instance Δ (%.1f, %.1f) — release re-solves mates"
						% [delta.x, delta.y])


## Window (left-to-right) is blue; crossing (right-to-left) differs by the fill.
## The edge is the same blue in both. `_draw` and the automation bridge both
## read this so the colours cannot drift.
func box_colours(crossing: bool) -> Dictionary:
	if box_colours_override is Dictionary:
		return box_colours_override
	var fill := Color(0.35, 0.6, 0.95, 0.18)
	var edge := Color(0.35, 0.6, 0.95, 0.85)
	if crossing:
		fill = Color(0.35, 0.85, 0.45, 0.18)
	return {"fill": fill, "edge": edge}

## True while a body/face mod or camera drag is active.
func _is_modifying() -> bool:
	var vi = host
	return vi._drag_mode != ViewportInteraction.DragMode.NONE or vi._pending_body_move \
			or vi._pending_instance_move or handles().busy()


## Measure chrome stays up during place and body move (same marks); other mods hide it.

func _clear_box_band() -> void:
	var vi = host
	vi._box_rect = Rect2()
	if vi._drag_mode == ViewportInteraction.DragMode.BOX_SELECT:
		vi._drag_mode = ViewportInteraction.DragMode.NONE
	vi.queue_redraw()


## Stored rotation of an instance as [axis: Vector3, angle_deg: float].

func _on_release(pos: Vector2) -> void:
	var vi = host
	state = State.RELEASED
	# Duplicate / late mouse-up after a lost-up was already finished as a click.
	if not vi._pressed:
		return
	vi._pressed = false
	vi._press_travel = maxf(vi._press_travel, pos.distance_to(vi._press_pos))
	if vi.triball != null and vi.triball.active and vi.triball._dragging:
		vi.triball.end_drag()
		vi._box_drag = false
		vi._additive_click = false
		vi._press_empty = false
		vi._press_travel = 0.0
		return
	var hs_rel = handles()
	if hs_rel.busy():
		var q_rel = vi._ensure_input_queue() if vi.has_method("_ensure_input_queue") else null
		hs_rel.update_drag(pos, q_rel.last_item if q_rel != null else {})
		hs_rel.end_drag()
		vi._box_drag = false
		vi._additive_click = false
		vi._press_empty = false
		vi._press_travel = 0.0
		vi._drag_mode = ViewportInteraction.DragMode.NONE
		return
	# Trackpads often jitter past a few pixels during a "click". Treat small travel
	# as a click for select / deselect; real empty-orbit needs more motion.
	var was_click = vi._press_travel < ViewportInteraction.CLICK_SLOP
	match vi._drag_mode:
		ViewportInteraction.DragMode.ORBIT_VIEW:
			vi._drag_mode = ViewportInteraction.DragMode.NONE
			var keep_additive = vi._additive_click
			vi._box_drag = false
			vi._additive_click = false
			vi._press_empty = false
			# Empty-space travel below ORBIT_CLICK_SLOP is still a deselect
			# click (trackpad jitter); a real tumble keeps selection like peers.
			if vi._press_travel < ViewportInteraction.ORBIT_CLICK_SLOP and not keep_additive:
				vi.view.clear_selection()
				# Deselect keeps a live PropertyPanel preview (no OK). Do not
				# shout Selection cleared over that keep (walk 1 A13: click-away
				# after typing 14).
				if not vi._commit_property_panel_on_deselect():
					vi.status.emit("Selection cleared")
			vi._press_travel = 0.0
			return
		ViewportInteraction.DragMode.BOX_SELECT:
			vi._box_rect = Rect2(vi._press_pos, pos - vi._press_pos).abs()
			vi.view.select_in_rect(vi._box_rect, vi.camera, vi.model_space, vi._additive_click)
			if vi.view.selection_size() > 1:
				vi.status.emit("%d selected" % vi.view.selection_size())
			elif vi.view.selection_size() == 1:
				vi.status.emit("Selected body " + vi.view.selected_body.left(8))
			else:
				vi.status.emit("Selection cleared")
			_clear_box_band()
			vi._box_drag = false
			vi._additive_click = false
			vi._press_travel = 0.0
			return
		ViewportInteraction.DragMode.MOVE_BODY:
			if not _body_click_release() and vi._drag_accum.length() > 1e-6:
				# Reset live preview, then commit absolute Δ from pre-drag pose.
				var node = vi.view.body_node(vi.view.selected_body)
				if node != null:
					node.transform = vi._move_start_node_xform
				if vi.view.move_selected(vi._drag_accum):
					vi._move_delta_base = vi._drag_accum
					vi.status.emit("Moved body")
					if vi.transform_hud != null:
						vi.transform_hud.show_move_delta(vi._drag_accum)
				else:
					vi.status.emit("Move failed")
			elif vi.view.selected_body != "":
				vi.view.refresh()
				if vi.transform_hud != null:
					vi.transform_hud.hide_move_delta()
			vi._drag_mode = ViewportInteraction.DragMode.NONE
			vi._move_snap_active = {}
			vi._move_snap_hover_body = ""
			vi._move_start_bb = {}
			vi._hide_snap_bar_unless_placing()
			vi._box_drag = false
			vi._additive_click = false
			vi._refresh_transform_hud()
			# Resume idle transport measure against the committed pose.
			if vi.measure_overlay != null:
				vi._update_transport_measure(pos)
			vi.queue_redraw()
			vi._press_travel = 0.0
			return
		ViewportInteraction.DragMode.ROTATE_BODY:
			if not was_click and absf(_rotate_angle) > 1e-4:
				var node_r = vi.view.body_node(vi.view.selected_body)
				if node_r != null:
					node_r.transform = vi._rotate_start_node_xform
				if vi.view.rotate_selected(vi._rotate_center, vi._rotate_axis, _rotate_angle):
					vi.status.emit("Rotated %.1f° about %s" % [
							rad_to_deg(_rotate_angle), vi._axis_label(vi._rotate_axis)])
					vi._precision_kind = "rotate"
					vi._precision_rotate_axis = vi._rotate_axis
					vi._precision_rotate_center = vi._rotate_center
					vi._show_precision_after_drag(rad_to_deg(_rotate_angle),
							"Δ° %s" % vi._axis_label(vi._rotate_axis), "°")
				else:
					vi.status.emit("Rotate failed")
			elif vi.view.selected_body != "":
				vi.view.refresh()
			vi._drag_mode = ViewportInteraction.DragMode.NONE
			vi._box_drag = false
			vi._additive_click = false
			vi._refresh_transform_hud()
			vi.queue_redraw()
			vi._press_travel = 0.0
			return
		ViewportInteraction.DragMode.PUSH_PULL:
			# A still click on the selected face is drill-select, not a push.
			# Near an edge (2.5 mm) that becomes the edge; otherwise the face stays.
			if was_click:
				var edge_ray = vi._model_ray(vi._press_pos)
				var edge_hit: Dictionary = vi.view.pick_info(edge_ray[0], edge_ray[1])
				if not edge_hit.is_empty():
					var edge_id = vi.view.edge_near_point(str(edge_hit.get("body", "")), \
							edge_hit.get("point", Vector3.ZERO), 2.5, vi.camera)
					if edge_id != "" and edge_id != vi.view.selected_edge:
						vi.view.select_edge(str(edge_hit.get("body", "")), edge_id)
						vi.status.emit("Selected edge " + edge_id.left(8))
						vi._pp_preview_dist = 0.0
						vi._drag_mode = ViewportInteraction.DragMode.NONE
						vi._box_drag = false
						vi._additive_click = false
						vi._press_empty = false
						vi._press_travel = 0.0
						vi._refresh_transform_hud()
						vi.queue_redraw()
						return
				vi._pp_preview_dist = 0.0
				vi._drag_mode = ViewportInteraction.DragMode.NONE
				vi._box_drag = false
				vi._additive_click = false
				vi._press_empty = false
				vi._press_travel = 0.0
				vi.queue_redraw()
				return
			var dist = vi._push_pull_distance(pos)
			var pstep = DragRuler.step_from_camera(vi.camera)
			dist = DragRuler.snap_value(dist, pstep)
			if absf(dist) > 1e-3:
				var bus = vi._ensure_command_bus() if vi.has_method("_ensure_command_bus") else null
				var applied := false
				if bus != null:
					var r: Dictionary = bus.run("feature.press_pull", {
						"distance": dist,
						"face": vi.view.selected_face,
					})
					applied = bool(r.get("ok", false))
				elif vi.view.push_pull_selected(dist):
					applied = true
				if applied:
					vi.status.emit("Press-Pull %s applied" % DragRuler.format_mm(dist, pstep))
					vi._show_precision_after_drag(dist, "Δ push")
				else:
					vi.status.emit("Press-Pull failed (planar faces only for now)")
			vi._pp_preview_dist = 0.0
			vi._drag_mode = ViewportInteraction.DragMode.NONE
			vi._box_drag = false
			vi._additive_click = false
			vi._refresh_transform_hud()
			vi.queue_redraw()
			vi._press_travel = 0.0
			return
		ViewportInteraction.DragMode.RESIZE_BODY:
			if not was_click and absf(vi._resize_distance) > 1e-3:
				vi._commit_resize()
			vi._drag_mode = ViewportInteraction.DragMode.NONE
			vi._box_drag = false
			vi._additive_click = false
			vi.queue_redraw()
			vi._press_travel = 0.0
			return
		ViewportInteraction.DragMode.MOVE_INSTANCE:
			var inode = vi.view.instance_node(vi._drag_instance_id)
			var inst_click = was_click or _body_click_release()
			# Dropped on a connector: fasten there instead of leaving it loose.
			# Alt-drag (M4) records the same mate via CommandBus drag-to-mate.
			if not inst_click and inode != null and vi._snap_target_face != "":
				var alt := Input.is_key_pressed(KEY_ALT)
				if alt:
					var main_n = vi._find_main()
					var bus = main_n._ensure_command_bus() if main_n != null and main_n.has_method("_ensure_command_bus") else null
					if bus != null:
						bus.run("assembly.drag_to_mate", {
							"instance": vi._drag_instance_id,
							"source_face": vi._snap_source_face,
							"target_instance": "",
							"target_face": vi._snap_target_face,
							"preview": false,
							"kind": "fastened",
						})
					if vi.connector_overlay != null and vi.connector_overlay.has_method("clear_ghost"):
						vi.connector_overlay.clear_ghost()
					vi._drag_mode = ViewportInteraction.DragMode.NONE
					vi._drag_instance_id = ""
					vi._box_drag = false
					vi._additive_click = false
					vi._press_travel = 0.0
					return
			if not inst_click and inode != null and vi._snap_on_drop():
				if vi.connector_overlay != null and vi.connector_overlay.has_method("clear_ghost"):
					vi.connector_overlay.clear_ghost()
				vi._drag_mode = ViewportInteraction.DragMode.NONE
				vi._drag_instance_id = ""
				vi._box_drag = false
				vi._additive_click = false
				vi._press_travel = 0.0
				return
			# A jointed part has one degree of freedom; the drag drives it.
			if not inst_click and inode != null and vi._drive_joint_from_drag(pos):
				vi._drag_mode = ViewportInteraction.DragMode.NONE
				vi._drag_instance_id = ""
				vi._box_drag = false
				vi._additive_click = false
				vi._press_travel = 0.0
				return
			if not inst_click and inode != null:
				var rot = vi._instance_rotation(vi._drag_instance_id)
				if vi.view.doc.set_instance_transform(vi._drag_instance_id,
						inode.transform.origin, rot[0], rot[1]):
					# Peer feel: drop the instance, then mates pull it home.
					var had_mates: bool = vi.view.doc.mate_list().size() > 0
					var solved: bool = vi.view.doc.solve_mates() if had_mates else true
					vi.view.refresh()
					if had_mates:
						vi.status.emit("Instance moved — mates re-solved" if solved
								else "Instance moved — mate solve FAILED")
					else:
						vi.status.emit("Instance moved")
				else:
					inode.transform = _instance_start_xform
					vi.status.emit("Move instance failed")
			vi._drag_mode = ViewportInteraction.DragMode.NONE
			vi._drag_instance_id = ""
			vi._box_drag = false
			vi._additive_click = false
			vi._press_travel = 0.0
			return
	# Press landed on an instance but never travelled: keep it selected.
	if vi._pending_instance_move:
		vi._pending_instance_move = false
		vi._drag_mode = ViewportInteraction.DragMode.NONE
		vi._box_drag = false
		vi._additive_click = false
		vi._press_empty = false
		vi._press_travel = 0.0
		vi.status.emit("Instance selected — drag to move (mates re-solve on release)")
		return
	# No drag gesture was armed (or pending move never started): resolve selection.
	vi._pending_body_move = false
	vi._drag_mode = ViewportInteraction.DragMode.NONE
	# Pads sit on faces — prefer a pad hit even when the body ray is non-empty,
	# otherwise face-hosted pads are unclickable under the solid.
	# An armed fillet/chamfer/hole pick must hit the solid, not reopen the pad.
	if was_click and vi._click_hits_pad():
		return
	var armed_pick = vi.ops_panel != null and vi.ops_panel.consumes_viewport_pick()
	if vi._press_empty and not armed_pick:
		if not vi._additive_click:
			vi.view.clear_selection()
			if not vi._commit_property_panel_on_deselect():
				vi.status.emit("Selection cleared")
			vi._box_drag = false
			vi._additive_click = false
			vi._press_empty = false
			vi._press_travel = 0.0
			return
	# Prefer the press ray so a tiny slide off the body still selects it.
	var ray = vi._model_ray(vi._press_pos)
	# Armed geometry picks (Hole Wizard / Fillet edges / …) must NOT go through
	# select_ray face-refine — that clears accumulated edges mid-pick. An empty
	# press while armed keeps the set (silhouette pick or a named miss).
	if armed_pick:
		# Front sits inside a mid-plane solid. Face-on origin-plane hits win
		# over the body so Feature Mirror can take the Front datum.
		if vi._try_mirror_origin_plane(ray):
			vi._box_drag = false
			vi._additive_click = false
			vi._press_empty = false
			vi._press_travel = 0.0
			return
		var hit: Dictionary = vi.view.pick_info(ray[0], ray[1])
		if not hit.is_empty():
			vi.ops_panel.handle_viewport_pick(
				str(hit.get("body", "")), str(hit.get("face", "")),
				hit.get("point", Vector3.ZERO) as Vector3, vi._additive_click)
		else:
			vi.ops_panel.handle_viewport_miss(vi._press_pos, vi.get_viewport().get_camera_3d())
		vi._box_drag = false
		vi._additive_click = false
		vi._press_empty = false
		vi._press_travel = 0.0
		return
	if vi.view.select_ray(ray[0], ray[1], vi._additive_click):
		if vi.view.selection_size() > 1:
			vi.status.emit("%d selected" % vi.view.selection_size())
		else:
			var level = "body"
			var picked_id = vi.view.selected_body
			if vi.view.selected_edge != "":
				level = "edge"
				picked_id = vi.view.selected_edge
			elif vi.view.selected_face != "":
				level = "face"
				picked_id = vi.view.selected_face
				handles().try_eyedropper(picked_id)
			vi.status.emit("Selected %s %s" % [level, picked_id.left(8)])
	elif not vi._additive_click:
		# Deselect keeps PropertyPanel live-preview edits (no OK button).
		if not vi._commit_property_panel_on_deselect():
			vi.status.emit("Selection cleared")
	vi._box_drag = false
	vi._additive_click = false
	vi._press_empty = false
	vi._press_travel = 0.0


## Ctrl/Cmd (or Shift) click on a sketch pad selects it for Merge sketches.
## A plain click never reopens a sketch — it falls through to body/face
## selection. An armed fillet/chamfer/hole pick must hit the solid instead.
## Returns true when the click was consumed by a pad.

func _ensure_finish_click_shield() -> Control:
	var vi = host
	if vi._finish_click_shield != null and is_instance_valid(vi._finish_click_shield):
		return vi._finish_click_shield
	var shield = Control.new()
	shield.name = "FinishClickShield"
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	shield.focus_mode = Control.FOCUS_NONE
	shield.visible = false
	shield.z_index = 20
	shield.gui_input.connect(func(_ev: InputEvent) -> void:
		shield.accept_event())
	vi.add_child(shield)
	vi._finish_click_shield = shield
	return shield

func _visible_extrude_button() -> Control:
	var vi = host
	if _extrude_button != null and is_instance_valid(_extrude_button):
		if _extrude_button.is_visible_in_tree():
			return _extrude_button
		return null
	if not vi.is_inside_tree():
		return null
	_extrude_button = vi.get_tree().root.find_child("ExtrudeButton", true, false) as Control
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
	var vi = host
	_remember_extrude_rect()
	_finish_press_guard_on = true
	_finish_press_guard_until_msec = Time.get_ticks_msec() + ViewportInteraction.POST_FINISH_PRESS_GUARD_MSEC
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
	var vi = host
	if vi._selection_strip == null or not vi._selection_strip.visible:
		return false
	var r = vi._selection_strip.get_global_rect()
	if r.get_area() < 4.0 or r.get_area() > vi._chrome_area_cap():
		return false
	return r.has_point(at)

func _track_finish_press_guard(event: InputEvent) -> void:
	var vi = host
	if not _finish_press_guard_on:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_finish_press_released = not (event as InputEventMouseButton).pressed
		return
	if event is InputEventMouseMotion and _finish_click_rect.size.x >= 2.0:
		var at = vi._pointer_viewport_pos(event as InputEventMouse)
		if not _finish_click_rect.has_point(at):
			_finish_press_moved = true


## Eat a left press that would repeat the Extrude click onto the part chips.
func _swallow_finish_press(event: InputEvent) -> bool:
	var vi = host
	if not (event is InputEventMouseButton):
		return false
	var mb = event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not _finish_click_shield_armed and not _part_chip_guard_active():
		return false
	var at = vi._pointer_viewport_pos(mb)
	var on_extrude = _finish_click_shield_armed and _finish_click_rect.size.x >= 2.0 \
			and _finish_click_rect.has_point(at)
	# Whole chip row only while the pointer is still on the Extrude rect.
	# A motion onto Fillet (or any other chip) is a new gesture and must land.
	var on_row = _part_chip_guard_active() and not _finish_press_moved \
			and _press_on_part_chip_row(at)
	if not on_extrude and not on_row:
		return false
	if mb.pressed:
		_note_click("drop:shield", at)
	state = State.SWALLOWED
	return true


## A later click that is not the Extrude follow-up ends the dead zone.
func _note_finish_press_outside(event: InputEvent) -> void:
	var vi = host
	if not _finish_click_shield_armed or not _is_left_press(event):
		return
	var at = vi._pointer_viewport_pos(event as InputEventMouse)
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
	if vi._sketch_rail_button_at(at) == null and _shield_press_is_chrome(at):
		return
	call_deferred("_disarm_finish_click_shield")


## Cover the Extrude button so a same-pixel follow-up is eaten, and keep the
## part chip row off that rect. Motion inside or away from the button does
## not drop the cover: sx-038's second click comes back to the same pixel
## after the pointer has moved. A new sketch, or a left press elsewhere,
## drops it.
func _arm_finish_click_shield() -> void:
	var vi = host
	if not vi.is_inside_tree():
		return
	_remember_extrude_rect()
	var rect = _extrude_button_rect
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		# No rect to hold. The chip-row window is the 400 ms timer only.
		_finish_press_moved = true
		return
	_finish_click_rect = rect
	_finish_click_global = rect.get_center()
	_finish_click_shield_armed = true
	var shield = _ensure_finish_click_shield()
	var origin = vi.get_global_rect().position
	shield.position = rect.position - origin
	shield.size = rect.size
	shield.visible = true
	vi.move_child(shield, vi.get_child_count() - 1)
	if _finish_click_rect.size.y >= 2.0:
		_finish_strip_floor_y = _finish_click_rect.end.y - vi.get_global_rect().position.y + 6.0
	vi._layout_selection_strip()

func _disarm_finish_click_shield() -> void:
	var vi = host
	if not _finish_click_shield_armed and not _finish_press_guard_on \
			and (vi._finish_click_shield == null or not vi._finish_click_shield.visible):
		return
	_finish_click_shield_armed = false
	_finish_press_guard_on = false
	_finish_press_guard_until_msec = 0
	_finish_press_released = true
	_finish_press_moved = true
	_finish_click_rect = Rect2()
	if vi._finish_click_shield != null and is_instance_valid(vi._finish_click_shield):
		vi._finish_click_shield.visible = false
	_sync_chip_mouse_under_extrude()
	# The chip-row y was settled when the shield armed. Laying out again
	# pulls the row back onto the Extrude pixel.

func _shield_press_is_chrome(at: Vector2) -> bool:
	var vi = host
	if vi._over_chrome(at):
		return true
	var tree = vi.get_tree()
	if tree == null:
		return false
	for node_name in ["FileMenu", "StatusBar", "Timeline", "OpsPanel", "Palette", "CardPanel"]:
		var ctrl = tree.root.find_child(node_name, true, false) as Control
		if ctrl != null and ctrl.is_visible_in_tree() and ctrl.get_global_rect().has_point(at):
			return true
	return vi._popup_contains_point(tree.root, at)

## While the shield is up, the chip row starts below the Extrude button so
## Hide (and every other state-changing chip) is not on that pixel. The floor
## stays after disarm: a File-menu press used to clear it and park the row
## on that pixel.
func _finish_click_strip_y(y_natural: float) -> float:
	var vi = host
	if _finish_strip_floor_y >= 0.0:
		return maxf(y_natural, _finish_strip_floor_y)
	if not _finish_click_shield_armed or vi._selection_strip == null:
		return y_natural
	if _finish_click_rect.size.y < 2.0:
		return y_natural
	var floor_y = _finish_click_rect.end.y - vi.get_global_rect().position.y + 6.0
	return maxf(y_natural, floor_y)


## A chip that still intersects the Extrude rect cannot take a click.
func _sync_chip_mouse_under_extrude() -> void:
	var vi = host
	if vi._selection_strip == null:
		return
	var block = _finish_click_shield_armed and _finish_click_rect.size.x >= 2.0
	_set_chip_mouse_under_extrude(vi._selection_strip, block)

func _set_chip_mouse_under_extrude(node: Node, block: bool) -> void:
	if node is BaseButton:
		var b := node as BaseButton
		var hit := block and b.get_global_rect().intersects(_finish_click_rect)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE if hit else Control.MOUSE_FILTER_STOP
	for child in node.get_children():
		_set_chip_mouse_under_extrude(child, block)
