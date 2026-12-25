class_name ClickTargets
extends RefCounted
## One pick service: what is under a screen / sketch point, and whether chrome
## is in the way. Label clicks go through label_hit_rect so hover styling
## cannot grow the hit area.

var host: Node
## Cluster-only (SketchMode).
var _pointer_additive := false
## Cluster-only (ViewportInteraction).
var _cached_sketch_tools: Control
var _last_hover_key := ""
## F3 failing-id overlay. Hover never changes these ids or label_hit_rect.
var failing_ids: Array = []
var _rmb_orbiting := false
var _rmb_press_pos := Vector2.ZERO
var _rmb_pressed := false
var _rmb_start_pose: Dictionary = {}
var _select_menu_svc: SelectMenu


func bind(node: Node) -> void:
	host = node


func _select_menu() -> SelectMenu:
	if _select_menu_svc == null:
		_select_menu_svc = SelectMenu.new()
		_select_menu_svc.bind(host)
	return _select_menu_svc


func set_failing_ids(ids: Array) -> void:
	var next: Array = []
	for id in ids:
		var s := str(id)
		if s != "" and not next.has(s):
			next.append(s)
	if str(next) == str(failing_ids):
		return
	failing_ids = next
	var view = host.get("view") if host != null else null
	if view != null and view.has_method("set_failing_ids"):
		view.set_failing_ids(next)


## Hit area slightly larger than the text, shrunk when neighbours are close.
## Hover styling never changes this rect.
static func label_hit_rect(text_rect: Rect2, neighbours: Array) -> Rect2:
	var pad = 8.0
	const PAD_MIN = 1.0
	for n in neighbours:
		var other: Rect2 = n
		var gap = _rect_gap(text_rect, other)
		if gap < pad * 2.0:
			pad = minf(pad, maxf(gap * 0.5, PAD_MIN))
	return text_rect.grow(pad)


static func _rect_gap(a: Rect2, b: Rect2) -> float:
	var dx = 0.0
	if a.end.x < b.position.x:
		dx = b.position.x - a.end.x
	elif b.end.x < a.position.x:
		dx = a.position.x - b.end.x
	var dy = 0.0
	if a.end.y < b.position.y:
		dy = b.position.y - a.end.y
	elif b.end.y < a.position.y:
		dy = a.position.y - b.end.y
	if dx <= 0.0 and dy <= 0.0:
		return 0.0
	if dx <= 0.0:
		return dy
	if dy <= 0.0:
		return dx
	return Vector2(dx, dy).length()

## Hover / preview endpoint: mouse when free; last + dir×override when locked.
func effective_hover() -> Vector2:
	var sm = host
	if sm._length_override < 0.0 or not sm.has_single_dof_preview():
		if sm.tool == SketchMode.Tool.POLYGON and sm._tool_points.size() == 1:
			return sm._ensure_draw()._polygon_pointer_tip(sm._tool_points[0], sm._hover)
		return sm._hover
	if sm.tool == SketchMode.Tool.ARC and sm.tool_variant == "three_point" and sm._tool_points.size() == 2:
		return sm._ensure_draw()._three_point_end_at_radius(sm._tool_points[0], sm._tool_points[1], sm._hover, sm._length_override)
	var last: Vector2 = sm._tool_points[sm._tool_points.size() - 1]
	var d = sm._hover - last
	if d.length_squared() < 1e-12:
		return last + Vector2(sm._length_override, 0.0)
	return last + d.normalized() * sm._length_override

# --- selection & constraints ---

func _set_selected(ids: Array[String]) -> void:
	var picks: Array = []
	for id in ids:
		picks.append({"id": id, "role": "self"})
	_set_picks(picks)

func _set_picks(picks: Array) -> void:
	var sm = host
	var ids: Array[String] = []
	sm.selected_roles.clear()
	var seen: Dictionary = {}
	for pick in picks:
		var sid = str(pick.get("id", ""))
		var role = str(pick.get("role", "self"))
		var key = "%s:%s" % [sid, role]
		if sid == "" or seen.has(key):
			continue
		seen[key] = true
		ids.append(sid)
		sm.selected_roles.append(role)
	sm.selected = ids
	sm._ensure_contour()._redraw_selected()
	sm._ensure_label_layout()._rebuild_constraint_glyphs()
	sm.selection_changed.emit(sm.selected)
	sm.selection_actions_needed.emit()

func _role_at(index: int) -> String:
	var sm = host
	if index < 0 or index >= sm.selected_roles.size():
		return "self"
	return sm.selected_roles[index]

func _ref_at(index: int) -> Dictionary:
	var sm = host
	return {"entity": sm.selected[index], "role": _role_at(index)}

func select_all_entities() -> int:
	var sm = host
	if sm.sketch == null:
		return 0
	var ids: Array[String] = []
	for id in sm.sketch.entity_ids():
		ids.append(id)
	_set_selected(ids)
	return ids.size()

func entity_at(pos2: Vector2) -> String:
	var sm = host
	if sm.sketch == null:
		return ""
	return _nearest_entity_at(pos2)

func select_in_screen_rect(rect: Rect2, crossing: bool, additive: bool) -> int:
	var sm = host
	if sm.sketch == null or sm.camera == null:
		return 0
	var ids: Array[String] = []
	if additive:
		ids = sm.selected.duplicate()
	for id in sm.sketch.entity_ids():
		var sid = str(id)
		if ids.has(sid):
			continue
		var info: Dictionary = sm.sketch.entity_info(sid)
		var pts = _entity_screen_samples(info)
		if pts.is_empty():
			continue
		var hit = false
		if crossing:
			for p in pts:
				if rect.has_point(p):
					hit = true
					break
			if not hit and _samples_cross_rect(pts, rect, str(info.get("type", "")) == "circle"):
				hit = true
		else:
			hit = true
			for p in pts:
				if not rect.has_point(p):
					hit = false
					break
		if hit:
			ids.append(sid)
	_set_selected(ids)
	return ids.size()

func _entity_screen_samples(info: Dictionary) -> PackedVector2Array:
	var sm = host
	var out = PackedVector2Array()
	if sm.camera == null:
		return out
	match str(info.get("type", "")):
		"line":
			var a: Vector2 = info["start"]
			var b: Vector2 = info["end"]
			var sa = sm.camera.unproject_position(sm.to_global(sm.to_model(a)))
			var sb = sm.camera.unproject_position(sm.to_global(sm.to_model(b)))
			out.append(sa)
			var dist = sa.distance_to(sb)
			var n = int(ceil(dist / 8.0))
			for i in range(1, n):
				out.append(sa.lerp(sb, float(i) / float(n)))
			out.append(sb)
		"circle":
			var c: Vector2 = info["center"]
			var r: float = info["radius"]
			for i in 48:
				var ang = TAU * float(i) / 48.0
				var p = c + Vector2.from_angle(ang) * r
				out.append(sm.camera.unproject_position(sm.to_global(sm.to_model(p))))
		"arc":
			var c2: Vector2 = info["center"]
			var r2: float = info["radius"]
			var a0: float = info["start_angle"]
			var a1: float = info["end_angle"]
			if a1 < a0:
				a1 += TAU
			for i in 48:
				var ang2 = lerpf(a0, a1, float(i) / 47.0)
				var p2 = c2 + Vector2.from_angle(ang2) * r2
				out.append(sm.camera.unproject_position(sm.to_global(sm.to_model(p2))))
		"point":
			var pt: Vector2 = info["position"]
			out.append(sm.camera.unproject_position(sm.to_global(sm.to_model(pt))))
	return out

func _samples_cross_rect(pts: PackedVector2Array, rect: Rect2, wrap: bool) -> bool:
	var n = pts.size()
	if n < 2:
		return false
	var pairs = n if wrap else n - 1
	for i in pairs:
		if _segment_crosses_rect(pts[i], pts[(i + 1) % n], rect):
			return true
	return false

func _segment_crosses_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	var dx = b.x - a.x
	var dy = b.y - a.y
	var t0 = 0.0
	var t1 = 1.0
	var p = PackedFloat64Array([-dx, dx, -dy, dy])
	var q = PackedFloat64Array([
		a.x - rect.position.x,
		rect.end.x - a.x,
		a.y - rect.position.y,
		rect.end.y - a.y,
	])
	for i in 4:
		if absf(p[i]) < 1e-9:
			if q[i] < 0.0:
				return false
		else:
			var t = q[i] / p[i]
			if p[i] < 0.0:
				if t > t1:
					return false
				t0 = maxf(t0, t)
			else:
				if t < t0:
					return false
				t1 = minf(t1, t)
	return t0 <= t1

func _pick_tolerance() -> float:
	var sm = host
	var tol = SketchMode.PICK_TOLERANCE
	if sm.camera != null and sm.camera.has_method("pixels_per_mm_at_pivot"):
		var ppm = float(sm.camera.pixels_per_mm_at_pivot())
		if ppm > 1e-4:
			tol = maxf(tol, minf(SketchMode.PICK_SCREEN_PX / ppm, SketchMode.PICK_TOLERANCE_MAX_MM))
	return tol

func _nearest_profile_entity_at(pos2: Vector2) -> String:
	var sm = host
	var best_id = ""
	var best_d = _pick_tolerance()
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if bool(info.get("construction", false)):
			continue
		var d = _entity_distance(info, pos2)
		if d < best_d:
			best_d = d
			best_id = str(id)
	return best_id

func _nearest_trim_entity_at(pos2: Vector2, skip: Dictionary = {}) -> String:
	var sm = host
	var best_id = ""
	var best_d = _pick_tolerance()
	var best_line = ""
	var best_line_d = _pick_tolerance()
	const TRIM_CURVE_MM = 3.0
	for id in sm.sketch.entity_ids():
		if skip.has(str(id)):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if bool(info.get("construction", false)):
			continue
		var kind = str(info.get("type", ""))
		var d = _entity_distance(info, pos2)
		if kind == "line":
			var a: Vector2 = info["start"]
			var b: Vector2 = info["end"]
			d = SketchGeom.trim_line_pick_distance(pos2, a, b, 3.0, 25.0,
					_point_on_trim_curve(a), _point_on_trim_curve(b))
			if d < best_line_d:
				best_line_d = d
				best_line = str(id)
		elif kind == "ellipse" or kind == "elliptical_arc":
			if pos2.x > 5.0:
				continue
			if d > TRIM_CURVE_MM:
				continue
		if d < best_d:
			best_d = d
			best_id = str(id)
	if best_line != "" and best_line != best_id and best_line_d <= best_d + 2.0:
		var k = str(sm.sketch.entity_info(best_id).get("type", ""))
		if (k == "ellipse" or k == "elliptical_arc") and pos2.x > 5.0:
			return best_line
	if best_line != "" and best_id == "":
		return best_line
	return best_id

func _point_on_trim_curve(p: Vector2, tol = 0.08) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "ellipse" and kind != "elliptical_arc" \
				and kind != "circle" and kind != "arc":
			continue
		if _entity_distance(info, p) <= tol:
			return true
	return false

func _nearest_entity_at(pos2: Vector2) -> String:
	var sm = host
	var best_id = ""
	var best_d = _pick_tolerance()
	var best_con = true
	const TIE_MM = 0.35
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		var d = _entity_distance(info, pos2)
		var con = bool(info.get("construction", false))
		if d + TIE_MM < best_d:
			best_d = d
			best_id = str(id)
			best_con = con
		elif d <= best_d + TIE_MM and best_con and not con:
			best_d = minf(best_d, d)
			best_id = str(id)
			best_con = false
	return best_id

func _additive_entity_at(pos2: Vector2) -> Dictionary:
	var sm = host
	if sm.sketch == null:
		return {}
	var best_id = _nearest_profile_entity_at(pos2)
	if best_id == "":
		return {}
	var role = _endpoint_role_at(best_id, pos2)
	var has_line = false
	for id in sm.selected:
		if sm.sketch.is_construction(id):
			continue
		if str(sm.sketch.entity_info(id).get("type", "")) == "line":
			has_line = true
			break
	if not has_line:
		return {"id": best_id, "role": role}
	var curve_id = ""
	var curve_d = _pick_tolerance()
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id) or sm.selected.has(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if not sm._ensure_constrain()._is_curve_kind(str(info.get("type", ""))):
			continue
		var d = _entity_distance(info, pos2)
		if d < curve_d:
			curve_d = d
			curve_id = str(id)
	if curve_id != "":
		return {"id": curve_id, "role": "self"}
	return {"id": best_id, "role": role}

func _select_at(pos2: Vector2) -> void:
	var best_id = _nearest_entity_at(pos2)
	var region_idx = _region_index_at(pos2)
	var on_stroke = best_id != "" and _on_stroke(best_id, pos2)
	if _additive_pick():
		var hit = _additive_entity_at(pos2)
		if not hit.is_empty():
			toggle_pick_entity(str(hit["id"]), str(hit["role"]))
		return
	if region_idx >= 0 and not on_stroke:
		_set_selected([])
		_apply_region_pick(region_idx)
		return
	if best_id == "":
		_set_selected([])
		return
	toggle_pick_entity(best_id, _endpoint_role_at(best_id, pos2))

func set_pointer_additive(on: bool) -> void:
	var sm = host
	sm._pointer_additive = on

func _additive_pick() -> bool:
	var sm = host
	return sm._pointer_additive \
			or Input.is_key_pressed(KEY_SHIFT) \
			or Input.is_key_pressed(KEY_CTRL) \
			or Input.is_key_pressed(KEY_META)

func keep_drag_pick(on_stroke: bool) -> bool:
	if drag_entity_id() == "":
		return false
	return on_stroke or _additive_pick()

func commit_select_drag(release_uv: Vector2) -> void:
	var sm = host
	var grabbed = drag_entity_id()
	var role = drag_pick_role()
	var keep = keep_drag_pick(drag_on_stroke())
	var additive = _additive_pick()
	sm.cancel_drag()
	if additive:
		if grabbed != "":
			pick_entity(grabbed, true, role, false)
		var at = _nearest_profile_entity_at(release_uv)
		if at != "" and at != grabbed:
			pick_entity(at, true, _endpoint_role_at(at, release_uv), false)
		return
	if keep:
		if sm.selected.size() > 1 and sm.selected.has(grabbed):
			pick_entity(grabbed, false, role, false)
		else:
			toggle_pick_entity(grabbed, role)
	else:
		sm.click(release_uv)

func _stroke_mm() -> float:
	return minf(0.75, _pick_tolerance() * 0.35)

func _on_stroke(id: String, pos2: Vector2) -> bool:
	var sm = host
	if sm.sketch == null or id == "":
		return false
	var info: Dictionary = sm.sketch.entity_info(id)
	var kind = str(info.get("type", ""))
	if kind == "circle" or kind == "arc":
		var centre: Vector2 = info["center"]
		var radius = float(info.get("radius", 0.0))
		var dc = pos2.distance_to(centre)
		if dc < radius * SketchMode.STROKE_FILL_FRAC:
			return false
		return absf(dc - radius) < _pick_tolerance()
	return _entity_distance(info, pos2) < _stroke_mm()

func drag_entity_id() -> String:
	var sm = host
	return str(sm._drag.get("id", "")) if not sm._drag.is_empty() else ""

func drag_on_stroke() -> bool:
	var sm = host
	if sm._drag.is_empty():
		return false
	var grab: Vector2 = sm._drag.get("grab_pos", Vector2.ZERO)
	return _on_stroke(str(sm._drag.get("id", "")), grab)

func drag_pick_role() -> String:
	var sm = host
	if sm._drag.is_empty():
		return "self"
	var part = str(sm._drag.get("part", "whole"))
	if part == "start" or part == "end":
		return part
	return "self"

func toggle_pick_entity(id: String, role: String = "self") -> void:
	pick_entity(id, true, role, true)

func pick_entity(id: String, additive: bool = false, role: String = "self",
		toggle_off: bool = false) -> void:
	var sm = host
	if not sm.active or id == "":
		return
	if not additive:
		_set_picks([{"id": id, "role": role}])
		return
	var picks: Array = []
	for i in sm.selected.size():
		picks.append(_ref_at(i))
	var existing = -1
	for i in picks.size():
		if str(picks[i]["entity"]) == id and str(picks[i]["role"]) == role:
			existing = i
			break
	if existing >= 0:
		if toggle_off:
			picks.remove_at(existing)
		else:
			return
	else:
		picks.append({"entity": id, "role": role})
		while picks.size() > 8:
			picks.pop_front()
	var stored: Array = []
	for pick in picks:
		stored.append({"id": pick["entity"], "role": pick["role"]})
	_set_picks(stored)

func _region_index_at(uv: Vector2) -> int:
	var sm = host
	if sm.sketch == null or sm.view == null or sm.view.doc == null:
		return -1
	if sm.host_face_id != "" and sm.view.doc.has_method("sketch_region_at"):
		return int(sm.view.doc.sketch_region_at(sm.sketch, sm.host_face_id, uv.x, uv.y))
	if sm.sketch.has_method("region_at"):
		return int(sm.sketch.region_at(uv.x, uv.y))
	return -1

func _apply_region_pick(idx: int) -> void:
	var sm = host
	var chrome = sm._sketch_chrome()
	if chrome != null and chrome.has_method("pick_region"):
		chrome.pick_region(idx)
	IntentResolver.apply_finish(chrome, sm.host_face_id, sm.target_fid)
	sm.status.emit("Region %d — %s %s" % [
		idx + 1,
		IntentResolver.finish_op(sm.host_face_id, sm.target_fid).capitalize(),
		"Through All" if IntentResolver.finish_end(sm.host_face_id, sm.target_fid) == "through_all" else "Blind",
	])
	var included: Array = [idx]
	if chrome != null:
		included = chrome._selected_contours.duplicate()
		if not included.has(idx):
			included.append(idx)
	sm.set_contour_highlight(included, idx)

func _endpoint_pick() -> bool:
	return _endpoint_count() > 0

func _endpoint_count() -> int:
	var sm = host
	var n = 0
	for i in sm.selected.size():
		if _role_at(i) != "self":
			n += 1
	return n

func _is_point_pair(refs: Array) -> bool:
	if refs.size() != 2:
		return false
	for ref in refs:
		if typeof(ref) != TYPE_DICTIONARY:
			return false
		var role = str(ref.get("role", "self"))
		if role != "start" and role != "end":
			return false
	return true

func _endpoint_pairs(info: Dictionary) -> Array:
	var kind = str(info.get("type", ""))
	var out: Array = []
	if kind == "line" or kind == "arc" or kind == "spline":
		if info.has("start"):
			out.append(["start", info["start"]])
		if info.has("end"):
			out.append(["end", info["end"]])
	elif kind == "ellipse":
		if info.has("major_start"):
			out.append(["start", info["major_start"]])
		if info.has("major_end"):
			out.append(["end", info["major_end"]])
	elif kind == "elliptical_arc":
		if info.has("start"):
			out.append(["start", info["start"]])
		if info.has("end"):
			out.append(["end", info["end"]])
	return out

func _endpoint_role_at(id: String, pos2: Vector2) -> String:
	var sm = host
	var info: Dictionary = sm.sketch.entity_info(id)
	var ends: Array = _endpoint_pairs(info)
	if ends.is_empty():
		return "self"
	var best_role = "self"
	var best_d = INF
	for pair in ends:
		var d: float = pos2.distance_to(pair[1])
		if d < best_d:
			best_d = d
			best_role = str(pair[0])
	if str(info.get("type", "")) == "line":
		var a: Vector2 = ends[0][1]
		var b: Vector2 = ends[1][1] if ends.size() > 1 else a
		if best_d < pos2.distance_to((a + b) * 0.5):
			return best_role
		return "self"
	if best_d <= _pick_tolerance():
		return best_role
	return "self"

func _entity_distance(info: Dictionary, p: Vector2) -> float:
	match info.get("type", ""):
		"line":
			return SketchGeom.point_segment_distance(p, info["start"], info["end"])
		"circle", "arc":
			return absf(p.distance_to(info["center"]) - info["radius"])
		"ellipse", "elliptical_arc":
			return SketchEllipse.distance(info, p)
		"spline":
			return SketchGeom.polyline_distance(p, info.get("polyline", info.get("fit_points", [])))
		"point":
			return p.distance_to(info["position"])
	return INF

func uv_near_geometry(uv: Vector2, rad: float = 20.0) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if info.is_empty():
			continue
		if _entity_distance(info, uv) <= rad:
			return true
	return false

func closest_on_entity(eid: String, pos2: Vector2) -> Vector2:
	var sm = host
	if sm.sketch == null or eid == "":
		return pos2
	var info: Dictionary = sm.sketch.entity_info(eid)
	match str(info.get("type", "")):
		"line":
			var a: Vector2 = info["start"]
			var b: Vector2 = info["end"]
			var ab = b - a
			var t = 0.0 if ab.length_squared() < 1e-12 else clampf((pos2 - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			return a + ab * t
		"circle", "arc":
			var c: Vector2 = info["center"]
			var r = float(info.get("radius", 0.0))
			var d = pos2 - c
			if d.length_squared() < 1e-12 or r < 1e-9:
				return c + Vector2(r, 0.0)
			return c + d.normalized() * r
		"ellipse", "elliptical_arc":
			return SketchEllipse.closest(info, pos2)
		"spline":
			return SketchGeom.polyline_closest(pos2, info.get("polyline", info.get("fit_points", [])))
		"point":
			return info["position"]
	return pos2

# --- drag-to-edit (SELECT tool) ---

func drag_hit(pos2: Vector2) -> Dictionary:
	var sm = host
	if sm.sketch == null:
		return {}
	var best_id = ""
	var best_part = ""
	var best_d = _pick_tolerance()
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		match info.get("type", ""):
			"line", "arc", "ellipse", "elliptical_arc":
				for pair in _endpoint_pairs(info):
					var d: float = pos2.distance_to(pair[1])
					if d <= best_d:
						best_d = d
						best_id = id
						best_part = pair[0]
			"spline":
				var sh: Dictionary = sm.spline_edit.hit(info, pos2, best_d)
				if not sh.is_empty():
					best_d = pos2.distance_to(sm._ensure_ops()._spline_handle_pos(info, str(sh["part"])))
					best_id = id
					best_part = str(sh["part"])
			"circle":
				pass
		if str(info.get("type", "")) == "circle" or str(info.get("type", "")) == "arc":
			var d2: float = pos2.distance_to(info["center"])
			var d_curve = absf(d2 - float(info.get("radius", 0.0)))
			if d2 <= best_d and d2 < d_curve:
				best_d = d2
				best_id = id
				best_part = "center"
	if best_id != "":
		return {"id": best_id, "part": best_part}
	best_d = _pick_tolerance()
	for id in sm.sketch.entity_ids():
		var info2: Dictionary = sm.sketch.entity_info(id)
		var d3 = _entity_distance(info2, pos2)
		if d3 <= best_d:
			best_d = d3
			best_id = id
			match info2.get("type", ""):
				"line":
					best_part = "whole"
				"circle", "arc":
					best_part = "radius"
				_:
					best_part = "whole"
	if best_id == "":
		return {}
	return {"id": best_id, "part": best_part}

func _endpoint_hit(p: Vector2, exclude_id: String) -> Array:
	var sm = host
	for id in sm.sketch.entity_ids():
		if id == exclude_id:
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if info.get("type", "") != "line":
			continue
		if p.distance_to(info["start"]) <= SketchMode.INFER_TOL:
			return [id, "start"]
		if p.distance_to(info["end"]) <= SketchMode.INFER_TOL:
			return [id, "end"]
	return []

func note_pointer_screen(screen: Vector2) -> void:
	var sm = host
	sm._pointer_screen = screen
	sm._ensure_label_layout()._sync_coincident_glyphs()

func hover(pos2: Vector2) -> void:
	var sm = host
	if sm.camera != null and sm.is_inside_tree():
		sm._pointer_screen = sm.camera.unproject_position(sm.to_global(sm.to_model(pos2)))
	if sm.tool == SketchMode.Tool.TRIM:
		sm._trim_hover_id = _nearest_trim_entity_at(pos2)
		sm._hover = pos2
		sm._ensure_snap_infer()._hide_infer_hint()
		sm._ensure_draw()._update_preview()
		sm._ensure_label_layout()._sync_coincident_glyphs()
		return
	sm._hover = sm.snap_point(pos2)
	_set_hovered_dimension(pos2)
	var tip = effective_hover()
	if sm._infer_label != null:
		var hint = sm._ensure_snap_infer()._infer_hint_text(tip)
		sm._infer_label.visible = hint != ""
		if hint != "":
			sm._infer_label.text = hint
			sm._infer_label.position = sm._to3(tip + Vector2(2.0, 2.0))
	sm._ensure_draw()._update_preview()
	sm._ensure_label_layout()._sync_coincident_glyphs()
	if sm.has_single_dof_preview():
		sm.preview_distance_changed.emit(sm.preview_distance())
	if sm.tool == SketchMode.Tool.POLYGON and sm.tool_variant == "across_flats" and sm._tool_points.size() == 1:
		var af = sm._tool_points[0].distance_to(effective_hover())
		if af >= 0.05:
			sm.status.emit("Polygon AF %.4f — flats horizontal — click to place (or type the size)" % af)

func dimension_label_hit_rect(hit: int) -> Rect2:
	var sm = host
	if hit < 0 or hit >= sm.dimensions.size():
		return Rect2()
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null:
		return Rect2()
	var dim: Dictionary = sm.dimensions[hit]
	var lp: Variant = dim.get("label_pos", null)
	if lp == null:
		lp = sm._ensure_label_layout()._dimension_label_pos2(dim)
	if lp == null:
		return Rect2()
	var sp: Vector2 = cam.unproject_position(sm._ensure_label_layout()._dimension_label_world(lp as Vector2))
	return sm._ensure_label_layout()._dimension_label_rect(dim, sp, sm._ensure_label_layout()._label_px_scale(cam))

func hovered_dimension_index() -> int:
	var sm = host
	return sm._hovered_dim_index

func _set_hovered_dimension(pos2: Vector2) -> void:
	var sm = host
	var hit = dimension_hit(pos2, true)
	if hit != sm._hovered_dim_index:
		sm._hovered_dim_index = hit
		sm._ensure_label_layout()._apply_dimension_hover_style()

func _pointer_on_glyph(cid: String) -> bool:
	var sm = host
	if cid == "" or sm._pointer_screen == Vector2.INF or not sm.is_inside_tree():
		return false
	var cam = sm.get_viewport().get_camera_3d()
	if cam == null:
		return false
	var k = sm._ensure_label_layout()._label_px_scale(cam)
	for a in sm._glyph_anchors:
		if str(a.get("cid", "")) != cid:
			continue
		var rect = sm._ensure_label_layout()._glyph_screen_rect(a["pos"], str(a.get("type", "")), cam, k)
		if rect.has_point(sm._pointer_screen):
			return true
	return false

func _point_on_selected_vertex(p: Vector2) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	for id in sm.selected:
		var info: Dictionary = sm.sketch.entity_info(str(id))
		if info.is_empty():
			continue
		var pts: Array[Vector2] = []
		match str(info.get("type", "")):
			"line":
				pts = [info["start"], info["end"]]
			"point":
				pts = [info["position"]]
			"circle":
				if info.has("center"):
					pts = [info["center"]]
			"arc":
				if info.has("start"):
					pts.append(info["start"])
				if info.has("end"):
					pts.append(info["end"])
		for v in pts:
			if p.distance_to(v) <= 0.05:
				return true
	return false

func _endpoint_nearer_than_glyph(pos2: Vector2, glyph_id: String) -> bool:
	var sm = host
	var id = _nearest_entity_at(pos2)
	if id == "":
		return false
	var role = _endpoint_role_at(id, pos2)
	if role != "start" and role != "end":
		return false
	var info: Dictionary = sm.sketch.entity_info(id)
	var ep: Vector2 = info["end"] if role == "end" else info["start"]
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null:
		return true
	var click_s = cam.unproject_position(sm.to_global(sm.to_model(pos2)))
	var ep_s = cam.unproject_position(sm.to_global(sm.to_model(ep)))
	var glyph_s = click_s
	for a in sm._glyph_anchors:
		if str(a.get("cid", "")) != glyph_id:
			continue
		glyph_s = cam.unproject_position(sm.to_global(sm.to_model(a["pos"])))
		break
	return click_s.distance_to(ep_s) < click_s.distance_to(glyph_s)

func constraint_hit(pos2: Vector2) -> String:
	var sm = host
	if sm.sketch == null:
		return ""
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam != null:
		var screen = cam.unproject_position(sm.to_global(sm.to_model(pos2)))
		var best = ""
		var best_d = INF
		var k = sm._ensure_label_layout()._label_px_scale(cam)
		for a in sm._glyph_anchors:
			var type = str(a.get("type", ""))
			var rect = sm._ensure_label_layout()._glyph_screen_rect(a["pos"], type, cam, k)
			if not rect.has_point(screen):
				continue
			var d = screen.distance_to(rect.get_center())
			if d < best_d:
				best_d = d
				best = str(a.get("cid", ""))
		return best
	var best2 = ""
	var best_mm = SketchMode.GLYPH_PICK_RADIUS
	for a in sm._glyph_anchors:
		var d2: float = pos2.distance_to(a["pos"])
		if d2 < best_mm:
			best_mm = d2
			best2 = str(a.get("cid", ""))
	return best2

func _dimension_claims_click(pos2: Vector2, hit: int) -> bool:
	var sm = host
	if hit < 0:
		return false
	if sm.tool == SketchMode.Tool.SMART_DIM and not sm._ensure_smart_dim()._center_ref_near(pos2).is_empty():
		return false
	if sm._ensure_label_layout()._radius_label_on_own_rim(hit, pos2):
		return false
	if _dimension_text_contains(pos2, hit) or _dimension_anchor_contains(pos2, hit):
		return true
	if (sm.tool == SketchMode.Tool.SELECT or sm.tool == SketchMode.Tool.SMART_DIM) and _dimension_pad_contains(pos2, hit):
		return true
	if (sm.tool == SketchMode.Tool.SELECT or sm.tool == SketchMode.Tool.SMART_DIM) and entity_at(pos2) != "":
		return false
	if sm.tool == SketchMode.Tool.TRIM or sm.tool == SketchMode.Tool.EXTEND:
		return false
	return true

const DIM_ANCHOR_SLOP_PX = 4.0

func _dimension_anchor_contains(pos2: Vector2, hit: int) -> bool:
	var sm = host
	if hit < 0 or hit >= sm.dimensions.size():
		return false
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null:
		var dim0: Dictionary = sm.dimensions[hit]
		var lp0: Variant = dim0.get("label_pos", null)
		if lp0 == null:
			lp0 = sm._ensure_label_layout()._dimension_label_pos2(dim0)
		return lp0 is Vector2 and pos2.distance_to(lp0) <= 0.5
	var dim: Dictionary = sm.dimensions[hit]
	var lp: Variant = dim.get("label_pos", null)
	if lp == null:
		lp = sm._ensure_label_layout()._dimension_label_pos2(dim)
	if not (lp is Vector2):
		return false
	var sp: Vector2 = cam.unproject_position(sm._ensure_label_layout()._dimension_label_world(lp as Vector2))
	var screen = cam.unproject_position(sm.to_global(sm.to_model(pos2)))
	return screen.distance_to(sp) <= DIM_ANCHOR_SLOP_PX

func _dimension_pad_contains(pos2: Vector2, hit: int) -> bool:
	var sm = host
	if hit < 0 or hit >= sm.dimensions.size():
		return false
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null:
		return true
	var dim: Dictionary = sm.dimensions[hit]
	var lp: Variant = dim.get("label_pos", null)
	if lp == null:
		lp = sm._ensure_label_layout()._dimension_label_pos2(dim)
	if lp == null:
		return false
	var sp: Vector2 = cam.unproject_position(sm._ensure_label_layout()._dimension_label_world(lp as Vector2))
	var rect = sm._ensure_label_layout()._dimension_label_rect(dim, sp, sm._ensure_label_layout()._label_px_scale(cam))
	var screen = cam.unproject_position(sm.to_global(sm.to_model(pos2)))
	return SketchGeom.point_rect_distance(screen, rect) <= sm._ensure_label_layout()._dimension_pad_px(hit)

func _dimension_text_contains(pos2: Vector2, hit: int) -> bool:
	var sm = host
	if hit < 0 or hit >= sm.dimensions.size():
		return false
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null:
		return true
	var dim: Dictionary = sm.dimensions[hit]
	var lp: Variant = dim.get("label_pos", null)
	if lp == null:
		lp = sm._ensure_label_layout()._dimension_label_pos2(dim)
	if lp == null:
		return false
	var sp: Vector2 = cam.unproject_position(sm._ensure_label_layout()._dimension_label_world(lp as Vector2))
	var rect = sm._ensure_label_layout()._dimension_label_rect(dim, sp, sm._ensure_label_layout()._label_px_scale(cam))
	var screen = cam.unproject_position(sm.to_global(sm.to_model(pos2)))
	return rect.has_point(screen)

func dimension_hit(pos2: Vector2, rect_only: bool = false) -> int:
	var sm = host
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	var screen = Vector2(INF, INF)
	var k = 0.0
	if cam != null:
		screen = cam.unproject_position(sm.to_global(sm.to_model(pos2)))
		k = sm._ensure_label_layout()._label_px_scale(cam)
	var rect_hit = -1
	var rect_gap = INF
	var rect_centre_d = INF
	var anchor_hit = -1
	var best_px = 22.0
	var mm_hit = -1
	var best_mm = 6.0
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		var lp: Variant = dim.get("label_pos", null)
		if lp == null:
			lp = sm._ensure_label_layout()._dimension_label_pos2(dim)
		if lp == null:
			continue
		var p: Vector2 = lp
		if cam != null:
			var sp = cam.unproject_position(sm._ensure_label_layout()._dimension_label_world(p))
			var rect = sm._ensure_label_layout()._dimension_label_rect(dim, sp, k)
			var gap = SketchGeom.point_rect_distance(screen, rect)
			var centre_d = screen.distance_to(rect.get_center())
			var pad = sm._ensure_label_layout()._dimension_pad_px(i)
			if gap <= pad and (gap < rect_gap - 0.01
					or (absf(gap - rect_gap) <= 0.01 and centre_d < rect_centre_d)):
				rect_hit = i
				rect_gap = gap
				rect_centre_d = centre_d
			if not rect_only:
				var dpx = screen.distance_to(sp)
				if dpx < best_px:
					best_px = dpx
					anchor_hit = i
		if not rect_only:
			var dmm = pos2.distance_to(p)
			if dmm < best_mm:
				best_mm = dmm
				mm_hit = i
	if rect_hit >= 0:
		return rect_hit
	if rect_only:
		return -1
	if anchor_hit >= 0:
		return anchor_hit
	return mm_hit

func _chrome_wants_face_pick() -> bool:
	var vi = host
	return vi.sketch_chrome != null \
			and vi.sketch_chrome.has_method("wants_face_pick") \
			and bool(vi.sketch_chrome.wants_face_pick())

func _chrome_face_pick_explicit() -> bool:
	var vi = host
	return vi.sketch_chrome != null \
			and vi.sketch_chrome.has_method("face_pick_explicit") \
			and bool(vi.sketch_chrome.face_pick_explicit())

func _sketch_draw_tool_beats_face_pick() -> bool:
	var vi = host
	if _chrome_face_pick_explicit():
		return false
	if vi.sketch_mode == null or not vi.sketch_mode.active:
		return false
	return vi.sketch_mode.tool != SketchMode.Tool.SELECT \
			and vi.sketch_mode.tool != SketchMode.Tool.NONE

func _solid_hit_t(ray: Array, hit: Dictionary) -> float:
	if hit.is_empty() or not (hit.get("point") is Vector3):
		return INF
	var d: Vector3 = (ray[1] as Vector3).normalized()
	return ((hit["point"] as Vector3) - (ray[0] as Vector3)).dot(d)

func _pick_measure_target(screen_pos: Vector2, skip: Dictionary) -> Dictionary:
	var vi = host
	if vi.view == null:
		return {}
	var ray = vi._model_ray(screen_pos)
	var o: Vector3 = ray[0]
	var d: Vector3 = ray[1]
	if d.length_squared() < 1e-12:
		return {}
	d = d.normalized()
	for _i in range(32):
		var hit: Dictionary = vi.view.doc.pick(o, d)
		if hit.is_empty():
			return {}
		var body = str(hit.get("body", ""))
		if body != "" and not skip.has(body) and not vi.view.hidden_bodies.has(body):
			return hit
		var pt: Vector3 = hit.get("point", o)
		o = pt + d * 0.05
	return {}

func _sketch_tools_control() -> Control:
	var vi = host
	if vi._cached_sketch_tools != null and is_instance_valid(vi._cached_sketch_tools):
		return vi._cached_sketch_tools
	var n = vi.get_parent()
	if n != null:
		vi._cached_sketch_tools = n.find_child("SketchTools", true, false) as Control
	return vi._cached_sketch_tools

func _over_sketch_rail(global_mouse: Vector2) -> bool:
	var rail = _sketch_tools_control()
	if rail == null or not rail.visible or not rail.is_visible_in_tree():
		return false
	return rail.get_global_rect().has_point(global_mouse)

func _sketch_rail_button_at(pos: Vector2) -> Button:
	var rail = _sketch_tools_control()
	if rail == null or not rail.visible or not rail.is_visible_in_tree():
		return null
	if not rail.get_global_rect().grow(1.0).has_point(pos):
		return null
	return _front_rail_button(rail, pos)

func _front_rail_button(node: Node, pos: Vector2) -> Button:
	if node == null or not is_instance_valid(node):
		return null
	var kids = node.get_children()
	for i in range(kids.size() - 1, -1, -1):
		var hit = _front_rail_button(kids[i], pos)
		if hit != null:
			return hit
	var btn = node as Button
	if btn == null or not btn.visible or not btn.is_visible_in_tree():
		return null
	if btn.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return null
	var r = btn.get_global_rect()
	if r.get_area() < 4.0 or not r.has_point(pos):
		return null
	return btn

func _activate_sketch_rail_button(btn: Button) -> void:
	var vi = host
	if vi.sketch_chrome != null:
		if vi.sketch_chrome.has_method("release_dim_focus"):
			vi.sketch_chrome.release_dim_focus()
		if vi.sketch_chrome.has_method("release_distance_focus"):
			vi.sketch_chrome.release_distance_focus()
	var vp = vi.get_viewport()
	if vp != null:
		var focus: Control = vp.gui_get_focus_owner()
		if focus is LineEdit and vi._line_is_tracked_numeric(focus as LineEdit):
			SxUi.release_line_now(focus as LineEdit)
	if btn == null or vi.sketch_mode == null:
		return
	if str(btn.name) == "JawTool":
		vi.sketch_mode.start_jaw_tool()
		return
	if btn.has_meta("sx_tool"):
		vi.sketch_mode.set_tool(int(btn.get_meta("sx_tool")) as SketchMode.Tool)

func _viewport_owns_pointer(event_pos: Vector2 = Vector2.INF) -> bool:
	var vi = host
	if event_pos != Vector2.INF and _over_chrome(event_pos):
		return false
	var vp = vi.get_viewport()
	if vp == null:
		return true
	var h: Control = vp.gui_get_hovered_control()
	if h == null:
		return true
	if vi._dim_edit_owns_keys():
		var n: Node = h
		while n != null:
			if n == vi._dim_edit_popup or n == vi._dim_edit_line:
				return false
			n = n.get_parent()
	if h == vi:
		return true
	if vi.is_ancestor_of(h):
		if event_pos == Vector2.INF:
			return true
		return not _over_chrome(event_pos)
	if event_pos != Vector2.INF:
		if _pointer_hits_control(h, event_pos):
			return false
		return true
	return false

func _handle_model_pointer(event: InputEvent) -> bool:
	var vi = host
	if event is InputEventMouseButton:
		var mb = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				vi._rmb_pressed = true
				vi._rmb_press_pos = mb.position
				vi._rmb_orbiting = false
				vi._last_drag_pos = mb.position
				vi._rmb_start_pose = vi.camera.capture_pose() if vi.camera != null else {}
				vi.set_meta("sx_rmb_radial", true)
			else:
				var travel: float = mb.position.distance_to(vi._rmb_press_pos)
				# Bare RMB is context (<56 px) or orbit (≥56). Flick only when
				# S is held or the S-key pie is already open — otherwise short
				# camera nudges in the 28–56 band fired Shell / Frame.
				var pie_open: bool = vi.marking_menu != null and vi.marking_menu.visible
				var s_chord: bool = Input.is_key_pressed(KEY_S)
				var radial_ok: bool = bool(vi.get_meta("sx_rmb_radial", false)) \
						and not vi._rmb_orbiting \
						and travel >= 28.0 \
						and travel < 56.0 \
						and (s_chord or pie_open)
				if radial_ok:
					var q: InputQueue = vi._ensure_input_queue()
					if q != null and q.has_action("radial.flick"):
						q._call_action("radial.flick", {
							"event": event,
							"from": vi._rmb_press_pos,
							"to": mb.position,
							"args": {"from": vi._rmb_press_pos, "to": mb.position},
						})
					else:
						vi._ensure_command_bus().run("radial.flick", {
							"from": vi._rmb_press_pos, "to": mb.position})
				elif vi._rmb_pressed and not vi._rmb_orbiting:
					vi._open_context_menu(vi._rmb_press_pos)
				vi._rmb_pressed = false
				vi._rmb_orbiting = false
				vi.set_meta("sx_rmb_radial", false)
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				vi._note_click("model-click", mb.position)
				vi._box_drag = mb.ctrl_pressed
				vi._additive_click = mb.shift_pressed or mb.ctrl_pressed
				vi._on_press(mb.position)
			else:
				if vi._ignore_select_release and vi._drag_mode == ViewportInteraction.DragMode.NONE:
					vi._ignore_select_release = false
					vi._pressed = false
					return true
				vi._ignore_select_release = false
				vi._on_release(mb.position)
			return true
	elif event is InputEventMouseMotion:
		var mm = event as InputEventMouseMotion
		if vi._rmb_pressed:
			var dist: float = mm.position.distance_to(vi._rmb_press_pos)
			if dist >= 56.0:
				vi.set_meta("sx_rmb_radial", false)
			if not vi._rmb_orbiting and dist >= 56.0:
				vi._rmb_orbiting = true
				vi._last_drag_pos = vi._rmb_press_pos
				vi.status.emit("Orbit (right-drag) — release without drag for context menu")
			if vi._rmb_orbiting and vi.camera != null:
				vi._last_drag_pos = mm.position
				var pan = Input.is_key_pressed(KEY_SHIFT)
				if vi.camera.has_method("drag_from_start"):
					vi.camera.drag_from_start(vi._rmb_start_pose, vi._rmb_press_pos, mm.position, pan)
				elif pan:
					vi.camera._pan_by(mm.relative.x, mm.relative.y)
				else:
					vi.camera._orbit_by(mm.relative.x, mm.relative.y)
			return true
		if vi._pressed:
			var no_lmb = (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0
			if no_lmb and (vi._pending_body_move or vi._pending_instance_move \
					or vi._drag_mode == ViewportInteraction.DragMode.MOVE_BODY \
					or vi._drag_mode == ViewportInteraction.DragMode.MOVE_INSTANCE):
				vi._on_release(vi._press_pos)
				return true
			vi._on_drag(mm.position)
			return true
		_update_hover(mm.position)
		return false
	return false

func _over_chrome(global_mouse: Vector2) -> bool:
	return _over_chrome_who(global_mouse) != ""

func _camera_may_scroll(event: InputEvent) -> bool:
	if OrbitCamera.pointer_over_scrollable_ui():
		return false
	if event is InputEventMouse and _pointer_off_model((event as InputEventMouse).position):
		return false
	return true

func _pointer_off_model(pos: Vector2) -> bool:
	var vi = host
	if _over_chrome(pos) or _point_on_dock_panel(pos):
		return true
	var parent = vi.get_parent()
	if parent == null:
		return false
	var layout: Variant = vi._panel_layout()
	if layout == null:
		return false
	for panel_name in ["TopChrome", "StatusBar", "FileMenu"]:
		if panel_name == "StatusBar" and _sketch_places_point():
			continue
		if layout.live_named_covers(parent, pos, panel_name):
			return true
	return false

func _control_block_name(node: Node) -> String:
	if node == null:
		return "rect"
	var n = str(node.name)
	return n if n != "" else "rect"

func _over_chrome_who(global_mouse: Vector2) -> String:
	var vi = host
	_sync_view_cube_place_through()
	if vi._dim_edit_owns_keys():
		if vi._dim_edit_line != null:
			var lr: Rect2 = vi._dim_edit_line.get_global_rect()
			if lr.has_point(global_mouse):
				return _control_block_name(vi._dim_edit_line)
		if vi._dim_edit_popup != null:
			var wr = Rect2(Vector2(vi._dim_edit_popup.position), Vector2(vi._dim_edit_popup.size))
			if wr.has_point(global_mouse):
				return _control_block_name(vi._dim_edit_popup)
	var max_area = vi._chrome_area_cap()
	var move_delta: Control = vi.transform_hud.move_delta_panel() if vi.transform_hud != null else null
	var view_hud = vi._named_chrome_control("ViewHud")
	var shell_panel: Control = vi._shell_chrome.panel() if vi._shell_chrome != null else null
	for ctrl in [vi._place_snap_panel, vi.transform_hud, move_delta, vi._selection_strip, vi._finish_click_shield, view_hud, shell_panel]:
		if ctrl == null or not ctrl.visible:
			continue
		if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r: Rect2 = ctrl.get_global_rect()
		if r.get_area() < 4.0 or r.get_area() > max_area:
			continue
		if r.has_point(global_mouse):
			return _control_block_name(ctrl)
	if vi._selection_strip != null and vi._selection_strip.visible and vi._selection_strip.is_visible_in_tree():
		var strip_who = _tree_blocking_name(vi._selection_strip, global_mouse, max_area)
		if strip_who != "":
			return strip_who
	if _over_sketch_rail(global_mouse):
		var rail = _sketch_tools_control()
		return _control_block_name(rail) if rail != null else "SketchTools"
	if vi.sketch_chrome != null and vi.sketch_chrome.is_visible_in_tree():
		var chrome_who = _tree_blocking_name(vi.sketch_chrome, global_mouse, max_area)
		if chrome_who != "":
			return chrome_who
	if view_hud != null and view_hud.is_visible_in_tree():
		var hud_who = _tree_blocking_name(view_hud, global_mouse, max_area)
		if hud_who != "":
			return hud_who
	if not _sketch_places_point():
		var bar_who = _status_bar_who(global_mouse)
		if bar_who != "":
			return bar_who
	return ""

func _status_bar_who(global_mouse: Vector2) -> String:
	var vi = host
	var layout: Variant = vi._panel_layout()
	if layout != null:
		for n in layout.covers_point(global_mouse):
			if str(n) == "StatusBar":
				return "StatusBar"
	var parent = vi.get_parent()
	if parent == null:
		return ""
	var bar = parent.find_child("StatusBar", true, false) as Control
	if bar == null or not bar.visible or not bar.is_visible_in_tree():
		return ""
	var r: Rect2 = bar.get_global_rect()
	if r.get_area() < 4.0:
		var vp = vi.get_viewport()
		if vp == null:
			return ""
		var vs = vp.get_visible_rect()
		r = Rect2(Vector2(vs.position.x, vs.position.y + vs.size.y - 30.0), Vector2(vs.size.x, 30.0))
	if r.has_point(global_mouse):
		return "StatusBar"
	return ""

func _pointer_hits_control(ctrl: Control, pos: Vector2) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	if _hud_places_through(ctrl):
		return false
	if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE and not (ctrl is BaseButton):
		return false
	var global_r = ctrl.get_global_rect()
	if _hit_rect_sane(global_r) and global_r.has_point(pos):
		return true
	var xf = ctrl.get_global_transform_with_canvas()
	var canvas_r = Rect2(xf.origin, xf.get_scale() * ctrl.size)
	if not _canvas_rect_trusted(global_r, canvas_r):
		return false
	return canvas_r.has_point(pos)

func _hit_rect_sane(r: Rect2) -> bool:
	var vi = host
	var area = absf(r.get_area())
	return area >= 4.0 and area <= vi._chrome_area_cap()

func _canvas_rect_trusted(global_r: Rect2, canvas_r: Rect2) -> bool:
	if not _hit_rect_sane(canvas_r):
		return false
	var g_area = absf(global_r.get_area())
	var c_area = absf(canvas_r.get_area())
	if g_area >= 4.0 and c_area > g_area * 2.5:
		return false
	if g_area >= 4.0 and not global_r.grow(8.0).intersects(canvas_r):
		return false
	return true

func _control_blocks_at(ctrl: Control, pos: Vector2, max_area: float) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return false
	if ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE and not (ctrl is BaseButton):
		return false
	if _hud_places_through(ctrl):
		return false
	var r = ctrl.get_global_rect()
	var area = r.get_area()
	if area < 4.0 or area > max_area:
		return false
	return r.has_point(pos)

func _sketch_places_point() -> bool:
	var vi = host
	return vi.sketch_mode != null and vi.sketch_mode.places_on_model()

func _sync_view_cube_place_through() -> void:
	var vi = host
	var hud = vi._named_chrome_control("ViewHud") as ViewHud
	if hud == null:
		return
	hud.set_place_through(_sketch_places_point())

func _hud_places_through(ctrl: Control) -> bool:
	var vi = host
	if ctrl == null or not _sketch_places_point():
		return false
	if ctrl is ViewWidget:
		return true
	var hud = vi._named_chrome_control("ViewHud") as ViewHud
	if hud == null:
		return false
	return ctrl == hud._display_btn or ctrl == hud._section_btn \
			or ctrl == hud._zebra_btn or ctrl == hud._explode_btn \
			or ctrl == hud._fit_btn

func _try_view_cube_click(pos: Vector2) -> bool:
	var vi = host
	if vi.sketch_mode != null and vi.sketch_mode.active:
		return false
	var hud = vi._named_chrome_control("ViewHud") as ViewHud
	if hud == null or hud.view_cube == null or not hud.view_cube.visible:
		return false
	var cube: ViewWidget = hud.view_cube
	if not cube.get_global_rect().has_point(pos):
		return false
	var xf = cube.get_global_transform_with_canvas()
	var local: Vector2 = xf.affine_inverse() * pos
	var zone = cube.zone_at(local)
	if zone == "":
		return false
	cube.click_zone(zone)
	return true

func _tree_blocking_name(node: Node, pos: Vector2, max_area: float) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	var ctrl = node as Control
	if ctrl != null:
		if not ctrl.is_visible_in_tree():
			return ""
		if _control_blocks_at(ctrl, pos, max_area):
			return _control_block_name(ctrl)
	for child in node.get_children():
		var hit = _tree_blocking_name(child, pos, max_area)
		if hit != "":
			return hit
	return ""

func _press_blocker_name(pos: Vector2) -> String:
	var vi = host
	var parent = vi.get_parent()
	if parent == null:
		return ""
	var max_area = vi._chrome_area_cap()
	for root_name in ["Palette", "SketchTools"]:
		var root = parent.find_child(root_name, true, false)
		if root == null:
			continue
		var hit = _front_blocker_name(root, pos, max_area)
		if hit != "":
			return hit
	if vi.sketch_chrome != null and is_instance_valid(vi.sketch_chrome):
		return _front_blocker_name(vi.sketch_chrome, pos, max_area)
	return ""

func _front_blocker_name(node: Node, pos: Vector2, max_area: float) -> String:
	var vi = host
	if node == null or not is_instance_valid(node):
		return ""
	var kids = node.get_children()
	for i in range(kids.size() - 1, -1, -1):
		var hit = _front_blocker_name(kids[i], pos, max_area)
		if hit != "":
			return hit
	if node == vi:
		return ""
	var ctrl = node as Control
	if ctrl == null or not _control_blocks_at(ctrl, pos, max_area):
		return ""
	return _control_block_name(ctrl)

func _point_on_dock_panel(pos: Vector2) -> bool:
	return _dock_panel_at(pos) != null

func _dock_panel_at(pos: Vector2) -> Control:
	var vi = host
	var parent = vi.get_parent()
	if parent == null:
		return null
	var layout: Variant = vi._panel_layout()
	if layout == null:
		return null
	for panel_name in ["Timeline", "OpsPanel"]:
		if layout.live_named_covers(parent, pos, panel_name):
			return layout.named_chrome_control(parent, panel_name)
	return null

func _pointer_viewport_pos(event: InputEventMouse) -> Vector2:
	var gp = event.global_position
	if gp == Vector2.ZERO and event.position != Vector2.ZERO:
		return event.position
	return gp

func _update_hover(screen_pos: Vector2) -> void:
	var vi = host
	if vi.view == null or vi._place_kind != "" or (vi._drag_mode != ViewportInteraction.DragMode.NONE):
		return
	var off_model = _pointer_off_model(screen_pos) or OrbitCamera.pointer_over_scrollable_ui()
	if vi.sketch_mode != null and vi.sketch_mode.active:
		if off_model:
			vi.view.clear_hover()
		return
	if off_model:
		vi.view.clear_hover()
		vi.hover_hint.emit("")
		vi._last_hover_key = ""
		vi.mouse_default_cursor_shape = Control.CURSOR_ARROW
		vi._measure_hover_miss()
		vi._update_connector_hover("")
		return
	var ray = vi._model_ray(screen_pos)
	var hit: Dictionary = vi.view.pick_info(ray[0], ray[1])
	if vi.view.selected_body != "" and vi.view.selection_size() >= 1:
		vi._update_transport_measure(screen_pos)
		if hit.is_empty():
			vi.view.clear_hover()
			vi.hover_hint.emit("")
			vi._last_hover_key = ""
			vi.mouse_default_cursor_shape = Control.CURSOR_ARROW
			return
		vi.view.set_hover(str(hit.get("body", "")), str(hit.get("face", "")), str(hit.get("edge", "")))
		vi.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if vi._last_hover_key != "":
			vi.hover_hint.emit("")
			vi._last_hover_key = ""
		return
	if hit.is_empty():
		vi.view.clear_hover()
		vi._measure_hover_miss()
		vi._update_connector_hover("")
		vi.hover_hint.emit("")
		vi._last_hover_key = ""
		vi.mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	var body = str(hit.get("body", ""))
	var face = str(hit.get("face", ""))
	var edge = str(hit.get("edge", ""))
	var hit_pt: Vector3 = hit.get("point", Vector3.ZERO)
	vi.view.set_hover(body, face, edge)
	vi._update_measure_hover(body, hit_pt)
	vi._update_connector_hover(face)
	var key = "%s|%s|%s|%.3f,%.3f,%.3f" % [body, face, edge, hit_pt.x, hit_pt.y, hit_pt.z]
	if key == vi._last_hover_key:
		return
	vi._last_hover_key = key
	vi.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if vi.measure_overlay != null and vi.measure_overlay.has_anchor() and not vi.measure_overlay.following:
		vi.hover_hint.emit("Measure — Δ to perpendicular on near body · approach snap to move X · Esc clears")
	elif edge != "":
		vi.hover_hint.emit("Edge — click to select · Ctrl/Shift+click adds")
	elif face != "":
		vi.hover_hint.emit("Face — click selects body first, click again for face · then Pull arrow")
	else:
		vi.hover_hint.emit("Body — click to select · drag empty space / Alt / two-finger to orbit")

func refresh_sketch_intersections() -> void:
	var vi = host
	if vi.sketch_mode == null or not vi.sketch_mode.active or vi.view == null:
		return
	var pts: Array[Vector2] = []
	var origin = vi.sketch_mode.plane_origin
	var n = vi.sketch_mode.plane_normal()
	var px = vi.sketch_mode.plane_x
	var py = vi.sketch_mode.plane_y
	if vi.view.doc.has_method("pierce_uvs"):
		var uv: PackedVector2Array = vi.view.doc.pierce_uvs(origin, px, py)
		for i in range(uv.size()):
			pts.append(uv[i])
		vi.sketch_mode.intersection_points = pts
		return
	const TOL = 0.15
	for body_id in vi.view.doc.body_ids():
		var edges: Dictionary = vi.view.doc.get_edge_lines(body_id)
		for edge_id in edges:
			var poly: PackedVector3Array = edges[edge_id]
			if poly.size() < 2:
				continue
			var closed = poly[0].distance_to(poly[poly.size() - 1]) <= 0.2
			for i in range(poly.size() - 1):
				var a: Vector3 = poly[i]
				var b: Vector3 = poly[i + 1]
				var da = (a - origin).dot(n)
				var db = (b - origin).dot(n)
				if da * db < 0.0 and absf(da - db) > 1e-9:
					var t = da / (da - db)
					var hit: Vector3 = a.lerp(b, t)
					var lh = hit - origin
					pts.append(Vector2(lh.dot(px), lh.dot(py)))
			if closed:
				continue
			for end_i in [0, poly.size() - 1]:
				var v: Vector3 = poly[end_i]
				var dv = (v - origin).dot(n)
				if absf(dv) > TOL:
					continue
				var lv = v - origin
				pts.append(Vector2(lv.dot(px), lv.dot(py)))
	vi.sketch_mode.intersection_points = pts

func _dimension_blocks_curve(p2: Vector2) -> bool:
	var vi = host
	if vi.sketch_mode == null:
		return false
	var hit = vi.sketch_mode.dimension_hit(p2)
	if hit < 0:
		return false
	if vi.sketch_mode.has_method("_ensure_click_targets"):
		return bool(vi.sketch_mode._ensure_click_targets()._dimension_claims_click(p2, hit))
	return true

func _click_hits_pad() -> bool:
	var vi = host
	if not vi._additive_click:
		return false
	var armed_pick = vi.ops_panel != null and vi.ops_panel.consumes_viewport_pick()
	if armed_pick or vi.view.sketch_pads == null:
		return false
	if vi.sketch_mode != null and vi.sketch_mode.active:
		return false
	var pad_ray = vi._model_ray(vi._press_pos)
	var pad_hit: Dictionary = vi.view.pick_info(pad_ray[0], pad_ray[1])
	var pad_fid: String = vi.view.sketch_pads.pick_pad_visible(
			pad_ray[0], pad_ray[1], _solid_hit_t(pad_ray, pad_hit), true)
	if pad_fid == "":
		return false
	vi.sketch_pad_clicked.emit(pad_fid, vi._additive_click)
	vi._box_drag = false
	vi._additive_click = false
	vi._press_empty = false
	vi._press_travel = 0.0
	return true

func _pick_resize_handle(screen_pos: Vector2) -> Dictionary:
	var vi = host
	if vi.view.selected_body == "" or not vi.view.is_primitive_body(vi.view.selected_body):
		return {}
	if vi.view.selection_size() != 1:
		return {}
	var bb = vi.view.selection_bbox()
	if bb.is_empty():
		return {}
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var pad = maxf(maxf(bb["size"].x, bb["size"].y), bb["size"].z) * 0.06 + 2.0
	var best = {}
	var best_d = ViewportInteraction.HANDLE_PX
	var face_handles = [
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
		var pick_pt: Vector3 = vi._screen_capped_tip(h["point"], tip_guess)
		var d: float = vi._model_to_screen(pick_pt).distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = h
	if best.is_empty():
		return {}
	best["min"] = mn
	best["max"] = mx
	return best

func _pick_z_move_grip(screen_pos: Vector2) -> Dictionary:
	var vi = host
	var h = vi._z_move_grip_anchor()
	if h.is_empty():
		return {}
	var tip_d: float = vi._model_to_screen(h["point"]).distance_to(screen_pos)
	var mid: Vector3 = (h["base"] as Vector3).lerp(h["point"], 0.55)
	var mid_d: float = vi._model_to_screen(mid).distance_to(screen_pos)
	if minf(tip_d, mid_d) > ViewportInteraction.AXIS_HANDLE_PX:
		return {}
	return h

func _popup_contains_point(node: Node, at: Vector2) -> bool:
	if node == null:
		return false
	if node is PopupMenu or node is PopupPanel:
		var pop = node as Window
		if pop.visible:
			var rect = Rect2(Vector2(pop.position), Vector2(pop.size))
			if rect.has_point(at):
				return true
	for child in node.get_children():
		if _popup_contains_point(child, at):
			return true
	return false

func _press_hits_triball_ring(pt: Vector3) -> bool:
	var vi = host
	if vi.triball == null or not vi.triball.active:
		return false
	var axis: Vector3 = vi.triball.axis.normalized() if vi.triball.axis.length_squared() > 1e-12 else Vector3.UP
	var radial: Vector3 = pt - vi.triball.origin
	var along: float = radial.dot(axis)
	radial = radial - axis * along
	var rlen = radial.length()
	if absf(along) <= 4.0 and absf(rlen - 12.0) <= 4.0:
		return true
	if rlen <= 4.0 and along >= -2.0 and along <= 16.0:
		return true
	return false

func _pick_rotate_grip(screen_pos: Vector2) -> Dictionary:
	var vi = host
	var best = {}
	var best_d = ViewportInteraction.AXIS_HANDLE_PX
	for g in vi._rotate_grips():
		for pt in vi._rotate_tick_points(g):
			var d: float = vi._model_to_screen(pt).distance_to(screen_pos)
			if d < best_d:
				best_d = d
				best = g
	return best

func _pick_push_pull_handle(screen_pos: Vector2) -> Dictionary:
	var vi = host
	var h = vi._face_pull_anchor()
	if h.is_empty():
		return {}
	if vi._model_to_screen(h["point"]).distance_to(screen_pos) > ViewportInteraction.AXIS_HANDLE_PX:
		return {}
	return h

func _pick_under_cursor() -> Dictionary:
	var vi = host
	if vi.view == null:
		return {}
	var screen = vi.get_viewport().get_mouse_position()
	var ray: Array = vi._model_ray(screen)
	if ray.size() < 2:
		return {}
	return vi.view.doc.pick(ray[0], ray[1])

