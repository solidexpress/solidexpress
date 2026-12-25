class_name SketchOps
extends RefCounted
## Fillet, offset, pattern, mirror, chamfer, convert, spline, block.
## Existing sketch_offset / sketch_convert_edge / sketch_circular_pattern /
## sketch_spline_edit stay and are called from here.

var host: Node
var _picture_node: MeshInstance3D
var blocks: Dictionary = {}
var offset_ui: SketchOffset
var sketch_picture: Texture2D
var sketch_picture_size := Vector2(100, 100)


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



## Fillet the corner shared by two selected lines. Requires exactly two selected
## line entities. Returns the new arc id, or "" on failure (emits status).
func fillet_selected(radius: float) -> String:
	var sm = host
	if not sm.active or sm.selected.size() != 2:
		sm.status.emit("Fillet needs exactly 2 selected lines")
		return ""
	for id in sm.selected:
		if sm.sketch.entity_info(id).get("type", "") != "line":
			sm.status.emit("Fillet needs exactly 2 selected lines")
			return ""
	var arc_id: String = sm.sketch.fillet_corner(sm.selected[0], sm.selected[1], radius)
	if arc_id == "":
		sm.status.emit("Fillet failed")
		return ""
	sm._undo_note("Fillet")
	sm.run_solve()
	sm._redraw()
	sm._ensure_contour()._redraw_selected()
	return arc_id



## Offset all selected entities by signed distance. Returns new entity ids.
## Same kernel OFFSETTERS table as rail:Offset (chip:Offset path).
func offset_selected(distance: float) -> Array:
	var sm = host
	if not sm.active or sm.selected.is_empty():
		sm.status.emit("Offset needs a selection")
		return []
	var ids = PackedStringArray()
	for id in sm.selected:
		ids.append(id)
	var new_ids: PackedStringArray = sm.sketch.offset_entities(ids, distance)
	if new_ids.is_empty():
		sm.status.emit("Offset failed")
		return []
	sm._undo_note("Offset")
	sm.run_solve()
	sm._redraw()
	sm._ensure_contour()._redraw_selected()
	var out: Array = []
	for id in new_ids:
		out.append(id)
	return out




## Linear or circular pattern of the selection.
func pattern_selected(dx: float, dy: float, count: int) -> Array:
	var sm = host
	if sm.tool_variant == "circular":
		return apply_circular_pattern()
	if not sm.active or sm.selected.is_empty():
		sm.status.emit("Pattern needs a selection")
		return []
	var ids = PackedStringArray()
	for id in sm.selected:
		ids.append(id)
	var new_ids: PackedStringArray = sm.sketch.pattern_entities(ids, dx, dy, count)
	if new_ids.is_empty():
		sm.status.emit("Pattern failed")
		return []
	sm._undo_note("Pattern")
	sm._redraw()
	var out: Array = []
	for id2 in new_ids:
		out.append(id2)
	return out



## 8-about-origin (SPEC) circular pattern. Count includes the seed.
func apply_circular_pattern() -> Array:
	var sm = host
	if not sm.active:
		return []
	if sm.pattern_ui != null:
		sm.pattern_ui.pull_fields()
	var n = int(sm.pattern_ui.count) if sm.pattern_ui != null else 8
	var ang_deg = float(sm.pattern_ui.angle_deg) if sm.pattern_ui != null else 360.0
	var c: Vector2 = sm.pattern_ui.centre if sm.pattern_ui != null else Vector2.ZERO
	if sm.selected.is_empty():
		sm.status.emit(SketchCircularPattern.REFUSALS["empty"])
		return []
	if n < 2:
		sm.status.emit(SketchCircularPattern.REFUSALS["count"])
		if sm.pattern_ui != null:
			sm.pattern_ui.restore_count_default()
		return []
	if is_zero_approx(ang_deg):
		sm.status.emit(SketchCircularPattern.REFUSALS["angle"])
		return []
	var ids = PackedStringArray()
	var kinds: Array = sm.pattern_ui.kinds() if sm.pattern_ui != null else ["circle"]
	for id in sm.selected:
		var kind = str(sm.sketch.entity_info(id).get("type", ""))
		if kind in kinds:
			ids.append(id)
	if ids.is_empty():
		sm.status.emit(SketchCircularPattern.REFUSALS["empty"])
		return []
	if not sm.sketch.has_method("circular_pattern_entities"):
		sm.status.emit(SketchCircularPattern.REFUSALS["failed"])
		return []
	var new_ids: PackedStringArray = sm.sketch.circular_pattern_entities(
			ids, c.x, c.y, n, deg_to_rad(ang_deg))
	if new_ids.is_empty():
		sm.status.emit(SketchCircularPattern.REFUSALS["failed"])
		return []
	sm._undo_note("Pattern")
	sm.run_solve()
	sm._redraw()
	sm.status.emit(SketchCircularPattern.APPLIED % n)
	var out: Array = []
	for id2 in new_ids:
		out.append(id2)
	return out



## Mirror selected entities about a selected line axis (or sketch Y if none).
## A construction line in the set is the axis — the 17° jaw copy and the
## handle copy about the CL both pick that way, and an ellipse under the
## axis click must not steal the axis role.
func mirror_selected() -> Array:
	var sm = host
	if sm.selected.is_empty():
		sm.status.emit("Mirror needs a selection")
		return []
	var axis_id = _axis_line_in_selection()
	var geo_ids: Array[String] = []
	for id in sm.selected:
		if id != axis_id:
			geo_ids.append(id)
	if axis_id == "" or geo_ids.is_empty():
		sm.status.emit("Mirror: select geometry plus one axis line")
		return []
	var packed = PackedStringArray()
	for id in geo_ids:
		packed.append(id)
	var copied: PackedStringArray = sm.sketch.mirror_entities(packed, axis_id)
	var out: Array = []
	for i in range(copied.size()):
		out.append(copied[i])
	if not out.is_empty():
		sm._undo_note("Mirror")
		sm.run_solve()
	elif geo_ids.size() > 0:
		sm.status.emit("Mirror: select geometry plus one axis line")
	sm._redraw()
	return out



func _axis_line_in_selection() -> String:
	var sm = host
	var construction = ""
	var first_line = ""
	for id in sm.selected:
		if str(sm.sketch.entity_info(id).get("type", "")) != "line":
			continue
		if first_line == "":
			first_line = id
		if sm.sketch.is_construction(id) and construction == "":
			construction = id
	return construction if construction != "" else first_line



## Convert pierce / edge intersection points into sketch points (and optional lines).
func convert_pierce_points() -> int:
	var sm = host
	var n = 0
	for ip in sm.intersection_points:
		sm.sketch.add_point(ip.x, ip.y)
		n += 1
	if n == 0:
		sm.status.emit("Convert: no pierce points on this plane")
	else:
		sm._undo_note("Convert")
		sm.status.emit("Converted %d pierce points" % n)
		sm._redraw()
	return n



## Sketch chamfer: trim two lines and add a connecting segment.
func chamfer_selected(distance: float) -> String:
	var sm = host
	if sm.selected.size() != 2:
		sm.status.emit("Chamfer needs 2 lines")
		return ""
	# Approximate: fillet with tiny radius then replace arc with line — simpler:
	# offset endpoints along each line by distance and connect.
	var ia: Dictionary = sm.sketch.entity_info(sm.selected[0])
	var ib: Dictionary = sm.sketch.entity_info(sm.selected[1])
	if ia.get("type") != "line" or ib.get("type") != "line":
		sm.status.emit("Chamfer needs 2 lines")
		return ""
	# Find shared corner.
	var pts_a = [ia["start"], ia["end"]]
	var pts_b = [ib["start"], ib["end"]]
	var corner: Variant = null
	var a_other: Vector2
	var b_other: Vector2
	for pa in pts_a:
		for pb in pts_b:
			if pa.distance_to(pb) < 1e-3:
				corner = pa
				a_other = pts_a[1] if pa.distance_to(pts_a[0]) < 1e-3 else pts_a[0]
				b_other = pts_b[1] if pb.distance_to(pts_b[0]) < 1e-3 else pts_b[0]
	if corner == null:
		sm.status.emit("Chamfer: lines must share a corner")
		return ""
	var c: Vector2 = corner
	var da = (a_other - c).normalized() * distance
	var db = (b_other - c).normalized() * distance
	var p1 = c + da
	var p2 = c + db
	# Shorten both lines to the chamfer points.
	sm.sketch.set_entity_geometry(sm.selected[0], {"start": p1, "end": a_other})
	sm.sketch.set_entity_geometry(sm.selected[1], {"start": p2, "end": b_other})
	var cid: String = sm.sketch.add_line(p1.x, p1.y, p2.x, p2.y)
	sm._undo_note("Chamfer")
	sm.run_solve()
	sm._redraw()
	return cid



## Group selection into a named sketch block.
func create_block(block_name: String) -> bool:
	var sm = host
	if sm.selected.is_empty() or block_name == "":
		return false
	var ids = PackedStringArray()
	for id in sm.selected:
		ids.append(id)
	blocks[block_name] = ids
	sm.status.emit("Block “%s” (%d entities)" % [block_name, ids.size()])
	return true



## Place a fit polyline spline through successive clicks (commit with end_chain).
func _commit_spline() -> void:
	var sm = host
	if sm._spline_pts.size() < 2:
		sm._spline_pts.clear()
		return
	# Commit as a kernel spline entity (fit points). Preview samples the same
	# GeomAPI_Interpolate curve.
	var fit: PackedVector2Array = []
	for p in sm._spline_pts:
		fit.push_back(p)
	if fit.size() >= 2:
		sm.sketch.add_spline(fit)
	sm._spline_pts.clear()
	sm._redraw()



func spline_handle_mode() -> String:
	var sm = host
	return sm.spline_edit.mode



func set_spline_handle_mode(mode: String) -> void:
	var sm = host
	sm.spline_edit.set_mode(mode)
	sm._redraw()
	sm._ensure_draw()._update_preview()
	if sm.selected.size() == 1:
		var info: Dictionary = sm.sketch.entity_info(sm.selected[0])
		if info.get("type", "") == "spline":
			sm.status.emit(SketchSplineEdit.property_label(info) + " — " + sm.spline_edit.mode)



func toggle_spline_comb() -> bool:
	var sm = host
	var on = sm.spline_edit.toggle_comb()
	sm._redraw()
	sm._ensure_draw()._update_preview()
	sm.status.emit("Curvature comb " + ("on" if on else "off"))
	return on



func spline_property_label() -> String:
	var sm = host
	if sm.sketch == null or sm.selected.size() != 1:
		return ""
	var info: Dictionary = sm.sketch.entity_info(sm.selected[0])
	if info.get("type", "") != "spline":
		return ""
	return SketchSplineEdit.property_label(info)



func _spline_handle_pos(info: Dictionary, part: String) -> Vector2:
	var sm = host
	if part.begins_with("fit:"):
		var fits: Array = info.get("fit_points", [])
		var i = int(part.substr(4))
		if i >= 0 and i < fits.size():
			return fits[i]
	elif part.begins_with("pole:"):
		var poles: Array = info.get("poles", [])
		var j = int(part.substr(5))
		if j >= 0 and j < poles.size():
			return poles[j]
	elif part == "tan_start" or part == "tan_start_mag":
		return (info.get("start", Vector2.ZERO) as Vector2) + (info.get("start_tangent", Vector2.ZERO) as Vector2)
	elif part == "tan_start_dir":
		return SketchSplineEdit._dir_mark(info.get("start", Vector2.ZERO) as Vector2,
				info.get("start_tangent", Vector2.ZERO) as Vector2)
	elif part == "tan_end" or part == "tan_end_mag":
		return (info.get("end", Vector2.ZERO) as Vector2) + (info.get("end_tangent", Vector2.ZERO) as Vector2)
	elif part == "tan_end_dir":
		return SketchSplineEdit._dir_mark(info.get("end", Vector2.ZERO) as Vector2,
				info.get("end_tangent", Vector2.ZERO) as Vector2)
	return Vector2.ZERO



## Dense polyline of the kernel interpolating spline (same curve as the solid).
func _densify_fit_spline(pts: Array[Vector2]) -> Array[Vector2]:
	var sm = host
	var densified: Array[Vector2] = []
	if pts.size() < 2:
		return densified
	var fit = PackedVector2Array()
	for p in pts:
		fit.append(p)
	if sm.sketch != null and sm.sketch.has_method("interpolate_spline"):
		var sampled: PackedVector2Array = sm.sketch.interpolate_spline(fit, maxi(16, pts.size() * 8))
		for i in range(sampled.size()):
			densified.append(sampled[i])
		if densified.size() >= 2:
			return densified
	return pts.duplicate()




func _convert_edge_click(uv: Vector2) -> void:
	var sm = host
	_convert_silhouette_at(uv)



## Project a silhouette / pierce edge at `uv`. Returns the new entity id.
func _convert_silhouette_at(uv: Vector2) -> String:
	var sm = host
	if sm.sketch == null or sm.view == null or sm.view.doc == null:
		return ""
	var ctx = SketchConvertEdge.Context.new()
	ctx.doc = sm.view.doc
	ctx.view = sm.view
	ctx.plane = sm.plane
	ctx.sketch = sm.sketch
	ctx.host_face_id = sm.host_face_id
	ctx.support_host = sm.support_host
	ctx.support_normal = sm.support_normal
	ctx.ensure_feature = sm._ensure_sketch_feature
	ctx.adopt = sm._adopt_converted_sketch
	ctx.commit = func(label: String) -> void:
		sm._undo_note(label)
		sm.run_solve()
		sm._redraw()
	ctx.status = func(text: String) -> void:
		sm.status.emit(text)
	ctx.fallback = convert_pierce_points
	var id = SketchConvertEdge.new(ctx).click(uv)
	sm.host_face_id = ctx.host_face_id
	return id



func _offset_click(uv: Vector2) -> void:
	var sm = host
	if offset_ui == null or sm.sketch == null or sm.view == null or sm.view.doc == null:
		return
	var ctx = SketchOffset.Context.new()
	ctx.doc = sm.view.doc
	ctx.view = sm.view
	ctx.plane = sm.plane
	ctx.sketch = sm.sketch
	ctx.host_face_id = sm.host_face_id
	ctx.support_host = sm.support_host
	ctx.support_normal = sm.support_normal
	ctx.ensure_feature = sm._ensure_sketch_feature
	ctx.adopt = sm._adopt_converted_sketch
	ctx.nearest_entity = sm._ensure_click_targets()._nearest_entity_at
	ctx.pick_tol = sm._ensure_click_targets()._pick_tolerance()
	ctx.selected = sm.selected.duplicate()
	ctx.commit = func(label: String) -> void:
		sm._undo_note(label)
		sm.run_solve()
		sm._redraw()
	ctx.status = func(text: String) -> void:
		sm.status.emit(text)
	offset_ui.click(ctx, uv)
	sm.host_face_id = ctx.host_face_id



func _pattern_centre_click(uv: Vector2) -> void:
	var sm = host
	if sm.pattern_ui == null or sm.sketch == null:
		return
	if sm.pattern_ui.pick_centre(sm.sketch, uv, sm._ensure_click_targets()._pick_tolerance()):
		sm.status.emit("Pattern centre at (%.4f, %.4f)" % [sm.pattern_ui.centre.x, sm.pattern_ui.centre.y])
	else:
		sm.status.emit("Pattern centre is the origin")




## Load an underlay image onto the sketch plane (trace with existing tools).
func set_sketch_picture(tex: Texture2D, size: Vector2 = Vector2(100, 100)) -> void:
	var sm = host
	sketch_picture = tex
	sketch_picture_size = size
	_rebuild_picture()


func _rebuild_picture() -> void:
	var sm = host
	if _picture_node != null:
		_picture_node.queue_free()
		_picture_node = null
	if sketch_picture == null or not sm.active:
		return
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx = sketch_picture_size.x * 0.5
	var hy = sketch_picture_size.y * 0.5
	var corners = [
		sm._to3(Vector2(-hx, -hy)),
		sm._to3(Vector2(hx, -hy)),
		sm._to3(Vector2(hx, hy)),
		sm._to3(Vector2(-hx, hy)),
	]
	var uvs = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	st.set_uv(uvs[0]); st.add_vertex(corners[0])
	st.set_uv(uvs[1]); st.add_vertex(corners[1])
	st.set_uv(uvs[2]); st.add_vertex(corners[2])
	st.set_uv(uvs[0]); st.add_vertex(corners[0])
	st.set_uv(uvs[2]); st.add_vertex(corners[2])
	st.set_uv(uvs[3]); st.add_vertex(corners[3])
	_picture_node = MeshInstance3D.new()
	_picture_node.mesh = st.commit()
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = sketch_picture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 0.55)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_picture_node.material_override = mat
	sm.add_child(_picture_node)



## Instantiate a named block by translating a copy of its entities.
func place_block(block_name: String, offset: Vector2) -> Array:
	var sm = host
	if not blocks.has(block_name):
		sm.status.emit("Unknown block: %s" % block_name)
		return []
	var out: Array = []
	var ids: PackedStringArray = blocks[block_name]
	for id in ids:
		var info: Dictionary = sm.sketch.entity_info(id)
		match str(info.get("type", "")):
			"line":
				var a: Vector2 = info["start"] + offset
				var b: Vector2 = info["end"] + offset
				out.append(sm.sketch.add_line(a.x, a.y, b.x, b.y))
			"circle":
				var c: Vector2 = info["center"] + offset
				out.append(sm.sketch.add_circle(c.x, c.y, float(info["radius"])))
			"point":
				var p: Vector2 = info.get("position", Vector2.ZERO) + offset
				out.append(sm.sketch.add_point(p.x, p.y))
	sm._redraw()
	return out
