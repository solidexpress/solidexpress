class_name SketchSnapInfer
extends RefCounted
## Snap magnet and inference hints.

var host: Node
var snap_enabled := true


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



func _hide_infer_hint() -> void:
	var sm = host
	if sm._infer_label != null:
		sm._infer_label.visible = false




func set_snap(on: bool) -> void:
	var sm = host
	snap_enabled = on
	if not on:
		sm._snap_marker = null



func set_infer(on: bool) -> void:
	var sm = host
	sm.infer_enabled = on
	if not on and sm._infer_label != null:
		sm._infer_label.visible = false



## Snap radius grows with the ortho view so a 232 mm part can still hit the
## origin. Never tighter than SNAP_RADIUS.
func _snap_radius() -> float:
	var sm = host
	var span = sm._ensure_view_framing()._view_span_mm()
	return clampf(maxf(SketchMode.SNAP_RADIUS, span * 0.02), SketchMode.SNAP_RADIUS, maxf(SketchMode.SNAP_RADIUS, span * 0.08))



## Snap sketch-plane point to nearby geometry / axis. Priority:
## (a) entity endpoints, (b) line midpoints, circle/arc centers, sketch (0,0)
## and projected circular-edge centres, (c) H/V alignment to the last
## in-progress tool point. When snap_enabled is false, returns p unchanged.
## Ctrl (SOLIDWORKS suppress) skips snap/inference without turning the tools off.
func _suppress_held() -> bool:
	return Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)


func snap_point(p: Vector2) -> Vector2:
	var sm = host
	sm._snap_marker = null
	if not snap_enabled or sm.sketch == null or _suppress_held():
		return p
	var rad = _snap_radius()
	# (a) endpoints
	var best_d = rad
	var best_pt = p
	var found = false
	for id in sm.sketch.entity_ids():
		for ep in _snap_endpoints(id):
			var d = p.distance_to(ep)
			if d <= best_d:
				best_d = d
				best_pt = ep
				found = true
	if found:
		sm._snap_marker = best_pt
		return best_pt
	# (b) midpoints, sketch centres, part origin, projected arc centres
	best_d = rad
	found = false
	var centers: Array[Vector2] = [Vector2.ZERO]
	centers.append_array(_model_circle_centers())
	centers.append_array(_model_pierce_points())
	for id in sm.sketch.entity_ids():
		for mp in _snap_mid_centers(id):
			centers.append(mp)
	for ip in sm.intersection_points:
		centers.append(ip)
	for mp in centers:
		var d2 = p.distance_to(mp)
		# A Ø150 rim click is 75 mm from the origin; a view-scaled snap
		# must not pull it onto the centre (Smart Dim would wait for a
		# second pick instead of emitting diameter).
		if d2 <= best_d and not _snap_blocked_by_curve(p, mp):
			best_d = d2
			best_pt = mp
			found = true
	if found:
		sm._snap_marker = best_pt
		return best_pt
	# Other visible sketches (path start when the ellipse is on Right).
	best_d = rad
	found = false
	if sm.view != null and sm.view.doc != null:
		for op in SketchTempAxes.other_sketch_points(sm.view.doc, sm.editing_fid, sm.plane):
			var d3 = p.distance_to(op)
			if d3 <= best_d:
				best_d = d3
				best_pt = op
				found = true
	if found:
		sm._snap_marker = best_pt
		return best_pt
	# Revolve axis: x = 0 at any Y (not only the origin).
	var axis_pt = SketchTempAxes.snap_y_axis(p, rad)
	if axis_pt != p:
		sm._snap_marker = axis_pt
		return axis_pt
	# Tangent contact before H/V. A horizontal chord already on the circle
	# (the wrench blank) must still take the axis snap — projecting onto the
	# rim first walks that click off y = constant and the blank stops being
	# three contours.
	var tang: Variant = _snap_line_tangent(p)
	if tang != null:
		sm._snap_marker = tang
		return tang
	# (c) axis alignment from last committed tool point. Skip when the
	# previous segment already has a typed angle — inferred H/V/90° must
	# not override 17°.
	if not sm._tool_points.is_empty() and not _last_tool_line_has_driving_angle():
		var last: Vector2 = sm._tool_points[sm._tool_points.size() - 1]
		var out = p
		var snapped_axis = false
		if absf(p.x - last.x) <= rad:
			out.x = last.x
			snapped_axis = true
		if absf(p.y - last.y) <= rad:
			out.y = last.y
			snapped_axis = true
		if snapped_axis:
			sm._snap_marker = out
			return out
	# Near the rim, not a tangent and not on an axis.
	var circ: Variant = _snap_line_on_circle(p)
	if circ != null:
		sm._snap_marker = circ
		return circ
	return p



func _last_tool_line_has_driving_angle() -> bool:
	var sm = host
	if sm.sketch == null or sm._tool_points.is_empty():
		return false
	var last: Vector2 = sm._tool_points[sm._tool_points.size() - 1]
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info["start"]
		var b: Vector2 = info["end"]
		if a.distance_to(last) > SketchMode.INFER_TOL and b.distance_to(last) > SketchMode.INFER_TOL:
			continue
		if sm._ensure_constrain()._entity_has_driving_angle(str(id)):
			return true
	return false



func _line_snap_armed() -> bool:
	var sm = host
	return (sm.tool == SketchMode.Tool.LINE or sm.tool == SketchMode.Tool.CENTERLINE) and sm.sketch != null



## Tangent contact from the anchored end. Empty until the line tool has an
## anchor, and only when the cursor is within the snap radius of a contact.
func _snap_line_tangent(p: Vector2) -> Variant:
	var sm = host
	if not _line_snap_armed() or sm._tool_points.is_empty():
		return null
	var anchor: Vector2 = sm._tool_points[sm._tool_points.size() - 1]
	var best_d = _snap_radius()
	var best: Variant = null
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "circle" and kind != "arc":
			continue
		var c: Vector2 = info["center"]
		var r: float = float(info.get("radius", 0.0))
		for t in _circle_tangent_points(anchor, c, r):
			var d = p.distance_to(t)
			if d <= best_d:
				best_d = d
				best = t
	return best



## Project onto a circumference when the cursor is within the snap radius of
## the rim. Used for the first click (no anchor) and for a free end that is
## not a tangent and not on an axis.
func _snap_line_on_circle(p: Vector2) -> Variant:
	var sm = host
	if not _line_snap_armed():
		return null
	var rad = _snap_radius()
	var best_d = rad
	var best: Variant = null
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "circle" and kind != "arc":
			continue
		var c: Vector2 = info["center"]
		var r: float = float(info.get("radius", 0.0))
		if r < 1e-6:
			continue
		var dist = p.distance_to(c)
		if dist < 1e-9 or absf(dist - r) > rad:
			continue
		var proj = c + (p - c) * (r / dist)
		var d = p.distance_to(proj)
		if d <= best_d:
			best_d = d
			best = proj
	return best



## External tangents from `anchor` to the circle. Empty when the anchor is
## inside or on the circle (no real tangent).
func _circle_tangent_points(anchor: Vector2, c: Vector2, r: float) -> Array[Vector2]:
	var sm = host
	var out: Array[Vector2] = []
	if r < 1e-6:
		return out
	var v = anchor - c
	var dist = v.length()
	if dist <= r + 1e-4:
		return out
	var theta = acos(clampf(r / dist, -1.0, 1.0))
	var u = v / dist
	out.append(c + u.rotated(theta) * r)
	out.append(c + u.rotated(-theta) * r)
	return out



## Circle/arc centres of body edges that lie on this sketch plane (the Ø20
## and Ø45 rims of a face sketch). refresh_sketch_intersections only stores
## edge pierces, so snap reads these directly.
func _model_circle_centers() -> Array[Vector2]:
	var sm = host
	var out: Array[Vector2] = []
	for row in _kernel_plane_circles():
		out.append(sm.plane.to_uv(row["center"] as Vector3))
	return out



func _kernel_plane_circles() -> Array:
	var sm = host
	if sm.view == null or sm.view.doc == null or sm.plane == null:
		return []
	if not sm.view.doc.has_method("circles_on_plane"):
		return []
	return sm.view.doc.circles_on_plane(sm.plane.origin, sm.plane.x, sm.plane.y)


## Vertices and edge pierces of the solid on this sketch plane (F4 refs).
func _model_pierce_points() -> Array[Vector2]:
	var sm = host
	var out: Array[Vector2] = []
	if sm.view == null or sm.view.doc == null or sm.plane == null:
		return out
	if not sm.view.doc.has_method("pierce_uvs"):
		return out
	var uvs: PackedVector2Array = sm.view.doc.pierce_uvs(sm.plane.origin, sm.plane.x, sm.plane.y)
	for uv in uvs:
		out.append(uv)
	return out



func _snap_endpoints(id: String) -> Array[Vector2]:
	var sm = host
	var info: Dictionary = sm.sketch.entity_info(id)
	var out: Array[Vector2] = []
	match info.get("type", ""):
		"line":
			out.append(info["start"])
			out.append(info["end"])
		"arc":
			var c: Vector2 = info["center"]
			var r: float = info["radius"]
			out.append(c + Vector2.from_angle(info["start_angle"]) * r)
			out.append(c + Vector2.from_angle(info["end_angle"]) * r)
		"ellipse":
			if info.has("major_start"):
				out.append(info["major_start"])
			if info.has("major_end"):
				out.append(info["major_end"])
			if info.has("minor_start"):
				out.append(info["minor_start"])
			if info.has("minor_end"):
				out.append(info["minor_end"])
		"elliptical_arc":
			if info.has("start"):
				out.append(info["start"])
			if info.has("end"):
				out.append(info["end"])
		"point":
			out.append(info["position"])
	return out



func _snap_mid_centers(id: String) -> Array[Vector2]:
	var sm = host
	var info: Dictionary = sm.sketch.entity_info(id)
	var out: Array[Vector2] = []
	match info.get("type", ""):
		"line":
			out.append((info["start"] + info["end"]) * 0.5)
		"circle", "arc", "ellipse", "elliptical_arc":
			out.append(info["center"])
	return out


## Ellipse centre landed on another sketch's endpoint: pin it there.
func _coincident_ellipse_to_path(eid: String, centre: Vector2) -> void:
	var sm = host
	if sm.sketch == null or sm.view == null or sm.view.doc == null or eid == "":
		return
	var rad = _snap_radius()
	var best = {}
	var best_d = rad
	for hit in SketchTempAxes.other_sketch_hits(sm.view.doc, sm.editing_fid, sm.plane):
		var d: float = centre.distance_to(hit["uv"])
		if d < best_d:
			best_d = d
			best = hit
	if best.is_empty():
		return
	var uv: Vector2 = best["uv"]
	var pid: String = sm.sketch.add_point(uv.x, uv.y)
	if pid == "":
		return
	sm.sketch.set_construction(pid, true)
	sm.sketch.add_constraint("fix", [{"entity": pid, "role": "self"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": eid, "role": "center"},
		{"entity": pid, "role": "self"}], 0.0)



## True when `p` sits on a circle/arc/ellipse curve closer than `centre`.
func _snap_blocked_by_curve(p: Vector2, centre: Vector2) -> bool:
	var sm = host
	var to_c = p.distance_to(centre)
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "circle" and kind != "arc" and kind != "ellipse" and kind != "elliptical_arc":
			continue
		if sm._ensure_click_targets()._entity_distance(info, p) + 1.0e-6 < to_c:
			return true
	return false




func _infer_line(lid: String, a: Vector2, b: Vector2, pin_tangent: bool = false) -> void:
	var sm = host
	if lid == "":
		return
	if not sm.infer_enabled or _suppress_held():
		SketchOriginAnchor.pin_line_through_origin(sm.sketch, lid)
		return
	# Pin after H/V+solve. Fix-first froze a 0.3 mm off-axis origin line
	# (run_infer_tests) so Horizontal could not flatten it.
	var origin_line = a.length() <= SketchOriginAnchor.ORIGIN_PIN_TOL \
			or b.length() <= SketchOriginAnchor.ORIGIN_PIN_TOL
	var added = false
	var d = b - a
	# A typed/constrained angle owns this line. Inferred H/V (and later
	# perpendicular chips) must not snap it to 90°.
	var keep_angle = sm._ensure_constrain()._entity_has_driving_angle(lid)
	if d.length() > SketchMode.INFER_TOL and not keep_angle:
		if absf(d.y) <= SketchMode.INFER_TOL:
			sm.sketch.add_constraint("horizontal", [{"entity": lid, "role": "self"}], 0.0)
			added = true
		elif absf(d.x) <= SketchMode.INFER_TOL:
			sm.sketch.add_constraint("vertical", [{"entity": lid, "role": "self"}], 0.0)
			added = true
	for role_pos in [["start", a], ["end", b]]:
		var hit = sm._ensure_click_targets()._endpoint_hit(role_pos[1], lid)
		if hit.size() == 2:
			sm.sketch.add_constraint("coincident", [
				{"entity": lid, "role": role_pos[0]},
				{"entity": hit[0], "role": hit[1]}], 0.0)
			added = true
		else:
			var tang_id = _infer_tangent_at(lid, role_pos[1], d)
			if tang_id != "":
				added = true
				if pin_tangent:
					sm._ensure_constrain()._pin_tangent_contact(lid, str(role_pos[0]), tang_id, role_pos[1])
				elif _infer_on_circle(lid, str(role_pos[0]), role_pos[1]):
					added = true
			elif _infer_on_circle(lid, str(role_pos[0]), role_pos[1]):
				added = true
	if added:
		# Snap contacts onto the circles before DogLeg runs — otherwise a
		# horizontal tangent has two solutions (y=+r and y=-r) and the solver
		# can jump to the far side of a typed Ø20.
		sm._ensure_constrain()._weld_on_circle_endpoints(lid)
		var info0: Dictionary = sm.sketch.entity_info(lid)
		sm.run_solve()
		var flipped = false
		var info1: Dictionary = sm.sketch.entity_info(lid)
		if not info0.is_empty() and not info1.is_empty():
			var mid_click = (a + b) * 0.5
			var mid1: Vector2 = ((info1["start"] as Vector2) + (info1["end"] as Vector2)) * 0.5
			if absf(mid_click.y) > 1.0 and mid_click.y * mid1.y < 0.0:
				flipped = true
				sm.sketch.set_entity_geometry(lid, {
					"start": info0["start"],
					"end": info0["end"],
				})
		sm._ensure_constrain()._weld_on_circle_endpoints(lid)
		sm._ensure_constrain()._sync_tangent_pins()
		# Pin a restored horizontal tangent so a later Extrude solve cannot
		# jump it to the far side again. Shaft Lines must not: Fix plus the
		# horizontal is the redundant lock that paints the H badge red, and
		# the pair pin already puts both lines back on their constructed sides.
		if flipped and not pin_tangent and not sm._ensure_constrain()._entity_has_constraint(lid, "fix"):
			sm.sketch.add_constraint("fix", [{"entity": lid, "role": "self"}], 0.0)
	if origin_line:
		SketchOriginAnchor.pin_vertex_at_origin(sm.sketch, lid)
	SketchOriginAnchor.pin_line_through_origin(sm.sketch, lid)



## Endpoint lying on a circle, with the segment perpendicular to the radius,
## is a line–circle tangent (the shaft lines on the Ø20). A secant that merely
## ends on a larger circle is left alone. Returns the circle id, or "".
func _infer_tangent_at(lid: String, p: Vector2, seg: Vector2) -> String:
	var sm = host
	if seg.length() <= SketchMode.INFER_TOL:
		return ""
	var dir = seg.normalized()
	for id in sm.sketch.entity_ids():
		if id == lid:
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "circle" and kind != "arc":
			continue
		var c: Vector2 = info["center"]
		var r: float = float(info.get("radius", 0.0))
		if absf(p.distance_to(c) - r) > SketchMode.INFER_TOL:
			continue
		var radial = p - c
		if radial.length() <= 1e-6:
			continue
		if absf(radial.normalized().dot(dir)) > 0.2:
			continue
		# Typed radius already lives on this circle. Lock centre + radius so
		# the tangent solve may slide contact but must not move the boss.
		sm._ensure_constrain()._lock_sized_circle(id)
		sm.sketch.add_constraint("tangent", [
			{"entity": lid, "role": "self"},
			{"entity": id, "role": "self"}], 0.0)
		return id
	return ""



func _infer_on_circle(lid: String, role: String, p: Vector2) -> bool:
	var sm = host
	for id in sm.sketch.entity_ids():
		if id == lid:
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "circle" and kind != "arc":
			continue
		var c: Vector2 = info["center"]
		var r: float = float(info.get("radius", 0.0))
		if absf(p.distance_to(c) - r) > SketchMode.INFER_TOL:
			continue
		sm._ensure_constrain()._lock_sized_circle(id)
		sm.sketch.add_constraint("distance", [
			{"entity": lid, "role": role},
			{"entity": id, "role": "center"}], r)
		return true
	return false


## Live inference hint while drawing: which constraint the LINE tool would add
## for a segment from the last tool point to `p` ("H", "V", coincident glyph).
func _infer_hint_text(p: Vector2) -> String:
	var sm = host
	if not sm.infer_enabled or sm.tool != SketchMode.Tool.LINE or sm._tool_points.is_empty():
		return ""
	if not sm._ensure_click_targets()._endpoint_hit(p, "").is_empty():
		return SketchMode.GLYPH_SYMBOLS["coincident"]
	var d = p - sm._tool_points[sm._tool_points.size() - 1]
	if d.length() <= SketchMode.INFER_TOL:
		return ""
	if absf(d.y) <= SketchMode.INFER_TOL:
		return "H"
	if absf(d.x) <= SketchMode.INFER_TOL:
		return "V"
	return ""
