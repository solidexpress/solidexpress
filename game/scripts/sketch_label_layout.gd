class_name SketchLabelLayout
extends RefCounted

const _Diagnostics := preload("res://scripts/diagnostics.gd")
## Dimension-label and constraint-glyph layout. Receives SketchMode as a Node
## host (parent labels / meshes) and reads shared state through that host:
## SketchSession plus camera, dimensions, glyph anchors, view and free_rect.
## Tutorial-shaped callout helpers are moved verbatim — generalize later.

var host: Node
## Cluster-only: coincident glyph visibility signature.
var _coincident_sig := ""


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



func _clear_meshes() -> void:
	var sm = host
	sm._draw_node.mesh = null
	sm._preview_node.mesh = null
	sm._snap_marker = null
	sm._sync_pick_marker()
	sm._selected_node.mesh = null
	if sm._dimension_geom != null:
		sm._dimension_geom.mesh = null
		sm._dimension_geom.visible = false
	if sm._contour_node != null:
		sm._contour_node.mesh = null
	if sm._contour_tag != null:
		sm._contour_tag.visible = false
		sm._contour_tag.text = ""
		sm._contour_tag.set_meta("leader", false)
	sm._contour_fill_alphas = []
	sm._contour_outline_count = 0
	var empty_ids: Array[String] = []
	sm.selected = empty_ids
	sm.selected_roles.clear()
	sm.selected_constraint = ""
	sm.dimensions.clear()
	_clear_dimension_labels()
	_rebuild_constraint_glyphs()
	if sm._infer_label != null:
		sm._infer_label.visible = false



func _clear_dimension_labels() -> void:
	var sm = host
	_free_direct_child("CircleLabelLeaders")
	if sm._dimension_labels == null:
		return
	while sm._dimension_labels.get_child_count() > 0:
		var child = sm._dimension_labels.get_child(0)
		sm._dimension_labels.remove_child(child)
		child.free()



func _free_direct_child(node_name: String) -> void:
	var sm = host
	var node = sm.get_node_or_null(node_name)
	if node == null:
		return
	sm.remove_child(node)
	node.free()



func _entity_draw_color(info: Dictionary, id: String = "") -> Color:
	var sm = host
	if id != "" and sm._conflict_entities.has(id):
		return SketchMode.COLOR_CONFLICT
	if info.get("construction", false):
		return SketchMode.COLOR_CONSTRUCTION
	# Fully-constrained sketches draw near-white (per-entity DOF isn't reported
	# by the solver yet, so the whole sketch flips together).
	if sm.last_dofs == 0 and sm.last_solve_status != "failed":
		return _Diagnostics.constrained_color(_canvas_is_light())
	return SketchMode.COLOR_ENTITY


func _canvas_is_light() -> bool:
	var sm = host
	var view = sm.get("view") if sm != null else null
	if view == null:
		return false
	var world = view.get_world_3d()
	if world == null or world.environment == null:
		return false
	return _Diagnostics.is_light_canvas(world.environment.background_color)



func _point_line_label_value(ids: Array) -> float:
	var sm = host
	var line_id = ""
	var point_id = ""
	for id in ids:
		var info: Dictionary = sm.sketch.entity_info(str(id))
		if str(info.get("type", "")) == "line" and line_id == "":
			line_id = str(id)
		elif point_id == "":
			point_id = str(id)
	if line_id == "" or point_id == "":
		return -1.0
	var li: Dictionary = sm.sketch.entity_info(line_id)
	var p = sm._ensure_smart_dim()._point_xy({"entity": point_id, "role": "center"})
	return SketchGeom.point_line_distance(p, li["start"], li["end"])



func _dimension_display_value(dim: Dictionary) -> float:
	var sm = host
	var type = str(dim.get("type", ""))
	var ids: Array = dim.get("ids", [])
	# Angle and diameter must win over measured_value: two lines report the
	# endpoint gap, and a circle reports radius, neither of which is the dim.
	if type == "angle" and ids.size() >= 2 and sm.sketch != null:
		var signed = sm._ensure_smart_dim()._lines_signed_angle(str(ids[0]), str(ids[1]))
		if sm._ensure_jaw_trim()._dimension_is_jaw_angle(dim):
			return rad_to_deg(sm._ensure_jaw_trim()._normalize_jaw_angle_rad(signed))
		return rad_to_deg(signed)
	if type == "diameter" and not ids.is_empty() and sm.sketch != null:
		var dinfo: Dictionary = sm.sketch.entity_info(str(ids[0]))
		if str(dinfo.get("type", "")) in ["circle", "arc"]:
			return float(dinfo.get("radius", 0.0)) * 2.0
	# A radius constraint stays a radius on a full circle and on an arc
	# (the pivot hole is 5, the wrench head is 22.5). Diameter constraints
	# are the ones that read Ø.
	if str(dim.get("callout", "")) == "point_line" and ids.size() >= 2 and sm.sketch != null:
		var p2l = _point_line_label_value(ids)
		if p2l >= 0.0:
			return p2l
	var measured = sm.measured_value(ids)
	if measured > 1e-12:
		return measured
	if type == "angle":
		return rad_to_deg(float(dim.get("value", 0.0)))
	return float(dim.get("value", 0.0))



## Another arc of the same radius, far enough to be the other slot cap.
func _slot_sibling_center(info: Dictionary) -> Variant:
	var sm = host
	if sm.sketch == null or str(info.get("type", "")) != "arc":
		return null
	var c: Vector2 = info["center"]
	var r = float(info.get("radius", 0.0))
	if r < 1e-6:
		return null
	for id in sm.sketch.entity_ids():
		var other: Dictionary = sm.sketch.entity_info(id)
		if str(other.get("type", "")) != "arc":
			continue
		var oc: Vector2 = other["center"]
		if oc.distance_to(c) <= 1e-3:
			continue
		if absf(float(other.get("radius", 0.0)) - r) > 1e-3:
			continue
		if oc.distance_to(c) > r * 2.0:
			return oc
	return null



## Slot-cap radius sits beside the stadium, 4 mm outside the body.
func _slot_cap_radius_pos(info: Dictionary) -> Variant:
	var sm = host
	var sib: Variant = _slot_sibling_center(info)
	if sib == null:
		return null
	var c: Vector2 = info["center"]
	var axis: Vector2 = (sib as Vector2) - c
	if axis.length_squared() < 1e-12:
		return null
	var perp = Vector2(-axis.y, axis.x).normalized()
	var r = float(info.get("radius", 0.0))
	return c + perp * (r + SketchMode.DIM_LABEL_OFFSET)



## Radius callout on a slot cap. The overlap resolver must not walk it.
func _is_slot_cap_radius(dim: Dictionary) -> bool:
	var sm = host
	if sm.sketch == null or str(dim.get("type", "")) != "radius":
		return false
	var ids: Array = dim.get("ids", [])
	if ids.size() != 1:
		return false
	return _slot_sibling_center(sm.sketch.entity_info(str(ids[0]))) != null



func _dimension_label_pos2(dim: Dictionary) -> Variant:
	var sm = host
	## Sketch-plane 2D position for a dimension label, or null if unresolvable.
	var ids: Array = dim.get("ids", [])
	var type: String = dim.get("type", "")
	if ids.is_empty() or sm.sketch == null:
		return null
	if type == "radius" or type == "diameter" or (ids.size() == 1 and sm.sketch.entity_info(str(ids[0])).get("type", "") in ["circle", "arc", "ellipse", "elliptical_arc"]):
		var info: Dictionary = sm.sketch.entity_info(str(ids[0]))
		var ekind = str(info.get("type", ""))
		if ekind == "ellipse" or ekind == "elliptical_arc":
			var c_e: Vector2 = info.get("center", Vector2.ZERO)
			var maj: Vector2 = info.get("major_start", c_e + Vector2(float(info.get("rx", 0.0)), 0.0))
			var out_e: Vector2 = maj - c_e
			if out_e.length_squared() < 1e-12:
				out_e = Vector2(1, 0)
			return maj + out_e.normalized() * SketchMode.DIM_LABEL_OFFSET
		if ekind != "circle" and ekind != "arc":
			return null
		var c: Vector2 = info["center"]
		var r: float = float(info.get("radius", 0.0))
		var reach = r + SketchMode.DIM_LABEL_OFFSET
		# Slot cap radius sits beside the stadium, not off the outer end of
		# cap A. Still outside the body and within 1.5r+6 of the slot AABB.
		if str(info.get("type", "")) == "arc":
			var slot_pos: Variant = _slot_cap_radius_pos(info)
			if slot_pos != null:
				return slot_pos
		# Keep-side jaw arc: sit on the remaining metal, away from the 20 / 45°
		# cluster in the opening. Full circles sit below the centre so a head
		# Ø45 label is not in the 45° jaw click fan.
		if str(info.get("type", "")) == "arc":
			var sa = float(info.get("start_angle", 0.0))
			var ea = float(info.get("end_angle", sa + PI))
			if ea < sa:
				ea += TAU
			return c + Vector2.from_angle((sa + ea) * 0.5) * reach
		return c + Vector2(0.0, -reach)
	if type == "angle" and ids.size() >= 2:
		var ia: Dictionary = sm.sketch.entity_info(str(ids[0]))
		var ib: Dictionary = sm.sketch.entity_info(str(ids[1]))
		if str(ia.get("type", "")) == "line" and str(ib.get("type", "")) == "line":
			var hit = sm._ensure_trim()._line_line_intersect(ia["start"], ia["end"] - ia["start"], ib["start"], ib["end"] - ib["start"])
			var da: Vector2 = (ia["end"] - ia["start"]).normalized()
			var db: Vector2 = (ib["end"] - ib["start"]).normalized()
			var bis = da + db
			if bis.length_squared() < 1e-8:
				bis = Vector2(-da.y, da.x)
			var off = bis.normalized() * (SketchMode.DIM_LABEL_OFFSET * 2.0)
			# A shallow angle meets the datum far from the jaw. Park the
			# label at the datum start, the same place parallel lines use.
			var p0: Vector2 = ia["start"]
			var p1: Vector2 = ia["end"]
			var datum_len = p0.distance_to(p1)
			var mid = (p0 + p1) * 0.5
			var anchor: Vector2 = hit
			if datum_len > 1e-6 and hit.distance_to(mid) > 2.0 * datum_len:
				anchor = p0
			return anchor + off
	# Distance (or other): midpoint of the two reference points, offset perpendicular.
	var a: Vector2
	var b: Vector2
	if ids.size() == 1:
		var li: Dictionary = sm.sketch.entity_info(str(ids[0]))
		var lkind = str(li.get("type", ""))
		if lkind == "ellipse" or lkind == "elliptical_arc":
			a = li.get("center", Vector2.ZERO)
			b = li.get("major_start", a)
		elif lkind != "line":
			return null
		else:
			a = li["start"]
			b = li["end"]
	elif ids.size() >= 2:
		var pair = sm._ensure_constrain()._closest_endpoints(str(ids[0]), str(ids[1]))
		if pair.size() != 2:
			return null
		a = sm._ensure_constrain()._endpoint_pos(str(ids[0]), pair[0])
		b = sm._ensure_constrain()._endpoint_pos(str(ids[1]), pair[1])
	else:
		return null
	var mid = (a + b) * 0.5
	var ab = b - a
	var perp = Vector2(-ab.y, ab.x)
	if perp.length_squared() < 1e-12:
		perp = Vector2(0, 1)
	else:
		perp = perp.normalized()
	return mid + perp * SketchMode.DIM_LABEL_OFFSET



func _dimension_label_text(dim: Dictionary) -> String:
	var sm = host
	var shown = snappedf(_dimension_display_value(dim), 0.0001)
	var text = sm._ensure_dimension_values()._format_dimension(shown)
	var kind = str(dim.get("type", ""))
	if kind == "diameter":
		text = "Ø" + text
	if str(dim.get("type", "")) == "angle":
		text = text + "°"
	return text



## Screen px per Label3D font px for a fixed_size label seen by `cam`.
func _label_px_scale(cam: Camera3D) -> float:
	var sm = host
	var h = cam.get_viewport().get_visible_rect().size.y
	var k = SketchMode.DIM_LABEL_PIXEL * h * 0.5
	if cam.projection == Camera3D.PROJECTION_PERSPECTIVE:
		k /= tan(deg_to_rad(cam.fov) * 0.5)
	return k



func _dimension_label_size_px(text: String) -> Vector2:
	var sm = host
	var font: Font = ThemeDB.fallback_font
	return Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SketchMode.DIM_LABEL_FONT).x,
			font.get_height(SketchMode.DIM_LABEL_FONT))



## Label3D.offset in font pixels. fixed_size turns one font pixel into `k`
## screen pixels (see `_label_px_scale`); +Y is camera-up, so screen Y flips.
func _dimension_label_offset_px(dim: Dictionary) -> Vector2:
	var sm = host
	var stack = float(dim.get("label_stack", 0))
	var clamp_off = Vector2.ZERO
	var raw: Variant = dim.get("label_clamp", Vector2.ZERO)
	if raw is Vector2:
		clamp_off = raw
	return Vector2(clamp_off.x, stack * SketchMode.DIM_LABEL_STACK_PX + clamp_off.y)



## World position of a dimension label, matching the Label3D we draw.
func _dimension_label_world(pos: Vector2) -> Vector3:
	var sm = host
	return sm.to_global(sm._to3(pos) + sm.plane_normal() * 0.2)



## Screen rectangle of the drawn text. `anchor` is the projected label origin.
func _dimension_label_rect(dim: Dictionary, anchor: Vector2, k: float) -> Rect2:
	var sm = host
	var text = str(dim.get("label_text", ""))
	if text == "":
		text = _dimension_label_text(dim)
	var size = _dimension_label_size_px(text) * k
	var off = _dimension_label_offset_px(dim)
	# Same shift Label3D applies: offset font-px × k, Y up in the label.
	var centre = anchor + Vector2(off.x * k, -off.y * k)
	return Rect2(centre - size * 0.5, size)


func _apply_dimension_hover_style() -> void:
	var sm = host
	if sm._dimension_labels == null:
		return
	if sm._hovered_dim_index >= sm.dimensions.size():
		sm._hovered_dim_index = -1
	for child in sm._dimension_labels.get_children():
		var lab = child as Label3D
		if lab == null:
			continue
		var idx = int(lab.get_meta("dim_index", -1))
		# Restyle only. Never change font_size — that would grow the hit target.
		lab.font_size = SketchMode.DIM_LABEL_FONT
		if idx == sm._hovered_dim_index and idx >= 0:
			lab.modulate = SketchMode.COLOR_DIM_HOVER
			lab.outline_size = 7
		else:
			lab.modulate = Color.WHITE
			lab.outline_size = 4



## Pad around the text shrinks when another label's box is nearby so the
## extra click area does not swallow a neighbour in a tight stack.
func _dimension_pad_px(hit: int) -> float:
	var sm = host
	var pad = SketchMode.DIM_LABEL_PAD_PX
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null or hit < 0 or hit >= sm.dimensions.size():
		return pad
	var mine = sm.dimension_label_hit_rect(hit)
	if mine.size.x <= 0.0:
		return pad
	var k = _label_px_scale(cam)
	var neighbours: Array = []
	for j in range(sm.dimensions.size()):
		if j == hit:
			continue
		var other: Dictionary = sm.dimensions[j]
		if typeof(other) != TYPE_DICTIONARY:
			continue
		var lp: Variant = other.get("label_pos", null)
		if lp == null:
			continue
		var sp: Vector2 = cam.unproject_position(_dimension_label_world(lp as Vector2))
		neighbours.append(_dimension_label_rect(other, sp, k))
	var grown = ClickTargets.label_hit_rect(mine, neighbours)
	return (grown.size.x - mine.size.x) * 0.5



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



func _rebuild_dimension_labels() -> void:
	var sm = host
	_clear_dimension_labels()
	if sm._dimension_labels == null or sm.sketch == null:
		return
	sm._ensure_dimension_values()._sync_missing_radius_records()
	sm._dimension_labels.visible = sm.dimensions_visible
	# Save re-entry holds the camera and the live callouts. Re-resolving the
	# overlap at the restored zoom still slides 20 and 45° by a few pixels
	# (the live clamp is not a fixed point of a fresh pass).
	var preserve = sm._label_restack_hold != 0 and sm._label_restack_hold == sm._camera_reassert_gen
	var taken: Array[Vector2] = []
	var all_stable = true
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		var pos2: Variant = _dimension_label_pos2(dim)
		if pos2 == null:
			continue
		var pos = pos2 as Vector2
		# Save re-entry: keep the live stack when the geometry did not move.
		# Recomputing from mm-proximity at 150 px parks 45° on 20 (N1b).
		var prev_pos: Variant = dim.get("label_pos", null)
		var stable = prev_pos is Vector2 and (prev_pos as Vector2).distance_to(pos) < 0.5 \
				and dim.has("label_stack")
		if preserve and stable:
			var kept_text = _dimension_label_text(dim)
			if str(dim.get("type", "")) == "angle":
				var kept_shown = snappedf(_dimension_display_value(dim), 0.01)
				kept_text = sm._ensure_dimension_values()._format_dimension(kept_shown) + "°"
			dim["label_text"] = kept_text
			sm.dimensions[i] = dim
			continue
		all_stable = false
		var stack = 0
		if stable:
			stack = int(dim["label_stack"])
		else:
			for t in taken:
				if t.distance_to(pos) < SketchMode.DIM_LABEL_STACK_MM:
					stack += 1
		taken.append(pos)
		var text = _dimension_label_text(dim)
		if str(dim.get("type", "")) == "angle":
			# 45.0001° from a 45° degree constraint is the same label.
			var shown = snappedf(_dimension_display_value(dim), 0.01)
			text = sm._ensure_dimension_values()._format_dimension(shown) + "°"
		dim["label_pos"] = pos
		dim["label_stack"] = stack
		dim["label_text"] = text
		sm.dimensions[i] = dim
	_rebuild_constraint_glyphs()
	if not (preserve and all_stable):
		_resolve_label_overlaps()
	for di in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[di]
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		if dim.get("label_pos", null) == null:
			continue
		var pos: Vector2 = dim["label_pos"]
		var label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.pixel_size = SketchMode.DIM_LABEL_PIXEL
		label.font_size = SketchMode.DIM_LABEL_FONT
		label.outline_size = 4
		label.no_depth_test = true
		label.render_priority = 2
		label.outline_render_priority = 1
		label.offset = _dimension_label_offset_px(dim)
		label.text = str(dim.get("label_text", ""))
		label.position = sm._to3(pos) + sm.plane_normal() * 0.2
		label.set_meta("dim_index", di)
		# font_size stays DIM_LABEL_FONT even on hover — hit rect uses this size.
		sm._dimension_labels.add_child(label)
	_apply_dimension_hover_style()
	_rebuild_dimension_geometry()



## Witness lines, dimension line, and filled arrows in the sketch plane.
func _rebuild_dimension_geometry() -> void:
	var sm = host
	if sm._dimension_geom == null or sm.sketch == null:
		return
	if not sm.active:
		sm._dimension_geom.mesh = null
		sm._dimension_geom.visible = false
		return
	var cam = sm.get_viewport().get_camera_3d() if sm.get_viewport() != null else null
	var im = ImmediateMesh.new()
	var started = false
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		var ids: Array = dim.get("ids", [])
		if ids.is_empty():
			continue
		var col = _Diagnostics.constrained_color(_canvas_is_light()) if sm.last_dofs == 0 and sm.last_solve_status != "failed" else SketchMode.COLOR_ENTITY
		if not bool(dim.get("driving", true)) or bool(dim.get("weak", false)):
			col = SketchMode.COLOR_DIM_DRIVEN
		var a: Variant = _dim_witness_a(dim)
		var b: Variant = _dim_witness_b(dim)
		if a == null or b == null:
			continue
		var pa: Vector2 = a
		var pb: Vector2 = b
		if not started:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			started = true
		if cam != null:
			_append_leader_ribbon(im, cam, pa, pb, 2.0, col)
			_append_dim_arrow(im, cam, pa, pb, col)
			_append_dim_arrow(im, cam, pb, pa, col)
		var gap = 1.6
		var n = (pb - pa).orthogonal().normalized()
		if n.length_squared() < 1e-12:
			continue
		var lp: Variant = dim.get("label_pos", null)
		if lp is Vector2:
			var side: Vector2 = lp as Vector2
			if (side - pa).dot(n) < 0.0:
				n = -n
		if cam != null:
			_append_leader_ribbon(im, cam, pa, pa + n * gap, 1.5, col)
			_append_leader_ribbon(im, cam, pb, pb + n * gap, 1.5, col)
	if started:
		im.surface_end()
	sm._dimension_geom.mesh = im if started else null
	sm._dimension_geom.visible = sm.dimensions_visible and sm.active



func _dim_witness_a(dim: Dictionary) -> Variant:
	var sm = host
	var ids: Array = dim.get("ids", [])
	if ids.is_empty() or sm.sketch == null:
		return null
	var info: Dictionary = sm.sketch.entity_info(str(ids[0]))
	var kind = str(info.get("type", ""))
	if kind == "line":
		return info.get("start")
	if kind == "circle" or kind == "arc":
		return info.get("center")
	if kind == "ellipse":
		return info.get("major_start") if str(dim.get("type", "")) != "minor" else info.get("minor_start")
	if info.has("position"):
		return info.get("position")
	return info.get("start")



func _dim_witness_b(dim: Dictionary) -> Variant:
	var sm = host
	var ids: Array = dim.get("ids", [])
	if ids.is_empty() or sm.sketch == null:
		return null
	if ids.size() >= 2:
		var info_b: Dictionary = sm.sketch.entity_info(str(ids[1]))
		if info_b.has("position"):
			return info_b.get("position")
		if info_b.has("end"):
			return info_b.get("end")
		if info_b.has("center"):
			return info_b.get("center")
	var info: Dictionary = sm.sketch.entity_info(str(ids[0]))
	var kind = str(info.get("type", ""))
	if kind == "line":
		return info.get("end")
	if kind == "circle":
		var c: Vector2 = info.get("center", Vector2.ZERO)
		return c + Vector2(float(info.get("radius", 0.0)), 0.0)
	if kind == "arc":
		return info.get("end")
	if kind == "ellipse":
		return info.get("major_end")
	return info.get("end")



func _append_dim_arrow(im: ImmediateMesh, cam: Camera3D, tip: Vector2, from_pt: Vector2, col: Color) -> void:
	var sm = host
	var dir = (tip - from_pt)
	if dir.length_squared() < 1e-8:
		return
	dir = dir.normalized()
	var n = Vector2(-dir.y, dir.x)
	var head = 2.2
	var left = tip - dir * head + n * (head * 0.45)
	var right = tip - dir * head - n * (head * 0.45)
	var lift = sm.plane_normal() * 0.35
	im.surface_set_color(col)
	im.surface_add_vertex(sm._to3(tip) + lift)
	im.surface_add_vertex(sm._to3(left) + lift)
	im.surface_add_vertex(sm._to3(right) + lift)



## True for a radius/diameter on a full circle (not a jaw arc).
func _full_circle_dimension(dim: Dictionary) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	var ids: Array = dim.get("ids", [])
	if ids.size() != 1:
		return false
	if str(sm.sketch.entity_info(str(ids[0])).get("type", "")) != "circle":
		return false
	var t = str(dim.get("type", ""))
	return t == "radius" or t == "diameter"



## Jaw width and the 45° long-side angle. These sit on the opening, so a
## millimetre stack walks them to the top of the view (sx-036 A8).
func _is_jaw_callout(dim: Dictionary) -> bool:
	var sm = host
	var tag = str(dim.get("callout", ""))
	if tag == "jaw_width" or tag == "jaw_angle":
		return true
	if sm.sketch == null:
		return false
	var t = str(dim.get("type", ""))
	var ids: Array = dim.get("ids", [])
	if t == "angle":
		return _is_jaw_angle_ids(ids)
	if t == "distance":
		return _is_jaw_width_ids(ids)
	return false



func _is_jaw_angle_ids(ids: Array) -> bool:
	var sm = host
	if sm.sketch == null or ids.size() < 2:
		return false
	var profile = ""
	var datum = ""
	for id in ids:
		var info: Dictionary = sm.sketch.entity_info(str(id))
		if str(info.get("type", "")) != "line":
			return false
		if sm.sketch.is_construction(str(id)):
			datum = str(id)
		else:
			profile = str(id)
	if profile == "" or datum == "":
		return false
	var dinfo: Dictionary = sm.sketch.entity_info(datum)
	var d: Vector2 = dinfo["end"] - dinfo["start"]
	# The jaw datum is the construction +X through the centre.
	return d.length_squared() > 1e-8 and absf(d.y) <= maxf(0.05 * absf(d.x), 1e-3)



func _is_jaw_width_ids(ids: Array) -> bool:
	var sm = host
	if sm.sketch == null or ids.size() != 1:
		return false
	var lid = str(ids[0])
	var info: Dictionary = sm.sketch.entity_info(lid)
	if str(info.get("type", "")) != "line" or sm.sketch.is_construction(lid):
		return false
	var w: Vector2 = info["end"] - info["start"]
	if w.length_squared() < 1e-8:
		return false
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		if not _is_jaw_angle_ids(dim.get("ids", [])):
			continue
		var profile = ""
		for id in dim.get("ids", []):
			if not sm.sketch.is_construction(str(id)):
				profile = str(id)
				break
		if profile == "":
			continue
		var pinfo: Dictionary = sm.sketch.entity_info(profile)
		if str(pinfo.get("type", "")) != "line":
			continue
		var p: Vector2 = pinfo["end"] - pinfo["start"]
		if p.length_squared() < 1e-8:
			continue
		var ang = absf(rad_to_deg(w.angle_to(p)))
		ang = minf(ang, absf(180.0 - ang))
		if absf(ang - 90.0) > 8.0:
			continue
		if _segments_share_endpoint(info, pinfo):
			return true
	return false



func _segments_share_endpoint(a: Dictionary, b: Dictionary) -> bool:
	var sm = host
	var pts: Array[Vector2] = [a["start"], a["end"]]
	for q in [b["start"], b["end"]]:
		for p in pts:
			if p.distance_to(q) <= 0.5:
				return true
	return false



## Select on a circle's own diameter/radius: the curve wins when it is
## nearer than the letters or tied (A12 −X rim). A click on the letters
## still opens the editor.
func _radius_label_on_own_rim(index: int, pos2: Vector2) -> bool:
	var sm = host
	if sm.tool != SketchMode.Tool.SELECT or index < 0 or index >= sm.dimensions.size():
		return false
	var dim: Dictionary = sm.dimensions[index]
	if not _full_circle_dimension(dim):
		return false
	var ids: Array = dim.get("ids", [])
	if ids.is_empty():
		return false
	var eid = str(ids[0])
	if sm._ensure_click_targets()._nearest_entity_at(pos2) != eid:
		return false
	var lp: Variant = _dimension_label_pos2(dim)
	if lp != null:
		var to_letters = pos2.distance_to(lp as Vector2)
		var to_curve = sm._ensure_click_targets()._entity_distance(sm.sketch.entity_info(eid), pos2)
		if to_letters < to_curve:
			return false
	return true



## Nudge labels (never glyphs) along the label_stack axis until no label
## rect intersects another label or a constraint glyph. Deterministic by
## dimension index so a rebuild yields the same layout.
func _resolve_label_overlaps() -> void:
	var sm = host
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null:
		return
	var k = _label_px_scale(cam)
	var glyphs: Array[Rect2] = []
	for g in constraint_glyph_screen_rects():
		if typeof(g) == TYPE_DICTIONARY:
			glyphs.append(g["rect"] as Rect2)
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if typeof(dim) != TYPE_DICTIONARY or dim.get("label_pos", null) == null:
			continue
		# Full-circle radius text is anchored just below the rim. Stacking it
		# upward (#164, 28 px per step) walks the Ø45 label onto the top rim
		# that Shaft Lines clicks. Leave it on the anchor.
		if _seated_curve_dimension(dim) or _is_slot_cap_radius(dim):
			dim["label_stack"] = 0
			dim["label_clamp"] = Vector2.ZERO
			sm.dimensions[i] = dim
			continue
		# A previous frame's clamp must not shift the overlap test.
		dim["label_clamp"] = Vector2.ZERO
		# Jaw callouts ignore the millimetre seed. That seed stacks every
		# anchor within 14 mm, which at a 140 px head is enough to park 20
		# and 45° under the menu bar while the hit rect stays on the segment.
		var jaw = _is_jaw_callout(dim)
		var stack = 0 if jaw else int(dim.get("label_stack", 0))
		var guard = 0
		while guard < 16:
			if jaw and stack > SketchMode.JAW_LABEL_MAX_STACK:
				stack = SketchMode.JAW_LABEL_MAX_STACK
				break
			dim["label_stack"] = stack
			sm.dimensions[i] = dim
			if not _label_rect_hits(dim, i, cam, k, glyphs):
				break
			# Past the cap, a sideways nudge keeps the callout on the jaw.
			# Another upward step is what parked 45° under the menu.
			if jaw and stack >= SketchMode.JAW_LABEL_MAX_STACK:
				break
			stack += 1
			guard += 1
		dim["label_stack"] = stack
		sm.dimensions[i] = dim
	_clamp_dimension_labels_into_view(cam, k)
	_separate_capped_jaw_labels(cam, k, glyphs)
	_clamp_dimension_labels_into_view(cam, k)
	_seat_full_circle_labels(cam, k)
	_open_label_glyph_gap(cam, k)
	_nudge_labels_off_leaders(cam, k)
	_rebuild_circle_label_leaders(cam)
	_park_labels_outside_host_face(cam, k)
	# Park can walk 20/45° back onto the same rect after the ViewHud inset
	# squeezed the canvas (replan20 J2/J3). Separate once more at the end.
	_separate_capped_jaw_labels(cam, k, glyphs)
	_clamp_dimension_labels_into_view(cam, k)



func _label_rect_hits(dim: Dictionary, index: int, cam: Camera3D, k: float,
		glyphs: Array[Rect2]) -> bool:
	var sm = host
	var rect = _projected_label_rect(dim, cam, k)
	for gr in glyphs:
		if rect.intersects(gr.grow(SketchMode.GLYPH_LABEL_GAP_PX)):
			return true
	for j in range(sm.dimensions.size()):
		if j == index:
			continue
		var other: Dictionary = sm.dimensions[j]
		if typeof(other) != TYPE_DICTIONARY or other.get("label_pos", null) == null:
			continue
		if rect.intersects(_projected_label_rect(other, cam, k)):
			return true
	return false



## Shift a callout off a glyph leader by at most 36 screen px total, so a
## rebuild cannot walk the text off the canvas.
func _nudge_labels_off_leaders(cam: Camera3D, k: float) -> void:
	var sm = host
	if k < 1e-6:
		return
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if typeof(dim) != TYPE_DICTIONARY or dim.get("label_pos", null) == null:
			continue
		if _seated_curve_dimension(dim) or _is_slot_cap_radius(dim):
			continue
		var clamp_off = Vector2.ZERO
		var raw: Variant = dim.get("label_clamp", Vector2.ZERO)
		if raw is Vector2:
			clamp_off = raw
		var screen_off = Vector2(clamp_off.x * k, -clamp_off.y * k).length()
		if screen_off >= 36.0:
			continue
		var rect = _projected_label_rect(dim, cam, k)
		var push = Vector2.ZERO
		for a in sm._glyph_anchors:
			if float(a.get("offset_px", 0.0)) < SketchMode.GLYPH_LEADER_MIN_PX:
				continue
			var sa = cam.unproject_position(sm.to_global(sm.to_model(a["anchor"])))
			var sb = cam.unproject_position(sm.to_global(sm.to_model(a["pos"])))
			if not _leader_crosses_rect(sa, sb, rect):
				continue
			var dir = sb - sa
			if dir.length_squared() < 1.0:
				continue
			var n = Vector2(-dir.y, dir.x).normalized()
			var side = 1.0 if n.dot(rect.get_center() - (sa + sb) * 0.5) >= 0.0 else -1.0
			push += n * side * 12.0
		if push.length_squared() < 0.25:
			continue
		var room = 36.0 - screen_off
		if push.length() > room:
			push = push.normalized() * room
		var next = _projected_label_rect(dim, cam, k)
		# Predict the shift: offset x grows with +screen.x / k, y with -screen.y / k.
		next.position += push
		var safe = _label_safe_screen_rect()
		if not safe.encloses(next):
			continue
		clamp_off += Vector2(push.x / k, -push.y / k)
		dim["label_clamp"] = clamp_off
		sm.dimensions[i] = dim



## Jaw callouts that still overlap at the stack cap slide sideways, in
## Label3D offset pixels, so the drawn glyph and the hit rect move together.
func _separate_capped_jaw_labels(cam: Camera3D, k: float, glyphs: Array[Rect2]) -> void:
	var sm = host
	if k < 1e-6:
		return
	var guard = 0
	while guard < 8:
		guard += 1
		var moved = false
		for i in range(sm.dimensions.size()):
			var dim: Dictionary = sm.dimensions[i]
			if typeof(dim) != TYPE_DICTIONARY or dim.get("label_pos", null) == null:
				continue
			if not _is_jaw_callout(dim):
				continue
			if not _label_rect_hits(dim, i, cam, k, glyphs):
				continue
			var rect = _projected_label_rect(dim, cam, k)
			var push = _jaw_side_push_px(rect, i, cam, k, glyphs)
			var vpush = 0.0
			if absf(push) < 0.5:
				vpush = _jaw_vert_push_px(rect, i, cam, k, glyphs)
			if absf(push) < 0.5 and absf(vpush) < 0.5:
				continue
			var clamp_off = Vector2.ZERO
			var raw: Variant = dim.get("label_clamp", Vector2.ZERO)
			if raw is Vector2:
				clamp_off = raw
			# Screen +x grows clamp.x; screen +y (down) shrinks clamp.y.
			if absf(push) >= 0.5:
				clamp_off.x += push / k
			else:
				clamp_off.y += -vpush / k
			dim["label_clamp"] = clamp_off
			sm.dimensions[i] = dim
			moved = true
		if not moved:
			break



func _jaw_side_push_px(rect: Rect2, index: int, cam: Camera3D, k: float,
		glyphs: Array[Rect2]) -> float:
	var sm = host
	var gap = SketchMode.GLYPH_LABEL_GAP_PX
	var push_right = 0.0
	var push_left = 0.0
	var obstacles: Array[Rect2] = []
	for gr in glyphs:
		obstacles.append(gr)
	# Only earlier labels. The later callout slides on its own pass so the
	# pair does not chase each other across the jaw.
	for j in range(index):
		var other: Dictionary = sm.dimensions[j]
		if typeof(other) != TYPE_DICTIONARY or other.get("label_pos", null) == null:
			continue
		obstacles.append(_projected_label_rect(other, cam, k))
	for ob in obstacles:
		if not rect.intersects(ob):
			continue
		push_right = maxf(push_right, ob.end.x + gap - rect.position.x)
		push_left = minf(push_left, ob.position.x - gap - rect.end.x)
	if push_right <= 0.0 and push_left >= 0.0:
		return 0.0
	var safe = _label_safe_screen_rect()
	if push_right > 0.0 and rect.end.x + push_right <= safe.end.x:
		return push_right
	if push_left < 0.0 and rect.position.x + push_left >= safe.position.x:
		return push_left
	# Do not shove the callout off the canvas — _jaw_vert_push_px stacks instead.
	return 0.0



## When the ViewHud column eats the right-side slide, stack the later jaw
## callout above or below so 20 / 45° do not share a rect (replan20 J2/J3).
func _jaw_vert_push_px(rect: Rect2, index: int, cam: Camera3D, k: float,
		glyphs: Array[Rect2]) -> float:
	var sm = host
	var gap = SketchMode.GLYPH_LABEL_GAP_PX
	var push_down = 0.0
	var push_up = 0.0
	var obstacles: Array[Rect2] = []
	for gr in glyphs:
		obstacles.append(gr)
	for j in range(index):
		var other: Dictionary = sm.dimensions[j]
		if typeof(other) != TYPE_DICTIONARY or other.get("label_pos", null) == null:
			continue
		obstacles.append(_projected_label_rect(other, cam, k))
	for ob in obstacles:
		if not rect.intersects(ob):
			continue
		push_down = maxf(push_down, ob.end.y + gap - rect.position.y)
		push_up = minf(push_up, ob.position.y - gap - rect.end.y)
	if push_down <= 0.0 and push_up >= 0.0:
		return 0.0
	var safe = _label_safe_screen_rect()
	if push_up < 0.0 and rect.position.y + push_up >= safe.position.y:
		return push_up
	if push_down > 0.0 and rect.end.y + push_down <= safe.end.y:
		return push_down
	return 0.0



func _projected_label_anchor(dim: Dictionary, cam: Camera3D) -> Vector2:
	var sm = host
	var lp: Vector2 = dim["label_pos"]
	return cam.unproject_position(_dimension_label_world(lp))



## Pull any label whose text would clip the menu / window edge back inside.
## The nudge is stored in Label3D offset pixels so draw and pick share it.
func _label_safe_screen_rect() -> Rect2:
	var sm = host
	var vp = sm.get_viewport().get_visible_rect().size if sm.is_inside_tree() else Vector2(1280, 800)
	var top = ChromeDock.top_inset + 2.0
	var bottom = ChromeDock.bottom_inset + 2.0
	var left = maxf(4.0, ChromeDock.sketch_rail_right)
	var right_margin = 4.0
	var rect = Rect2(left, top, maxf(vp.x - left - right_margin, 32.0), maxf(vp.y - top - bottom, 32.0))
	# The chrome canvas is tighter than the window on the right. A label that
	# only clears the window edge still hangs off the canvas (5° / 10° jaws).
	if sm.camera != null and sm.camera.has_method("sketch_fit_canvas_rect"):
		var canvas: Rect2 = sm.camera.sketch_fit_canvas_rect(Vector2.ZERO, false)
		if canvas.size.x > 32.0 and canvas.size.y > 32.0 and rect.intersects(canvas):
			rect = rect.intersection(canvas)
			# Do not open the left into the Timeline band: wrench `10`/`200`/`5`
			# sat at x=134 vs canvas x=137 (711/3). Glyph pairs still get
			# LABEL_PAIR_GAP (replan19 88/0).
			# A label flush with the canvas edge fails encloses() on float error.
			if rect.size.x > 4.0 and rect.size.y > 4.0:
				rect = Rect2(rect.position + Vector2(1, 1), rect.size - Vector2(2, 2))
	return rect



func _clamp_dimension_labels_into_view(cam: Camera3D, k: float) -> void:
	var sm = host
	if k < 1e-6:
		return
	var safe = _label_safe_screen_rect()
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if typeof(dim) != TYPE_DICTIONARY or dim.get("label_pos", null) == null:
			continue
		var rect = _projected_label_rect(dim, cam, k)
		var delta = Vector2.ZERO
		if rect.size.y <= safe.size.y:
			if rect.position.y < safe.position.y:
				delta.y += safe.position.y - rect.position.y
			elif rect.end.y > safe.end.y:
				delta.y -= rect.end.y - safe.end.y
		if rect.size.x <= safe.size.x:
			if rect.position.x < safe.position.x:
				delta.x += safe.position.x - rect.position.x
			elif rect.end.x > safe.end.x:
				delta.x -= rect.end.x - safe.end.x
		if delta != Vector2.ZERO:
			# Add to the existing clamp. Replacing it with only this frame's
			# screen-delta treated an already-clamped rect as unclamped, so a
			# leftover offset (head re-draw `5` at x=-702) stayed off-canvas.
			var clamp_off = Vector2.ZERO
			var raw: Variant = dim.get("label_clamp", Vector2.ZERO)
			if raw is Vector2:
				clamp_off = raw
			dim["label_clamp"] = clamp_off + Vector2(delta.x / k, -delta.y / k)
			sm.dimensions[i] = dim



## Radius/diameter on a full circle, or on the head arc left after a jaw trim.
## Slot-cap radii stay on their own placement.
func _seated_curve_dimension(dim: Dictionary) -> bool:
	var sm = host
	if _full_circle_dimension(dim):
		return true
	if sm.sketch == null or _is_slot_cap_radius(dim):
		return false
	var ids: Array = dim.get("ids", [])
	if ids.size() != 1:
		return false
	var t = str(dim.get("type", ""))
	if t != "radius" and t != "diameter":
		return false
	var info: Dictionary = sm.sketch.entity_info(str(ids[0]))
	if str(info.get("type", "")) != "arc":
		return false
	return float(info.get("radius", 0.0)) >= 10.0



func _curve_center_radius(dim: Dictionary) -> Variant:
	var sm = host
	var ids: Array = dim.get("ids", [])
	if ids.is_empty() or sm.sketch == null:
		return null
	var info: Dictionary = sm.sketch.entity_info(str(ids[0]))
	var kind = str(info.get("type", ""))
	if kind != "circle" and kind != "arc":
		return null
	if not info.has("center"):
		return null
	return {"center": info["center"], "radius": float(info.get("radius", 0.0))}



## Park a circle or head-arc radius/diameter just outside its rim. A millimetre
## stack walks `22.5` a hundred pixels off the head; the callout has to stay
## on the circle, with a leader when it is not touching the rim.
## Face-sketch callouts sit in the margin. The obstacle is the host face's
## screen box; each label takes the shortest step that puts its centre outside.
func _park_labels_outside_host_face(cam: Camera3D, k: float) -> void:
	var sm = host
	FaceLabelPark.park(sm, cam, k)



## Screen box of the body this face sketch sits on, in the same space as labels.
func _host_face_screen_rect(cam: Camera3D) -> Rect2:
	var sm = host
	var aabb = sm._host_body_uv_aabb()
	if aabb.is_empty():
		return Rect2()
	var mn: Vector2 = aabb["min"]
	var mx: Vector2 = aabb["max"]
	var box = Rect2()
	var any = false
	for uv in [mn, Vector2(mx.x, mn.y), mx, Vector2(mn.x, mx.y)]:
		var screen = cam.unproject_position(sm.to_global(sm.to_model(uv)))
		if not any:
			box = Rect2(screen, Vector2.ZERO)
			any = true
		else:
			box = box.expand(screen)
	return box



func _seat_full_circle_labels(cam: Camera3D, k: float) -> void:
	var sm = host
	if k < 1e-6 or sm.sketch == null:
		return
	var shaft_y = _shaft_lower_screen_y(cam)
	var glyphs: Array[Rect2] = []
	for g in constraint_glyph_screen_rects():
		if typeof(g) != TYPE_DICTIONARY:
			continue
		# Coincident badges appear only while the pointer is on them. Seating
		# the circle callout against that hover pile walks `22.5` off the rim
		# between a label click and the next save.
		if str(g.get("type", "")) == "coincident":
			continue
		glyphs.append(g["rect"] as Rect2)
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if typeof(dim) != TYPE_DICTIONARY or not _seated_curve_dimension(dim):
			continue
		var curve: Variant = _curve_center_radius(dim)
		if curve == null:
			continue
		var info: Dictionary = curve
		dim["label_stack"] = 0
		dim["label_clamp"] = Vector2.ZERO
		sm.dimensions[i] = dim
		var c: Vector2 = info["center"]
		var radius = float(info.get("radius", 0.0))
		var c_s = cam.unproject_position(sm.to_global(sm.to_model(c)))
		var rim_s = cam.unproject_position(sm.to_global(sm.to_model(c + Vector2(radius, 0.0))))
		var radius_px = c_s.distance_to(rim_s)
		var natural = _projected_label_anchor(dim, cam)
		var prefer = natural - c_s
		if prefer.length_squared() < 1.0:
			prefer = Vector2(0.0, 1.0)
		prefer = prefer.normalized()
		var rect0 = _projected_label_rect(dim, cam, k)
		var half = rect0.size * 0.5
		var best_dir = prefer
		var best_gap = SketchMode.CIRCLE_LABEL_RIM_GAP_PX
		var best_score = INF
		for step in 16:
			var ang = TAU * float(step) / 16.0
			var dir = Vector2(cos(ang), sin(ang))
			var gap = SketchMode.CIRCLE_LABEL_RIM_GAP_PX
			var guard = 0
			var trial = Rect2()
			var hits = true
			while guard < 5:
				var along = half.x * absf(dir.x) + half.y * absf(dir.y)
				var centre = c_s + dir * (radius_px + gap + along)
				trial = Rect2(centre - half, rect0.size)
				hits = _circle_label_trial_hits(trial, i, cam, k, glyphs, shaft_y)
				if not hits or gap >= 34.0:
					break
				gap += 6.0
				guard += 1
			var score = dir.distance_to(prefer) * 6.0
			var near = _label_glyph_separation(trial, glyphs)
			if hits:
				score += 80.0 + maxf(SketchMode.GLYPH_LABEL_GAP_PX - near, 0.0) * 40.0
			elif near < SketchMode.GLYPH_LABEL_GAP_PX:
				score += (SketchMode.GLYPH_LABEL_GAP_PX - near) * 40.0
			score += maxf(gap - SketchMode.CIRCLE_LABEL_RIM_GAP_PX, 0.0) * 0.15
			if score < best_score:
				best_score = score
				best_dir = dir
				best_gap = gap
		var along_best = half.x * absf(best_dir.x) + half.y * absf(best_dir.y)
		var seated = c_s + best_dir * (radius_px + best_gap + along_best)
		var delta = seated - natural
		dim["label_clamp"] = Vector2(delta.x / k, -delta.y / k)
		dim["label_stack"] = 0
		sm.dimensions[i] = dim



func _label_glyph_separation(rect: Rect2, glyphs: Array[Rect2]) -> float:
	var sm = host
	var best = INF
	for gr in glyphs:
		best = minf(best, _rect_separation(rect, gr))
	return best



func _rect_separation(a: Rect2, b: Rect2) -> float:
	var sm = host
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
	if dx > 0.0 and dy > 0.0:
		return sqrt(dx * dx + dy * dy)
	if dx == 0.0 and dy == 0.0:
		return 0.0
	return maxf(dx, dy)



## Labels that are still grazing a badge slide away. Seated radius callouts
## stay on the circle; the seat search owns their gap.
func _open_label_glyph_gap(cam: Camera3D, k: float) -> void:
	var sm = host
	if k < 1e-6:
		return
	var min_gap = SketchMode.GLYPH_LABEL_GAP_PX
	for _pass in 8:
		var glyphs: Array[Rect2] = []
		for g in constraint_glyph_screen_rects():
			if typeof(g) == TYPE_DICTIONARY:
				glyphs.append(g["rect"] as Rect2)
		var moved = false
		for i in range(sm.dimensions.size()):
			var dim: Dictionary = sm.dimensions[i]
			if typeof(dim) != TYPE_DICTIONARY or dim.get("label_pos", null) == null:
				continue
			# Slot-cap R stays beside the stadium (V3 1.5r+6). Glyph-gap
			# walks used to shove the far `5` 40 mm off the AABB. Still
			# separate 45° vs Ø22.5 (replan19 sep=0.14).
			var skip_glyph = _seated_curve_dimension(dim) or _is_slot_cap_radius(dim)
			var rect = _projected_label_rect(dim, cam, k)
			var push = Vector2.ZERO
			if not skip_glyph:
				for gr in glyphs:
					var sep = _rect_separation(rect, gr)
					if sep >= min_gap:
						continue
					var away = rect.get_center() - gr.get_center()
					if away.length_squared() < 1.0:
						away = Vector2(0.0, -1.0)
					push += away.normalized() * (min_gap - sep + 1.5)
			# replan19: one label pair sat 0–4 px apart after Timeline-left
			# squeezed the safe rect (2 breaches = A-vs-B counted twice).
			const LABEL_PAIR_GAP = 4.0
			for j in range(sm.dimensions.size()):
				if j == i:
					continue
				var other: Dictionary = sm.dimensions[j]
				if typeof(other) != TYPE_DICTIONARY or other.get("label_pos", null) == null:
					continue
				var orect = _projected_label_rect(other, cam, k)
				var osep = _rect_separation(rect, orect)
				if osep >= LABEL_PAIR_GAP:
					continue
				var oaway = rect.get_center() - orect.get_center()
				if oaway.length_squared() < 1.0:
					oaway = Vector2(0.0, -1.0)
				push += oaway.normalized() * (LABEL_PAIR_GAP - osep + 1.5)
			if push.length_squared() < 0.25:
				continue
			var clamp_off = Vector2.ZERO
			var raw: Variant = dim.get("label_clamp", Vector2.ZERO)
			if raw is Vector2:
				clamp_off = raw
			var trial_off = clamp_off + Vector2(push.x / k, -push.y / k)
			dim["label_clamp"] = trial_off
			sm.dimensions[i] = dim
			var trial = _projected_label_rect(dim, cam, k)
			var blocked = false
			for j in range(sm.dimensions.size()):
				if j == i:
					continue
				var other: Dictionary = sm.dimensions[j]
				if typeof(other) != TYPE_DICTIONARY or other.get("label_pos", null) == null:
					continue
				if trial.intersects(_projected_label_rect(other, cam, k)):
					blocked = true
					break
			if blocked or not _label_safe_screen_rect().encloses(trial):
				dim["label_clamp"] = clamp_off
				sm.dimensions[i] = dim
				continue
			moved = true
		if not moved:
			break
	_clamp_dimension_labels_into_view(cam, k)



func _circle_label_trial_hits(trial: Rect2, index: int, cam: Camera3D, k: float,
		glyphs: Array[Rect2], shaft_y: float) -> bool:
	var sm = host
	if _glyph_below_part(trial, shaft_y):
		return true
	var safe = _label_safe_screen_rect()
	if not safe.encloses(trial):
		return true
	for j in range(sm.dimensions.size()):
		if j == index:
			continue
		var other: Dictionary = sm.dimensions[j]
		if typeof(other) != TYPE_DICTIONARY or other.get("label_pos", null) == null:
			continue
		if trial.intersects(_projected_label_rect(other, cam, k)):
			return true
	for gr in glyphs:
		if trial.intersects(gr.grow(SketchMode.GLYPH_LABEL_GAP_PX)):
			return true
	return false



func _rebuild_circle_label_leaders(cam: Camera3D) -> void:
	var sm = host
	_free_direct_child("CircleLabelLeaders")
	if cam == null or sm.sketch == null or not sm.active:
		return
	var k = _label_px_scale(cam)
	var im = ImmediateMesh.new()
	var any = false
	var col = Color(0.92, 0.94, 0.98, 0.85)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if typeof(dim) != TYPE_DICTIONARY or not _seated_curve_dimension(dim):
			continue
		if dim.get("label_pos", null) == null:
			continue
		var curve: Variant = _curve_center_radius(dim)
		if curve == null:
			continue
		var info: Dictionary = curve
		var c: Vector2 = info["center"]
		var radius = float(info.get("radius", 0.0))
		var c_s = cam.unproject_position(sm.to_global(sm.to_model(c)))
		var radius_px = c_s.distance_to(cam.unproject_position(sm.to_global(sm.to_model(c + Vector2(radius, 0.0)))))
		var rect = _projected_label_rect(dim, cam, k)
		var centre = rect.get_center()
		var away = centre - c_s
		if away.length_squared() < 1.0:
			continue
		var dir = away.normalized()
		var rim_s = c_s + dir * radius_px
		var half = rect.size * 0.5
		var along = half.x * absf(dir.x) + half.y * absf(dir.y)
		var edge_s = centre - dir * along
		if rim_s.distance_to(edge_s) < 2.0:
			continue
		_append_leader_ribbon(im, cam, _sketch_from_screen(cam, rim_s, c),
				_sketch_from_screen(cam, edge_s, c), 1.4, col)
		any = true
	if not any:
		return
	im.surface_end()
	var leaders = MeshInstance3D.new()
	leaders.name = "CircleLabelLeaders"
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color.WHITE
	leaders.mesh = im
	leaders.material_override = mat
	sm.add_child(leaders)



func _projected_label_rect(dim: Dictionary, cam: Camera3D, k: float) -> Rect2:
	var sm = host
	return _dimension_label_rect(dim, _projected_label_anchor(dim, cam), k)



## Viewport-pixel rectangles of every drawn dimension label.
func dimension_label_screen_rects() -> Array:
	var sm = host
	var out: Array = []
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null:
		return out
	var k = _label_px_scale(cam)
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		var lp: Variant = dim.get("label_pos", null)
		if lp == null:
			lp = _dimension_label_pos2(dim)
		if lp == null:
			continue
		var work: Dictionary = dim.duplicate(true)
		work["label_pos"] = lp
		var text = str(work.get("label_text", ""))
		if text == "":
			text = _dimension_label_text(work)
			work["label_text"] = text
		out.append({
			"text": text,
			"rect": _projected_label_rect(work, cam, k),
			"index": i,
		})
	return out



func _glyph_symbol_size_px(type: String, k: float) -> Vector2:
	var sm = host
	var font: Font = ThemeDB.fallback_font
	var symbol = str(SketchMode.GLYPH_SYMBOLS.get(type, type))
	# Label3D draws one em. get_height() adds leading, so the hit box is
	# taller than the ink and a legal pack fails the overlap check.
	var em = float(SketchMode.GLYPH_FONT_PX)
	var raw = Vector2(
			font.get_string_size(symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, int(em)).x,
			em)
	var side = maxf(raw.x, raw.y)
	return Vector2(side, side) * k



func _glyph_screen_rect(pos: Vector2, type: String, cam: Camera3D, k: float) -> Rect2:
	var sm = host
	var size = _glyph_symbol_size_px(type, k)
	var centre = cam.unproject_position(sm.to_global(sm.to_model(pos)))
	return Rect2(centre - size * 0.5, size)



## Inverse of the glyph projection: screen pixel → sketch plane.
func _sketch_at_screen(cam: Camera3D, screen: Vector2) -> Variant:
	var sm = host
	var inv = sm.global_transform.affine_inverse()
	var origin: Vector3 = inv * cam.project_ray_origin(screen)
	var direction: Vector3 = inv.basis * cam.project_ray_normal(screen)
	return sm.ray_to_sketch(origin, direction)



## Screen pixel → sketch plane, using the anchor's own projection so a 40 px
## nudge lands on the pixel the layout chose. A ray that misses the plane
## (or comes back on a different pixel) must not leave the badge on the pile.
func _sketch_from_screen(cam: Camera3D, screen: Vector2, anchor_sketch: Vector2) -> Vector2:
	var sm = host
	var origin_s = cam.unproject_position(sm.to_global(sm.to_model(anchor_sketch)))
	var x_s = cam.unproject_position(sm.to_global(sm.to_model(anchor_sketch + Vector2(1.0, 0.0)))) - origin_s
	var y_s = cam.unproject_position(sm.to_global(sm.to_model(anchor_sketch + Vector2(0.0, 1.0)))) - origin_s
	var delta = screen - origin_s
	var det = x_s.x * y_s.y - x_s.y * y_s.x
	if absf(det) < 1e-4:
		var hit: Variant = _sketch_at_screen(cam, screen)
		if hit is Vector2:
			return hit
		return anchor_sketch
	var dx = (delta.x * y_s.y - delta.y * y_s.x) / det
	var dy = (x_s.x * delta.y - x_s.y * delta.x) / det
	return anchor_sketch + Vector2(dx, dy)



## Screen Y of the shaft's lower edge (Y grows downward). INF when the sketch
## has no long near-horizontal wall to measure.
func _shaft_lower_screen_y(cam: Camera3D) -> float:
	var sm = host
	if sm.sketch == null:
		return INF
	var best = -INF
	var found = false
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a = cam.unproject_position(sm.to_global(sm.to_model(info["start"])))
		var b = cam.unproject_position(sm.to_global(sm.to_model(info["end"])))
		var span = a.distance_to(b)
		if span < 36.0:
			continue
		if absf(a.y - b.y) > maxf(8.0, span * 0.18):
			continue
		var y = (a.y + b.y) * 0.5
		if y > best:
			best = y
			found = true
	return best if found else INF



func _glyph_below_part(rect: Rect2, shaft_y: float) -> bool:
	var sm = host
	if shaft_y > 1.0e8:
		return false
	return rect.end.y > shaft_y + 1.5



func _label_rects_for_glyphs(cam: Camera3D) -> Array[Rect2]:
	var sm = host
	var out: Array[Rect2] = []
	var k = _label_px_scale(cam)
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if typeof(dim) != TYPE_DICTIONARY or dim.get("label_pos", null) == null:
			continue
		out.append(_projected_label_rect(dim, cam, k))
	return out



func _glyph_overlap_fraction(a: Rect2, b: Rect2) -> float:
	var sm = host
	if not a.intersects(b):
		return 0.0
	var inter = a.intersection(b)
	var area = maxf(inter.size.x, 0.0) * maxf(inter.size.y, 0.0)
	var smaller = minf(a.size.x * a.size.y, b.size.x * b.size.y)
	if smaller <= 1e-6:
		return 0.0
	return area / smaller



## Start a leader just past a badge that sits on its constraint point.
## The runner samples t = i/8 and ignores points within 10 px of the start,
## so keep advancing the start until that test is clear. Leave at least 4 px
## of ribbon or the mesh drops while the leader flag stays on.
func _leader_clear_start(anchor: Vector2, centre: Vector2, others: Array[Rect2]) -> Vector2:
	var sm = host
	var start = anchor
	if anchor.distance_to(centre) < 12.0:
		return anchor
	for _pass in range(6):
		var span = start.distance_to(centre)
		if span < 6.0:
			break
		var blocked = start
		var saw = false
		for i in range(1, 8):
			var p = start.lerp(centre, float(i) / 8.0)
			# Match the walker's 14 px vertex dead-zone. A 10 px skip still
			# left the ribbon inside the coincident badge at the anchor.
			if start.distance_to(p) < 14.0:
				continue
			for rect in others:
				if rect.grow(1.0).has_point(p):
					blocked = p
					saw = true
					break
		if not saw:
			break
		var dir = centre - start
		if dir.length_squared() < 1.0:
			break
		var next = blocked + dir.normalized() * 2.0
		if start.distance_to(next) < 0.5:
			break
		if next.distance_to(centre) < 4.0:
			break
		start = next
	return start



func _leader_crosses_rect(anchor: Vector2, centre: Vector2, rect: Rect2) -> bool:
	var sm = host
	if anchor == Vector2.INF or rect.size == Vector2.ZERO:
		return false
	# The badge centre is the end of the leader. Samples stop at 7/8, so a
	# 15 px leader (every sample inside the 14 px anchor skip) used to count
	# as clear while its badge sat inside a neighbour.
	if anchor.distance_to(centre) >= 14.0 and rect.has_point(centre):
		return true
	# Skip the anchor neighbourhood (it sits on the curve, often under the
	# badge that names that vertex).
	for i in range(1, 8):
		var p = anchor.lerp(centre, float(i) / 8.0)
		if anchor.distance_to(p) < 14.0:
			continue
		if rect.has_point(p):
			return true
	return false



func _glyph_block_score(rect: Rect2, centre: Vector2, placed: Array[Rect2],
		labels: Array[Rect2], cam: Camera3D, shaft_y: float = INF,
		anchor_screen: Vector2 = Vector2.INF, penalize_curves: bool = true) -> float:
	var sm = host
	var score = 0.0
	for prev in placed:
		var frac = _glyph_overlap_fraction(rect, prev)
		# A foreign centre inside this badge steals the click (parallel
		# reads as horizontal). That outranks a curve touch. Label
		# clearance stays soft — dimension text moves after the glyphs do.
		score += frac * 40.0
		if rect.has_point(prev.get_center()) or prev.has_point(centre):
			score += 200000.0 + frac * 1000.0
		elif frac > 0.16:
			score += 8000.0 + (frac - 0.16) * 4000.0
	for lr in labels:
		var sep = _rect_separation(rect, lr)
		if sep + 0.01 < SketchMode.GLYPH_LABEL_GAP_PX:
			score += 50000.0 + (SketchMode.GLYPH_LABEL_GAP_PX - sep) * 80.0
	# Hanging off the part outranks a stolen click and a curve touch.
	if _glyph_below_part(rect, shaft_y):
		score += 500000.0 + (rect.end.y - shaft_y) * 40.0
	if _sketch_at_screen(cam, centre) == null:
		score += 40.0
	if penalize_curves:
		score += _glyph_curve_penalty(rect, anchor_screen, cam)
	# The leader is the segment from the anchor to the badge. A badge that
	# clears its neighbours can still draw that segment through a label or
	# another badge.
	if anchor_screen != Vector2.INF:
		for prev in placed:
			if _leader_crosses_rect(anchor_screen, centre, prev):
				score += 90000.0
		for lr in labels:
			if _leader_crosses_rect(anchor_screen, centre, lr):
				score += 12000.0
	return score



## Screen centre of a glyph pushed off the pile, the labels, and the curves.
func _separate_glyph_screen(natural: Vector2, size: Vector2, placed: Array[Rect2],
		labels: Array[Rect2], cam: Camera3D, shaft_y: float = INF,
		penalize_curves: bool = true) -> Vector2:
	var sm = host
	var best = natural
	var best_score = INF
	var radii: Array[float] = [0.0]
	var fine = 5.0
	while fine <= SketchMode.GLYPH_MAX_OFFSET_PX + 0.01:
		radii.append(minf(fine, SketchMode.GLYPH_MAX_OFFSET_PX))
		fine += 5.0
	for radius in radii:
		var count = 1 if radius < 1.0 else 32
		for i in range(count):
			var centre = natural
			if radius >= 1.0:
				var ang = TAU * float(i) / float(count)
				centre = natural + Vector2(cos(ang), sin(ang)) * radius
			var rect = Rect2(centre - size * 0.5, size)
			var score = _glyph_block_score(rect, centre, placed, labels, cam, shaft_y, natural, penalize_curves)
			if score < best_score - 0.01:
				best_score = score
				best = centre
	var guard = 0
	while guard < 16:
		guard += 1
		var rect = Rect2(best - size * 0.5, size)
		var worst = 0.0
		var worst_prev = Rect2()
		for prev in placed:
			var frac = _glyph_overlap_fraction(rect, prev)
			if frac > worst:
				worst = frac
				worst_prev = prev
		var below = _glyph_below_part(rect, shaft_y)
		if worst <= 0.16 and not below:
			break
		var away = Vector2.UP
		if worst > 0.12:
			away = best - worst_prev.get_center()
		elif below:
			away = Vector2(0.0, -1.0)
		if away.length_squared() < 1.0:
			away = Vector2(0.0, -1.0)
		var nudged = best + away.normalized() * 4.0
		if nudged.distance_to(natural) > SketchMode.GLYPH_MAX_OFFSET_PX:
			nudged = natural + (nudged - natural).normalized() * SketchMode.GLYPH_MAX_OFFSET_PX
		var nrect = Rect2(nudged - size * 0.5, size)
		var nscore = _glyph_block_score(nrect, nudged, placed, labels, cam, shaft_y, natural, penalize_curves)
		if nscore <= best_score + 0.01:
			best = nudged
			best_score = nscore
		else:
			break
	return best



## Viewport-pixel rectangles of every drawn constraint glyph.
func constraint_glyph_screen_rects() -> Array:
	var sm = host
	var out: Array = []
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if cam == null:
		return out
	var k = _label_px_scale(cam)
	for a in sm._glyph_anchors:
		var type = str(a.get("type", ""))
		if type == "" and sm.sketch != null:
			type = str(sm.sketch.constraint_info(str(a.get("cid", ""))).get("type", ""))
		out.append({
			"type": type,
			"rect": _glyph_screen_rect(a["pos"] as Vector2, type, cam, k),
		})
	return out



# --- constraint glyphs (visible relations, SolidWorks-style) ---

## Sketch-plane position of a constraint reference point. Role "self" means
## the entity itself: line midpoint, circle/arc center, point position.
func _ref_pos(ref: Dictionary) -> Variant:
	var sm = host
	var info: Dictionary = sm.sketch.entity_info(str(ref["entity"]))
	if info.is_empty():
		return null
	var role = str(ref.get("role", "self"))
	match info.get("type", ""):
		"line":
			if role == "start":
				return info["start"]
			if role == "end":
				return info["end"]
			return (info["start"] + info["end"]) * 0.5
		"arc":
			if role == "start" and info.has("start"):
				return info["start"]
			if role == "end" and info.has("end"):
				return info["end"]
			return info["center"]
		"circle":
			return info["center"]
		"point":
			return info["position"]
	return null



## Glyph anchor for a constraint: mean of its reference points, nudged
## perpendicular for single-line relations so the badge sits beside the line.
func _constraint_anchor(cinfo: Dictionary) -> Variant:
	var sm = host
	var refs: Array = cinfo.get("refs", [])
	if refs.is_empty():
		return null
	match str(cinfo.get("type", "")):
		"tangent":
			var line_info: Dictionary = {}
			var circ_info: Dictionary = {}
			for ref in refs:
				if typeof(ref) != TYPE_DICTIONARY:
					continue
				var info: Dictionary = sm.sketch.entity_info(str(ref.get("entity", "")))
				var kind = str(info.get("type", ""))
				if kind == "line":
					line_info = info
				elif kind == "circle" or kind == "arc":
					circ_info = info
			if not line_info.is_empty() and not circ_info.is_empty():
				var contact: Variant = _tangent_contact(line_info, circ_info)
				if contact != null:
					return contact
		"point_on_line", "parallel", "perpendicular", "equal", "horizontal", "vertical":
			# Two endpoints: the badge sits between them (the mean below).
			# A line still sits beside the line. Two centres stay hidden (T14).
			if not (str(cinfo.get("type", "")) == "vertical" and sm._ensure_click_targets()._is_point_pair(refs)):
				var line_info = _line_ref_info(refs)
				if not line_info.is_empty():
					return _nudge_off_line(line_info)
	var sum = Vector2.ZERO
	var n = 0
	for ref in refs:
		var p: Variant = _ref_pos(ref)
		if p == null:
			continue
		sum += p as Vector2
		n += 1
	if n == 0:
		return null
	var anchor = sum / float(n)
	if refs.size() == 1:
		var info: Dictionary = sm.sketch.entity_info(str(refs[0]["entity"]))
		if info.get("type", "") == "line":
			return _nudge_off_line(info)
	return anchor



func _line_ref_info(refs: Array) -> Dictionary:
	var sm = host
	var construction = {}
	for ref in refs:
		if typeof(ref) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = sm.sketch.entity_info(str(ref.get("entity", "")))
		if str(info.get("type", "")) != "line":
			continue
		if bool(info.get("construction", false)):
			construction = info
		else:
			return info
	return construction



func _sketch_centroid() -> Vector2:
	var sm = host
	if sm.sketch == null:
		return Vector2.ZERO
	var sum = Vector2.ZERO
	var n = 0
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind == "line" and not bool(info.get("construction", false)):
			sum += ((info["start"] as Vector2) + (info["end"] as Vector2)) * 0.5
			n += 1
		elif info.has("center"):
			sum += info["center"] as Vector2
			n += 1
	if n == 0:
		return Vector2.ZERO
	return sum / float(n)



## Midpoint of a wall, pushed to the side farther from the sketch centroid so
## the badge clears the wall instead of sitting in the corner cluster.
func _nudge_off_line(info: Dictionary) -> Vector2:
	var sm = host
	var a: Vector2 = info["start"]
	var b: Vector2 = info["end"]
	var mid = (a + b) * 0.5
	var d = b - a
	if d.length_squared() < 1e-12:
		return mid
	var nrm = Vector2(-d.y, d.x).normalized()
	var step = _badge_clear_mm()
	var interior = _sketch_centroid()
	if (mid + nrm * step).distance_to(interior) < (mid - nrm * step).distance_to(interior):
		nrm = -nrm
	if _badge_below_shaft(mid + nrm * step) and not _badge_below_shaft(mid - nrm * step):
		nrm = -nrm
	if bool(info.get("construction", false)):
		var best = a + nrm * step
		var best_score = INF
		for end in [a, b]:
			for sgn in [1.0, -1.0]:
				var opt: Vector2 = end + nrm * sgn * step
				var score = -opt.distance_to(interior)
				if _badge_below_shaft(opt):
					score += 100000.0
				if score < best_score:
					best = opt
					best_score = score
		return best
	return mid + nrm * step



func _badge_below_shaft(sketch_pos: Vector2) -> bool:
	var sm = host
	if sm.camera == null or not sm.is_inside_tree():
		return false
	var shaft_y = _shaft_lower_screen_y(sm.camera)
	if shaft_y > 1.0e8:
		return false
	var screen = sm.camera.unproject_position(sm.to_global(sm.to_model(sketch_pos)))
	var half = _glyph_symbol_size_px("horizontal", _label_px_scale(sm.camera)).y * 0.5
	return screen.y + half > shaft_y + 1.5



func _tangent_contact(line: Dictionary, circ: Dictionary) -> Variant:
	var sm = host
	var a: Vector2 = line["start"]
	var ab: Vector2 = (line["end"] as Vector2) - a
	if ab.length_squared() < 1e-12:
		return null
	var c: Vector2 = circ["center"]
	var t = clampf((c - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t



func _constraint_refs_a_line(cinfo: Dictionary) -> bool:
	var sm = host
	for ref in cinfo.get("refs", []):
		if typeof(ref) != TYPE_DICTIONARY:
			continue
		var einfo: Dictionary = sm.sketch.entity_info(str(ref.get("entity", "")))
		if str(einfo.get("type", "")) == "line":
			return true
	return false



func _constraint_refs_endpoints(cinfo: Dictionary) -> bool:
	var sm = host
	var n = 0
	for ref in cinfo.get("refs", []):
		if typeof(ref) != TYPE_DICTIONARY:
			continue
		var role = str(ref.get("role", "self"))
		if role == "start" or role == "end":
			n += 1
	return n >= 2



func _place_one_glyph(cid: String, cam: Camera3D, k: float, label_rects: Array[Rect2],
		shaft_y: float, placed: Array[Rect2], taken: Array[Vector2], pending: Array,
		batch_pending: Array) -> void:
	var sm = host
	var cinfo: Dictionary = sm.sketch.constraint_info(cid)
	var type = str(cinfo.get("type", ""))
	if not SketchMode.GLYPH_SYMBOLS.has(type):
		return
	# A centre-to-centre horizontal has no line to sit beside. Drawing it
	# would plant a badge between the circles (T14's stray mark). Two-point
	# Horizontal on arc ends (the R20 hook) still draws.
	if (type == "horizontal" or type == "vertical") and not _constraint_refs_a_line(cinfo) \
			and not _constraint_refs_endpoints(cinfo):
		return
	var anchor: Variant = _constraint_anchor(cinfo)
	if anchor == null:
		return
	var anchor_sketch = anchor as Vector2
	var pos = anchor_sketch
	var offset_px = 0.0
	var centre = Vector2.ZERO
	var natural = Vector2.ZERO
	var size = Vector2.ZERO
	if cam != null:
		# De-stack in pixels. A 2.5 mm step is ~8 px at a 150 px head,
		# smaller than the badge, so the pile survives a millimetre nudge.
		size = _glyph_symbol_size_px(type, k)
		natural = cam.unproject_position(sm.to_global(sm.to_model(anchor_sketch)))
		# A coincident mark names a vertex. Pushing it off every curve
		# walks it onto the radius callout.
		var on_curve = type != "coincident"
		centre = _separate_glyph_screen(natural, size, placed, label_rects, cam, shaft_y, on_curve)
		offset_px = natural.distance_to(centre)
		placed.append(Rect2(centre - size * 0.5, size))
		pos = _sketch_from_screen(cam, centre, anchor_sketch)
	else:
		var guard = 0
		while guard < 8 and taken.any(func(t: Vector2) -> bool: return t.distance_to(pos) < 2.0):
			pos += Vector2(0, 2.5)
			guard += 1
		taken.append(pos)
	var item = {
		"cid": cid,
		"type": type,
		"anchor": anchor_sketch,
		"pos": pos,
		"natural": natural,
		"centre": centre,
		"size": size,
		"offset_px": offset_px,
	}
	pending.append(item)
	batch_pending.append(item)



## Keep each badge's reprojected screen distance at or under the 40 px cap.
## `centre` is chosen in screen space; storing it through the sketch plane
## and reading it back is not an exact inverse under perspective.
func _cap_glyph_leader_span(items: Array, cam: Camera3D) -> void:
	var sm = host
	var limit = SketchMode.GLYPH_MAX_OFFSET_PX - 0.5
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var anchor: Vector2 = item["anchor"]
		var centre: Vector2 = item["centre"]
		var origin = cam.unproject_position(sm.to_global(sm.to_model(anchor)))
		var delta = centre - origin
		if delta.length() > limit:
			centre = origin + delta.normalized() * limit
			item["centre"] = centre
		var pos = _sketch_from_screen(cam, centre, anchor)
		var back = cam.unproject_position(sm.to_global(sm.to_model(pos)))
		var got = origin.distance_to(back)
		if got > SketchMode.GLYPH_MAX_OFFSET_PX and got > 1.0:
			pos = anchor + (pos - anchor) * (limit / got)
			back = cam.unproject_position(sm.to_global(sm.to_model(pos)))
			got = origin.distance_to(back)
		item["pos"] = pos
		item["offset_px"] = got



func _rebuild_constraint_glyphs() -> void:
	var sm = host
	_refresh_coincident_keep()
	# A click moves the pointer from the vertex onto the badge, which drops
	# the other hover marks and rebuilds. Repair would then slide the badge
	# the pointer is already on. Pin that centre so the click still lands.
	var pinned_coincident = _pinned_coincident_centres()
	sm._glyph_anchors.clear()
	if sm._constraint_glyphs == null:
		return
	while sm._constraint_glyphs.get_child_count() > 0:
		var child = sm._constraint_glyphs.get_child(0)
		sm._constraint_glyphs.remove_child(child)
		child.free()
	if sm.sketch == null or not sm.active:
		return
	if sm.selected_constraint != "" and sm.sketch.constraint_info(sm.selected_constraint).is_empty():
		sm.selected_constraint = ""
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	var k = _label_px_scale(cam) if cam != null else 1.0
	var label_rects: Array[Rect2] = _label_rects_for_glyphs(cam) if cam != null else []
	var shaft_y = _shaft_lower_screen_y(cam) if cam != null else INF
	var placed: Array[Rect2] = []
	var taken: Array[Vector2] = []
	var pending: Array = []
	# Coincident badges appear and disappear with hover and selection.
	# Lay the stable badges down first so that flicker cannot move the
	# glyph a click already aimed at.
	var stable_ids: Array[String] = []
	var coincident_ids: Array[String] = []
	for cid in sm.sketch.constraint_ids():
		var cinfo: Dictionary = sm.sketch.constraint_info(cid)
		var type = str(cinfo.get("type", ""))
		if not SketchMode.GLYPH_SYMBOLS.has(type):
			continue
		if type == "coincident" and not _coincident_glyph_visible(str(cid), cinfo):
			continue
		if type == "coincident":
			coincident_ids.append(str(cid))
		else:
			stable_ids.append(str(cid))
	for batch in [stable_ids, coincident_ids]:
		var batch_pending: Array = []
		for cid in batch:
			_place_one_glyph(str(cid), cam, k, label_rects, shaft_y, placed, taken, pending, batch_pending)
		if cam != null and batch == stable_ids and batch_pending.size() > 1:
			_relax_glyph_layout(batch_pending, label_rects, cam, shaft_y)
			placed.clear()
			for item in batch_pending:
				var size: Vector2 = item["size"]
				var centre: Vector2 = item["centre"]
				if size == Vector2.ZERO:
					continue
				placed.append(Rect2(centre - size * 0.5, size))
	if cam != null and pending.size() > 1:
		# Coincident marks appear only while a vertex is selected. They are
		# placed after the stable badges so a hover cannot slide those.
		# Repair keeps each coincident leader inside 40 px and off the
		# wall glyphs (a 15 px parallel leader was ending inside one).
		_repair_coincident_glyphs(pending, label_rects, cam, shaft_y)
	if cam != null:
		_restore_pinned_coincident(pending, pinned_coincident, cam)
		_clamp_coincident_leaders(pending, cam)
		# Screen→sketch is a local linearisation. A badge parked on the 40 px
		# cap can reproject a fraction past it, which is what the walk rejects.
		_cap_glyph_leader_span(pending, cam)
	for item in pending:
		var gtype = str(item["type"])
		var gcid = str(item["cid"])
		var gpos: Vector2 = item["pos"]
		var label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.pixel_size = 0.004
		label.font_size = SketchMode.GLYPH_FONT_PX
		label.no_depth_test = true
		label.render_priority = 3
		label.text = SketchMode.GLYPH_SYMBOLS[gtype]
		if gcid == sm.selected_constraint:
			label.modulate = SketchMode.COLOR_GLYPH_SELECTED
		elif sm.last_conflicting.has(gcid):
			label.modulate = SketchMode.COLOR_CONFLICT
		else:
			label.modulate = SketchMode.COLOR_GLYPH
		label.position = sm._to3(gpos) + sm.plane_normal() * 0.25
		label.set_meta("cid", gcid)
		if gtype != "coincident":
			var pad = MeshInstance3D.new()
			pad.name = "GlyphPad"
			var quad = QuadMesh.new()
			# 14×14 px at Label3D.pixel_size 0.004 (survey #4 green squares).
			quad.size = Vector2(0.056, 0.056)
			pad.mesh = quad
			var pad_mat = StandardMaterial3D.new()
			pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pad_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			pad_mat.no_depth_test = true
			pad_mat.albedo_color = SketchMode.COLOR_GLYPH if gcid != sm.selected_constraint else SketchMode.COLOR_GLYPH_SELECTED
			if sm.last_conflicting.has(gcid):
				pad_mat.albedo_color = SketchMode.COLOR_CONFLICT
			pad.material_override = pad_mat
			pad.position = label.position - sm.plane_normal() * 0.02
			sm._constraint_glyphs.add_child(pad)
		sm._constraint_glyphs.add_child(label)
		sm._glyph_anchors.append({
			"cid": gcid,
			"pos": gpos,
			"type": gtype,
			"anchor": item["anchor"],
			"offset_px": float(item["offset_px"]),
		})
	var lead = false
	for a in sm._glyph_anchors:
		if float(a.get("offset_px", 0.0)) >= SketchMode.GLYPH_LEADER_MIN_PX:
			lead = true
			break
	if lead and cam != null:
		var leaders = MeshInstance3D.new()
		leaders.name = "GlyphLeaders"
		var im = ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var col = SketchMode.COLOR_GLYPH
		col.a = 0.9
		for a in sm._glyph_anchors:
			if float(a.get("offset_px", 0.0)) < SketchMode.GLYPH_LEADER_MIN_PX:
				continue
			var from_sketch: Vector2 = a["anchor"]
			var to_sketch: Vector2 = a["pos"]
			var sa = cam.unproject_position(sm.to_global(sm.to_model(from_sketch)))
			var sb = cam.unproject_position(sm.to_global(sm.to_model(to_sketch)))
			var others: Array[Rect2] = []
			for b in sm._glyph_anchors:
				if b == a:
					continue
				var bc: Vector2 = cam.unproject_position(sm.to_global(sm.to_model(b["pos"])))
				var bsize = _glyph_symbol_size_px(str(b.get("type", "")), k)
				others.append(Rect2(bc - bsize * 0.5, bsize))
			var start = _leader_clear_start(sa, sb, others)
			if start.distance_to(sa) > 0.5:
				from_sketch = _sketch_from_screen(cam, start, from_sketch)
				a["anchor"] = from_sketch
			_append_leader_ribbon(im, cam, from_sketch, to_sketch, 1.6, col)
		im.surface_end()
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		mat.render_priority = 4
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color.WHITE
		leaders.mesh = im
		leaders.material_override = mat
		sm._constraint_glyphs.add_child(leaders)
	_coincident_sig = _coincident_visibility_sig()



func _sync_coincident_glyphs() -> void:
	var sm = host
	var sig = _coincident_visibility_sig()
	if sig == _coincident_sig:
		return
	_rebuild_constraint_glyphs()



func _coincident_visibility_sig() -> String:
	var sm = host
	if sm.sketch == null or not sm.active:
		return ""
	var ids: PackedStringArray = []
	for cid in sm.sketch.constraint_ids():
		var cinfo: Dictionary = sm.sketch.constraint_info(cid)
		if str(cinfo.get("type", "")) != "coincident":
			continue
		if _coincident_glyph_visible(str(cid), cinfo):
			ids.append(str(cid))
	ids.sort()
	return "|".join(ids)



func _pinned_coincident_centres() -> Dictionary:
	var sm = host
	var out = {}
	if sm._pointer_screen == Vector2.INF or not sm.is_inside_tree():
		return out
	var cam = sm.get_viewport().get_camera_3d()
	if cam == null:
		return out
	var k = _label_px_scale(cam)
	for a in sm._glyph_anchors:
		if str(a.get("type", "")) != "coincident":
			continue
		var rect = _glyph_screen_rect(a["pos"], "coincident", cam, k)
		if rect.has_point(sm._pointer_screen):
			out[str(a.get("cid", ""))] = rect.get_center()
	return out



func _restore_pinned_coincident(items: Array, pinned: Dictionary, cam: Camera3D) -> void:
	var sm = host
	if pinned.is_empty() or cam == null:
		return
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var cid = str(it.get("cid", ""))
		if not pinned.has(cid):
			continue
		var centre: Vector2 = pinned[cid]
		var anchor: Vector2 = it["anchor"]
		var natural: Vector2 = it["natural"]
		it["centre"] = centre
		it["offset_px"] = natural.distance_to(centre)
		it["pos"] = _sketch_from_screen(cam, centre, anchor)
		items[i] = it



## Keep a coincident leader inside the 14 px vertex hover after projection.
func _clamp_coincident_leaders(items: Array, cam: Camera3D) -> void:
	var sm = host
	for i in range(items.size()):
		var it: Dictionary = items[i]
		if str(it.get("type", "")) != "coincident":
			continue
		var natural: Vector2 = it["natural"]
		var centre: Vector2 = it["centre"]
		var anchor: Vector2 = it["anchor"]
		var span = natural.distance_to(centre)
		if span > SketchMode.COINCIDENT_LEADER_CAP and span > 0.5:
			centre = natural + (centre - natural) * (SketchMode.COINCIDENT_LEADER_CAP / span)
		var pos: Vector2 = _sketch_from_screen(cam, centre, anchor)
		var landed = cam.unproject_position(sm.to_global(sm.to_model(pos)))
		var got = natural.distance_to(landed)
		if got > SketchMode.COINCIDENT_LEADER_CAP and got > 0.5:
			centre = natural + (centre - natural) * (13.0 / got)
			pos = _sketch_from_screen(cam, centre, anchor)
		it["centre"] = centre
		it["offset_px"] = natural.distance_to(centre)
		it["pos"] = pos
		items[i] = it


func _refresh_coincident_keep() -> void:
	var sm = host
	var next: Dictionary = {}
	if sm._pointer_screen != Vector2.INF and sm.is_inside_tree():
		var cam = sm.get_viewport().get_camera_3d()
		if cam != null:
			var k = _label_px_scale(cam)
			for a in sm._glyph_anchors:
				if str(a.get("type", "")) != "coincident":
					continue
				var rect = _glyph_screen_rect(a["pos"], "coincident", cam, k)
				if rect.has_point(sm._pointer_screen):
					next[str(a.get("cid", ""))] = true
	sm._coincident_keep = next



func _coincident_glyph_visible(cid: String, cinfo: Dictionary) -> bool:
	var sm = host
	if cid != "" and sm._coincident_keep.has(cid):
		return true
	# The pointer can move from the vertex onto the badge in one click.
	# Keep is only refreshed while rebuilding, so a badge more than the
	# hover radius from its vertex would hide before that click lands.
	if cid != "" and sm._ensure_click_targets()._pointer_on_glyph(cid):
		return true
	if cid != "" and cid == sm.selected_constraint:
		return true
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	for ref in cinfo.get("refs", []):
		if typeof(ref) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = sm.sketch.entity_info(str(ref.get("entity", "")))
		var kind = str(info.get("type", ""))
		var role = str(ref.get("role", "self"))
		if kind == "line" and role != "start" and role != "end":
			continue
		if (kind == "circle" or kind == "arc") and role != "start" and role != "end" and role != "center":
			continue
		var pos: Variant = _ref_pos(ref)
		if not (pos is Vector2):
			continue
		var p: Vector2 = pos
		if sm._ensure_click_targets()._point_on_selected_vertex(p):
			return true
		if cam != null and sm._pointer_screen != Vector2.INF:
			var screen = cam.unproject_position(sm.to_global(sm.to_model(p)))
			if screen.distance_to(sm._pointer_screen) <= SketchMode.COINCIDENT_HOVER_PX:
				return true
	return false


func _glyph_curve_penalty(rect: Rect2, anchor_screen: Vector2, cam: Camera3D) -> float:
	var sm = host
	if sm.sketch == null or cam == null:
		return 0.0
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if info.is_empty() or bool(info.get("construction", false)):
			continue
		var kind = str(info.get("type", ""))
		if kind != "line" and kind != "circle" and kind != "arc":
			continue
		for s in _curve_screen_samples(info, cam):
			var gap = SketchGeom.point_rect_distance(s, rect)
			var need = SketchMode.PICK_SCREEN_PX + 4.0
			if gap + 0.01 < need:
				return 80000.0 + (need - gap) * 100.0
	return 0.0



## Perpendicular offset that keeps a 25.6 px badge ≥ hit-slop + 4 px off a wall,
## capped at GLYPH_MAX_OFFSET_PX.
func _badge_clear_mm() -> float:
	var sm = host
	var ppm = 1.0
	if sm.camera != null and sm.camera.has_method("pixels_per_mm_at_pivot"):
		ppm = maxf(float(sm.camera.pixels_per_mm_at_pivot()), 0.05)
	var k = 1.0
	if sm.camera != null:
		k = _label_px_scale(sm.camera)
	var side = 16.0 * k
	for type in ["horizontal", "vertical", "parallel", "perpendicular", "equal"]:
		side = maxf(side, _glyph_symbol_size_px(type, k).x)
	var need_px = side * 0.5 + SketchMode.PICK_SCREEN_PX + 4.0 + 2.0
	return minf(need_px / ppm, SketchMode.GLYPH_MAX_OFFSET_PX / ppm)



func _curve_screen_samples(info: Dictionary, cam: Camera3D) -> PackedVector2Array:
	var sm = host
	var out = PackedVector2Array()
	match str(info.get("type", "")):
		"line":
			var a: Vector2 = info["start"]
			var b: Vector2 = info["end"]
			var sa = cam.unproject_position(sm.to_global(sm.to_model(a)))
			var sb = cam.unproject_position(sm.to_global(sm.to_model(b)))
			out.append(sa)
			var dist = sa.distance_to(sb)
			var n = maxi(int(ceil(dist / 8.0)), 1)
			for i in range(1, n):
				out.append(sa.lerp(sb, float(i) / float(n)))
			out.append(sb)
		"circle", "arc":
			var c: Vector2 = info["center"]
			var r: float = float(info.get("radius", 0.0))
			var a0 = 0.0
			var a1 = TAU
			if str(info.get("type", "")) == "arc":
				a0 = float(info.get("start_angle", 0.0))
				a1 = float(info.get("end_angle", TAU))
				if a1 < a0:
					a1 += TAU
			for i in 24:
				var ang = lerpf(a0, a1, float(i) / 23.0)
				out.append(cam.unproject_position(sm.to_global(sm.to_model(c + Vector2.from_angle(ang) * r))))
	return out



func glyph_debug() -> Array:
	var sm = host
	var out: Array = []
	for a in sm._glyph_anchors:
		var off = float(a.get("offset_px", 0.0))
		var anchor: Vector2 = a.get("anchor", Vector2.ZERO)
		var pos: Vector2 = a.get("pos", Vector2.ZERO)
		out.append({
			"cid": str(a.get("cid", "")),
			"type": str(a.get("type", "")),
			"offset_px": off,
			"leader": off >= SketchMode.GLYPH_LEADER_MIN_PX,
			"anchor": anchor,
			"pos": pos,
		})
	return out


## Slide coincident badges off stable glyphs and off each other. Stable
## badges stay put. The leader stays inside 40 px: at 1280×800 the vertex
## is close to the shaft, and stepping past the cap is what the walk rejects.
func _repair_coincident_glyphs(items: Array, labels: Array[Rect2], cam: Camera3D,
		shaft_y: float) -> void:
	var sm = host
	for _pass in 8:
		var moved = false
		for i in range(items.size()):
			var it: Dictionary = items[i]
			if str(it.get("type", "")) != "coincident":
				continue
			var size: Vector2 = it["size"]
			if size == Vector2.ZERO:
				continue
			var natural: Vector2 = it["natural"]
			var centre: Vector2 = it["centre"]
			var anchor: Vector2 = it["anchor"]
			var cost = _coincident_place_cost(items, i, natural, centre, size, labels, shaft_y)
			if cost < 1.0:
				continue
			var best = centre
			var best_cost = cost
			var radii: Array[float] = [0.0, 6.0, 12.0, SketchMode.COINCIDENT_LEADER_CAP]
			for radius in radii:
				var count = 1 if radius < 1.0 else 48
				for k in count:
					var trial = natural
					if radius >= 1.0:
						var ang = TAU * float(k) / float(count)
						trial = natural + Vector2(cos(ang), sin(ang)) * radius
					var c = _coincident_place_cost(items, i, natural, trial, size, labels, shaft_y)
					if c < best_cost - 0.5:
						best_cost = c
						best = trial
			if best.distance_to(centre) <= 0.5:
				continue
			it["centre"] = best
			it["offset_px"] = natural.distance_to(best)
			it["pos"] = _sketch_from_screen(cam, best, anchor)
			items[i] = it
			moved = true
		if not moved:
			break



func _coincident_place_cost(items: Array, index: int, natural: Vector2, centre: Vector2,
		size: Vector2, labels: Array[Rect2], shaft_y: float) -> float:
	var sm = host
	var rect = Rect2(centre - size * 0.5, size)
	var dist = natural.distance_to(centre)
	var cost = 0.0
	if dist > SketchMode.COINCIDENT_LEADER_CAP + 0.5:
		cost += 2000000.0 + (dist - SketchMode.COINCIDENT_LEADER_CAP) * 40.0
	# A badge on the vertex covers the pick (Vertical / hex AF). Sit just
	# outside GLYPH_LEADER_MIN_PX so n21 still has a leader to click.
	if dist < SketchMode.GLYPH_LEADER_MIN_PX:
		cost += 50000.0 + (SketchMode.GLYPH_LEADER_MIN_PX - dist) * 200.0
	for j in range(items.size()):
		if j == index:
			continue
		var other: Dictionary = items[j]
		var os: Vector2 = other["size"]
		if os == Vector2.ZERO:
			continue
		var oc: Vector2 = other["centre"]
		var orect = Rect2(oc - os * 0.5, os)
		if orect.has_point(centre) or rect.has_point(oc):
			cost += 1000000.0
		else:
			var frac = _glyph_overlap_fraction(rect, orect)
			if frac > 0.16:
				cost += 100000.0 + frac * 1000.0
			elif frac > 0.0:
				cost += frac * 80.0
		if dist >= SketchMode.GLYPH_LEADER_MIN_PX and _leader_crosses_rect(natural, centre, orect):
			cost += 500000.0
		var onat: Vector2 = other["natural"]
		var ooff = onat.distance_to(oc)
		if ooff >= SketchMode.GLYPH_LEADER_MIN_PX and _leader_crosses_rect(onat, oc, rect):
			cost += 500000.0
	for lr in labels:
		var sep = _rect_separation(rect, lr)
		if sep + 0.01 < SketchMode.GLYPH_LABEL_GAP_PX:
			cost += 2000.0 + (SketchMode.GLYPH_LABEL_GAP_PX - sep) * 8.0
		if dist >= SketchMode.GLYPH_LEADER_MIN_PX and _leader_crosses_rect(natural, centre, lr):
			cost += 4000.0
	if _glyph_below_part(rect, shaft_y):
		cost += 8000.0 + (rect.end.y - shaft_y) * 20.0
	# A 38 px badge centred on the vertex covers the short jaw wall at
	# 1920×1200, so every wall sample selects the constraint. Sit off the line.
	cost += _coincident_line_penalty(rect)
	return cost



func _coincident_line_penalty(rect: Rect2) -> float:
	var sm = host
	var cam = sm.get_viewport().get_camera_3d() if sm.is_inside_tree() else null
	if sm.sketch == null or cam == null:
		return 0.0
	var worst = 0.0
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if info.is_empty() or bool(info.get("construction", false)):
			continue
		if str(info.get("type", "")) != "line":
			continue
		for s in _curve_screen_samples(info, cam):
			var gap = SketchGeom.point_rect_distance(s, rect)
			if gap + 0.01 < 4.0:
				worst = maxf(worst, 90000.0 + (4.0 - gap) * 100.0)
	return worst



func _relax_glyph_layout(items: Array, labels: Array[Rect2], cam: Camera3D,
		shaft_y: float) -> void:
	var sm = host
	for _pass in 10:
		var moved = false
		for i in items.size():
			var it: Dictionary = items[i]
			var natural: Vector2 = it["natural"]
			var size: Vector2 = it["size"]
			var centre: Vector2 = it["centre"]
			if size == Vector2.ZERO:
				continue
			var others: Array[Rect2] = []
			for j in items.size():
				if j == i:
					continue
				var oc: Vector2 = items[j]["centre"]
				var os: Vector2 = items[j]["size"]
				others.append(Rect2(oc - os * 0.5, os))
			var rect = Rect2(centre - size * 0.5, size)
			var on_curve = str(it.get("type", "")) != "coincident"
			var score = _glyph_block_score(rect, centre, others, labels, cam, shaft_y, natural, on_curve)
			if score < 1.0:
				continue
			var better = _separate_glyph_screen(natural, size, others, labels, cam, shaft_y, on_curve)
			if better.distance_to(centre) <= 0.5:
				continue
			it["centre"] = better
			it["offset_px"] = natural.distance_to(better)
			it["pos"] = _sketch_from_screen(cam, better, it["anchor"])
			items[i] = it
			moved = true
		if not moved:
			break
	_repel_glyph_items(items, cam, shaft_y)
	_uncross_glyph_leaders(items, labels, cam, shaft_y)



## Swing a leader off other badges without moving the badge onto a wall.
func _uncross_glyph_leaders(items: Array, labels: Array[Rect2], cam: Camera3D,
		shaft_y: float) -> void:
	var sm = host
	for _pass in 4:
		var moved = false
		for i in range(items.size()):
			var it: Dictionary = items[i]
			var size: Vector2 = it["size"]
			var natural: Vector2 = it["natural"]
			var centre: Vector2 = it["centre"]
			if size == Vector2.ZERO:
				continue
			var obstacles: Array[Rect2] = []
			for j in range(items.size()):
				if j == i:
					continue
				var os: Vector2 = items[j]["size"]
				if os == Vector2.ZERO:
					continue
				var oc: Vector2 = items[j]["centre"]
				obstacles.append(Rect2(oc - os * 0.5, os))
			for lr in labels:
				obstacles.append(lr)
			if not _leader_crosses_any(natural, centre, obstacles):
				continue
			var cur_curve = _glyph_curve_penalty(Rect2(centre - size * 0.5, size), natural, cam)
			var best = centre
			var best_rank = 1000000.0
			for radius in [12.0, 20.0, 28.0, 36.0, 40.0]:
				for k in 32:
					var ang = TAU * float(k) / 32.0
					var trial: Vector2 = natural + Vector2(cos(ang), sin(ang)) * radius
					var rect = Rect2(trial - size * 0.5, size)
					if _glyph_below_part(rect, shaft_y):
						continue
					var curve = _glyph_curve_penalty(rect, natural, cam)
					if curve > cur_curve + 1.0:
						continue
					if _leader_crosses_any(natural, trial, obstacles):
						continue
					var rank = curve + trial.distance_to(centre) * 0.1
					if rank < best_rank:
						best_rank = rank
						best = trial
			if best.distance_to(centre) <= 0.5:
				if _nudge_crossed_badges(items, i, cam, shaft_y):
					moved = true
				continue
			it["centre"] = best
			it["offset_px"] = natural.distance_to(best)
			it["pos"] = _sketch_from_screen(cam, best, it["anchor"])
			items[i] = it
			moved = true
		if not moved:
			break



## Slide a badge the leader cuts through, perpendicular to that leader,
## staying off the wall. Returns true when the leader is clear afterwards.
func _nudge_crossed_badges(items: Array, leader_i: int, cam: Camera3D,
		shaft_y: float) -> bool:
	var sm = host
	var src: Dictionary = items[leader_i]
	var natural: Vector2 = src["natural"]
	var centre: Vector2 = src["centre"]
	var dir = centre - natural
	if dir.length_squared() < 4.0:
		return false
	dir = dir.normalized()
	var normal = Vector2(-dir.y, dir.x)
	var moved = false
	for j in range(items.size()):
		if j == leader_i:
			continue
		var other: Dictionary = items[j]
		var os: Vector2 = other["size"]
		if os == Vector2.ZERO:
			continue
		var oc: Vector2 = other["centre"]
		var orect = Rect2(oc - os * 0.5, os)
		if not _leader_crosses_rect(natural, centre, orect):
			continue
		var onat: Vector2 = other["natural"]
		var cur_curve = _glyph_curve_penalty(orect, onat, cam)
		var best = oc
		var best_rank = 1000000.0
		for dist in [8.0, 16.0, 24.0, 32.0]:
			for sgn in [-1.0, 1.0]:
				var trial: Vector2 = oc + normal * sgn * dist
				if trial.distance_to(onat) > SketchMode.GLYPH_MAX_OFFSET_PX:
					var delta = trial - onat
					trial = onat + delta.normalized() * SketchMode.GLYPH_MAX_OFFSET_PX
				var rect = Rect2(trial - os * 0.5, os)
				if _glyph_below_part(rect, shaft_y):
					continue
				var curve = _glyph_curve_penalty(rect, onat, cam)
				if curve > cur_curve + 1.0:
					continue
				if _leader_crosses_rect(natural, centre, rect):
					continue
				var rank = curve + trial.distance_to(oc) * 0.1
				if rank < best_rank:
					best_rank = rank
					best = trial
		if best.distance_to(oc) <= 0.5:
			continue
		other["centre"] = best
		other["offset_px"] = onat.distance_to(best)
		other["pos"] = _sketch_from_screen(cam, best, other["anchor"])
		items[j] = other
		moved = true
	return moved



func _leader_crosses_any(anchor: Vector2, centre: Vector2, obstacles: Array[Rect2]) -> bool:
	var sm = host
	for rect in obstacles:
		if _leader_crosses_rect(anchor, centre, rect):
			return true
	return false



## Push overlapping badges apart inside the 40 px cap, and lift any badge
## whose box crosses the shaft's lower edge.
func _repel_glyph_items(items: Array, cam: Camera3D, shaft_y: float) -> void:
	var sm = host
	for _pass in 28:
		var moved = false
		for i in range(items.size()):
			var it: Dictionary = items[i]
			var size: Vector2 = it["size"]
			var centre: Vector2 = it["centre"]
			if size == Vector2.ZERO:
				continue
			var rect = Rect2(centre - size * 0.5, size)
			var push = Vector2.ZERO
			if _glyph_below_part(rect, shaft_y):
				push.y -= (rect.end.y - shaft_y) + 2.0
			for j in range(items.size()):
				if j == i:
					continue
				var other: Dictionary = items[j]
				var oc: Vector2 = other["centre"]
				var os: Vector2 = other["size"]
				var orect = Rect2(oc - os * 0.5, os)
				var frac = _glyph_overlap_fraction(rect, orect)
				if frac <= 0.16:
					continue
				var away = centre - oc
				if away.length_squared() < 1.0:
					away = Vector2(cos(float(i) * 0.9), sin(float(i) * 0.9))
				push += away.normalized() * (4.0 + frac * 10.0)
			if push.length_squared() < 0.25:
				continue
			var next = _clamp_glyph_centre(centre + push, it["natural"], size, shaft_y)
			if next.distance_to(centre) <= 0.4:
				continue
			var next_rect = Rect2(next - size * 0.5, size)
			if str(it.get("type", "")) != "coincident" \
					and _glyph_curve_penalty(next_rect, it["natural"], cam) > _glyph_curve_penalty(rect, it["natural"], cam) + 1.0:
				continue
			it["centre"] = next
			it["offset_px"] = (it["natural"] as Vector2).distance_to(next)
			it["pos"] = _sketch_from_screen(cam, next, it["anchor"])
			items[i] = it
			moved = true
		if not moved:
			break



func _clamp_glyph_centre(centre: Vector2, natural: Vector2, size: Vector2, shaft_y: float) -> Vector2:
	var sm = host
	var delta = centre - natural
	if delta.length() > SketchMode.GLYPH_MAX_OFFSET_PX:
		delta = delta.normalized() * SketchMode.GLYPH_MAX_OFFSET_PX
	var clamped = natural + delta
	if shaft_y > 1.0e8:
		return clamped
	var limit = shaft_y - size.y * 0.5 - 1.5
	if clamped.y <= limit:
		return clamped
	# Highest point of the cap at this x. If that still hangs below the
	# shaft, slide toward the anchor (the cap's top) until it clears.
	var room = SketchMode.GLYPH_MAX_OFFSET_PX * SketchMode.GLYPH_MAX_OFFSET_PX - delta.x * delta.x
	var y_lo = natural.y - sqrt(maxf(room, 0.0))
	if y_lo <= limit:
		clamped.y = limit
		return clamped
	var top = natural + Vector2(0.0, -SketchMode.GLYPH_MAX_OFFSET_PX)
	if top.y <= limit:
		return top
	return clamped



## 1 px-ish ribbon in screen space. GL compatibility drops PRIMITIVE_LINES.
func _append_leader_ribbon(im: ImmediateMesh, cam: Camera3D, a_sketch: Vector2,
		b_sketch: Vector2, width_px: float, col: Color) -> void:
	var sm = host
	var sa = cam.unproject_position(sm.to_global(sm.to_model(a_sketch)))
	var sb = cam.unproject_position(sm.to_global(sm.to_model(b_sketch)))
	if sa.distance_to(sb) < 1.5:
		return
	var dir = (sb - sa).normalized()
	var n = Vector2(-dir.y, dir.x) * (width_px * 0.5)
	var p0 = _sketch_from_screen(cam, sa + n, a_sketch)
	var p1 = _sketch_from_screen(cam, sa - n, a_sketch)
	var p2 = _sketch_from_screen(cam, sb - n, b_sketch)
	var p3 = _sketch_from_screen(cam, sb + n, b_sketch)
	var lift = sm.plane_normal() * 0.35
	var v0 = sm._to3(p0) + lift
	var v1 = sm._to3(p1) + lift
	var v2 = sm._to3(p2) + lift
	var v3 = sm._to3(p3) + lift
	im.surface_set_color(col)
	im.surface_add_vertex(v0)
	im.surface_add_vertex(v1)
	im.surface_add_vertex(v2)
	im.surface_add_vertex(v0)
	im.surface_add_vertex(v2)
	im.surface_add_vertex(v3)
