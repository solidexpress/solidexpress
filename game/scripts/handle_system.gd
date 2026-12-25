class_name HandleSystem
extends RefCounted
## Compact triad, Press-Pull arrow, edge fillet/chamfer drag-dot, and Tab ExactValue.
## Picks stay on handle tips so orbit / sketch strokes are not stolen.

const AXIS_PX := 22.0
const TRIAD_LEN := 18.0
const DRESS_PX := 16.0

var host: Node
var ruler := DragRuler.new()
var session := ""
var last_value := 0.0
var eyedrop_radius := 0.0
var _exact: LineEdit
var _axis := Vector3.ZERO
var _center := Vector3.ZERO
var _pick: Dictionary = {}


func bind(node: Node) -> void:
	host = node


func busy() -> bool:
	return session != "" or ruler.active


func _vi():
	return host


func _view():
	var vi = host
	return null if vi == null else vi.view


func _cam():
	var vi = host
	return null if vi == null else vi.camera


func _queue() -> InputQueue:
	var vi = host
	if vi == null or not vi.has_method("_ensure_input_queue"):
		return null
	return vi._ensure_input_queue()


func _bus() -> CommandBus:
	var vi = host
	if vi == null or not vi.has_method("_ensure_command_bus"):
		return null
	return vi._ensure_command_bus()


func pick(screen_pos: Vector2) -> Dictionary:
	var vi = host
	if vi == null or vi.view == null:
		return {}
	if vi.sketch_mode != null and bool(vi.sketch_mode.active):
		var region := _region_pull_anchor()
		if not region.is_empty() and _near(screen_pos, region["point"]):
			return region
		return {}
	var dress := _dressup_dot()
	if not dress.is_empty() and _near(screen_pos, dress["point"], DRESS_PX):
		return dress
	var pull := {}
	if vi.has_method("_face_pull_anchor"):
		pull = vi._face_pull_anchor()
	if not pull.is_empty() and _near(screen_pos, pull["point"]):
		pull["kind"] = "press_pull"
		return pull
	for h in triad_handles():
		if _near(screen_pos, h["point"]):
			return h
	return {}


func pill_hit(screen_pos: Vector2) -> bool:
	return ruler.active and ruler.pill_rect.has_point(screen_pos)


func begin_drag(hit: Dictionary, screen_pos: Vector2, item: Dictionary = {}) -> void:
	session = str(hit.get("kind", ""))
	_pick = hit
	_axis = hit.get("normal", hit.get("axis", Vector3.UP)) as Vector3
	_center = hit.get("anchor", hit.get("center", hit.get("point", Vector3.ZERO))) as Vector3
	ruler.capture_item(item)
	ruler.start_pos = screen_pos
	ruler.current_pos = screen_pos
	var cmd := "feature.press_pull"
	var kind := "length"
	match session:
		"triad_t":
			cmd = "body.translate"
		"triad_r":
			cmd = "body.rotate"
			kind = "angle"
		"dressup":
			cmd = "feature.fillet"
		"press_pull", "region_pull":
			cmd = "feature.press_pull"
	ruler.begin(kind, cmd, hit, _cam())
	last_value = 0.0
	var vi = host
	if vi != null:
		vi._press_empty = false
		vi.queue_redraw()


func update_drag(screen_pos: Vector2, item: Dictionary = {}) -> float:
	if session == "":
		return 0.0
	ruler.capture_item(item)
	ruler.current_pos = screen_pos
	var vi = host
	var v := 0.0
	match session:
		"press_pull", "region_pull":
			if vi.has_method("_push_pull_distance"):
				vi._drag_start_point = _center
				vi._drag_normal = _axis
				v = float(vi._push_pull_distance(screen_pos))
		"triad_t":
			v = _axis_distance(screen_pos)
		"triad_r":
			v = rad_to_deg(_angle_delta(screen_pos))
		"dressup":
			v = _axis_distance(screen_pos)
	last_value = ruler.update_raw(v, _cam())
	if vi != null:
		if session == "press_pull" or session == "region_pull":
			vi._pp_preview_dist = last_value
			vi._pp_badge_screen = vi._model_to_screen(_center + _axis * last_value)
		vi.status.emit(_status_line())
		vi.queue_redraw()
	return last_value


func end_drag() -> Dictionary:
	if session == "":
		return {}
	var value := last_value
	var kind := session
	var hit: Dictionary = _pick.duplicate()
	var typed := ruler.typed
	ruler.end()
	session = ""
	_pick = {}
	var vi = host
	if vi != null:
		vi._pp_preview_dist = 0.0
		vi.queue_redraw()
	if absf(value) < 1e-6 and not typed:
		return {"ok": true, "skipped": true}
	return _commit(kind, value, hit)


func cancel() -> void:
	session = ""
	ruler.end()
	_hide_exact()
	var vi = host
	if vi != null:
		vi._pp_preview_dist = 0.0
		vi.queue_redraw()


func open_exact() -> void:
	if session == "" and not ruler.active:
		return
	var vi = host
	if vi == null:
		return
	if _exact == null:
		_exact = LineEdit.new()
		_exact.name = "HandleExact"
		_exact.custom_minimum_size = Vector2(88, 22)
		_exact.placeholder_text = "value"
		vi.add_child(_exact)
		_exact.text_submitted.connect(func(t: String) -> void:
			commit_exact(t))
	_exact.visible = true
	_exact.mouse_filter = Control.MOUSE_FILTER_STOP
	var at: Vector2 = vi._press_pos
	if ruler.pill_rect.size != Vector2.ZERO:
		at = ruler.pill_rect.position
	_exact.position = at
	_exact.text = str(last_value)
	_exact.grab_focus()
	_exact.select_all()


func commit_exact(text: String) -> Dictionary:
	var env := {}
	var bus := _bus()
	if bus != null:
		env = ExactField.env_from_doc(bus._view().doc) if bus._view() != null else {}
	var parsed: Dictionary = ruler.apply_exact(text, env)
	_hide_exact()
	if not bool(parsed.get("ok", false)):
		if host != null:
			host.status.emit(str(parsed.get("error", "bad number")))
		return parsed
	last_value = ruler.snapped
	var kind := session
	var hit: Dictionary = _pick.duplicate()
	ruler.end()
	session = ""
	return _commit(kind, last_value, hit)


func try_tab(event: InputEvent) -> bool:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return false
	if (event as InputEventKey).keycode != KEY_TAB:
		return false
	if session == "" and not ruler.active:
		return false
	open_exact()
	return true


func try_eyedropper(face_id: String) -> float:
	var view = _view()
	if view == null or view.doc == null or face_id == "":
		return 0.0
	if not view.doc.has_method("describe_face_json"):
		return 0.0
	var parsed: Variant = JSON.parse_string(view.doc.describe_face_json(face_id))
	if not (parsed is Dictionary):
		return 0.0
	var r: Variant = parsed.get("radius", null)
	if r == null:
		return 0.0
	eyedrop_radius = float(r)
	var vi = host
	if vi != null and vi.ops_panel != null and vi.ops_panel.has_method("set_dressup_radius"):
		vi.ops_panel.set_dressup_radius(eyedrop_radius)
	if vi != null:
		vi.status.emit("Radius %.3f mm" % eyedrop_radius)
	return eyedrop_radius


func triad_handles() -> Array:
	var vi = host
	var view = _view()
	if vi == null or view == null or view.selected_body == "":
		return []
	if view.selected_face != "" or view.selected_edge != "":
		return []
	if view.selection_size() != 1:
		return []
	if vi.sketch_mode != null and bool(vi.sketch_mode.active):
		return []
	var bb: Dictionary = view.selection_bbox()
	if bb.is_empty():
		return []
	var c: Vector3 = bb["center"]
	var half: Vector3 = bb["size"] * 0.5
	var span := maxf(maxf(half.x, half.y), half.z)
	var L := maxf(span * 0.35, 8.0)
	var R := L * 0.7
	return [
		{"kind": "triad_t", "axis": Vector3.RIGHT, "center": c, "point": c + Vector3.RIGHT * L,
			"color": Color(0.9, 0.25, 0.2), "normal": Vector3.RIGHT},
		{"kind": "triad_t", "axis": Vector3.UP, "center": c, "point": c + Vector3.UP * L,
			"color": Color(0.25, 0.85, 0.3), "normal": Vector3.UP},
		{"kind": "triad_t", "axis": Vector3(0, 0, 1), "center": c, "point": c + Vector3(0, 0, 1) * L,
			"color": Color(0.3, 0.55, 1.0), "normal": Vector3(0, 0, 1)},
		{"kind": "triad_r", "axis": Vector3.RIGHT, "center": c, "point": c + Vector3.UP * R,
			"color": Color(0.9, 0.25, 0.2), "normal": Vector3.RIGHT},
		{"kind": "triad_r", "axis": Vector3.UP, "center": c, "point": c + Vector3(0, 0, 1) * R,
			"color": Color(0.25, 0.85, 0.3), "normal": Vector3.UP},
		{"kind": "triad_r", "axis": Vector3(0, 0, 1), "center": c, "point": c + Vector3.RIGHT * R,
			"color": Color(0.3, 0.55, 1.0), "normal": Vector3(0, 0, 1)},
	]


func draw(canvas: CanvasItem) -> void:
	var vi = host
	if vi == null or canvas == null:
		return
	if session == "press_pull" or session == "region_pull":
		var a: Vector2 = vi._model_to_screen(_center)
		var t: Vector2 = vi._model_to_screen(_center + _axis * last_value)
		ruler.draw_on(canvas, a, t, Color(1.0, 0.72, 0.2, 0.95))
		return
	if session == "dressup":
		var a2: Vector2 = vi._model_to_screen(_center)
		var t2: Vector2 = vi._model_to_screen(_center + _axis * last_value)
		var col := Color(0.35, 0.85, 0.45) if last_value >= 0.0 else Color(0.95, 0.55, 0.2)
		ruler.draw_on(canvas, a2, t2, col)
		return
	if session == "triad_t" or session == "triad_r":
		var a3: Vector2 = vi._model_to_screen(_center)
		var tip := _center + _axis.normalized() * (last_value if session == "triad_t" else 12.0)
		var t3: Vector2 = vi._model_to_screen(tip)
		ruler.draw_on(canvas, a3, t3, Color(1.0, 0.85, 0.25))
		return
	_draw_idle(canvas)


func _draw_idle(canvas: CanvasItem) -> void:
	var vi = host
	var dress := _dressup_dot()
	if not dress.is_empty():
		var p: Vector2 = vi._model_to_screen(dress["point"])
		canvas.draw_circle(p, 5.0, Color(0.4, 0.9, 0.5, 0.95))
		canvas.draw_circle(p, 5.0, Color(1, 1, 1, 0.55), false, 1.0)
	var region := _region_pull_anchor()
	if not region.is_empty():
		var ra: Vector2 = vi._model_to_screen(region["anchor"])
		var rt: Vector2 = vi._model_to_screen(region["point"])
		_draw_arrow(canvas, ra, rt, Color(1.0, 0.76, 0.03, 0.95), "Press-Pull")
	for h in triad_handles():
		var c: Vector2 = vi._model_to_screen(h["center"])
		var t: Vector2 = vi._model_to_screen(h["point"])
		var col: Color = h["color"]
		if str(h["kind"]) == "triad_t":
			_draw_arrow(canvas, c, t, col, "")
		else:
			canvas.draw_circle(t, 4.0, col)
			canvas.draw_circle(t, 4.0, Color(1, 1, 1, 0.55), false, 1.0)


func _draw_arrow(canvas: CanvasItem, base: Vector2, tip: Vector2, color: Color, label: String) -> void:
	var delta := tip - base
	if delta.length_squared() < 9.0:
		canvas.draw_circle(tip, 4.0, color)
		return
	var dir := delta.normalized()
	canvas.draw_line(base, tip - dir * 6.0, color, 2.0)
	var left := (tip - dir * 7.0) + Vector2(-dir.y, dir.x) * 4.0
	var right := (tip - dir * 7.0) - Vector2(-dir.y, dir.x) * 4.0
	canvas.draw_colored_polygon(PackedVector2Array([tip, left, right]), color)
	if label != "":
		canvas.draw_string(ThemeDB.fallback_font, tip + Vector2(8, -8), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)


func _near(screen_pos: Vector2, model_pt: Vector3, px: float = AXIS_PX) -> bool:
	var vi = host
	return vi._model_to_screen(model_pt).distance_to(screen_pos) <= px


func _region_pull_anchor() -> Dictionary:
	var vi = host
	if vi == null or vi.sketch_mode == null or not bool(vi.sketch_mode.active):
		return {}
	var sm = vi.sketch_mode
	var origin: Vector3 = sm.plane_origin
	var n: Vector3 = sm.plane_normal() if sm.has_method("plane_normal") else Vector3(0, 0, 1)
	if n.length_squared() < 1e-8:
		n = Vector3(0, 0, 1)
	n = n.normalized()
	var tip: Vector3 = origin + n * 22.0
	return {"kind": "region_pull", "point": tip, "anchor": origin, "normal": n, "center": origin}


func _dressup_dot() -> Dictionary:
	var view = _view()
	var vi = host
	if view == null or view.selected_edge == "" or view.selected_body == "":
		return {}
	if vi != null and vi.sketch_mode != null and bool(vi.sketch_mode.active):
		return {}
	var n := Vector3.UP
	if view.selected_face != "":
		n = view.selected_face_normal()
	elif view.has_method("selected_face_normal"):
		n = view.selected_face_normal()
	if n.length_squared() < 1e-8:
		n = Vector3(0, 0, 1)
	n = n.normalized()
	var pt := Vector3.ZERO
	if view.has_method("closest_edge_point"):
		pt = view.closest_edge_point(view.selected_body, view.last_pick_point)
	else:
		pt = view.last_pick_point
	var tip := pt + n * 10.0
	return {"kind": "dressup", "point": tip, "anchor": pt, "normal": n, "center": pt,
			"edge": view.selected_edge}


func _axis_distance(screen_pos: Vector2) -> float:
	var vi = host
	if vi == null or not vi.has_method("_push_pull_distance"):
		return 0.0
	vi._drag_start_point = _center
	vi._drag_normal = _axis.normalized()
	return float(vi._push_pull_distance(screen_pos))


func _angle_delta(screen_pos: Vector2) -> float:
	var vi = host
	if vi == null or not vi.has_method("_angle_about_axis"):
		return 0.0
	var now: float = vi._angle_about_axis(screen_pos, _axis, _center)
	var start: float = vi._angle_about_axis(ruler.start_pos, _axis, _center)
	return wrapf(now - start, -PI, PI)


func _status_line() -> String:
	match session:
		"dressup":
			if last_value >= 0.0:
				return "Fillet %s" % ruler.readout
			return "Chamfer %s" % ruler.readout
		"triad_r":
			return "Rotate %s" % ruler.readout
		"triad_t":
			return "Move %s" % ruler.readout
		_:
			return "Press-Pull %s" % ruler.readout


func _commit(kind: String, value: float, hit: Dictionary) -> Dictionary:
	var bus := _bus()
	if bus == null:
		return {"ok": false, "message": "no command bus"}
	match kind:
		"press_pull", "region_pull":
			return bus.run("feature.press_pull", {
				"distance": value,
				"face": _face_id(),
				"typed": ruler.typed,
			})
		"triad_t":
			var axis: Vector3 = hit.get("axis", _axis)
			return bus.run("body.translate", {
				"dx": axis.x * value,
				"dy": axis.y * value,
				"dz": axis.z * value,
			})
		"triad_r":
			return bus.run("body.rotate", {
				"axis": [ _axis.x, _axis.y, _axis.z ],
				"angle": deg_to_rad(value),
			})
		"dressup":
			var size := absf(value)
			if eyedrop_radius > 1e-9 and absf(value) < 1e-6:
				size = eyedrop_radius
			if value >= 0.0:
				return bus.run("feature.fillet", {"radius": size, "edges": [_edge_id(hit)]})
			return bus.run("feature.chamfer", {"distance": size, "edges": [_edge_id(hit)]})
	return {"ok": false, "message": "unknown handle"}


func _face_id() -> String:
	var view = _view()
	if view == null:
		return ""
	return str(view.selected_face)


func _edge_id(hit: Dictionary) -> String:
	var e := str(hit.get("edge", ""))
	if e != "":
		return e
	var view = _view()
	return "" if view == null else str(view.selected_edge)


func _hide_exact() -> void:
	if _exact != null:
		_exact.visible = false
		_exact.release_focus()
