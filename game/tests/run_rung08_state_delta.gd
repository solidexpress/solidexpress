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
	_typed_radius_keeps_height_dim(ctx)
	_leftover_pair_empty_click_no_angle(ctx)
	_vertical_smartdim_no_90(ctx)
	_tangent_clears_selection(ctx)
	_esc_clears_preview_buffer(ctx)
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
	var before := ctx.main.state_snapshot()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0.0, 0.0))
	sm.click(Vector2(40.0, 0.3))
	sm.end_chain()
	sm.promote_propose("perpendicular")
	sm.run_solve()
	var after := ctx.main.state_snapshot()
	var types := _constraint_types(after)
	check(_has_angle(after, 17.0), "17° still driving (types %s)" % str(types))
	check(not _has_angle(after, 90.0), "no stray 90° after infer (types %s)" % str(types))
	var added := _added_constraint_types(before, after)
	check(not added.has("perpendicular") or _has_angle(after, 17.0),
			"perpendicular leftover %s" % str(added))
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
	var snap := ctx.main.state_snapshot()
	var types := _constraint_types(snap)
	check(_has_distance(snap, 80.0), "height 80 still driving (types %s)" % str(types))
	check(_has_radius(snap, 15.0), "radius 15 driving (types %s)" % str(types))
	check(not _has_angle(snap, 90.0), "typed R15 did not infer 90° (types %s)" % str(types))
	var n_fix_pts := 0
	for c in (snap.get("sketch_live") or {}).get("constraints", []):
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
	sm._set_selected([ids[0], ids[1]])
	var before := ctx.main.state_snapshot()
	sm.set_tool(SketchMode.Tool.SMART_DIM)
	sm.click(Vector2(200, 200))
	var after := ctx.main.state_snapshot()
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
	sm._set_selected([])
	sm.set_tool(SketchMode.Tool.SMART_DIM)
	sm.click(Vector2(0, 40))
	var snap := ctx.main.state_snapshot()
	check(_has_distance(snap, 80.0), "length 80")
	check(not _has_angle(snap, 90.0), "no 90° on axis-aligned length")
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
	sm._set_selected([circles[0], circles[1]])
	var st := sm.constrain("tangent")
	check(st != "failed", "tangent applied (%s)" % st)
	check(sm.selected.is_empty(), "selection empty after tangent")
	sm.cancel()


func _esc_clears_preview_buffer(ctx: FilmContext) -> void:
	print("- Esc drops preview buffer / place / fillet pending")
	var sm: SketchMode = ctx.main.sketch_mode
	_fresh_sketch(ctx)
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.hover(Vector2(20, 0))
	if ctx.main.interaction != null:
		ctx.main.interaction._preview_length_typed = "20"
	var vp := ctx.main.get_viewport()
	_esc(vp)
	await process_frame
	var scratch: Dictionary = ctx.main.session_scratch()
	var ix: Dictionary = scratch.get("interaction", {})
	check(str(ix.get("preview_typed", "")) == "", "preview buffer empty after Esc")
	check(not bool(ix.get("placing", true)), "not placing after Esc")
	check(int(ix.get("pending", 1)) == 0, "no fillet pending after Esc")
	sm.cancel()


func _fresh_sketch(ctx: FilmContext) -> void:
	var sm: SketchMode = ctx.main.sketch_mode
	ctx.main.view.clear_selection()
	if sm.active:
		sm.cancel()
	ctx.main._do_new()
	ctx.main._start_sketch()


func _constraint_types(snap: Dictionary) -> Array:
	var out: Array = []
	for c in (snap.get("sketch_live") or {}).get("constraints", []):
		out.append("%s%s" % [c.get("type", ""), "" if bool(c.get("driving", true)) else ":driven"])
	return out


func _has_angle(snap: Dictionary, deg: float) -> bool:
	for c in (snap.get("sketch_live") or {}).get("constraints", []):
		if str(c.get("type", "")) != "angle" or not bool(c.get("driving", true)):
			continue
		var v := float(c.get("value", 0.0))
		if absf(v - deg) <= 1.0 or absf(rad_to_deg(v) - deg) <= 1.0:
			return true
	return false


func _has_distance(snap: Dictionary, mm: float) -> bool:
	for c in (snap.get("sketch_live") or {}).get("constraints", []):
		if str(c.get("type", "")) != "distance":
			continue
		if absf(float(c.get("value", 0.0)) - mm) <= 0.05:
			return true
	for d in snap.get("dims") or []:
		if str(d.get("type", "")) == "distance" and absf(float(d.get("value", 0.0)) - mm) <= 0.05:
			return true
	return false


func _has_radius(snap: Dictionary, mm: float) -> bool:
	for c in (snap.get("sketch_live") or {}).get("constraints", []):
		if str(c.get("type", "")) != "radius":
			continue
		if absf(float(c.get("value", 0.0)) - mm) <= 0.05:
			return true
	return false


func _added_constraint_types(before: Dictionary, after: Dictionary) -> Array:
	var b: Dictionary = {}
	for c in (before.get("sketch_live") or {}).get("constraints", []):
		b[str(c.get("id", ""))] = str(c.get("type", ""))
	var added: Array = []
	for c in (after.get("sketch_live") or {}).get("constraints", []):
		var id := str(c.get("id", ""))
		if not b.has(id):
			added.append(str(c.get("type", "")))
	return added


func _refs_point(snap: Dictionary, cons: Dictionary) -> bool:
	var ents: Dictionary = {}
	for e in (snap.get("sketch_live") or {}).get("entities", []):
		ents[str(e.get("id", ""))] = str(e.get("type", ""))
	for r in cons.get("refs") or []:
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


func _esc(vp: Viewport) -> void:
	var down := InputEventKey.new()
	down.keycode = KEY_ESCAPE
	down.physical_keycode = KEY_ESCAPE
	down.pressed = true
	vp.push_input(down)
	var up := InputEventKey.new()
	up.keycode = KEY_ESCAPE
	up.physical_keycode = KEY_ESCAPE
	up.pressed = false
	vp.push_input(up)
