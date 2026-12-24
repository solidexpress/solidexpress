class_name SketchDraw
extends RefCounted
## Line / rect / circle / arc / slot / polygon placement. SketchMode.click
## stays the public dispatcher and forwards here.

var host: Node
var _auto_close := true
var _pattern_count := 3
var _pattern_spacing := 10.0
var _point_from_length := false


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



## True when a draw tool has the first anchor and is waiting for the tip.
func has_pending_draw_point() -> bool:
	var sm = host
	match sm.tool:
		SketchMode.Tool.RECT:
			if sm.tool_variant == "center_three_point" or sm.tool_variant == "three_point" \
					or sm.tool_variant == "parallelogram":
				return sm._tool_points.size() >= 1
			return sm._tool_points.size() == 1
		SketchMode.Tool.LINE, SketchMode.Tool.CENTERLINE, SketchMode.Tool.POLYGON, SketchMode.Tool.SLOT:
			return sm._tool_points.size() == 1
		SketchMode.Tool.CIRCLE:
			if sm.tool_variant == "three_point" or sm.tool_variant == "perimeter":
				return not sm._tool_points.is_empty()
			return sm._tool_points.size() == 1
		SketchMode.Tool.ARC:
			# Centre and three-point are three clicks; tangent is two. Any
			# collected point means the rest of the gesture must place, not
			# open a dimension editor that sits on the next click.
			return not sm._tool_points.is_empty()
		SketchMode.Tool.ELLIPSE:
			return sm._tool_points.size() == 1 or sm._tool_points.size() == 2
		_:
			return false



## Draw / trim tools place on the model. Overlays (ViewCube) must not snap
## the camera or swallow that click. Select / Smart Dim still use the cube.
func places_on_model() -> bool:
	var sm = host
	if not sm.active:
		return false
	match sm.tool:
		SketchMode.Tool.LINE, SketchMode.Tool.CENTERLINE, SketchMode.Tool.ARC, SketchMode.Tool.CIRCLE, SketchMode.Tool.RECT, \
		SketchMode.Tool.POLYGON, SketchMode.Tool.SLOT, SketchMode.Tool.ELLIPSE, SketchMode.Tool.MIRROR, SketchMode.Tool.TRIM, \
		SketchMode.Tool.EXTEND, SketchMode.Tool.SPLINE, SketchMode.Tool.POINT:
			return true
		_:
			return has_pending_draw_point()



## Esc with a first anchor placed: drop the anchor and keep the sketch session.
func cancel_pending_draw() -> void:
	var sm = host
	sm._ensure_snap_infer()._hide_infer_hint()
	sm._tool_points.clear()
	sm._length_override = -1.0
	_update_preview()



## A stationary mouse-up lands on the anchor that the press just stored.
## That is not a second point: keep the anchor so the next click can finish
## the segment. A real second point closer than MIN_SEGMENT_MM is rejected
## without clearing the first anchor.
func reject_tiny_draw(pos2: Vector2) -> void:
	var sm = host
	if sm._tool_points.is_empty():
		return
	var prev: Vector2 = sm._tool_points[sm._tool_points.size() - 1]
	var dist = prev.distance_to(pos2)
	if dist < 1e-4:
		return
	if dist < SketchMode.MIN_SEGMENT_MM:
		sm.status.emit("Too short — drag further (view is %.0f mm across)" % sm._ensure_view_framing()._view_span_mm())
		_update_preview()
		return
	click(pos2)



## If the sketch is a single open polyline whose ends nearly meet, add a
## closing segment so Extrude can build a solid (wrench outline, etc.).
## When `force`, connect the two open ends regardless of distance (Done/Esc).
## Never "closes" a lone segment (that would only duplicate the same edge).
func _try_close_open_chain(tol: float = 0.5, force: bool = false) -> void:
	var sm = host
	if sm.sketch == null or sm.profile_is_closed(sm.sketch, tol):
		return
	var ends: Array = []  # unmatched endpoints
	var line_count = 0
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info["start"]
		var b: Vector2 = info["end"]
		if a.distance_to(b) <= 1e-9:
			continue
		line_count += 1
		ends.append(a)
		ends.append(b)
	if line_count < 2:
		return
	# Pair endpoints that coincide; leftovers are open ends.
	var used = {}
	var open_pts: Array[Vector2] = []
	for i in range(ends.size()):
		if used.has(i):
			continue
		var matched = false
		for j in range(i + 1, ends.size()):
			if used.has(j):
				continue
			if ends[i].distance_to(ends[j]) <= tol:
				used[i] = true
				used[j] = true
				matched = true
				break
		if not matched:
			open_pts.append(ends[i])
	if open_pts.size() == 2 and (force \
			or open_pts[0].distance_to(open_pts[1]) <= maxf(tol * 8.0, 5.0)):
		var lid: String = sm.sketch.add_line(open_pts[0].x, open_pts[0].y,
				open_pts[1].x, open_pts[1].y)
		sm._ensure_snap_infer()._infer_line(lid, open_pts[0], open_pts[1])
		sm._redraw()
		sm.status.emit("Closed open profile for Extrude")



## True when the current tool step has exactly one free length/radius DOF
## (line from last anchor, center-circle radius, polygon radius, slot length,
## or center-arc radius after the center click).
func has_single_dof_preview() -> bool:
	var sm = host
	if sm._tool_points.is_empty():
		return false
	match sm.tool:
		SketchMode.Tool.LINE, SketchMode.Tool.CENTERLINE, SketchMode.Tool.POLYGON, SketchMode.Tool.SLOT:
			return true
		SketchMode.Tool.CIRCLE:
			return sm.tool_variant == "center" and sm._tool_points.size() == 1
		SketchMode.Tool.ARC:
			if sm.tool_variant == "three_point":
				return sm._tool_points.size() == 2
			return sm.tool_variant == "center" and sm._tool_points.size() == 1
		_:
			return false



## Digits type into the dim blank, not Extrude Distance. Slot and Circle
## radius are typed as soon as the tool is armed, before the first centre.
func wants_dim_length_keys() -> bool:
	var sm = host
	if not sm.active:
		return false
	if has_single_dof_preview():
		return true
	return sm.tool == SketchMode.Tool.SLOT or sm.tool == SketchMode.Tool.CIRCLE



## Rubber-band length currently shown (override or mouse distance).
func preview_distance() -> float:
	var sm = host
	if not has_single_dof_preview():
		return 0.0
	if sm._length_override >= 0.0:
		return sm._length_override
	if sm.tool == SketchMode.Tool.ARC and sm.tool_variant == "three_point" and sm._tool_points.size() == 2:
		var ctr_v: Variant = _circumcenter(sm._tool_points[0], sm._tool_points[1], sm._hover)
		if ctr_v == null:
			return 0.0
		return (sm._tool_points[0] as Vector2).distance_to(ctr_v as Vector2)
	if sm.tool == SketchMode.Tool.POLYGON and sm.tool_variant == "across_flats":
		return sm._tool_points[0].distance_to(_polygon_pointer_tip(sm._tool_points[0], sm._hover))
	return sm._tool_points[sm._tool_points.size() - 1].distance_to(sm._hover)


## Commit the next click at `length` along the current hover direction.
## Returns false when no single-DOF preview is active, or when `length` is
## below MIN_SEGMENT_MM (typed arm must not sneak a 0.01 mm segment through).
func commit_at_length(length: float) -> bool:
	var sm = host
	if not has_single_dof_preview():
		return false
	if length < SketchMode.MIN_SEGMENT_MM:
		sm.status.emit("Too short")
		return false
	sm.set_length_override(length)
	# Pass the live hover so click() snaps the pointer for direction, then
	# locks `length`. click(effective_hover()) would snap the scaled tip.
	click(sm._hover)
	return not sm.has_length_override()



## Sentence from the last polygon-AF / circle / centre-to-flat / slot commit.
func last_commit_text() -> String:
	var sm = host
	return sm._last_commit_text



## Slot stadium readback. Four decimals so a rubber-band 150.3466 is visible.
func slot_cc_status(cc: float, typed: bool = false) -> String:
	var sm = host
	return "Slot c-c %.4f R%.4f%s" % [cc, sm.slot_radius, " — typed" if typed else ""]



## Slot c-c readback for a recorded dimension, or "" if it is not a slot stadium.
func slot_cc_status_for_dim(index: int) -> String:
	var sm = host
	if sm.sketch == null or index < 0 or index >= sm.dimensions.size():
		return ""
	return slot_cc_status_for_record(sm.dimensions[index])



## Same readback from a dimension record captured before a label rebuild.
## #154 collapses duplicate label texts and reindexes `dimensions` inside
## set_dimension_value, so the index the editor held can point at another dim.
func slot_cc_status_for_record(dim: Dictionary) -> String:
	var sm = host
	if sm.sketch == null or dim.is_empty():
		return ""
	if str(dim.get("type", "")) != "distance":
		return ""
	var ids: Array = dim.get("ids", [])
	if ids.size() != 2:
		return ""
	var r = -1.0
	for id in ids:
		var info: Dictionary = sm.sketch.entity_info(str(id))
		if str(info.get("type", "")) != "arc":
			return ""
		r = float(info.get("radius", 0.0))
	if r <= 0.0:
		r = sm.slot_radius
	return "Slot c-c %.4f R%.4f" % [float(dim.get("value", 0.0)), r]



func click(pos2: Vector2) -> void:
	var sm = host
	if not sm.active:
		return
	# A new pick means the user kept drawing. The next Esc is the normal
	# ladder again, not the exit promised by the previous point drop or by
	# an Extrude refusal.
	sm._esc_exit_promised = false
	sm._refusal_esc_ladder = false
	# Select hit-tests the real cursor. Snapping first pulls a shaft-line
	# click onto a nearby centre or endpoint and the line reads as a miss.
	var select_pos = pos2
	_point_from_length = false
	sm._last_commit_text = ""
	# A dimension label sits a few millimetres off the geometry. Snapping first
	# pulls that click onto the line and the in-sketch editor never opens.
	# Jaw / Trim / SMART_DIM stay armed after a commit; a click on the first
	# glyph must open the editor instead of starting a new gesture. Draw tools
	# use the on-screen text rect only — the 22 px / 6 mm halo would steal a
	# Jaw click 2 near a typed-circle radius label.
	# Line and Centerline still place the point: the jaw-width "20" label sits
	# on the 45° ray, and #164's rect hit ate the centreline's second click.
	# An in-progress Jaw (click 2 already down) must place click 3 too. The
	# 8 px pad around a shaft "22.5" covers the half-width point, and opening
	# that editor drops the gesture.
	# Polygon click 1 is a draw point. A 60° callout on the ring centre
	# stole walk 7 A13's vertex-hex centre (8→8) the same way a radius
	# label stole Line. Do not add RECT: Jaw stays armed after commit
	# so a click on `20` / `45°` must open the editor (jaw_label_hit).
	var place_point = sm.tool == SketchMode.Tool.LINE or sm.tool == SketchMode.Tool.CENTERLINE \
			or sm.tool == SketchMode.Tool.ARC \
			or sm.tool == SketchMode.Tool.MIRROR \
			or sm.tool == SketchMode.Tool.POLYGON \
			or has_pending_draw_point()
	var dhit_raw = -1
	if not place_point:
		dhit_raw = sm.dimension_hit(pos2, sm.tool != SketchMode.Tool.SELECT and sm.tool != SketchMode.Tool.SMART_DIM)
	# A stacked Ø45 radius label walks onto the top rim. Select still picks
	# that circle; the editor opens only when the click is not on its rim.
	# A typed radius commits through click(_hover). A callout under that
	# hover must not open the editor and drop the circle.
	# A 22 px / 6 mm halo around a callout used to steal a click that was
	# already on a curve. At 1280×800 the upper shaft line's midpoint sits
	# in that halo, so Select opened a broken editor and reported no
	# entities. The text rect still opens the editor. The curve wins when
	# the pointer is on it and only the halo matches.
	if dhit_raw >= 0 and sm._length_override < 0.0 and sm._ensure_click_targets()._dimension_claims_click(pos2, dhit_raw):
		sm._ensure_smart_dim()._emit_dimension_edit(dhit_raw)
		return
	# TRIM/EXTEND need the raw pick along the curve; snap would pull away.
	if sm.tool != SketchMode.Tool.TRIM and sm.tool != SketchMode.Tool.EXTEND:
		pos2 = sm.snap_point(pos2)
	# Typed length wins over the cursor: keep the (snapped) pick's direction
	# and lock the distance. Do not write the pick into _hover — finish_extrude
	# and the next rubber-band still need the live pointer — and do not snap
	# the already-scaled tip (that pulls a 150 mm slot onto 3D pierce points).
	_point_from_length = false
	if sm._length_override >= 0.0 and has_single_dof_preview():
		_point_from_length = true
		if sm._length_override < SketchMode.MIN_SEGMENT_MM:
			sm.status.emit("Too short")
			return
		if sm.tool == SketchMode.Tool.ARC and sm.tool_variant == "three_point" and sm._tool_points.size() == 2:
			pos2 = _three_point_end_at_radius(sm._tool_points[0], sm._tool_points[1], pos2, sm._length_override)
		else:
			var last: Vector2 = sm._tool_points[sm._tool_points.size() - 1]
			var d = pos2 - last
			if d.length_squared() < 1e-12:
				pos2 = last + Vector2(sm._length_override, 0.0)
			else:
				pos2 = last + d.normalized() * sm._length_override
		sm._length_override = -1.0
	elif sm.tool == SketchMode.Tool.POLYGON and sm._tool_points.size() == 1 and not _point_from_length:
		pos2 = _polygon_pointer_tip(sm._tool_points[0], pos2)
	match sm.tool:
		SketchMode.Tool.SELECT:
			# A badge parked beside a short edge can cover the vertex. The nearer
			# target wins: the endpoint when the click is on it, the badge when
			# the click is on the badge. Coincident uses the same rule so a hex
			# vertex press still picks the point (Vertical), while n21 clicks
			# the published glyph centre.
			var chit = sm.constraint_hit(select_pos)
			if chit != "" and not sm._ensure_click_targets()._endpoint_nearer_than_glyph(select_pos, chit):
				sm.select_constraint(chit)
				return
			if sm.selected_constraint != "":
				sm.select_constraint("")
			var dhit = sm.dimension_hit(select_pos)
			if dhit >= 0 and sm._ensure_click_targets()._dimension_claims_click(select_pos, dhit):
				sm._ensure_smart_dim()._emit_dimension_edit(dhit)
				return
			sm._ensure_click_targets()._select_at(select_pos)
			sm.selection_actions_needed.emit()
		SketchMode.Tool.TRIM:
			sm.trim_at(pos2)
		SketchMode.Tool.EXTEND:
			sm.extend_at(pos2)
		SketchMode.Tool.LINE, SketchMode.Tool.CENTERLINE:
			if not sm._tool_points.is_empty():
				var prev: Vector2 = sm._tool_points[sm._tool_points.size() - 1]
				if prev.distance_to(pos2) < SketchMode.MIN_SEGMENT_MM:
					sm.status.emit("Too short — drag further (view is %.0f mm across)" % sm._ensure_view_framing()._view_span_mm())
					return
			sm._tool_points.append(pos2)
			if sm._tool_points.size() >= 2:
				var a = sm._tool_points[sm._tool_points.size() - 2]
				var b = sm._tool_points[sm._tool_points.size() - 1]
				var as_centreline = sm.draw_construction or sm.tool == SketchMode.Tool.CENTERLINE
				var lid: String = sm.sketch.add_line(a.x, a.y, b.x, b.y)
				sm.remember_numeric(a.distance_to(b))
				if as_centreline:
					sm.sketch.set_construction(lid, true)
					# One leftover jaw cutter at a time (along-jaw then the
					# offset retry). Keep the rung 7 CL + 17° — those are not
					# jaw-cutter candidates.
					sm._ensure_jaw_trim()._drop_replaced_jaw_cutter_construction(lid)
					# Two-point centreline: do not extend the next click.
					sm._tool_points.clear()
				sm._ensure_snap_infer()._infer_line(lid, a, b)
				sm._ensure_snap_infer()._hide_infer_hint()
				if as_centreline:
					sm._ensure_jaw_trim()._drop_stale_dimensions()
				sm._redraw()
				# Propose chips follow new geometry even when infer did not solve.
				sm.selection_actions_needed.emit()
				if as_centreline:
					sm.status.emit("Centerline added — construction, not part of the profile")
		SketchMode.Tool.RECT:
			_click_rect(pos2)
		SketchMode.Tool.CIRCLE:
			_click_circle(pos2)
		SketchMode.Tool.ARC:
			_click_arc(pos2)
		SketchMode.Tool.POLYGON:
			if not sm._tool_points.is_empty() \
					and sm._tool_points[0].distance_to(pos2) < SketchMode.MIN_SEGMENT_MM:
				sm.status.emit("Too small — drag further (view is %.0f mm across)" % sm._ensure_view_framing()._view_span_mm())
				return
			sm._tool_points.append(pos2)
			if sm._tool_points.size() == 1:
				sm.status.emit(SketchMode.POLYGON_CENTRE_SET)
			if sm._tool_points.size() == 2:
				var c = sm._tool_points[0]
				var vertex = sm._tool_points[1]
				var drag = c.distance_to(vertex)
				# Across-flats is always flats-horizontal (start angle 0), in
				# preview and on commit. The drag/typed length is the AF.
				if sm.tool_variant == "across_flats":
					sm.polygon_sides = 6
				var verts = _polygon_ring_vertices(c, vertex)
				if verts.size() >= 3:
					var n = verts.size()
					var lids: Array[String] = []
					for i in range(n):
						var va: Vector2 = verts[i]
						var vb: Vector2 = verts[(i + 1) % n]
						var lid: String = sm.sketch.add_line(va.x, va.y, vb.x, vb.y)
						lids.append(lid)
					_weld_loop(lids)
					for i in range(n):
						var a_id: String = lids[i]
						var b_id: String = lids[(i + 1) % n]
						sm.sketch.add_constraint("coincident", [
							{"entity": a_id, "role": "end"},
							{"entity": b_id, "role": "start"}], 0.0)
					if sm.tool_variant == "across_flats":
						for lid in lids:
							var einfo: Dictionary = sm.sketch.entity_info(lid)
							var ed: Vector2 = einfo["end"] - einfo["start"]
							if absf(ed.y) <= 1e-6 and absf(ed.x) > 1e-6:
								sm.sketch.add_constraint("horizontal", [{"entity": lid, "role": "self"}], 0.0)
						PolygonPose.regularize(sm.sketch, lids)
						if c.length() <= SketchOriginAnchor.ORIGIN_PIN_TOL:
							SketchOriginAnchor.apply(sm.sketch, lids, "polygon.af", c)
							PolygonPose.inscribed_circle(sm.sketch, lids)
					else:
						# Walk 7 A13: a second hex at the ring (30° vertex)
						# next to an AF hex. Equal+parallel keeps the loop
						# without stealing the first hex's horizontals.
						# Skip run_solve: vertex+C DogLegs ~100s; AF already
						# solved. Click 1 place_point is what unblocked 8→8.
						PolygonPose.regularize(sm.sketch, lids)
					if sm.tool_variant == "across_flats":
						sm.run_solve()
					_weld_loop(lids)
					sm.remember_numeric(drag)
					if sm.tool_variant == "across_flats":
						sm._last_commit_text = "Polygon AF %.4f — flats horizontal" % drag
						sm.status.emit(sm._last_commit_text)
					else:
						sm._last_commit_text = "Polygon vertex n=%d r=%.4f" % [n, drag]
						sm.status.emit(sm._last_commit_text)
				sm._tool_points.clear()
				sm._redraw()
		SketchMode.Tool.POINT:
			sm.sketch.add_point(pos2.x, pos2.y)
			sm._redraw()
		SketchMode.Tool.SPLINE:
			sm._spline_pts.append(pos2)
			_update_preview()
		SketchMode.Tool.ELLIPSE:
			sm._tool_points.append(pos2)
			if sm._tool_points.size() == 3:
				var eid = SketchEllipse.build(sm.sketch, sm._tool_points[0], sm._tool_points[1], sm._tool_points[2])
				if eid != "":
					sm._ensure_snap_infer()._coincident_ellipse_to_path(eid, sm._tool_points[0])
					if sm.infer_enabled:
						SketchOriginAnchor.apply(sm.sketch, [eid], "ellipse", sm._tool_points[0])
					var info: Dictionary = sm.sketch.entity_info(eid)
					sm.remember_numeric(float(info.get("rx", 0.0)) * 2.0)
					sm.run_solve()
				else:
					sm.status.emit("Ellipse: major and minor must be positive")
				sm._tool_points.clear()
				sm._redraw()
		SketchMode.Tool.SLOT:
			sm._tool_points.append(pos2)
			if sm._tool_points.size() == 2:
				var cc = sm._tool_points[0].distance_to(sm._tool_points[1])
				sm.remember_numeric(cc, "slot_cc")
				_add_slot(sm._tool_points[0], sm._tool_points[1], sm.slot_radius)
				sm._last_commit_text = slot_cc_status(cc, _point_from_length)
				sm.status.emit(sm._last_commit_text)
				sm._tool_points.clear()
				sm._redraw()
		SketchMode.Tool.SMART_DIM:
			sm._ensure_smart_dim()._click_smart_dim(pos2)
		SketchMode.Tool.CONVERT:
			sm._ensure_ops()._convert_edge_click(pos2)
		SketchMode.Tool.OFFSET:
			sm._ensure_ops()._offset_click(pos2)
		SketchMode.Tool.MIRROR:
			# Selection must already include axis + geometry; click confirms.
			sm.mirror_selected()
		SketchMode.Tool.PATTERN:
			if sm.tool_variant == "circular":
				sm._ensure_ops()._pattern_centre_click(pos2)
			else:
				sm.pattern_selected(_pattern_spacing, 0.0, _pattern_count)
		SketchMode.Tool.CHAMFER:
			sm.chamfer_selected(2.0)
	_update_preview()
	if has_single_dof_preview():
		sm.preview_distance_changed.emit(preview_distance())



func _click_rect(pos2: Vector2) -> void:
	var sm = host
	sm._tool_points.append(pos2)
	match sm.tool_variant:
		"center":
			if sm._tool_points.size() == 2:
				var c = sm._tool_points[0]
				var corner = sm._tool_points[1]
				var d = corner - c
				var a = c - d
				var b = c + d
				var had = {}
				for existing in sm.sketch.entity_ids():
					had[str(existing)] = true
				_add_rect_lines(a, b)
				if sm.infer_enabled:
					var added: Array[String] = []
					for existing in sm.sketch.entity_ids():
						if not had.has(str(existing)):
							added.append(str(existing))
					SketchOriginAnchor.apply(sm.sketch, added, "rect.center", c)
					sm.run_solve()
				sm._tool_points.clear()
		"three_point":
			if sm._tool_points.size() == 3:
				var p0 = sm._tool_points[0]
				var p1 = sm._tool_points[1]
				var p2 = sm._tool_points[2]
				var edge = p1 - p0
				var n = Vector2(-edge.y, edge.x).normalized()
				var depth = (p2 - p0).dot(n)
				var a = p0
				var b = p1
				var c = p1 + n * depth
				var d = p0 + n * depth
				var l1: String = sm.sketch.add_line(a.x, a.y, b.x, b.y)
				var l2: String = sm.sketch.add_line(b.x, b.y, c.x, c.y)
				var l3: String = sm.sketch.add_line(c.x, c.y, d.x, d.y)
				var l4: String = sm.sketch.add_line(d.x, d.y, a.x, a.y)
				_infer_rect(l1, l2, l3, l4)
				sm._tool_points.clear()
		"center_three_point":
			# Click 1 = centre, click 2 = long-side direction and half-length,
			# click 3 = half-width (perpendicular distance from the axis).
			# Repeat click 2 must not commit: camera/snap noise sits well above
			# 1e-6 mm and still prints width 0.0000. Same floor as a line.
			var npts = sm._tool_points.size()
			if npts == 1:
				sm.status.emit(SketchMode.JAW_AFTER_CENTRE)
			elif npts == 2:
				if sm._tool_points[0].distance_to(sm._tool_points[1]) < SketchMode.MIN_SEGMENT_MM:
					sm._tool_points.remove_at(1)
					sm.status.emit(SketchMode.JAW_ZERO_LONG)
				else:
					sm.status.emit(SketchMode.JAW_AFTER_LONG)
			elif npts >= 3:
				var ctr: Vector2 = sm._tool_points[0]
				var along: Vector2 = sm._tool_points[1] - ctr
				if along.length() < SketchMode.MIN_SEGMENT_MM:
					sm._tool_points.resize(1)
					sm.status.emit(SketchMode.JAW_ZERO_LONG)
				else:
					var dir = along.normalized()
					var half_len = along.length()
					var nrm = Vector2(-dir.y, dir.x)
					var half_w = absf((sm._tool_points[2] - ctr).dot(nrm))
					var near_click2 = sm._tool_points[2].distance_to(sm._tool_points[1]) \
							< SketchMode.MIN_SEGMENT_MM
					if half_w < SketchMode.MIN_SEGMENT_MM or near_click2:
						sm._tool_points.resize(2)
						sm.status.emit(SketchMode.JAW_ZERO_WIDTH)
					else:
						var u = dir * half_len
						var v = nrm * half_w
						var ra = ctr - u - v
						var rb = ctr + u - v
						var rc = ctr + u + v
						var rd = ctr - u + v
						var q1: String = sm.sketch.add_line(ra.x, ra.y, rb.x, rb.y)
						var q2: String = sm.sketch.add_line(rb.x, rb.y, rc.x, rc.y)
						var q3: String = sm.sketch.add_line(rc.x, rc.y, rd.x, rd.y)
						var q4: String = sm.sketch.add_line(rd.x, rd.y, ra.x, ra.y)
						var qids: Array[String] = [q1, q2, q3, q4]
						_weld_loop(qids)
						_constrain_quad(q1, q2, q3, q4, false)
						var pt: String = sm.sketch.add_point(ctr.x, ctr.y)
						# Short side drives the jaw width. Long side is an angle
						# to a construction +X through the centre. Construction
						# stays out of the profile.
						_add_centre_rect_dimensions(q1, q2, q3, ctr, pt)
						sm._undo_note("Jaw")
						sm.status.emit("Jaw committed — width %.4f, long side %.1f° — click a label to edit it" % [
								half_w * 2.0, fposmod(rad_to_deg(dir.angle()), 180.0)])
						sm._tool_points.clear()
		"parallelogram":
			if sm._tool_points.size() == 3:
				var p0 = sm._tool_points[0]
				var p1 = sm._tool_points[1]
				var p2 = sm._tool_points[2]
				var p3 = p0 + (p2 - p1)
				sm.sketch.add_line(p0.x, p0.y, p1.x, p1.y)
				sm.sketch.add_line(p1.x, p1.y, p2.x, p2.y)
				sm.sketch.add_line(p2.x, p2.y, p3.x, p3.y)
				sm.sketch.add_line(p3.x, p3.y, p0.x, p0.y)
				sm._tool_points.clear()
		_:  # corner
			if sm._tool_points.size() == 2:
				_add_rect_lines(sm._tool_points[0], sm._tool_points[1])
				sm._tool_points.clear()
	sm._redraw()



func _add_rect_lines(a: Vector2, b: Vector2) -> void:
	var sm = host
	var l1: String = sm.sketch.add_line(a.x, a.y, b.x, a.y)
	var l2: String = sm.sketch.add_line(b.x, a.y, b.x, b.y)
	var l3: String = sm.sketch.add_line(b.x, b.y, a.x, b.y)
	var l4: String = sm.sketch.add_line(a.x, b.y, a.x, a.y)
	_infer_rect(l1, l2, l3, l4)



func _click_circle(pos2: Vector2) -> void:
	var sm = host
	sm._tool_points.append(pos2)
	match sm.tool_variant:
		"perimeter", "three_point":
			if sm._tool_points.size() == 3:
				var p1 = sm._tool_points[0]
				var p2 = sm._tool_points[1]
				var p3 = sm._tool_points[2]
				var tangent = sm.tool_variant == "perimeter" \
						and SketchCircleTangent.two_lines(sm.sketch, p1, p2, sm._ensure_click_targets()._pick_tolerance())
				if tangent:
					_place_tangent_circle(p1, p2, p3)
				else:
					var c_v: Variant = _circumcenter(p1, p2, p3)
					if c_v != null:
						var c: Vector2 = c_v
						var r: float = c.distance_to(p1)
						if r > 1e-6:
							sm.sketch.add_circle(c.x, c.y, r)
							sm.circle_radius = r
				sm._tool_points.clear()
		_:  # center
			if sm._tool_points.size() == 1:
				sm.status.emit(SketchMode.CIRCLE_CENTRE_SET)
			elif sm._tool_points.size() == 2:
				var c = sm._tool_points[0]
				var r = c.distance_to(sm._tool_points[1])
				if r > 1e-6:
					var typed = _point_from_length
					var circ_id: String = sm.sketch.add_circle(c.x, c.y, r)
					sm.circle_radius = r
					sm._last_commit_text = "Circle r=%.4f (Ø%.4f)" % [r, r * 2.0]
					sm.status.emit(sm._last_commit_text)
					if sm.infer_enabled and circ_id != "":
						SketchOriginAnchor.apply(sm.sketch, [circ_id], "circle.center", c)
						sm.run_solve()
					if typed and circ_id != "":
						var rcid: String = sm.sketch.add_constraint(
								"radius", [{"entity": circ_id, "role": "self"}], r)
						sm._ensure_dimension_values()._record_dimension("radius", [circ_id], r, rcid)
				sm._tool_points.clear()
	sm._redraw()



## Two line picks and a side click. A zero inset adds no circle.
func _place_tangent_circle(p1: Vector2, p2: Vector2, side: Vector2) -> void:
	var sm = host
	var circ_id = SketchCircleTangent.build(sm.sketch, p1, p2, side, sm._ensure_click_targets()._pick_tolerance())
	if circ_id == "":
		sm.status.emit("Circle refused")
		return
	var r = float(sm.sketch.entity_info(circ_id).get("radius", 0.0))
	sm.circle_radius = r
	sm._last_commit_text = "Tangent circle Ø%.4f" % (r * 2.0)
	sm.status.emit(sm._last_commit_text)
	sm.run_solve()



func _circumcenter(a: Vector2, b: Vector2, c: Vector2) -> Variant:
	var sm = host
	var d = 2.0 * (a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y))
	if absf(d) < 1e-12:
		return null
	var ux = ((a.x * a.x + a.y * a.y) * (b.y - c.y)
			+ (b.x * b.x + b.y * b.y) * (c.y - a.y)
			+ (c.x * c.x + c.y * c.y) * (a.y - b.y)) / d
	var uy = ((a.x * a.x + a.y * a.y) * (c.x - b.x)
			+ (b.x * b.x + b.y * b.y) * (a.x - c.x)
			+ (c.x * c.x + c.y * c.y) * (b.x - a.x)) / d
	return Vector2(ux, uy)



## Third 3-point click on the circle of `radius` through p1 and p2 (the bulge).
func _three_point_end_at_radius(p1: Vector2, p2: Vector2, hover: Vector2, radius: float) -> Vector2:
	var sm = host
	var chord = p2 - p1
	var d = chord.length()
	if d < 1e-9:
		return hover
	var r = maxf(radius, d * 0.5 + 1e-6)
	var mid = (p1 + p2) * 0.5
	var n = Vector2(-chord.y, chord.x).normalized()
	var h = sqrt(maxf(0.0, r * r - (d * 0.5) * (d * 0.5)))
	var best_p3 = hover
	var best_score = INF
	for sign in [1.0, -1.0]:
		var c: Vector2 = mid + n * h * sign
		var from = hover - c
		if from.length_squared() < 1e-12:
			from = (p2 - c).rotated(PI * 0.5)
			if from.length_squared() < 1e-12:
				from = n
		var p3: Vector2 = c + from.normalized() * r
		if p3.distance_to(p1) < 1e-3 or p3.distance_to(p2) < 1e-3:
			p3 = c + from.rotated(0.35).normalized() * r
		var sa = (p1 - c).angle()
		var ea = (p3 - c).angle()
		var ma = (p2 - c).angle()
		var from_m = fposmod(ma - sa, TAU)
		var span = fposmod(ea - sa, TAU)
		if span < 1e-9:
			span = TAU
		var score = p3.distance_to(hover)
		if from_m > span + 1e-6:
			score += 1.0e6
		if score < best_score:
			best_score = score
			best_p3 = p3
	return best_p3



## Driving radius on a 3-point arc. Typed value is already the radius; an
## untyped click still gets a radius dim so the user (and walks) can type it.
func _drive_three_point_radius(aid: String, typed: bool) -> void:
	var sm = host
	if sm.sketch == null or aid == "":
		return
	var info: Dictionary = sm.sketch.entity_info(aid)
	var r = float(info.get("radius", 0.0))
	sm.remember_numeric(r)
	# Do not Fix-pin or solve yet: that inferred 90° and ate the film C pad.
	# The walk/film types R15 next; rebuild_keep_ends then pins.
	info = sm.sketch.entity_info(aid)
	r = float(info.get("radius", r))
	if r <= 1e-6:
		return
	if sm._ensure_constrain()._entity_has_constraint(aid, "radius") or sm._ensure_constrain()._entity_has_constraint(aid, "diameter"):
		sm._last_commit_text = "Arc · Three Point R%.4f" % r
		sm.status.emit(sm._last_commit_text)
		return
	var rcid: String = sm.sketch.add_constraint("radius", [{"entity": aid, "role": "self"}], r)
	if rcid == "":
		return
	sm._ensure_dimension_values()._record_dimension("radius", [aid], r, rcid)
	sm._ensure_smart_dim()._tag_label_anchor({"label_anchor": "rim"}, [aid])
	sm._last_commit_text = "Arc · Three Point R%.4f%s" % [r, " — typed" if typed else ""]
	sm.status.emit(sm._last_commit_text)
	sm._redraw()
	if typed:
		return
	# Immediate Smart Dim: the on-canvas editor is how a user types R15.
	for i in range(sm.dimensions.size() - 1, -1, -1):
		var dim: Dictionary = sm.dimensions[i]
		if str(dim.get("type", "")) == "radius" and str(dim.get("cid", "")) == rcid:
			sm._ensure_smart_dim()._emit_dimension_edit(i)
			break



## Construction +X / jaw diagonal used only as an angle datum. Undo/redo
## reissues entity ids, so the node dict is not the source of truth.
func _is_angle_datum_line(id: String) -> bool:
	var sm = host
	if id == "" or sm.sketch == null:
		return false
	# Undo/redo reissues e1… ids. A leftover dict entry must not tag a
	# profile Line as a datum (walk 1 A9 then skips the real cutter).
	if not sm.sketch.is_construction(id):
		return false
	if str(sm.sketch.entity_info(id).get("type", "")) != "line":
		return false
	if sm._angle_datum_lines.has(id):
		return true
	# Midpoint on a centreline is ordinary CL-through-origin, not a datum.
	# Treating it as one left the along-jaw leftover in place (wrench B2.10).
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		if str(info.get("type", "")) != "angle":
			continue
		for ref in info.get("refs", []):
			if typeof(ref) == TYPE_DICTIONARY and str(ref.get("entity", "")) == id:
				return true
	return false



func _click_arc(pos2: Vector2) -> void:
	var sm = host
	sm._tool_points.append(pos2)
	match sm.tool_variant:
		"three_point":
			if sm._tool_points.size() == 3:
				var p1 = sm._tool_points[0]
				var p2 = sm._tool_points[1]
				var p3 = sm._tool_points[2]
				var typed = _point_from_length
				var aid = SketchTangentArc.add_three_point(
						sm.sketch, p1, p2, p3, sm._ensure_snap_infer()._snap_radius())
				if aid != "":
					_drive_three_point_radius(aid, typed)
				sm._tool_points.clear()
		"tangent":
			# First click near existing curve endpoint; second = end.
			if sm._tool_points.size() == 2:
				var start_pt = sm._tool_points[0]
				var end_pt = sm._tool_points[1]
				var aid = SketchTangentArc.build(sm.sketch, start_pt, end_pt, sm._ensure_snap_infer()._snap_radius())
				if aid != "":
					var info: Dictionary = sm.sketch.entity_info(aid)
					sm.remember_numeric(float(info.get("radius", 0.0)))
					sm.run_solve()
				else:
					# Empty-space two clicks still make a free arc (no host).
					var chord = end_pt - start_pt
					var r_free = chord.length() * 0.5
					if r_free > 1e-6:
						var mid = (start_pt + end_pt) * 0.5
						var n = Vector2(-chord.y, chord.x).normalized()
						var c = mid + n * r_free
						sm.remember_numeric(r_free)
						sm.sketch.add_arc(c.x, c.y, r_free, (start_pt - c).angle(), (end_pt - c).angle())
					else:
						sm.status.emit("Tangent Arc: radius must be positive")
				sm._tool_points.clear()
		_:  # center
			if sm._tool_points.size() == 3:
				var c = sm._tool_points[0]
				var start_pt = sm._tool_points[1]
				var end_pt = sm._tool_points[2]
				var r = c.distance_to(start_pt)
				if r > 1e-6:
					sm.remember_numeric(r)
					sm.sketch.add_arc(c.x, c.y, r, (start_pt - c).angle(), (end_pt - c).angle())
				sm._tool_points.clear()
	sm._redraw()



func _add_slot(a: Vector2, b: Vector2, half_w: float) -> void:
	var sm = host
	var d = b - a
	if d.length() < 1e-6 or half_w < 1e-6:
		return
	sm._undo_note("Slot")
	var r = half_w
	var n = Vector2(-d.y, d.x).normalized() * r
	var p_top_a = a + n
	var p_top_b = b + n
	var p_bot_a = a - n
	var p_bot_b = b - n
	var top: String = sm.sketch.add_line(p_top_a.x, p_top_a.y, p_top_b.x, p_top_b.y)
	var bot: String = sm.sketch.add_line(p_bot_a.x, p_bot_a.y, p_bot_b.x, p_bot_b.y)
	var out_b = d.normalized()
	var out_a = -out_b
	# CCW semicircle through the outward direction: start = outward-90°, end = outward+90°.
	var cap_b: String = sm.sketch.add_arc(b.x, b.y, r, out_b.angle() - PI * 0.5, out_b.angle() + PI * 0.5)
	var cap_a: String = sm.sketch.add_arc(a.x, a.y, r, out_a.angle() - PI * 0.5, out_a.angle() + PI * 0.5)
	sm.sketch.add_constraint("radius", [{"entity": cap_a, "role": "self"}], r)
	sm.sketch.add_constraint("radius", [{"entity": cap_b, "role": "self"}], r)
	var dist_cid: String = sm.sketch.add_constraint("distance", [
		{"entity": cap_a, "role": "center"},
		{"entity": cap_b, "role": "center"}], a.distance_to(b))
	sm._ensure_dimension_values()._record_dimension("distance", [cap_a, cap_b], a.distance_to(b), dist_cid)
	sm._ensure_dimension_values()._record_dimension("radius", [cap_a], r, "")
	sm.run_solve()
	# Arc rules can drift the caps; put the four joints back on the circles.
	_weld_slot(top, bot, cap_a, cap_b, a, b, r)
	# Keep the joints through the extrude re-solve (1e-6 wire tolerance).
	sm.sketch.add_constraint("coincident", [
		{"entity": top, "role": "start"},
		{"entity": cap_a, "role": "start"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": top, "role": "end"},
		{"entity": cap_b, "role": "end"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": bot, "role": "start"},
		{"entity": cap_a, "role": "end"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": bot, "role": "end"},
		{"entity": cap_b, "role": "start"}], 0.0)



## Rectangle: H/V on the four sides plus coincident corners, so the rect
## stays rectangular under later edits.
func _infer_rect(l1: String, l2: String, l3: String, l4: String) -> void:
	var sm = host
	if not sm.infer_enabled or "" in [l1, l2, l3, l4]:
		return
	for lid in [l1, l3]:
		sm.sketch.add_constraint("horizontal", [{"entity": lid, "role": "self"}], 0.0)
	for lid in [l2, l4]:
		sm.sketch.add_constraint("vertical", [{"entity": lid, "role": "self"}], 0.0)
	var corners = [[l1, "end", l2, "start"], [l2, "end", l3, "start"],
		[l3, "end", l4, "start"], [l4, "end", l1, "start"]]
	for c in corners:
		sm.sketch.add_constraint("coincident", [
			{"entity": c[0], "role": c[1]},
			{"entity": c[2], "role": c[3]}], 0.0)
	_pin_rect_corner_at_origin([l1, l2, l3, l4])
	sm.run_solve()



## A corner rectangle that starts on the sketch origin is fully defined once
## its two side lengths are driving. Without this pin the profile still has
## two translational degrees of freedom and a later length edit slides it.
func _pin_rect_corner_at_origin(line_ids: Array) -> void:
	var sm = host
	if sm.sketch == null:
		return
	var best_id = ""
	var best_role = ""
	var best = SketchMode.ORIGIN_PIN_TOL * SketchMode.ORIGIN_PIN_TOL
	for lid in line_ids:
		var info: Dictionary = sm.sketch.entity_info(str(lid))
		if str(info.get("type", "")) != "line":
			continue
		for role in ["start", "end"]:
			var p: Vector2 = info[role]
			var d = p.length_squared()
			if d <= best:
				best = d
				best_id = str(lid)
				best_role = role
	if best_id == "":
		return
	var origin = sm.sketch.add_point(0.0, 0.0)
	if origin == "":
		return
	sm.sketch.set_construction(origin, true)
	sm.sketch.add_constraint("fix", [{"entity": origin, "role": "self"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": origin, "role": "self"},
		{"entity": best_id, "role": best_role}], 0.0)



## Centre-3-pt rectangle: driving width on the short side, and an angle from
## the long side to a construction line along sketch +X through the centre.
## `opp_long_id` is the opposite long side; a construction diagonal pins the
## centre so a later width edit cannot flatten the driving angle.
func _add_centre_rect_dimensions(long_id: String, short_id: String, opp_long_id: String,
		ctr: Vector2, pt_id: String) -> void:
	var sm = host
	if sm.sketch == null:
		return
	var short_info: Dictionary = sm.sketch.entity_info(short_id)
	if str(short_info.get("type", "")) == "line":
		var a: Vector2 = short_info["end"]
		var b: Vector2 = short_info["start"]
		var width = a.distance_to(b)
		if width > 1e-6:
			var cid: String = sm.sketch.add_constraint("distance", [
				{"entity": short_id, "role": "start"},
				{"entity": short_id, "role": "end"}], width)
			sm._ensure_dimension_values()._record_dimension("distance", [short_id], width, cid, "jaw_width")
	if pt_id != "" and long_id != "" and opp_long_id != "":
		var ia: Dictionary = sm.sketch.entity_info(long_id)
		var ic: Dictionary = sm.sketch.entity_info(opp_long_id)
		if str(ia.get("type", "")) == "line" and str(ic.get("type", "")) == "line":
			var ra: Vector2 = ia["start"]
			var rc: Vector2 = ic["start"]
			var diag: String = sm.sketch.add_line(ra.x, ra.y, rc.x, rc.y)
			if diag != "":
				sm.sketch.set_construction(diag, true)
				sm._angle_datum_lines[diag] = true
				sm.sketch.add_constraint("coincident", [
					{"entity": long_id, "role": "start"},
					{"entity": diag, "role": "start"}], 0.0)
				sm.sketch.add_constraint("coincident", [
					{"entity": opp_long_id, "role": "start"},
					{"entity": diag, "role": "end"}], 0.0)
				sm.sketch.add_constraint("midpoint", [
					{"entity": pt_id, "role": "self"},
					{"entity": diag, "role": "self"}], 0.0)
		sm.sketch.add_constraint("fix", [{"entity": pt_id, "role": "self"}], 0.0)
	_add_angle_to_horizontal(long_id, ctr, pt_id, "jaw_angle")
	sm.run_solve()



## Construction +X through `through`, plus a driving angle to `line_id`.
## The construction line stays construction so it is not part of the profile.
## `pt_id` when set is kept on that line (the rectangle centre).
func _add_angle_to_horizontal(line_id: String, through: Vector2, pt_id: String = "",
		callout: String = "") -> void:
	var sm = host
	if sm.sketch == null or line_id == "" or _line_has_angle_dim(line_id):
		return
	var info: Dictionary = sm.sketch.entity_info(line_id)
	if str(info.get("type", "")) != "line":
		return
	var span: float = (info["end"] - info["start"]).length()
	var half = maxf(span * 0.75, 15.0)
	var a = through + Vector2(-half, 0.0)
	var b = through + Vector2(half, 0.0)
	var xid: String = sm.sketch.add_line(a.x, a.y, b.x, b.y)
	if xid == "":
		return
	sm.sketch.set_construction(xid, true)
	sm._angle_datum_lines[xid] = true
	sm.sketch.add_constraint("horizontal", [{"entity": xid, "role": "self"}], 0.0)
	if pt_id == "":
		pt_id = sm.sketch.add_point(through.x, through.y)
	if pt_id != "":
		sm.sketch.add_constraint("point_on_line", [
			{"entity": pt_id, "role": "self"},
			{"entity": xid, "role": "self"}], 0.0)
	var ang = sm._ensure_smart_dim()._lines_signed_angle(xid, line_id)
	var cid: String = sm.sketch.add_constraint("angle", [
		{"entity": xid, "role": "self"},
		{"entity": line_id, "role": "self"}], ang, true)
	var recorded = sm._ensure_jaw_trim()._normalize_jaw_angle_rad(ang) if callout == "jaw_angle" else ang
	sm._ensure_dimension_values()._record_dimension("angle", [xid, line_id], recorded, cid, callout)



func _line_locked_axis(line_id: String) -> bool:
	var sm = host
	if sm.sketch == null or line_id == "":
		return false
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		var kind = str(info.get("type", ""))
		if kind != "horizontal" and kind != "vertical":
			continue
		for ref in info.get("refs", []):
			if str(ref.get("entity", "")) == line_id:
				return true
	return false



func _line_has_angle_dim(line_id: String) -> bool:
	var sm = host
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		if str(dim.get("type", "")) != "angle":
			continue
		for id in dim.get("ids", []):
			if str(id) == line_id:
				return true
	return false



## Closed quad: coincident corners, parallel opposite sides, perpendicular
## neighbours. Axis-aligned rects also get H/V. Rotated centre-rects must not.
func _constrain_quad(l1: String, l2: String, l3: String, l4: String, axis_aligned: bool) -> void:
	var sm = host
	if "" in [l1, l2, l3, l4]:
		return
	var ids: Array[String] = [l1, l2, l3, l4]
	_weld_loop(ids)
	for i in 4:
		sm.sketch.add_constraint("coincident", [
			{"entity": ids[i], "role": "end"},
			{"entity": ids[(i + 1) % 4], "role": "start"}], 0.0)
	sm.sketch.add_constraint("parallel", [
		{"entity": l1, "role": "self"}, {"entity": l3, "role": "self"}], 0.0)
	sm.sketch.add_constraint("parallel", [
		{"entity": l2, "role": "self"}, {"entity": l4, "role": "self"}], 0.0)
	sm.sketch.add_constraint("perpendicular", [
		{"entity": l1, "role": "self"}, {"entity": l2, "role": "self"}], 0.0)
	if axis_aligned:
		for lid in [l1, l3]:
			sm.sketch.add_constraint("horizontal", [{"entity": lid, "role": "self"}], 0.0)
		for lid in [l2, l4]:
			sm.sketch.add_constraint("vertical", [{"entity": lid, "role": "self"}], 0.0)
	sm.run_solve()
	_weld_loop(ids)



## Copy each edge's end onto the next edge's start so contour_faces (1e-6)
## sees one wire even when a later solve only partially converges.
func _weld_loop(ids: Array) -> void:
	var sm = host
	if sm.sketch == null or ids.size() < 2:
		return
	for i in ids.size():
		var a_id = str(ids[i])
		var b_id = str(ids[(i + 1) % ids.size()])
		var ia: Dictionary = sm.sketch.entity_info(a_id)
		var ib: Dictionary = sm.sketch.entity_info(b_id)
		if ia.get("type", "") != "line" or ib.get("type", "") != "line":
			continue
		sm.sketch.set_entity_geometry(b_id, {"start": ia["end"], "end": ib["end"]})



func _weld_slot(top: String, bot: String, cap_a: String, cap_b: String,
		a: Vector2, b: Vector2, r: float) -> void:
	var sm = host
	var d = b - a
	if d.length() < 1e-9:
		return
	var n = Vector2(-d.y, d.x).normalized() * r
	sm.sketch.set_entity_geometry(top, {"start": a + n, "end": b + n})
	sm.sketch.set_entity_geometry(bot, {"start": a - n, "end": b - n})
	var out_b = d.normalized()
	var out_a = -out_b
	_set_arc_ends(cap_b, b, r, out_b.angle() - PI * 0.5, out_b.angle() + PI * 0.5)
	_set_arc_ends(cap_a, a, r, out_a.angle() - PI * 0.5, out_a.angle() + PI * 0.5)
	var ainfo: Dictionary = sm.sketch.entity_info(cap_a)
	var binfo: Dictionary = sm.sketch.entity_info(cap_b)
	if not ainfo.is_empty() and not binfo.is_empty():
		sm.sketch.set_entity_geometry(top, {"start": ainfo["start"], "end": binfo["end"]})
		sm.sketch.set_entity_geometry(bot, {"start": ainfo["end"], "end": binfo["start"]})



func _set_arc_ends(id: String, c: Vector2, r: float, sa: float, ea: float) -> void:
	var sm = host
	sm.sketch.set_entity_geometry(id, {
		"center": c,
		"radius": r,
		"start_angle": sa,
		"end_angle": ea,
		"start": c + Vector2.from_angle(sa) * r,
		"end": c + Vector2.from_angle(ea) * r,
	})



## Double-click or right-click ends a line chain / commits a spline.
func end_chain() -> void:
	var sm = host
	sm._ensure_snap_infer()._hide_infer_hint()
	if sm.tool == SketchMode.Tool.SPLINE and sm._spline_pts.size() >= 2:
		sm._ensure_ops()._commit_spline()
	elif _auto_close and (sm.tool == SketchMode.Tool.LINE or sm.tool == SketchMode.Tool.CENTERLINE):
		# Explicit end: close open polyline even when ends are far apart.
		_try_close_open_chain(0.5, true)
	sm._tool_points.clear()
	sm._length_override = -1.0
	_update_preview()



func set_auto_close(on: bool) -> void:
	var sm = host
	_auto_close = on



func has_open_chain() -> bool:
	var sm = host
	return (sm.tool == SketchMode.Tool.LINE or sm.tool == SketchMode.Tool.CENTERLINE) and sm._tool_points.size() >= 1



func _append_preview_seg(im: ImmediateMesh, a: Vector2, b: Vector2) -> void:
	var sm = host
	im.surface_add_vertex(sm._to3(a))
	im.surface_add_vertex(sm._to3(b))




func _append_slot_preview(im: ImmediateMesh, a: Vector2, b: Vector2, r: float) -> void:
	var sm = host
	var d = b - a
	if d.length() < 1e-6 or r < 1e-6:
		im.surface_add_vertex(sm._to3(a))
		im.surface_add_vertex(sm._to3(b))
		return
	var n = Vector2(-d.y, d.x).normalized() * r
	sm._append_entity_lines(im, {"type": "line", "start": a + n, "end": b + n})
	sm._append_entity_lines(im, {"type": "line", "start": a - n, "end": b - n})
	var out_b = d.normalized()
	var out_a = -out_b
	sm._append_entity_lines(im, {
		"type": "arc", "center": b, "radius": r,
		"start_angle": out_b.angle() - PI * 0.5,
		"end_angle": out_b.angle() + PI * 0.5,
	})
	sm._append_entity_lines(im, {
		"type": "arc", "center": a, "radius": r,
		"start_angle": out_a.angle() - PI * 0.5,
		"end_angle": out_a.angle() + PI * 0.5,
	})



## Pointer -> the across-flats "tip" `_polygon_ring_vertices` expects: its
## distance from the centre is the AF, so the circumscribed circle passes
## through the pointer. A typed length bypasses this (effective_hover()).
func _polygon_pointer_tip(c: Vector2, p: Vector2) -> Vector2:
	var sm = host
	if sm.tool_variant != "across_flats":
		return p
	return c + (p - c) * sqrt(3.0)



## Across-flats is always a flats-horizontal hex (start angle 0). The drag
## length is the across-flats size; the vertex variant keeps the pointer angle.
func _polygon_ring_vertices(c: Vector2, tip: Vector2) -> Array[Vector2]:
	var sm = host
	var drag = c.distance_to(tip)
	var n = sm.polygon_sides
	var radius = drag
	var start_angle = (tip - c).angle() if drag > 1e-9 else 0.0
	if sm.tool_variant == "across_flats":
		n = 6
		radius = drag / sqrt(3.0)
		start_angle = 0.0
	var verts: Array[Vector2] = []
	if n < 3 or radius < 1e-9:
		return verts
	for i in range(n):
		var a = start_angle + TAU * float(i) / float(n)
		verts.append(c + Vector2(cos(a), sin(a)) * radius)
	return verts



## Live across-flats / vertex ring. Empty until the centre click is down.
func polygon_preview_vertices() -> Array[Vector2]:
	var sm = host
	if sm.tool != SketchMode.Tool.POLYGON or sm._tool_points.is_empty():
		return []
	return _polygon_ring_vertices(sm._tool_points[0], sm.effective_hover())



func _update_preview() -> void:
	var sm = host
	# Smart Dim's centre pick is a status sentence, not a drawn cross.
	if sm.tool == SketchMode.Tool.SMART_DIM:
		sm._snap_marker = null
	var im = ImmediateMesh.new()
	var has = false
	var dragging = not sm._drag.is_empty()
	var trim_hover = sm.tool == SketchMode.Tool.TRIM and sm._trim_hover_id != ""
	if sm._tool_points.size() > 0 or dragging or trim_hover or sm._spline_pts.size() > 0:
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		has = true
	if trim_hover and sm.sketch != null:
		sm._append_entity_lines(im, sm.sketch.entity_info(sm._trim_hover_id))
	if dragging:
		sm._append_entity_lines(im, sm._drag["preview_info"])
	if sm._spline_pts.size() > 0:
		# Preview = committed fit points plus an imaginary point at the cursor.
		var preview_pts: Array[Vector2] = sm._spline_pts.duplicate()
		preview_pts.append(sm._hover)
		var densified = sm._ensure_ops()._densify_fit_spline(preview_pts)
		for i in range(densified.size() - 1):
			im.surface_add_vertex(sm._to3(densified[i]))
			im.surface_add_vertex(sm._to3(densified[i + 1]))
	if sm._tool_points.size() > 0:
		var last = sm._tool_points[sm._tool_points.size() - 1]
		var tip = sm.effective_hover()
		match sm.tool:
			SketchMode.Tool.LINE, SketchMode.Tool.CENTERLINE:
				im.surface_add_vertex(sm._to3(last))
				im.surface_add_vertex(sm._to3(tip))
			SketchMode.Tool.RECT:
				if sm.tool_variant == "center_three_point":
					sm._ensure_jaw_trim()._append_jaw_preview(im, tip)
				else:
					var a = sm._tool_points[0]
					var b = tip
					im.surface_add_vertex(sm._to3(a)); im.surface_add_vertex(sm._to3(Vector2(b.x, a.y)))
					im.surface_add_vertex(sm._to3(Vector2(b.x, a.y))); im.surface_add_vertex(sm._to3(b))
					im.surface_add_vertex(sm._to3(b)); im.surface_add_vertex(sm._to3(Vector2(a.x, b.y)))
					im.surface_add_vertex(sm._to3(Vector2(a.x, b.y))); im.surface_add_vertex(sm._to3(a))
			SketchMode.Tool.CIRCLE:
				var c = sm._tool_points[0]
				var r = c.distance_to(tip)
				var steps = 48
				for i in range(steps):
					var a0 = TAU * i / steps
					var a1 = TAU * (i + 1) / steps
					im.surface_add_vertex(sm._to3(c + Vector2(cos(a0), sin(a0)) * r))
					im.surface_add_vertex(sm._to3(c + Vector2(cos(a1), sin(a1)) * r))
			SketchMode.Tool.ELLIPSE:
				var c = sm._tool_points[0]
				if sm._tool_points.size() == 1:
					im.surface_add_vertex(sm._to3(c))
					im.surface_add_vertex(sm._to3(tip))
				else:
					var posed = SketchEllipse.pose(c, sm._tool_points[1], tip)
					if posed.is_empty():
						im.surface_add_vertex(sm._to3(c))
						im.surface_add_vertex(sm._to3(tip))
					else:
						posed["type"] = "ellipse"
						sm._append_entity_lines(im, posed)
			SketchMode.Tool.ARC:
				var c = sm._tool_points[0]
				if sm._tool_points.size() == 1:
					im.surface_add_vertex(sm._to3(c))
					im.surface_add_vertex(sm._to3(tip))
				else:
					var start_pt = sm._tool_points[1]
					var r = c.distance_to(start_pt)
					var s = (start_pt - c).angle()
					var e = (tip - c).angle()
					if e < s:
						e += TAU
					var steps2 = 32
					for i in range(steps2):
						var a0 = s + (e - s) * i / steps2
						var a1 = s + (e - s) * (i + 1) / steps2
						im.surface_add_vertex(sm._to3(c + Vector2(cos(a0), sin(a0)) * r))
						im.surface_add_vertex(sm._to3(c + Vector2(cos(a1), sin(a1)) * r))
			SketchMode.Tool.POLYGON:
				var c = sm._tool_points[0]
				var verts = _polygon_ring_vertices(c, tip)
				var r = c.distance_to(verts[0]) if not verts.is_empty() else 0.0
				var steps = 48
				for i in range(steps):
					var a0 = TAU * i / steps
					var a1 = TAU * (i + 1) / steps
					im.surface_add_vertex(sm._to3(c + Vector2(cos(a0), sin(a0)) * r))
					im.surface_add_vertex(sm._to3(c + Vector2(cos(a1), sin(a1)) * r))
				var n = verts.size()
				for i in range(n):
					im.surface_add_vertex(sm._to3(verts[i]))
					im.surface_add_vertex(sm._to3(verts[(i + 1) % n]))
			SketchMode.Tool.SLOT:
				_append_slot_preview(im, last, tip, sm.slot_radius)
	if has:
		im.surface_end()
		if trim_hover:
			sm._preview_material.albedo_color = Color(1.0, 0.25, 0.2, 0.95)
		else:
			sm._preview_material.albedo_color = Color(0.5, 0.8, 1.0, 0.8)
		sm._preview_node.mesh = im
	else:
		sm._preview_node.mesh = null
	sm._sync_pick_marker()
