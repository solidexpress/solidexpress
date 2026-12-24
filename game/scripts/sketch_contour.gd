class_name SketchContour
extends RefCounted
## Contour highlight fill, tag, and up-to-face depth.

var host: Node
var _contour_cache_sig := "\u0001"
var _contour_focus := -1
var _contour_id_sig := ""
var _contour_sig := ""
var _contour_tag_leader := false
var _contour_tag_leader_from := Vector2.ZERO


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



func _up_to_face_id() -> String:
	var sm = host
	var chrome = sm._sketch_chrome()
	if chrome == null:
		return ""
	return str(chrome.up_to_face_id).strip_edges()



## Signed sketch-plane → Up To Surface face depth (mm). NAN when the face is
## missing or has no midpoint. Status uses this instead of the Blind spinbox.
func up_to_surface_depth() -> float:
	var sm = host
	var face_id = _up_to_face_id()
	if face_id == "" or sm.view == null or sm.view.doc == null:
		return NAN
	if not sm.view.doc.has_method("face_midpoint"):
		return NAN
	var n = sm.plane_normal()
	if n.length_squared() < 1e-12:
		return NAN
	n = n.normalized()
	var mid: Variant = sm.view.doc.face_midpoint(face_id)
	if not (mid is Vector3):
		return NAN
	return absf(((mid as Vector3) - sm.plane_origin).dot(n))


func _sync_contour_bar() -> void:
	var sm = host
	# The finish bar only listed contours at session start, so a three-region
	# blank never offered Selected Contours until the next New.
	# Geometry is part of the signature: a Smart Dim moves a circle without
	# changing entity ids, and the filled disc must follow.
	var ids: PackedStringArray = sm.sketch.entity_ids()
	var id_sig = ",".join(ids)
	var full = id_sig + "|" + _contour_geom_sig() + "|" + sm.host_face_id
	if full == _contour_sig:
		return
	var ids_changed = id_sig != _contour_id_sig
	_contour_id_sig = id_sig
	_contour_sig = full
	if ids_changed:
		var chrome = sm._sketch_chrome()
		if chrome != null:
			chrome.refresh_contours(sm.sketch)
	_redraw_contour_highlight()



func _contour_geom_sig() -> String:
	var sm = host
	if sm.sketch == null:
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		var ty = str(info.get("type", ""))
		match ty:
			"line":
				var a: Vector2 = info["start"]
				var b: Vector2 = info["end"]
				parts.append("%s:L:%.3f,%.3f,%.3f,%.3f" % [id, a.x, a.y, b.x, b.y])
			"circle", "arc":
				var c: Vector2 = info["center"]
				parts.append("%s:%s:%.3f,%.3f,%.3f" % [
					id, ty, c.x, c.y, float(info.get("radius", 0.0))])
			"point":
				var p: Vector2 = info.get("position", info.get("point", Vector2.ZERO))
				parts.append("%s:P:%.3f,%.3f" % [id, p.x, p.y])
			_:
				parts.append("%s:%s" % [id, ty])
	return "|".join(parts)



## Copy a stashed Up To Surface face onto the new extrude. The finish signal
## arity does not carry the id; the chrome object does.
func _store_up_to_face(ex_fid: String) -> void:
	var sm = host
	if ex_fid == "" or sm.view == null or sm.view.doc == null:
		return
	var chrome = sm._sketch_chrome()
	if chrome == null:
		return
	var face_id = str(chrome.up_to_face_id).strip_edges()
	if face_id == "":
		return
	var params: Dictionary = {}
	for f in sm.view.doc.graph_features():
		if str(f.get("id", "")) == ex_fid:
			var parsed = JSON.parse_string(str(f.get("params", "{}")))
			if typeof(parsed) == TYPE_DICTIONARY:
				params = parsed
			break
	if params.is_empty():
		return
	params["to_face"] = face_id
	if not sm.view.doc.graph_set_params(ex_fid, JSON.stringify(params)):
		sm.status.emit("Up To Surface face was not stored" + sm._graph_error_suffix())




func _redraw_selected() -> void:
	var sm = host
	if sm.sketch == null or sm.selected.is_empty():
		sm._selected_node.mesh = null
		return
	var im = ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var any = false
	for id in sm.selected:
		var info: Dictionary = sm.sketch.entity_info(id)
		if info.is_empty():
			continue
		sm._append_entity_lines(im, info)
		if info.get("type", "") == "spline":
			sm._append_spline_edit_lines(im, info)
		any = true
	if not any:
		sm._selected_node.mesh = null
		return
	im.surface_end()
	sm._selected_node.mesh = im


func set_contour_highlight(included: Array, focus: int = -1) -> void:
	var sm = host
	sm._contour_included = included.duplicate()
	_contour_focus = focus
	_redraw_contour_highlight()



func contour_label(index: int) -> String:
	var sm = host
	var regions = _contour_regions()
	var n = regions.size()
	if index < 0 or index >= n:
		return "Contour %d of %d" % [index + 1, n]
	var region: Dictionary = regions[index]
	var sz: Vector2 = region["size"]
	var c: Vector2 = region["center"]
	return "Contour %d of %d — %.1f × %.1f mm at (%.1f, %.1f)" % [
		index + 1, n, sz.x, sz.y, c.x, c.y]



func contour_highlight_state() -> Dictionary:
	var sm = host
	var tag = ""
	if sm._contour_tag != null and sm._contour_tag.visible:
		tag = sm._contour_tag.text
	return {
		"count": sm._contour_fill_alphas.size(),
		"included": sm._contour_included.duplicate(),
		"focus": _contour_focus,
		"fills": sm._contour_fill_alphas.duplicate(),
		"outlines": sm._contour_outline_count,
		"tag": tag,
	}


## Interior point with the most screen clearance to every contour outline.
## A tag that cannot clear its own outline by 4 px sits outside, with a leader.
func _contour_tag_anchor(region: Dictionary, text: String) -> Vector2:
	var sm = host
	var centre: Vector2 = region["center"]
	_contour_tag_leader = false
	_contour_tag_leader_from = centre
	var holes: Array = region.get("holes", [])
	var outer: PackedVector2Array = region["outer"]
	if sm.camera == null or not sm.is_inside_tree():
		return centre
	var tris = _contour_fill_triangles(outer, holes)
	var candidates: Array[Vector2] = []
	var i = 0
	while i + 2 < tris.size():
		candidates.append((tris[i] + tris[i + 1] + tris[i + 2]) / 3.0)
		i += 3
	if candidates.is_empty():
		candidates.append(centre)
	var loops = _all_contour_loops()
	var best = candidates[0]
	var best_clear = -1.0
	for c in candidates:
		var rect = _contour_tag_screen_rect(c, text)
		var clear = _loops_screen_clearance(loops, rect)
		if clear > best_clear:
			best_clear = clear
			best = c
	if best_clear + 0.01 >= SketchMode.CONTOUR_TAG_CLEAR_PX:
		return best
	return _contour_tag_outside(outer, text, loops, centre)



func _all_contour_loops() -> Array:
	var sm = host
	var loops: Array = []
	for region in _contour_regions():
		if typeof(region) != TYPE_DICTIONARY:
			continue
		loops.append(region.get("outer", PackedVector2Array()))
		for hole in region.get("holes", []):
			loops.append(hole)
	return loops



func _contour_tag_outside(outer: PackedVector2Array, text: String, loops: Array,
		centre: Vector2) -> Vector2:
	var sm = host
	var ppm = 1.0
	if sm.camera != null and sm.camera.has_method("pixels_per_mm_at_pivot"):
		ppm = maxf(float(sm.camera.pixels_per_mm_at_pivot()), 0.05)
	var probe = _contour_tag_screen_rect(centre, text)
	var reach = (maxf(probe.size.x, probe.size.y) * 0.5 + SketchMode.CONTOUR_TAG_CLEAR_PX + 2.0) / ppm
	var best = centre
	var best_score = INF
	var n = outer.size()
	for i in n:
		var a: Vector2 = outer[i]
		var b: Vector2 = outer[(i + 1) % n]
		var edge = b - a
		if edge.length_squared() < 1e-8:
			continue
		var mid = (a + b) * 0.5
		var nrm = Vector2(-edge.y, edge.x).normalized()
		if (mid + nrm).distance_to(centre) < (mid - nrm).distance_to(centre):
			nrm = -nrm
		for step in [1.0, 1.5, 2.2]:
			var opt: Vector2 = mid + nrm * reach * step
			if outer.size() >= 3 and Geometry2D.is_point_in_polygon(opt, outer):
				continue
			var rect = _contour_tag_screen_rect(opt, text)
			var clear = _loops_screen_clearance(loops, rect)
			if clear + 0.01 < SketchMode.CONTOUR_TAG_CLEAR_PX:
				continue
			var score = opt.distance_to(centre)
			if score < best_score:
				best_score = score
				best = opt
				_contour_tag_leader_from = mid
	_contour_tag_leader = true
	if best_score >= INF * 0.5:
		var fallback = centre
		if n >= 2:
			var a0: Vector2 = outer[0]
			var b0: Vector2 = outer[1]
			var mid0 = (a0 + b0) * 0.5
			var edge0 = b0 - a0
			var nrm0 = Vector2(-edge0.y, edge0.x).normalized() if edge0.length_squared() > 1e-8 else Vector2.UP
			if (mid0 + nrm0).distance_to(centre) < (mid0 - nrm0).distance_to(centre):
				nrm0 = -nrm0
			fallback = mid0 + nrm0 * reach
			_contour_tag_leader_from = mid0
		return fallback
	return best



func _contour_tag_screen_rect(anchor: Vector2, text: String) -> Rect2:
	var sm = host
	var sp = sm.camera.unproject_position(sm.to_global(sm._to3(anchor)))
	var size = sm._ensure_label_layout()._dimension_label_size_px(text) * sm._ensure_label_layout()._label_px_scale(sm.camera)
	return Rect2(sp - size * 0.5, size)


func _loops_screen_clearance(loops: Array, rect: Rect2) -> float:
	var sm = host
	var best = 1e9
	for loop in loops:
		var poly: PackedVector2Array = loop
		if poly.size() < 2:
			continue
		for j in poly.size():
			var a = _sketch_point_screen(poly[j])
			var b = _sketch_point_screen(poly[(j + 1) % poly.size()])
			best = minf(best, SketchGeom.segment_rect_distance(a, b, rect))
	return best



func _sketch_point_screen(p: Vector2) -> Vector2:
	var sm = host
	return sm.camera.unproject_position(sm.to_global(sm._to3(p)))



func _contour_regions() -> Array:
	var sm = host
	if sm.sketch == null:
		return []
	var sig = _contour_geom_sig() + "|" + sm.host_face_id
	if _contour_cache_sig != sig:
		if sm.host_face_id != "" and sm.view != null and sm.view.doc != null \
				and sm.view.doc.has_method("sketch_region_outlines"):
			sm._contour_cache = sm.view.doc.sketch_region_outlines(sm.sketch, sm.host_face_id)
		elif sm.sketch.has_method("contour_outlines"):
			sm._contour_cache = sm.sketch.contour_outlines()
		else:
			sm._contour_cache = []
		_contour_cache_sig = sig
	return sm._contour_cache



func _contour_bar_visible() -> bool:
	var sm = host
	var chrome = sm._sketch_chrome()
	return chrome != null and chrome._contour_bar != null and chrome._contour_bar.visible



func _contour_is_on(index: int) -> bool:
	var sm = host
	for x in sm._contour_included:
		if int(x) == index:
			return true
	return false



func _redraw_contour_highlight() -> void:
	var sm = host
	sm._contour_fill_alphas = []
	sm._contour_outline_count = 0
	if sm._contour_tag != null:
		sm._contour_tag.visible = false
		sm._contour_tag.text = ""
		sm._contour_tag.set_meta("leader", false)
	var regions = _contour_regions()
	var show = not sm._contour_included.is_empty() or _contour_bar_visible()
	if sm.sketch == null or regions.is_empty() or not show:
		if sm._contour_node != null:
			sm._contour_node.mesh = null
		return
	if sm._contour_node == null:
		for i in regions.size():
			var on = _contour_is_on(i)
			var focused = i == _contour_focus
			var fill_alpha = 0.0
			if on:
				fill_alpha = SketchMode.CONTOUR_FOCUS_ALPHA if focused else SketchMode.CONTOUR_FILL_ALPHA
			sm._contour_fill_alphas.append(fill_alpha)
		return
	var tris = PackedVector2Array()
	var tri_cols = PackedColorArray()
	var lines = PackedVector2Array()
	var line_cols = PackedColorArray()
	for i in regions.size():
		var region: Dictionary = regions[i]
		var on = _contour_is_on(i)
		var focused = i == _contour_focus
		var base: Color = SketchMode.CONTOUR_COLORS[i % SketchMode.CONTOUR_COLORS.size()]
		var fill_alpha = 0.0
		if on:
			fill_alpha = SketchMode.CONTOUR_FOCUS_ALPHA if focused else SketchMode.CONTOUR_FILL_ALPHA
		sm._contour_fill_alphas.append(fill_alpha)
		var outer: PackedVector2Array = region["outer"]
		var holes: Array = region["holes"]
		if on and fill_alpha > 0.0 and outer.size() >= 3:
			var fill = Color(base.r, base.g, base.b, fill_alpha)
			for p in _contour_fill_triangles(outer, holes):
				tris.append(p)
				tri_cols.append(fill)
		var outline_col = base if on else SketchMode.CONTOUR_OFF_COLOR
		outline_col.a = 1.0 if on else SketchMode.CONTOUR_OFF_COLOR.a
		if _append_outline(lines, line_cols, outer, outline_col):
			sm._contour_outline_count += 1
		for hole in holes:
			if _append_outline(lines, line_cols, hole, outline_col):
				sm._contour_outline_count += 1
		if focused:
			_append_outline(lines, line_cols, _inset_loop(outer, 0.35), outline_col)
			_append_outline(lines, line_cols, _inset_loop(outer, 0.70), outline_col)
			for hole in holes:
				_append_outline(lines, line_cols, _inset_loop(hole, 0.35), outline_col)
				_append_outline(lines, line_cols, _inset_loop(hole, 0.70), outline_col)
	var tag_text = ""
	var tag_uv = Vector2.ZERO
	var draw_tag = false
	if _contour_focus >= 0 and _contour_focus < regions.size() and sm._contour_tag != null:
		var focused_region: Dictionary = regions[_contour_focus]
		tag_text = str(_contour_focus + 1)
		tag_uv = _contour_tag_anchor(focused_region, tag_text)
		draw_tag = true
		if _contour_tag_leader:
			var leader_col: Color = SketchMode.CONTOUR_COLORS[_contour_focus % SketchMode.CONTOUR_COLORS.size()]
			leader_col.a = 1.0
			lines.append(_contour_tag_leader_from)
			lines.append(tag_uv)
			line_cols.append(leader_col)
			line_cols.append(leader_col)
	if tris.is_empty() and lines.is_empty():
		sm._contour_node.mesh = null
		return
	# ArrayMesh so fills and outlines stay separate surfaces (vertex colours).
	# The sketch lines stay ImmediateMesh; this overlay only needs a static mesh.
	var mesh = ArrayMesh.new()
	var lift = sm.plane_normal() * SketchMode.CONTOUR_LIFT_MM
	if tris.size() >= 3:
		var verts = PackedVector3Array()
		for p in tris:
			verts.append(sm._to3(p) + lift)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = tri_cols
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, sm._contour_fill_material)
	if lines.size() >= 2:
		var lverts = PackedVector3Array()
		for p in lines:
			lverts.append(sm._to3(p) + lift)
		var larrays: Array = []
		larrays.resize(Mesh.ARRAY_MAX)
		larrays[Mesh.ARRAY_VERTEX] = lverts
		larrays[Mesh.ARRAY_COLOR] = line_cols
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, larrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, sm._contour_line_material)
	sm._contour_node.mesh = mesh
	if draw_tag and sm._contour_tag != null:
		sm._contour_tag.text = tag_text
		sm._contour_tag.position = sm._to3(tag_uv)
		sm._contour_tag.modulate = SketchMode.CONTOUR_COLORS[_contour_focus % SketchMode.CONTOUR_COLORS.size()]
		sm._contour_tag.set_meta("leader", _contour_tag_leader)
		sm._contour_tag.visible = true



func _append_outline(lines: PackedVector2Array, cols: PackedColorArray,
		loop: PackedVector2Array, col: Color) -> bool:
	var sm = host
	if loop.size() < 2:
		return false
	for i in loop.size():
		lines.append(loop[i])
		lines.append(loop[(i + 1) % loop.size()])
		cols.append(col)
		cols.append(col)
	return true



func _inset_loop(loop: PackedVector2Array, dist: float) -> PackedVector2Array:
	var sm = host
	if loop.size() < 3:
		return PackedVector2Array()
	var c = Vector2.ZERO
	for p in loop:
		c += p
	c /= float(loop.size())
	var out = PackedVector2Array()
	for p in loop:
		var d: Vector2 = c - p
		if d.length() > dist * 1.5:
			out.append(p + d.normalized() * dist)
		else:
			out.append(p)
	return out



func _contour_fill_triangles(outer: PackedVector2Array, holes: Array) -> PackedVector2Array:
	var sm = host
	var polys: Array = _contour_polygons(outer, holes)
	var tris = PackedVector2Array()
	for poly in polys:
		var loop: PackedVector2Array = poly
		tris.append_array(_triangulate_loop(loop))
	return tris



func _contour_polygons(outer: PackedVector2Array, holes: Array) -> Array:
	var sm = host
	if holes.is_empty():
		return [outer]
	var acc = outer
	for hole in holes:
		var hole_loop: PackedVector2Array = hole
		var clipped: Array = Geometry2D.clip_polygons(acc, hole_loop)
		var kept: Array = []
		for p in clipped:
			var poly: PackedVector2Array = p
			if Geometry2D.is_polygon_clockwise(poly):
				continue
			kept.append(poly)
		var kept_area = 0.0
		for p in kept:
			kept_area += absf(_loop_area(p))
		var base = absf(_loop_area(acc))
		var hole_area = absf(_loop_area(hole_loop))
		if kept.is_empty() or kept_area > base - hole_area * 0.5:
			acc = _bridge_hole(acc, hole_loop)
		else:
			return kept
	return [acc]



func _bridge_hole(outer: PackedVector2Array, hole: PackedVector2Array) -> PackedVector2Array:
	var sm = host
	var h = hole.duplicate()
	if Geometry2D.is_polygon_clockwise(outer) == Geometry2D.is_polygon_clockwise(h):
		h.reverse()
	var bi = 0
	var hi = 0
	var best = INF
	for i in outer.size():
		for j in h.size():
			var d: float = outer[i].distance_squared_to(h[j])
			if d < best:
				best = d
				bi = i
				hi = j
	var result = PackedVector2Array()
	for i in outer.size():
		result.append(outer[(bi + i) % outer.size()])
	result.append(outer[bi])
	for i in h.size():
		result.append(h[(hi + i) % h.size()])
	result.append(h[hi])
	return result



func _triangulate_loop(poly: PackedVector2Array) -> PackedVector2Array:
	var sm = host
	if poly.size() < 3:
		return PackedVector2Array()
	var idx = Geometry2D.triangulate_polygon(poly)
	var src = poly
	if idx.is_empty():
		src = poly.duplicate()
		src.reverse()
		idx = Geometry2D.triangulate_polygon(src)
	var tris = PackedVector2Array()
	for t in range(0, idx.size(), 3):
		tris.append(src[idx[t]])
		tris.append(src[idx[t + 1]])
		tris.append(src[idx[t + 2]])
	return tris



func _loop_area(poly: PackedVector2Array) -> float:
	var sm = host
	var a = 0.0
	var n = poly.size()
	if n < 3:
		return 0.0
	for i in n:
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return a * 0.5
