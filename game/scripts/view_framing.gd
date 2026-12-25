class_name ViewFraming
extends RefCounted
## One place for fit / frame / pan-into-view. Host is SketchMode, Main, or
## ViewportInteraction; camera primitives stay on OrbitCamera.

var host: Node
var _sketch_view_radius := 25.0


func bind(node: Node) -> void:
	host = node


func _cam() -> OrbitCamera:
	return host.get("camera") as OrbitCamera if host != null else null


func _emit_status(text: String) -> void:
	if host == null:
		return
	if host.has_signal("status"):
		host.emit_signal("status", text)
	elif host.has_method("_on_status"):
		host._on_status(text)


func _enter_camera() -> void:
	var camera := _cam()
	if camera == null:
		return
	var sm := host
	camera.sketch_fit = Callable(sm, "fit_view")
	_apply_sketch_frame(sm.sketch_extents(0.2))
	if not camera.view_changed.is_connected(Callable(sm, "_on_sketch_camera_moved")):
		camera.view_changed.connect(Callable(sm, "_on_sketch_camera_moved"))
	sm._camera_reassert_gen += 1
	var gen: int = sm._camera_reassert_gen
	_reassert_camera_if.call_deferred(gen)


func keep_current_view() -> void:
	var sm := host
	sm._camera_reassert_gen += 1
	sm._label_restack_hold = sm._camera_reassert_gen


func _reassert_camera_if(gen: int) -> void:
	var sm := host
	if gen != sm._camera_reassert_gen:
		return
	if not sm.active or _cam() == null:
		return
	_apply_sketch_frame(sm.sketch_extents(0.2))


func _reassert_camera() -> void:
	var sm := host
	var camera := _cam()
	if not sm.active or camera == null:
		return
	if camera.projection != Camera3D.PROJECTION_ORTHOGONAL or camera.size < sm.MIN_SKETCH_VIEW_MM:
		_apply_sketch_frame(sm.sketch_extents(0.2))


func _apply_sketch_frame(ext: Dictionary) -> void:
	var camera := _cam()
	if camera == null:
		return
	var sm := host
	var center: Vector3 = sm.plane_origin
	var hx := 25.0
	var hy := 25.0
	if not ext.is_empty():
		center = ext["center"]
		hx = float(ext.get("half_x", 25.0))
		hy = float(ext.get("half_y", 25.0))
	hx = maxf(hx, sm.MIN_SKETCH_VIEW_RADIUS_MM)
	hy = maxf(hy, sm.MIN_SKETCH_VIEW_RADIUS_MM)
	_sketch_view_radius = maxf(hx, hy)
	if camera.has_method("frame_sketch_rect"):
		camera.frame_sketch_rect(sm.plane_normal(), center, hx, hy, sm.plane_y)
	else:
		camera.enter_sketch_view(sm.plane_normal(), center, _sketch_view_radius, sm.plane_y)


func fit_view() -> void:
	if not host.active:
		return
	_enter_camera()
	_emit_status("Sketch view fit")


func _view_span_mm() -> float:
	var camera := _cam()
	if camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return maxf(camera.size, 1.0)
	return _sketch_view_radius * 2.0


func _leave_camera() -> void:
	var camera := _cam()
	if camera != null:
		if camera.view_changed.is_connected(Callable(host, "_on_sketch_camera_moved")):
			camera.view_changed.disconnect(Callable(host, "_on_sketch_camera_moved"))
		camera.sketch_fit = Callable()
		camera.leave_sketch_view()


func _on_sketch_camera_moved() -> void:
	var sm := host
	if not sm.active or sm._undo_restoring or sm.sketch == null:
		return
	var hold: bool = sm._label_restack_hold != 0 and sm._label_restack_hold == sm._camera_reassert_gen
	if not hold and not sm.dimensions.is_empty() and sm._dimension_labels != null:
		sm._ensure_label_layout()._rebuild_constraint_glyphs()
		sm._ensure_label_layout()._resolve_label_overlaps()
		var li := 0
		for dim in sm.dimensions:
			if typeof(dim) != TYPE_DICTIONARY or dim.get("label_pos", null) == null:
				continue
			if li >= sm._dimension_labels.get_child_count():
				break
			var lab := sm._dimension_labels.get_child(li) as Label3D
			if lab != null:
				lab.offset = sm._ensure_label_layout()._dimension_label_offset_px(dim)
				lab.position = sm._to3(dim["label_pos"] as Vector2) + sm.plane_normal() * 0.2
			li += 1
	sm._ensure_label_layout()._rebuild_constraint_glyphs()


func frame_fit_gap(point: Vector3, normal: Vector3, gap_mm: float) -> void:
	var camera := _cam()
	if camera == null:
		return
	camera.pivot = point
	if camera.has_method("look_along_model_normal"):
		camera.look_along_model_normal(normal)
	if camera.has_method("frame_contents"):
		camera.frame_contents()
	_emit_status("Fit gap %.3f mm" % gap_mm)


func _frame_new_body() -> void:
	var camera := _cam()
	if camera == null:
		return
	if camera.frame_selection():
		return
	camera.frame_contents()


func pending_frame_uvs() -> Array:
	var sm := host
	var out: Array = []
	for p in sm._tool_points:
		if p is Vector2:
			out.append(p)
	var sd: Vector2 = sm.smart_dim_pending_uv()
	if sd.is_finite():
		out.append(sd)
	return out


func _on_camera_view_changed() -> void:
	var vi := host
	vi._refresh_work_grid()
	var measure = vi.get("measure_overlay")
	if measure != null and measure.has_anchor():
		measure.clear_pair()
	var view = vi.get("view")
	if view != null and view.selected_body != "" and str(vi.get("_place_kind")) == "":
		vi.queue_redraw()


func _screen_delta_px(a: Vector3, b: Vector3) -> float:
	var vi := host
	var camera := _cam()
	if camera == null:
		return 1e9
	var ms = vi.get("model_space")
	var wa: Vector3 = ms.to_global(a)
	var wb: Vector3 = ms.to_global(b)
	if camera.is_position_behind(wa) or camera.is_position_behind(wb):
		return 1e9
	return camera.unproject_position(wa).distance_to(camera.unproject_position(wb))


func _screen_center() -> Vector2:
	var vi := host as Control
	if vi != null and vi.size.x > 1.0 and vi.size.y > 1.0:
		return vi.size * 0.5
	return vi.get_viewport().get_visible_rect().size * 0.5


func _model_to_screen(model_pt: Vector3) -> Vector2:
	var vi := host
	var world: Vector3 = vi.model_space.to_global(model_pt)
	return _cam().unproject_position(world)


func _ctx_look_at() -> void:
	var vi := host
	var camera := _cam()
	var view = vi.get("view")
	if camera == null or view == null or view.selected_face == "":
		_emit_status("Select a face first")
		return
	var n: Vector3 = view.selected_face_normal()
	camera.look_along_model_normal(n)
	_emit_status("Look at face")


func _install_orientation_menu() -> void:
	var main := host
	var popup: PopupMenu = main.get("_view_popup")
	popup.add_separator("Orientation")
	var n := 0
	for entry in OrbitCamera.standard_view_table():
		var id := 100 + n
		n += 1
		popup.add_item(str(entry["label"]), id)
		var idx := popup.get_item_index(id)
		popup.set_item_metadata(idx, str(entry["id"]))
		var ev := InputEventKey.new()
		ev.keycode = int(entry["key"]) as Key
		var sc := Shortcut.new()
		sc.events.append(ev)
		popup.set_item_shortcut(idx, sc, false)
	popup.add_separator()
	popup.add_item("Normal To", 90)


func normal_to_view() -> void:
	var main := host
	var camera := _cam()
	if camera == null:
		return
	var sketch_mode = main.get("sketch_mode")
	if sketch_mode != null and sketch_mode.active:
		var center: Vector3 = sketch_mode.plane.origin
		var radius := 40.0
		var ext: Dictionary = sketch_mode.sketch_extents(0.2) if sketch_mode.has_method("sketch_extents") else {}
		if not ext.is_empty():
			center = ext.get("center", center)
			radius = float(ext.get("radius", radius))
		camera.enter_sketch_view(sketch_mode.plane_normal(), center, radius, sketch_mode.plane_y)
		_emit_status("Normal to")
		return
	var view = main.get("view")
	var focus := ""
	if view != null:
		focus = str(view.get("datum_focus"))
	var row := OriginPlanes.row(focus)
	if row.is_empty():
		_emit_status("Normal to needs an active sketch")
		return
	camera.enter_sketch_view(row["normal"], Vector3.ZERO, DocumentView.DATUM_PLANE_HALF, row["y"])
	_emit_status("Normal to")


func _apply_named_standard_view(view_id: String) -> void:
	var camera := _cam()
	if camera == null:
		return
	if camera.apply_standard_view_id(view_id):
		var spec := OrbitCamera.standard_view_by_id(view_id)
		_emit_status("%s view" % str(spec["label"]))
	else:
		_emit_status("Unknown view “%s”" % view_id)


func _on_default_view(view_id: String) -> void:
	_apply_named_standard_view(view_id)


func _on_save_named_view(view_name: String) -> void:
	var main := host
	view_name = view_name.strip_edges()
	if view_name == "":
		return
	_cam().save_named_view(view_name)
	var hud = main.get("view_hud")
	hud.sync_named_views(_cam().named_view_list())
	_emit_status("Saved view “%s” — pick it under Views to restore" % view_name)
