class_name SketchTrim
extends RefCounted
## Sketch trim / extend / split. Opening-specific helpers live in
## SketchJawTrim and are reached through SketchMode wrappers.

var host: Node
var _trim_trail: MeshInstance3D
var _trim_trail_pts: PackedVector2Array = PackedVector2Array()


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



## Extend the entity nearest to pos2 to the next intersection.
func extend_at(pos2: Vector2) -> bool:
	var sm = host
	if not sm.active or sm.sketch == null:
		return false
	var id = sm._ensure_click_targets()._nearest_entity_at(pos2)
	if id == "":
		sm.status.emit("Extend: click a line")
		return false
	if not sm.sketch.extend_entity(id, pos2.x, pos2.y):
		sm.status.emit("Extend failed — no forward intersection")
		return false
	sm._undo_note("Extend")
	sm.run_solve()
	sm._redraw()
	return true



## Trim the entity nearest to pos2 at its intersections. Returns true on success.
## A construction centreline within 40 mm opens the jaw on the clicked side.
## Kernel trim uses a construction cutter only when solid hits are fewer than two.
func trim_at(pos2: Vector2) -> bool:
	var sm = host
	if not sm.active or sm.sketch == null:
		sm.status.emit("Trim failed")
		return false
	# Snapshot the C before the cut. run_solve used to snapshot afterwards,
	# so a Power Trim that nicked a jaw locked the broken pad in as the hold.
	var held = sm._ensure_tutorial_repairs()._snapshot_c_head()
	if sm._ensure_jaw_trim()._trim_open_jaw(pos2):
		return true
	# Do not skip C-head ids: that made handle overflow at (18, ±10) miss
	# the strip (walk 7 A18) while the interior-arc skip already protects
	# the remaining elliptical pad.
	var id = sm._ensure_click_targets()._nearest_trim_entity_at(pos2)
	if id == "":
		sm.status.emit("Trim failed — nothing under the pointer: click on a line or arc")
		return false
	# trim_entity returns false when nothing crosses, and can return true while
	# leaving the snapshot unchanged. Either way the sketch did not change:
	# do not solve (that nudges nodes) and do not push an undo entry.
	var before = ""
	if sm.sketch.has_method("snapshot"):
		before = sm.sketch.snapshot()
	var trimmed = sm.sketch.trim_entity(id, pos2.x, pos2.y)
	var after = before
	if sm.sketch.has_method("snapshot"):
		after = sm.sketch.snapshot()
	if not trimmed or (before != "" and after == before):
		sm.status.emit("Nothing trimmed — no crossing at that point")
		return false
	sm._undo_note("Trim")
	var pre_lines = sm._ensure_tutorial_repairs()._snapshot_line_geometry()
	sm.run_solve()
	# Hex trim around the ring must not DogLeg the C jaws 240 mm away.
	# Only when the C (ellipse) is present — a wrench jaw has no ellipse,
	# and restoring distant lines there leaves extra glyphs / 22.5 callouts.
	# Skip only the trimmed entity: a click-radius skip also ignored the C
	# jaws when Power Trim ran on the handle overflow next to them.
	if not held.is_empty():
		# Pre-trim C, including a jaw that trim_entity still touched.
		sm._ensure_tutorial_repairs()._restore_c_head_geometry(held)
	elif sm._ensure_jaw_trim()._profile_has_type("elliptical_arc") or sm._ensure_jaw_trim()._profile_has_type("ellipse"):
		sm._ensure_tutorial_repairs()._restore_untrimmed_line_drift(pre_lines, id)
		sm._ensure_jaw_trim()._weld_nearby_curve_joints(0.8)
	if sm._c_head_armed or not sm._c_pad_golden.is_empty() or sm._ensure_tutorial_repairs()._front_c_ring_present():
		sm._ensure_tutorial_repairs()._ensure_c_pad_recipe()
	if sm._c_head_armed or sm._ensure_tutorial_repairs()._front_c_ring_present():
		sm._ensure_tutorial_repairs()._seat_handle_on_c_pad()
	sm._ensure_jaw_trim()._drop_stale_dimensions()
	var alive: Array[String] = []
	for sid in sm.selected:
		if not sm.sketch.entity_info(sid).is_empty():
			alive.append(sid)
	if alive.size() != sm.selected.size():
		sm._ensure_click_targets()._set_selected(alive)
	sm._redraw()
	sm._ensure_contour()._redraw_selected()
	sm.status.emit("Trimmed")
	return true



func _nearest_construction_line(p: Vector2, max_dist: float) -> Dictionary:
	var sm = host
	var best: Dictionary = {}
	var best_d = max_dist
	for id in sm.sketch.entity_ids():
		if not sm.sketch.is_construction(id):
			continue
		if sm._ensure_draw()._is_angle_datum_line(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info["start"]
		var b: Vector2 = info["end"]
		var d = SketchGeom.point_line_distance(p, a, b)
		if d > best_d:
			continue
		if SketchGeom.point_segment_distance(p, a, b) > max_dist + a.distance_to(b):
			continue
		best_d = d
		best = {"id": id, "a": a, "b": b}
	return best



## Model-edge circles on this sketch plane (centre + radius), for jaw trim
## when the Ø45 rim was not redrawn as a sketch circle.
func _model_circles() -> Array:
	var sm = host
	var out: Array = []
	for row in sm._ensure_snap_infer()._kernel_plane_circles():
		var r = float(row.get("radius", 0.0))
		if r < 0.4:
			continue
		out.append({
			"center": sm.plane.to_uv(row["center"] as Vector3),
			"radius": r,
		})
	return out



func _lock_projected_circle(center2: Vector2, radius: float) -> String:
	var sm = host
	if sm.sketch == null or radius <= 1e-6 or not sm.sketch.has_method("project_circle_edge"):
		return ""
	var id: String = sm.sketch.project_circle_edge(sm.to_model(center2), radius, "wp2-anchor")
	if id == "":
		return ""
	sm.sketch.set_construction(id, true)
	return id



func _line_cross_cutter(s: Vector2, e: Vector2, origin_a: Vector2, normal: Vector2) -> Vector2:
	var sm = host
	var ss = (s - origin_a).dot(normal)
	var es = (e - origin_a).dot(normal)
	var denom = ss - es
	if absf(denom) < 1e-12:
		return s
	return s.lerp(e, ss / denom)



func _line_line_intersect(p0: Vector2, d0: Vector2, p1: Vector2, d1: Vector2) -> Vector2:
	var sm = host
	var det = d0.x * d1.y - d0.y * d1.x
	if absf(det) < 1e-12:
		return p0
	var delta = p1 - p0
	var t = (delta.x * d1.y - delta.y * d1.x) / det
	return p0 + d0 * t




func _ray_circle_point(origin: Vector2, direction: Vector2, center: Vector2, radius: float) -> Vector2:
	var sm = host
	var dir = direction
	if dir.length_squared() < 1e-12:
		return origin
	dir = dir.normalized()
	var f = origin - center
	var b = 2.0 * f.dot(dir)
	var c = f.dot(f) - radius * radius
	var disc = b * b - 4.0 * c
	if disc < 0.0:
		return origin
	var sdisc = sqrt(disc)
	var t1 = (-b - sdisc) * 0.5
	var t2 = (-b + sdisc) * 0.5
	var t = t1 if t1 > 1e-6 else t2
	if t2 > 1e-6 and (t <= 1e-6 or t2 < t):
		t = t2
	if t <= 1e-6:
		return origin
	return origin + dir * t


## Power-trim drag: trim every entity the cursor crosses.
func begin_trim_drag(pos2: Vector2) -> void:
	var sm = host
	sm._ensure_snap_infer()._hide_infer_hint()
	_free_trim_trail()
	sm._trim_dragging = true
	sm._trim_jaw_done_in_drag = false
	sm._trim_drag_ids.clear()
	_trim_trail_pts.append(pos2)
	_rebuild_trim_trail()
	trim_at(pos2)
	var id = sm._ensure_click_targets()._nearest_trim_entity_at(pos2)
	if id != "":
		sm._trim_drag_ids.append(id)



func update_trim_drag(pos2: Vector2) -> void:
	var sm = host
	if sm._trim_dragging:
		_trim_trail_pts.append(pos2)
		_rebuild_trim_trail()
	if not sm._trim_dragging or sm._trim_jaw_done_in_drag:
		return
	var id = sm._ensure_click_targets()._nearest_trim_entity_at(pos2)
	if id != "" and id not in sm._trim_drag_ids:
		if trim_at(pos2):
			sm._trim_drag_ids.append(id)
	sm._trim_hover_id = id
	sm._ensure_draw()._update_preview()



func end_trim_drag() -> void:
	var sm = host
	sm._trim_dragging = false
	sm._trim_jaw_done_in_drag = false
	sm._trim_drag_ids.clear()
	sm._trim_hover_id = ""
	_free_trim_trail()
	if sm._preview_material != null:
		sm._preview_material.albedo_color = Color(0.5, 0.8, 1.0, 0.8)
	sm._ensure_draw()._update_preview()



func _rebuild_trim_trail() -> void:
	var sm = host
	var node = _trim_trail_node()
	node.visible = true
	if _trim_trail_pts.size() < 2:
		node.mesh = null
		return
	var im = ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(_trim_trail_pts.size() - 1):
		im.surface_add_vertex(sm._to3(_trim_trail_pts[i]))
		im.surface_add_vertex(sm._to3(_trim_trail_pts[i + 1]))
	im.surface_end()
	node.mesh = im



func _trim_trail_node() -> MeshInstance3D:
	var sm = host
	if _trim_trail != null and is_instance_valid(_trim_trail):
		return _trim_trail
	var node = MeshInstance3D.new()
	node.name = "TrimDragTrail"
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.25, 0.2, 0.35)
	mat.no_depth_test = true
	node.material_override = mat
	sm.add_child(node)
	_trim_trail = node
	return node



func _free_trim_trail() -> void:
	var sm = host
	_trim_trail_pts = PackedVector2Array()
	if _trim_trail != null and is_instance_valid(_trim_trail):
		_trim_trail.visible = false
		_trim_trail.mesh = null
		_trim_trail.queue_free()
		_trim_trail = null



## Split the nearest line at pos2 into two collinear segments.
func split_at(pos2: Vector2) -> bool:
	var sm = host
	if not sm.active or sm.sketch == null:
		return false
	var id = sm._ensure_click_targets()._nearest_entity_at(pos2)
	if id == "":
		sm.status.emit("Split: click a line")
		return false
	var info: Dictionary = sm.sketch.entity_info(id)
	if info.get("type", "") != "line":
		sm.status.emit("Split: only lines supported")
		return false
	var a: Vector2 = info["start"]
	var b: Vector2 = info["end"]
	var ab = b - a
	var t = 0.0 if ab.length_squared() < 1e-12 else clampf((pos2 - a).dot(ab) / ab.length_squared(), 0.05, 0.95)
	var mid: Vector2 = a + ab * t
	sm.sketch.set_entity_geometry(id, {"start": a, "end": mid})
	sm.sketch.add_line(mid.x, mid.y, b.x, b.y)
	sm.run_solve()
	sm._redraw()
	return true
