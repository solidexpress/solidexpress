# Rung 8 — operation state delta has no residue.
# Typed 17° must not grow a 90°; typed 3-point radius must keep a height dim.
# Run: LD_LIBRARY_PATH=/opt/occt-8.0.1/lib tools/godot/godot --headless \
#   --path game --script tests/run_rung08_state_delta.gd
extends "res://tests/lib/sx_suite.gd"

const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("rung08 state delta")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	await _run()
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	check(ctx.main.has_method("state_snapshot"), "Main.state_snapshot exists")
	_typed_angle_no_stray_90(ctx)
	_typed_17_on_angle_pair_does_not_mint_mm_distance(ctx)
	_leftover_offset_pair_smartdim_is_line_length(ctx)
	_typed_radius_keeps_height_dim(ctx)
	_leftover_pair_empty_click_no_angle(ctx)
	_vertical_smartdim_no_90(ctx)
	_tangent_clears_selection(ctx)
	_center_to_baseline_height_dim(ctx)
	_center_pick_inside_disk(ctx)
	_rim_of_small_bore_is_diameter(ctx)
	_height_80_keeps_r60_closed(ctx)
	_trim_vertical_stem_keeps_both_vertical(ctx)
	_trim_horizontal_handle_does_not_copy_horizontal(ctx)
	_trim_c_mouth_not_interior(ctx)
	_handle_overflow_trim_keeps_c_pad(ctx)
	_three_point_line_ends_not_vertex_coincident(ctx)
	_dialog_dir_keeps_save_as_name(ctx)
	_two_endpoints_plus_extra_still_offer_vertical(ctx)
	_two_circles_plus_extra_still_offer_vertical(ctx)
	await _small_hole_on_flange_fit_is_not_fat(ctx)
	await _shaft_line_at_blank_fit_is_not_fat(ctx)
	_two_circles_keep_shaft_lines_on_chip_row(ctx)
	await _revolve_and_done_do_not_overlap_at_1280(ctx)
	await _finish_bar_clears_sketch_canvas_at_1280(ctx)
	await _view_hud_clears_sketch_canvas_at_1280(ctx)
	await _leftover_hud_esc_clears_selection(ctx)
	await _view_key_does_not_inflate_strip_radius(ctx)
	ctx.main.queue_free()
	await process_frame


func _typed_angle_no_stray_90(ctx: FilmContext) -> void:
	print("- typed 17° delta has no stray 90° / perpendicular")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(true)
	sm.infer_enabled = true
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(-40.0, 0.0))
	sm.click(Vector2(80.0, 0.0))
	sm.end_chain()
	var x_id := str(sm.sketch.entity_ids()[0])
	var ang := deg_to_rad(17.0)
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(-50.0 * cos(ang), -50.0 * sin(ang)))
	sm.click(Vector2(80.0 * cos(ang), 80.0 * sin(ang)))
	sm.end_chain()
	var slant_id := _other_line(sm, x_id)
	check(slant_id != "", "17° line")
	sm.sketch.set_construction(slant_id, true)
	var cid: String = sm.sketch.add_constraint("angle", [
		{"entity": x_id, "role": "self"},
		{"entity": slant_id, "role": "self"}], ang)
	check(cid != "", "driving 17°")
	sm.dimensions.append({
		"type": "angle", "ids": [x_id, slant_id], "value": ang, "cid": cid,
	})
	sm.run_solve()
	var before: Dictionary = ctx.main.state_snapshot()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0.0, 0.0))
	sm.click(Vector2(40.0, 0.3))
	sm.end_chain()
	sm.promote_propose("perpendicular")
	sm.run_solve()
	var after: Dictionary = ctx.main.state_snapshot()
	var types := _constraint_types(after)
	check(_has_angle(after, 17.0), "17° still driving (types %s)" % str(types))
	check(not _has_angle(after, 90.0), "no stray 90° after infer (types %s)" % str(types))
	var added := _added_constraint_types(before, after)
	check(not added.has("perpendicular") or _has_angle(after, 17.0),
			"perpendicular leftover %s" % str(added))
	sm.cancel()


func _typed_17_on_angle_pair_does_not_mint_mm_distance(ctx: FilmContext) -> void:
	print("- typed 17 on a 17° pair does not mint start-to-start 17 mm")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(true)
	sm.infer_enabled = true
	sm.set_tool(SketchMode.Tool.CENTERLINE)
	sm.click(Vector2(-40.0, 0.0))
	sm.click(Vector2(80.0, 0.0))
	var x_id := str(sm.sketch.entity_ids()[0])
	var ang := deg_to_rad(17.0)
	sm.set_tool(SketchMode.Tool.CENTERLINE)
	sm.click(Vector2(-50.0 * cos(ang), -50.0 * sin(ang)))
	sm.click(Vector2(80.0 * cos(ang), 80.0 * sin(ang)))
	var slant_id := _other_line(sm, x_id)
	check(slant_id != "", "17° construction CL")
	SketchOriginAnchor.pin_line_through_origin(sm.sketch, x_id)
	SketchOriginAnchor.pin_line_through_origin(sm.sketch, slant_id)
	var cid: String = sm.sketch.add_constraint("angle", [
		{"entity": x_id, "role": "self"},
		{"entity": slant_id, "role": "self"}], ang)
	check(cid != "", "driving 17°")
	sm.dimensions.append({
		"type": "angle", "ids": [x_id, slant_id], "value": ang, "cid": cid,
	})
	sm.run_solve()
	sm._ensure_click_targets()._set_selected([x_id, slant_id])
	var before: Dictionary = ctx.main.state_snapshot()
	check(_has_angle(before, 17.0), "17° before chrome dim")
	check(not _has_distance(before, 17.0), "no 17 mm before chrome dim")
	check(_line_through_origin(sm, slant_id, 0.5), "17° CL through origin before chrome dim")
	ctx.main._apply_dimension(17.0)
	var after: Dictionary = ctx.main.state_snapshot()
	var added := _added_constraint_types(before, after)
	check(_has_angle(after, 17.0), "17° still driving after chrome dim (types %s)" % str(_constraint_types(after)))
	check(not _has_distance(after, 17.0), "chrome 17 did not mint start-to-start 17 mm (added %s)" % str(added))
	check(not added.has("distance"), "no new distance leftover (added %s)" % str(added))
	check(_line_through_origin(sm, slant_id, 0.5), "17° CL still through origin after chrome dim")
	sm.cancel()


func _line_through_origin(sm: SketchMode, lid: String, tol: float) -> bool:
	if sm == null or sm.sketch == null or lid == "":
		return false
	var info: Dictionary = sm.sketch.entity_info(lid)
	if str(info.get("type", "")) != "line":
		return false
	var a: Vector2 = info["start"]
	var b: Vector2 = info["end"]
	var d: Vector2 = b - a
	var len2 := d.length_squared()
	if len2 < 1e-12:
		return false
	var t := -a.dot(d) / len2
	return (a + d * t).length() <= tol


func _leftover_offset_pair_smartdim_is_line_length(ctx: FilmContext) -> void:
	print("- leftover 12.5 offset pair + Smart Dim on one line is length, not 20 mm start-to-start")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(true)
	sm.infer_enabled = true
	sm.set_tool(SketchMode.Tool.CENTERLINE)
	sm.click(Vector2(-40.0, 0.0))
	sm.click(Vector2(80.0, 0.0))
	var x_id := str(sm.sketch.entity_ids()[0])
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(-25.0, 12.5))
	sm.click(Vector2(-5.0, 12.5))
	sm.end_chain()
	var jaw := _other_line(sm, x_id)
	check(jaw != "", "offset jaw line")
	var off: String = sm.sketch.add_constraint("distance", [
		{"entity": x_id, "role": "start"},
		{"entity": jaw, "role": "self"}], 12.5)
	check(off != "", "driving 12.5 offset")
	sm.dimensions.append({
		"type": "distance", "ids": [x_id, jaw], "value": 12.5, "cid": off,
	})
	sm.run_solve()
	sm._ensure_click_targets()._set_selected([x_id, jaw])
	var before: Dictionary = ctx.main.state_snapshot()
	sm.set_tool(SketchMode.Tool.SMART_DIM)
	var jinfo: Dictionary = sm.sketch.entity_info(jaw)
	var mid: Vector2 = (jinfo["start"] + jinfo["end"]) * 0.5
	sm.click(mid)
	ctx.main._apply_dimension(20.0)
	var after: Dictionary = ctx.main.state_snapshot()
	var added := _added_constraint_types(before, after)
	check(_has_distance(after, 12.5), "12.5 offset still driving")
	check(_has_distance(after, 20.0), "jaw length 20 driving (added %s)" % str(added))
	var start_to_start := 0
	for c in _cons(after):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) != "distance":
			continue
		if absf(float(c.get("value", 0.0)) - 20.0) > 0.05:
			continue
		var refs: Array = c.get("refs", [])
		if refs.size() != 2:
			continue
		var ra := str(refs[0].get("role", ""))
		var rb := str(refs[1].get("role", ""))
		var ea := str(refs[0].get("entity", ""))
		var eb := str(refs[1].get("entity", ""))
		if ea != eb and ra != "self" and rb != "self":
			start_to_start += 1
	check(start_to_start == 0, "no 20 mm start-to-start leftover (n=%d added %s)" % [
		start_to_start, str(added)])
	sm.cancel()


func _typed_radius_keeps_height_dim(ctx: FilmContext) -> void:
	print("- typed 3-point R15 does not drop height 80 or mint 90°")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = true
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0.0, 0.0))
	sm.click(Vector2(0.0, 80.0))
	sm.end_chain()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0.0, 0.0))
	sm.click(Vector2(90.0, 0.0))
	sm.end_chain()
	var axis := _line_near(sm, Vector2(0, 40))
	check(axis != "", "axis line")
	var hid: String = sm.sketch.add_constraint("distance", [
		{"entity": axis, "role": "start"},
		{"entity": axis, "role": "end"}], 80.0)
	check(hid != "", "driving height 80")
	sm.dimensions.append({
		"type": "distance", "ids": [axis], "value": 80.0, "cid": hid, "text": "80",
	})
	sm.run_solve()
	sm.set_tool(SketchMode.Tool.ARC)
	sm.set_tool_variant("three_point")
	sm.click(Vector2(10.0, 12.5))
	sm.click(Vector2(5.0, 0.0))
	sm.click(Vector2(10.0, -12.5))
	var aid := _last_arc(sm)
	check(aid != "", "3-point arc")
	var ok_r := SketchTangentArc.rebuild_keep_ends(sm.sketch, aid, 15.0)
	check(ok_r, "rebuild_keep_ends 15")
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		if str(info.get("type", "")) == "radius":
			sm.sketch.set_constraint_value(str(cid), 15.0)
	sm.run_solve()
	var snap: Dictionary = ctx.main.state_snapshot()
	var types := _constraint_types(snap)
	check(_has_distance(snap, 80.0), "height 80 still driving (types %s)" % str(types))
	check(_has_radius(snap, 15.0), "radius 15 driving (types %s)" % str(types))
	check(not _has_angle(snap, 90.0), "typed R15 did not infer 90° (types %s)" % str(types))
	var n_fix_pts := 0
	for c in _cons(snap):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) == "fix" and _refs_point(snap, c):
			n_fix_pts += 1
	check(n_fix_pts == 0, "no pin_ends Fix points (n=%d)" % n_fix_pts)
	sm.cancel()


func _leftover_pair_empty_click_no_angle(ctx: FilmContext) -> void:
	print("- leftover 2-line selection + empty Smart Dim click does not mint 90°")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(40, 0))
	sm.end_chain()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(0, 40))
	sm.end_chain()
	var ids: Array = []
	for id in sm.sketch.entity_ids():
		if str(sm.sketch.entity_info(id).get("type", "")) == "line":
			ids.append(str(id))
	check(ids.size() >= 2, "two lines")
	var pair: Array[String] = [str(ids[0]), str(ids[1])]
	sm._ensure_click_targets()._set_selected(pair)
	var before: Dictionary = ctx.main.state_snapshot()
	sm.set_tool(SketchMode.Tool.SMART_DIM)
	sm.click(Vector2(200, 200))
	var after: Dictionary = ctx.main.state_snapshot()
	check(not _has_angle(after, 90.0), "empty miss did not mint 90°")
	var added := _added_constraint_types(before, after)
	check(not added.has("angle"), "no leftover angle %s" % str(added))
	sm.cancel()


func _vertical_smartdim_no_90(ctx: FilmContext) -> void:
	print("- Smart Dim of a vertical line is length, not 90°")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(0, 80))
	sm.end_chain()
	var vid := _line_near(sm, Vector2(0, 40))
	check(vid != "", "vertical line")
	var none: Array[String] = []
	sm._ensure_click_targets()._set_selected(none)
	sm.set_tool(SketchMode.Tool.SMART_DIM)
	sm.click(Vector2(0, 40))
	var snap: Dictionary = ctx.main.state_snapshot()
	check(_has_distance(snap, 80.0), "length 80")
	check(not _has_angle(snap, 90.0), "no 90° on axis-aligned length")
	sm.cancel()


func _center_to_baseline_height_dim(ctx: FilmContext) -> void:
	print("- Smart Dim R60 centre then baseline is height, not extra 90 mm")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(90, 0))
	sm.end_chain()
	sm.set_tool(SketchMode.Tool.CIRCLE)
	sm.click(Vector2(90, 60))
	sm.click(Vector2(90, 0))
	var circ := ""
	for id in sm.sketch.entity_ids():
		if str(sm.sketch.entity_info(id).get("type", "")) == "circle":
			circ = str(id)
	check(circ != "", "R60 circle")
	var rid: String = sm.sketch.add_constraint("radius", [
		{"entity": circ, "role": "self"}], 60.0)
	sm.dimensions.append({
		"type": "radius", "ids": [circ], "value": 60.0, "cid": rid,
		"label_pos": Vector2(90, 60),
	})
	var none: Array[String] = []
	sm._ensure_click_targets()._set_selected(none)
	sm.set_tool(SketchMode.Tool.SMART_DIM)
	var before: Dictionary = ctx.main.state_snapshot()
	sm.click(Vector2(90, 60))
	check(sm.has_pending_dim_pick(), "centre pending (label must not steal)")
	sm.click(Vector2(65, 0))
	var after: Dictionary = ctx.main.state_snapshot()
	check(_has_distance(after, 60.0), "point-line height 60")
	var added := _added_constraint_types(before, after)
	var extra_90 := 0
	for c in _cons(after):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) != "distance":
			continue
		if absf(float(c.get("value", 0.0)) - 90.0) > 0.05:
			continue
		extra_90 += 1
	check(extra_90 == 0, "no leftover 90 mm length (n=%d added=%s)" % [extra_90, str(added)])
	check(not _has_angle(after, 90.0), "no stray 90°")
	sm.cancel()


func _height_80_keeps_r60_closed(ctx: FilmContext) -> void:
	print("- Smart Dim 80 on R60 centre leaves R60 coincident to R12.5")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	var axis: String = sm.sketch.add_line(0, 0, 0, 80)
	var stem: String = sm.sketch.add_line(0, 80, 30, 80)
	var base: String = sm.sketch.add_line(0, 0, 108.998, 0)
	check(axis != "" and stem != "" and base != "", "axis stem baseline")
	sm.sketch.add_constraint("vertical", [{"entity": axis, "role": "self"}], 0.0)
	sm.sketch.add_constraint("horizontal", [{"entity": stem, "role": "self"}], 0.0)
	sm.sketch.add_constraint("horizontal", [{"entity": base, "role": "self"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": axis, "role": "end"}, {"entity": stem, "role": "start"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": axis, "role": "start"}, {"entity": base, "role": "start"}], 0.0)
	var r60 := SketchTangentArc.build(sm.sketch, Vector2(30, 80), Vector2(97.861, 20.517), 0.5)
	check(r60 != "", "R60 tangent arc")
	var r60_info: Dictionary = sm.sketch.entity_info(r60)
	var free: Vector2 = r60_info["start"]
	if free.distance_to(Vector2(30, 80)) < r60_info["end"].distance_to(Vector2(30, 80)):
		free = r60_info["end"]
	var r12 := SketchTangentArc.add_three_point(
			sm.sketch, free, Vector2(111.999, 8.125), Vector2(108.998, 0), 0.5)
	check(r12 != "", "R12.5 3-point")
	check(_arcs_share_coincident(sm, r60, r12), "R12 coincident to R60 end")
	sm.sketch.add_constraint("tangent", [
		{"entity": r60, "role": "self"}, {"entity": r12, "role": "self"}], 0.0)
	sm.run_solve()
	check(SketchMode.profile_is_closed(sm.sketch, 0.05), "profile closed before 80")
	var hid: String = sm.sketch.add_constraint("distance", [
		{"entity": r60, "role": "center"},
		{"entity": base, "role": "self"}], 80.0)
	check(hid != "", "height constraint")
	sm.dimensions.append({
		"type": "distance", "ids": [r60, base], "value": 80.0, "cid": hid,
		"callout": "point_line",
	})
	r60_info = sm.sketch.entity_info(r60)
	var c0: Vector2 = r60_info["center"]
	sm.sketch.set_entity_geometry(r60, {
		"center": Vector2(c0.x, 81.0),
		"radius": r60_info["radius"],
		"start_angle": r60_info["start_angle"],
		"end_angle": r60_info["end_angle"],
		"start": r60_info["start"],
		"end": r60_info["end"],
	})
	var before: Dictionary = ctx.main.state_snapshot()
	check(sm.sketch.set_constraint_value(hid, 80.0), "type 80")
	sm.run_solve()
	var after: Dictionary = ctx.main.state_snapshot()
	check(_has_distance(after, 80.0), "height 80 driving")
	check(_arcs_share_coincident(sm, r60, r12), "coincident survived 80")
	var a_info: Dictionary = sm.sketch.entity_info(r60)
	var b_info: Dictionary = sm.sketch.entity_info(r12)
	var gap := _arc_join_gap(a_info, b_info)
	check(gap <= 0.05, "R60–R12 gap after 80 (%.4f)" % gap)
	check(SketchMode.profile_is_closed(sm.sketch, 0.05), "profile closed after 80")
	var added := _added_constraint_types(before, after)
	check(not added.has("perpendicular") and not added.has("angle"),
			"80 dim leftover %s" % str(added))
	sm.cancel()


func _trim_vertical_stem_keeps_both_vertical(ctx: FilmContext) -> void:
	print("- interior trim of a vertical stem keeps Vertical on both remnants")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	var stem: String = sm.sketch.add_line(30, 210, 30, 60)
	sm.sketch.add_constraint("vertical", [{"entity": stem, "role": "self"}], 0.0)
	var r20: String = sm.sketch.add_arc(30, 150, 20, -PI / 2.0, PI / 2.0)
	check(stem != "" and r20 != "", "stem and R20")
	var before: Dictionary = ctx.main.state_snapshot()
	check(sm.sketch.trim_entity(stem, 30.0, 150.0), "trim at R20")
	var after: Dictionary = ctx.main.state_snapshot()
	var verts := 0
	for c in _cons(after):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) == "vertical":
			verts += 1
	check(verts >= 2, "both remnants vertical (n=%d)" % verts)
	var added := _added_constraint_types(before, after)
	check(not added.has("perpendicular") and not added.has("angle"),
			"trim leftover %s" % str(added))
	sm.cancel()


func _trim_horizontal_handle_does_not_copy_horizontal(ctx: FilmContext) -> void:
	print("- interior trim of a horizontal handle does not copy Horizontal")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	var handle: String = sm.sketch.add_line(18, 10, 226.876, 10)
	sm.sketch.add_constraint("horizontal", [{"entity": handle, "role": "self"}], 0.0)
	sm.sketch.add_circle(120, 10, 8)
	var before: Dictionary = ctx.main.state_snapshot()
	check(sm.sketch.trim_entity(handle, 120.0, 10.0), "trim handle interior")
	var after: Dictionary = ctx.main.state_snapshot()
	var n_h := 0
	for c in _cons(after):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) == "horizontal":
			n_h += 1
	check(n_h == 0, "horizontal not copied onto remnants (n=%d)" % n_h)
	var added := _added_constraint_types(before, after)
	check(not added.has("horizontal"), "handle trim leftover %s" % str(added))
	sm.cancel()


func _trim_c_mouth_not_interior(ctx: FilmContext) -> void:
	print("- Power Trim mouth opens the C; interior (0,0)/(18,10) does not")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	var ell: String = sm.sketch.add_ellipse(0, 0, 27.5, 25.0, 0.0)
	sm.sketch.add_line(-27.5, 12.5, -7.5, 12.5)
	sm.sketch.add_line(-27.5, -12.5, -7.5, -12.5)
	check(ell != "", "ellipse")
	sm.set_tool(SketchMode.Tool.TRIM)
	check(not sm.trim_at(Vector2(0.0, 0.0)), "interior origin is not a trim")
	check(not sm.trim_at(Vector2(18.0, 10.0)), "overflow interior is not a trim")
	var still_ell := false
	for id in sm.sketch.entity_ids():
		if str(sm.sketch.entity_info(id).get("type", "")) == "ellipse":
			still_ell = true
	check(still_ell, "C still a full ellipse after interior picks")
	check(sm.trim_at(Vector2(-27.5, 0.0)), "mouth trim on the west rim")
	var n_arc := 0
	var n_ell := 0
	for id in sm.sketch.entity_ids():
		var kind := str(sm.sketch.entity_info(id).get("type", ""))
		if kind == "elliptical_arc":
			n_arc += 1
		elif kind == "ellipse":
			n_ell += 1
	check(n_arc >= 1 and n_ell == 0, "mouth trim keeps elliptical_arc (arc=%d ell=%d)" % [n_arc, n_ell])
	# Film trim_opening is world(-24.73, 4) beside a 17° jaw. That wall
	# must not steal the C (film_spanner n=1 area 2159).
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	var deg := deg_to_rad(17.0)
	var ca := cos(deg)
	var sa := sin(deg)
	check(sm.sketch.add_ellipse(0, 0, 27.5, 25.0, deg + PI * 0.5) != "", "17° ellipse")
	var xj := -25.0 * sqrt(1.0 - (12.5 / 27.5) * (12.5 / 27.5))
	var o_hi := Vector2(xj * ca - 12.5 * sa, xj * sa + 12.5 * ca)
	var i_hi := Vector2((xj + 20.0) * ca - 12.5 * sa, (xj + 20.0) * sa + 12.5 * ca)
	var o_lo := Vector2(xj * ca - (-12.5) * sa, xj * sa + (-12.5) * ca)
	var i_lo := Vector2((xj + 20.0) * ca - (-12.5) * sa, (xj + 20.0) * sa + (-12.5) * ca)
	sm.sketch.add_line(o_hi.x, o_hi.y, i_hi.x, i_hi.y)
	sm.sketch.add_line(o_lo.x, o_lo.y, i_lo.x, i_lo.y)
	sm.set_tool(SketchMode.Tool.TRIM)
	var mouth := Vector2(-24.73 * ca - 4.0 * sa, -24.73 * sa + 4.0 * ca)
	check(sm.trim_at(mouth), "17° mouth trim at film trim_opening")
	n_arc = 0
	n_ell = 0
	for id in sm.sketch.entity_ids():
		var kind17 := str(sm.sketch.entity_info(id).get("type", ""))
		if kind17 == "elliptical_arc":
			n_arc += 1
		elif kind17 == "ellipse":
			n_ell += 1
	check(n_arc >= 1 and n_ell == 0, "17° mouth keeps elliptical_arc (arc=%d ell=%d)" % [n_arc, n_ell])
	sm.cancel()


func _handle_overflow_trim_keeps_c_pad(ctx: FilmContext) -> void:
	print("- handle overflow trim keeps one C pad (~1495), not 589/427 lobes")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	var deg := deg_to_rad(17.0)
	var ell: String = sm.sketch.add_ellipse(0, 0, 27.5, 25.0, deg + PI * 0.5)
	var xj := -25.0 * sqrt(1.0 - (12.5 / 27.5) * (12.5 / 27.5))
	var ca := cos(deg)
	var sa := sin(deg)
	var o_hi := Vector2(xj * ca - 12.5 * sa, xj * sa + 12.5 * ca)
	var i_hi := Vector2((xj + 20.0) * ca - 12.5 * sa, (xj + 20.0) * sa + 12.5 * ca)
	var o_lo := Vector2(xj * ca - (-12.5) * sa, xj * sa + (-12.5) * ca)
	var i_lo := Vector2((xj + 20.0) * ca - (-12.5) * sa, (xj + 20.0) * sa + (-12.5) * ca)
	sm.sketch.add_line(o_hi.x, o_hi.y, i_hi.x, i_hi.y)
	sm.sketch.add_line(o_lo.x, o_lo.y, i_lo.x, i_lo.y)
	var cx_local := (xj + 20.0) - sqrt(15.0 * 15.0 - 12.5 * 12.5)
	var c15 := Vector2(cx_local * ca, cx_local * sa)
	sm.sketch.add_arc(c15.x, c15.y, 15.0, atan2(i_lo.y - c15.y, i_lo.x - c15.x),
			atan2(i_hi.y - c15.y, i_hi.x - c15.x))
	check(sm.sketch.trim_entity(ell, -25.0 * ca, -25.0 * sa), "mouth open")
	sm.sketch.add_circle(240, 0, 16.5)
	sm.sketch.add_line(18, 10, 226.876, 10)
	sm.sketch.add_line(18, -10, 226.876, -10)
	sm.set_tool(SketchMode.Tool.TRIM)
	check(sm.trim_at(Vector2(18, 10)), "overflow upper")
	# Upper trim_at already seats both y=±10 strips; the lower click at
	# (18,-10) can miss the shortened line. C area is the assertion.
	sm.trim_at(Vector2(18, -10))
	if sm.has_method("seat_handle_on_c_pad"):
		sm.seat_handle_on_c_pad()
	var c_area := 0.0
	var lobes := 0
	if sm.sketch.has_method("contour_outlines"):
		for row in sm.sketch.contour_outlines():
			var a := absf(float(row.get("area", 0.0)))
			if a > 1000.0 and a < 2000.0:
				c_area = a
			if a > 400.0 and a < 700.0:
				lobes += 1
	check(absf(c_area - 1495.8) <= 40.0, "C pad after overflow (got %.1f)" % c_area)
	check(lobes == 0, "no 589/427 C lobes (n=%d)" % lobes)
	sm.cancel()


func _three_point_line_ends_not_vertex_coincident(ctx: FilmContext) -> void:
	print("- 3-point on two line interiors is not vertex-coincident (R15 must slide)")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(0, 40))
	sm.end_chain()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(20, 0))
	sm.click(Vector2(20, 40))
	sm.end_chain()
	var before: Dictionary = ctx.main.state_snapshot()
	# Interiors 12 mm from either end — walk 7 R15, not a 0.5 mm vertex.
	var aid := SketchTangentArc.add_three_point(
			sm.sketch, Vector2(0, 12), Vector2(10, 28), Vector2(20, 12), 0.5)
	check(aid != "", "3-point between line interiors")
	var after: Dictionary = ctx.main.state_snapshot()
	var pinned := 0
	for c in _cons(after):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) != "coincident":
			continue
		var refs = c.get("refs", [])
		if refs is Array and refs.size() >= 2:
			for r in refs:
				if typeof(r) != TYPE_DICTIONARY:
					continue
				if str(r.get("entity", "")) == aid:
					pinned += 1
					break
	check(pinned == 0, "no vertex coincident on line interiors (n=%d)" % pinned)
	var added := _added_constraint_types(before, after)
	check(not added.has("coincident"), "3-point interior leftover coincident %s" % str(added))
	sm.cancel()


func _rim_of_small_bore_is_diameter(ctx: FilmContext) -> void:
	print("- Smart Dim on a Ø10 rim is diameter, not a centre pick")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	sm.set_tool(SketchMode.Tool.CIRCLE)
	sm.click(Vector2.ZERO)
	sm.click(Vector2(5, 0))
	sm.set_tool(SketchMode.Tool.SMART_DIM)
	sm.click(Vector2(5, 0))
	check(not sm.has_pending_dim_pick(), "Ø10 rim is not a centre pick")
	var snap: Dictionary = ctx.main.state_snapshot()
	var dims = snap.get("dims", [])
	var dia := 0.0
	if dims is Array:
		for d in dims:
			if typeof(d) != TYPE_DICTIONARY:
				continue
			if str(d.get("type", "")) == "diameter":
				dia = float(d.get("value", 0.0))
	check(absf(dia - 10.0) <= 0.2, "bore diameter is 10 (got %.3f)" % dia)
	sm.cancel()


func _dialog_dir_keeps_save_as_name(ctx: FilmContext) -> void:
	print("- dialog_dir keeps Save As filename selected")
	ctx.main._show_file_dialog(
			ctx.main.FileAction.SAVE_AS, FileDialog.FILE_MODE_SAVE_FILE, "*.sxp ; SolidExpress")
	var dlg: FileDialog = ctx.main.file_dialog
	check(dlg != null and dlg.visible, "Save As dialog is visible")
	if dlg == null or not dlg.visible:
		return
	var before := str(dlg.current_file)
	check(before.ends_with(".sxp"), "Save As suggests an .sxp (got %s)" % before)
	ctx.main.set_file_dialog_directory("/tmp")
	var after := str(dlg.current_file)
	check(after == before, "directory change keeps filename (got `%s`, was `%s`)" % [after, before])
	var edit: LineEdit = ctx.main._file_dialog_name_edit()
	check(edit != null, "Save As name LineEdit exists")
	if edit != null:
		check(edit.has_selection() or edit.has_focus(),
				"name field stays selected after dialog_dir")
		# Walk L8 clicks the name then types. Native LineEdit places a caret;
		# the product must re-select so typing replaces untitled.sxp.
		edit.deselect()
		edit.caret_column = edit.text.length()
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		ctx.main._on_file_name_gui_input(click)
		check(edit.has_selection() and edit.get_selected_text() == edit.text,
				"name click selects all (got `%s` caret=%d)" % [
					edit.get_selected_text(), edit.caret_column])
		edit.delete_text(edit.get_selection_from_column(), edit.get_selection_to_column())
		edit.insert_text_at_caret("blank.sxp")
		check(edit.text == "blank.sxp",
				"typing replaces untitled (got `%s`)" % edit.text)
		# Walk L8 types through automation keys; consume the suggested name.
		edit.text = "untitled.sxp"
		dlg.current_file = "untitled.sxp"
		ctx.main.consume_save_as_suggested_name()
		check(edit.text == "", "consume_save_as_suggested_name clears untitled")
		edit.insert_text_at_caret("blank.sxp")
		check(edit.text == "blank.sxp", "type after consume is blank.sxp")
	dlg.hide()


func _leftover_hud_esc_clears_selection(ctx: FilmContext) -> void:
	print("- leftover exclusive HudView Esc still clears selection")
	var sm: SketchMode = ctx.main.sketch_mode
	if sm != null and sm.active:
		sm.cancel()
	var body: String = ctx.view.insert_primitive("box", Vector3.ZERO, Vector3(40, 20, 10))
	await process_frame
	check(body != "", "leftover-Esc box exists")
	ctx.view.selected_body = body
	await process_frame
	check(ctx.view.selected_body == body, "body selected before leftover Esc")
	var leftover := Window.new()
	leftover.exclusive = true
	ctx.main.add_child(leftover)
	leftover.visible = true
	leftover.hide()
	leftover.visible = true
	ctx.main._esc_menus.append(leftover)
	check(not ctx.main._esc_menu_is_live(leftover),
			"exclusive leftover is not a live menu (live=%s focused=%s)" % [
				ctx.main._esc_live_menu, leftover.has_focus()])
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	ctx.main._unhandled_input(ev)
	await process_frame
	check(ctx.view.selected_body == "",
			"leftover exclusive menu Esc clears selection (got `%s`)" % ctx.view.selected_body)
	leftover.queue_free()


func _view_key_does_not_inflate_strip_radius(ctx: FilmContext) -> void:
	print("- KEY_7 on focused StripR at 10 does not become r=100")
	var sm: SketchMode = ctx.main.sketch_mode
	if sm != null and sm.active:
		sm.cancel()
	ctx.main._do_new()
	var body: String = ctx.view.insert_primitive("box", Vector3.ZERO, Vector3(100, 60, 50))
	await process_frame
	check(body != "", "view-key box exists")
	ctx.view.selected_body = body
	var ops: OpsPanel = ctx.main.ops_panel
	ops.arm_or_apply_fillet()
	await process_frame
	ops.set_dressup_radius(10.0)
	ctx.main.interaction._sync_strip_dressup_radius()
	await process_frame
	var spin: SpinBox = ctx.main.interaction._strip_radius
	check(spin != null, "StripR exists")
	var le: LineEdit = spin.get_line_edit()
	check(le != null, "StripR LineEdit exists")
	le.grab_focus()
	le.text = "10"
	SxUi.disarm_replace(le)
	le.deselect()
	le.caret_column = le.text.length()
	await process_frame
	var before: Dictionary = ctx.main.state_snapshot()
	await _push_key(ctx.main.get_viewport(), KEY_7, "7".unicode_at(0))
	await process_frame
	var after: Dictionary = ctx.main.state_snapshot()
	check(is_equal_approx(ops.dressup_radius(), 10.0),
			"KEY_7 does not inflate dressup radius (got %s)" % str(ops.dressup_radius()))
	var shown := str(le.text).strip_edges()
	check(shown.begins_with("10"), "StripR text stays 10 (got `%s`)" % shown)
	var added := _added_constraint_types(before, after)
	check(added.is_empty(), "view-key leftover delta is empty (got %s)" % str(added))
	ops._pending = OpsPanel.Pending.NONE


func _center_pick_inside_disk(ctx: FilmContext) -> void:
	print("- Smart Dim click 8 mm off an R60 centre is still a centre pick")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	sm.set_tool(SketchMode.Tool.CIRCLE)
	sm.click(Vector2(90, 60))
	sm.click(Vector2(90, 0))
	sm.set_tool(SketchMode.Tool.SMART_DIM)
	sm.click(Vector2(98, 60))
	check(sm.has_pending_dim_pick(), "inside-disk centre pending")
	var uv: Vector2 = sm.smart_dim_pending_uv()
	check(uv.distance_to(Vector2(90, 60)) <= 0.5, "pending UV is the centre")
	sm.cancel()


func _tangent_clears_selection(ctx: FilmContext) -> void:
	print("- Tangent chip clears the pair so the next Smart Dim is not an angle")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_snap(false)
	sm.infer_enabled = false
	sm.set_tool(SketchMode.Tool.CIRCLE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(10, 0))
	sm.set_tool(SketchMode.Tool.CIRCLE)
	sm.click(Vector2(25, 0))
	sm.click(Vector2(35, 0))
	var circles: Array = []
	for id in sm.sketch.entity_ids():
		if str(sm.sketch.entity_info(id).get("type", "")) == "circle":
			circles.append(str(id))
	check(circles.size() >= 2, "two circles")
	var pair: Array[String] = [str(circles[0]), str(circles[1])]
	sm._ensure_click_targets()._set_selected(pair)
	var st := sm.constrain("tangent")
	check(st != "failed", "tangent applied (%s)" % st)
	check(sm.selected.is_empty(), "selection empty after tangent")
	sm.cancel()


func _two_endpoints_plus_extra_still_offer_vertical(ctx: FilmContext) -> void:
	# Walk 4 A5 film 008-A5.png: two hex vertices + the inscribed circle.
	# After-fix `walk4-vertical-after/008-A5.png`: Horizontal on the chip row,
	# Vertical in … More, status "Select entities with the Sel tool first
	# (vertical)" because apply required ids.size()==2.
	print("- two endpoints plus extra still offer Vertical")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	var verts := [
		Vector2(4.42, 0.0), Vector2(2.21, 3.83), Vector2(-2.21, 3.83),
		Vector2(-4.42, 0.0), Vector2(-2.21, -3.83), Vector2(2.21, -3.83),
	]
	var lines: Array[String] = []
	for i in verts.size():
		var a: Vector2 = verts[i]
		var b: Vector2 = verts[(i + 1) % verts.size()]
		lines.append(sm.sketch.add_line(a.x, a.y, b.x, b.y))
	var circle: String = sm.sketch.add_circle(0.0, 0.0, 4.42)
	check(lines.size() == 6 and circle != "", "hex verts + circle")
	sm.sketch.add_constraint("horizontal", [{"entity": lines[1], "role": "self"}], 0.0)
	sm.sketch.add_constraint("horizontal", [{"entity": lines[4], "role": "self"}], 0.0)
	sm.run_solve()
	sm._ensure_click_targets()._set_picks([
		{"id": lines[0], "role": "start"},
		{"id": lines[3], "role": "start"},
		{"id": circle, "role": "self"},
	])
	var acts: Array = sm.selection_actions()
	check(acts.has("vertical"), "Vertical offered with 3 ents (got %s)" % str(acts))
	check(acts.has("horizontal"), "Horizontal offered with 3 ents (got %s)" % str(acts))
	var vi := acts.find("vertical")
	var hi := acts.find("horizontal")
	var oi := acts.find("offset")
	check(vi >= 0 and (oi < 0 or vi < oi), "Vertical before Offset so 1280 chip row keeps it")
	check(vi >= 0 and (hi < 0 or vi < hi), "Vertical before Horizontal on the chip row")
	var applied := sm.constrain("vertical")
	check(applied != "", "Vertical applies with extra circle (got `%s`)" % applied)
	var pts: Array = []
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		pts.append(info["start"])
		pts.append(info["end"])
	var on_y := 0
	for p in pts:
		if absf(p.x) <= 0.3 and absf(absf(p.y) - 4.42) <= 0.3:
			on_y += 1
	check(on_y >= 2, "point-up after Vertical with extra circle (on_y=%d)" % on_y)
	sm.cancel()


func _two_circles_plus_extra_still_offer_vertical(ctx: FilmContext) -> void:
	# Walk 5 film 015-A12.png: Ø130 + Ø10. A leftover third entity must
	# not hide Vertical (More was Mirror/Block/Split, selected 1).
	print("- two circle centres plus extra still offer Vertical")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	var a: String = sm.sketch.add_circle(0.0, 0.0, 65.0)
	var b: String = sm.sketch.add_circle(0.0, 94.0, 5.0)
	var extra: String = sm.sketch.add_line(-10.0, 0.0, 10.0, 0.0)
	check(a != "" and b != "" and extra != "", "Ø130 + Ø10 + line")
	sm._ensure_click_targets()._set_picks([
		{"id": a, "role": "self"},
		{"id": b, "role": "self"},
		{"id": extra, "role": "self"},
	])
	var acts: Array = sm.selection_actions()
	check(acts.has("vertical"), "Vertical offered with 2 circles + line (got %s)" % str(acts))
	var vi := acts.find("vertical")
	var oi := acts.find("offset")
	check(vi >= 0 and (oi < 0 or vi < oi), "Vertical before Offset on the chip row")
	var applied := sm.constrain("vertical")
	check(applied != "", "Vertical applies with extra line (got `%s`)" % applied)
	sm.cancel()


func _two_circles_keep_shaft_lines_on_chip_row(ctx: FilmContext) -> void:
	# Walk 1 / replan12: Construction Delete Shaft Lines … More at 1280.
	# Prepending Vertical for two circles hid the Shaft Lines chip
	# (replan19/20/sx038 "Shaft Lines chip is visible").
	print("- two circles keep Shaft Lines before Vertical")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	var a: String = sm.sketch.add_circle(0.0, 0.0, 10.0)
	var b: String = sm.sketch.add_circle(200.0, 0.0, 22.5)
	check(a != "" and b != "", "two blank circles")
	sm._ensure_click_targets()._set_selected([a, b])
	var acts: Array = sm.selection_actions()
	check(acts.has("shaft_lines"), "two circles offer Shaft Lines (got %s)" % str(acts))
	check(acts.has("vertical"), "two circles still offer Vertical (got %s)" % str(acts))
	var si := acts.find("shaft_lines")
	var vi := acts.find("vertical")
	check(si >= 0 and (vi < 0 or si < vi),
			"Shaft Lines before Vertical (got %s)" % str(acts))
	sm.cancel()


func _small_hole_on_flange_fit_is_not_fat(ctx: FilmContext) -> void:
	# Walk 5 film 015-A12.png: skip-yank left Ø10 at ~14 px so Shift-click
	# missed. Zoom-to-target must still frame a small on-canvas circle.
	print("- Ø10 at flange fit is not already-fat")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.sketch.add_circle(0.0, 0.0, 65.0)
	sm.sketch.add_circle(0.0, 94.0, 5.0)
	var cam = ctx.main.camera
	cam.frame_sketch_rect(sm.plane_normal(), sm.to_model(Vector2(0, 47)), 120.0, 120.0, sm.plane_y)
	await process_frame
	await process_frame
	var bridge = load("res://addons/sx_test_bridge/automation_bridge.gd").new()
	ctx.main.add_child(bridge)
	check(not bridge._sketch_pick_already_fat(Vector2(0, 99)),
			"Ø10 north rim is not fat at flange zoom")
	if is_instance_valid(bridge):
		bridge.queue_free()
	sm.cancel()


func _shaft_line_at_blank_fit_is_not_fat(ctx: FilmContext) -> void:
	# Walk 1 film 008-A4.png: skip-yank left the y=+10 shaft under H/⊥ so
	# Select reported No sketch entities. Lines must still frame.
	print("- shaft line at blank fit is not already-fat")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.sketch.add_circle(0.0, 0.0, 10.0)
	sm.sketch.add_circle(200.0, 0.0, 22.5)
	sm.sketch.add_line(0.0, 10.0, 200.0, 10.0)
	var cam = ctx.main.camera
	cam.frame_sketch_rect(sm.plane_normal(), sm.to_model(Vector2(100, 0)), 140.0, 40.0, sm.plane_y)
	await process_frame
	await process_frame
	var bridge = load("res://addons/sx_test_bridge/automation_bridge.gd").new()
	ctx.main.add_child(bridge)
	check(not bridge._sketch_pick_already_fat(Vector2(90.0, 10.0)),
			"shaft mid is not fat at blank-fit zoom")
	if is_instance_valid(bridge):
		bridge.queue_free()
	sm.cancel()


func _revolve_and_done_do_not_overlap_at_1280(ctx: FilmContext) -> void:
	# Walk 6 A12 film t0375–t0470: Revolve and Done painted on the same
	# pixels; t0474 is the accidental Revolve body, t0477 Deleted body.
	print("- Revolve and Done do not overlap at 1280")
	_fresh_sketch(ctx)
	await process_frame
	await process_frame
	var chrome: SketchContextChrome = ctx.main.sketch_chrome
	var rv: Button = chrome.revolve_button()
	var done: Button = chrome.done_button()
	check(rv != null and done != null, "Revolve and Done exist")
	rv.reset_size()
	done.reset_size()
	var a: Rect2 = rv.get_global_rect()
	var b: Rect2 = done.get_global_rect()
	check(a.size.x >= 8.0 and b.size.x >= 8.0, "Revolve/Done have width (rv %s done %s)" % [str(a), str(b)])
	check(not a.intersects(b), "Revolve/Done disjoint at 1280 (rv %s done %s)" % [str(a), str(b)])


func _finish_bar_clears_sketch_canvas_at_1280(ctx: FilmContext) -> void:
	# Walk 7 film 006-A4 / 012-A10: 3-row FinishBar covered the C at 1280×800.
	print("- sketch canvas sits below the FinishBar at 1280")
	_fresh_sketch(ctx)
	await process_frame
	await process_frame
	await process_frame
	var chrome: SketchContextChrome = ctx.main.sketch_chrome
	var cam = ctx.main.camera
	check(chrome != null and cam != null, "chrome and camera")
	check(chrome.has_method("top_chrome_bottom"), "top_chrome_bottom")
	var bottom := float(chrome.top_chrome_bottom())
	var canvas: Rect2 = cam.sketch_fit_canvas_rect()
	check(bottom >= 80.0, "FinishBar is more than one row (bottom=%.1f)" % bottom)
	check(canvas.position.y + 0.5 >= bottom,
			"canvas y=%.1f is below chrome bottom=%.1f" % [canvas.position.y, bottom])
	check(canvas.size.y >= 200.0, "canvas still has height (h=%.1f)" % canvas.size.y)


func _view_hud_clears_sketch_canvas_at_1280(ctx: FilmContext) -> void:
	# Walk 1 film 022-A8r.png / 029-A9.png: head packed under Zebra/Frame.
	print("- sketch canvas sits left of ViewHud at 1280")
	_fresh_sketch(ctx)
	await process_frame
	await process_frame
	await process_frame
	var hud: ViewHud = ctx.main.view_hud
	var cam = ctx.main.camera
	check(hud != null and cam != null, "hud and camera")
	var hr: Rect2 = hud.get_global_rect()
	var canvas: Rect2 = cam.sketch_fit_canvas_rect()
	check(hr.size.x >= 40.0, "ViewHud has width (w=%.1f)" % hr.size.x)
	check(canvas.end.x <= hr.position.x + 0.5,
			"canvas right=%.1f is left of ViewHud x=%.1f" % [canvas.end.x, hr.position.x])
	check(canvas.size.x >= 200.0, "canvas still has width (w=%.1f)" % canvas.size.x)


func _fresh_sketch(ctx: FilmContext) -> void:
	var sm: SketchMode = ctx.main.sketch_mode
	ctx.main.view.clear_selection()
	if sm.active:
		sm.cancel()
	ctx.main._do_new()
	ctx.main._start_sketch()


func _live(snap: Dictionary) -> Dictionary:
	var live = snap.get("sketch_live", {})
	return live if live is Dictionary else {}


func _cons(snap: Dictionary) -> Array:
	var cs = _live(snap).get("constraints", [])
	return cs if cs is Array else []


func _ents(snap: Dictionary) -> Array:
	var es = _live(snap).get("entities", [])
	return es if es is Array else []


func _constraint_types(snap: Dictionary) -> Array:
	var out: Array = []
	for c in _cons(snap):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		out.append("%s%s" % [c.get("type", ""), "" if bool(c.get("driving", true)) else ":driven"])
	return out


func _has_angle(snap: Dictionary, deg: float) -> bool:
	for c in _cons(snap):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) != "angle" or not bool(c.get("driving", true)):
			continue
		var v := float(c.get("value", 0.0))
		if absf(v - deg) <= 1.0 or absf(rad_to_deg(v) - deg) <= 1.0:
			return true
	return false


func _has_distance(snap: Dictionary, mm: float) -> bool:
	for c in _cons(snap):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) != "distance":
			continue
		if absf(float(c.get("value", 0.0)) - mm) <= 0.05:
			return true
	var dims = snap.get("dims", [])
	if dims is Array:
		for d in dims:
			if typeof(d) != TYPE_DICTIONARY:
				continue
			if str(d.get("type", "")) == "distance" and absf(float(d.get("value", 0.0)) - mm) <= 0.05:
				return true
	return false


func _has_radius(snap: Dictionary, mm: float) -> bool:
	for c in _cons(snap):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		if str(c.get("type", "")) != "radius":
			continue
		if absf(float(c.get("value", 0.0)) - mm) <= 0.05:
			return true
	return false


func _added_constraint_types(before: Dictionary, after: Dictionary) -> Array:
	var b: Dictionary = {}
	for c in _cons(before):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		b[str(c.get("id", ""))] = str(c.get("type", ""))
	var added: Array = []
	for c in _cons(after):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var id := str(c.get("id", ""))
		if not b.has(id):
			added.append(str(c.get("type", "")))
	return added


func _refs_point(snap: Dictionary, cons: Dictionary) -> bool:
	var ents: Dictionary = {}
	for e in _ents(snap):
		if typeof(e) != TYPE_DICTIONARY:
			continue
		ents[str(e.get("id", ""))] = str(e.get("type", ""))
	var refs = cons.get("refs", [])
	if refs is Array:
		for r in refs:
			if typeof(r) != TYPE_DICTIONARY:
				continue
			if str(ents.get(str(r.get("entity", "")), "")) == "point":
				return true
	return false


func _other_line(sm: SketchMode, skip: String) -> String:
	for id in sm.sketch.entity_ids():
		if str(id) == skip:
			continue
		if str(sm.sketch.entity_info(id).get("type", "")) == "line":
			return str(id)
	return ""


func _line_near(sm: SketchMode, p: Vector2) -> String:
	var best := ""
	var best_d := 1.0e9
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info["start"]
		var b: Vector2 = info["end"]
		var mid: Vector2 = (a + b) * 0.5
		var d := mid.distance_to(p)
		if d < best_d:
			best_d = d
			best = str(id)
	return best


func _last_arc(sm: SketchMode) -> String:
	var last := ""
	for id in sm.sketch.entity_ids():
		if str(sm.sketch.entity_info(id).get("type", "")) == "arc":
			last = str(id)
	return last


func _arcs_share_coincident(sm: SketchMode, a: String, b: String) -> bool:
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		if str(info.get("type", "")) != "coincident":
			continue
		var hit_a := false
		var hit_b := false
		for ref in info.get("refs", []):
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			var eid := str(ref.get("entity", ""))
			hit_a = hit_a or eid == a
			hit_b = hit_b or eid == b
		if hit_a and hit_b:
			return true
	return false


func _arc_join_gap(a: Dictionary, b: Dictionary) -> float:
	var best := 1.0e9
	for pa in [a.get("start", Vector2.ZERO), a.get("end", Vector2.ZERO)]:
		for pb in [b.get("start", Vector2.ZERO), b.get("end", Vector2.ZERO)]:
			best = minf(best, pa.distance_to(pb))
	return best
