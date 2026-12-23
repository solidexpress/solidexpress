# SOURCE: run_rung01_replan11_poly.gd
# Rung 1 replan 11 WP8 — typed across-flats hex stays horizontal.
# Boot main, FilmUI.enter_sketch, select Polygon (default variant is across_flats).
# The GUI nut row (A14) uses this path: centre click, type AF 20 with the pointer
# off the X axis. Export is not required; the Y extent check is the nut AF.
# Run: LD_LIBRARY_PATH=/opt/occt-8.0.1/lib tools/godot/godot --headless --path game --script tests/run_rung01_replan11_poly.gd
extends "res://tests/lib/topic_chunk.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")



func run_chunk() -> void:
	print("rung01 replan11 WP8 typed hex flats horizontal")
	FilmUI.reset_fail_count()
	await test_typed_and_dragged_hex()
	await test_second_hex_at_ring()
	pass  # topic runner finishes
func test_typed_and_dragged_hex() -> void:
	var main = await _boot()
	var sm: SketchMode = main.sketch_mode
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = suite
	await FilmUI.ensure_test_viewport(ctx)
	await FilmUI.enter_sketch(ctx)
	await FilmUI.select_sketch_tool(ctx, sm, SketchMode.Tool.POLYGON)
	sm.set_tool(SketchMode.Tool.POLYGON)
	check(sm.tool_variant == "across_flats",
			"sketch_mode.tool_variant == across_flats after set_tool(POLYGON) on a fresh sketch (got %s)" % sm.tool_variant)

	print("-- typed AF 20 with pointer at 20°")
	sm.snap_enabled = false
	sm.click(Vector2(0, 0))
	sm.hover(Vector2(18, 7))
	status_log.clear()
	sm.commit_at_length(20.0)
	var typed_status := _joined_status()
	check(typed_status.contains("flats horizontal") and typed_status.contains("20"),
			"typed AF 20 status contains flats horizontal and 20 (log: %s)" % typed_status)

	var typed := _polygon_lines(sm)
	var has_flat := false
	for info in typed:
		var a: Vector2 = info["start"]
		var b: Vector2 = info["end"]
		if absf(a.y - b.y) <= 1e-3 and absf(absf(a.y) - 10.0) <= 0.05:
			has_flat = true
			break
	check(has_flat, "typed AF 20 has a horizontal flat at |y| ≈ 10")

	var box := _bbox(typed)
	var x_span := box.z - box.x
	var y_span := box.w - box.y
	var expect_x := 20.0 / sqrt(3.0) * 2.0
	check(absf(x_span - expect_x) <= 0.05,
			"typed AF 20 X extent is across-corners %.4f ± 0.05 (got %.4f)" % [expect_x, x_span])
	check(absf(y_span - 20.0) <= 0.05,
			"typed AF 20 Y extent is 20 ± 0.05 (got %.4f)" % y_span)

	print("-- dragged second point at 10°")
	var after_typed: PackedStringArray = sm.sketch.entity_ids()
	var drag_c := Vector2(80.0, 0.0)
	var drag_p := drag_c + Vector2.from_angle(deg_to_rad(10.0)) * 20.0
	sm.set_tool(SketchMode.Tool.POLYGON)
	sm.click(drag_c)
	status_log.clear()
	sm.click(drag_p)
	var dragged := _polygon_lines(sm, after_typed)
	var all_hv60 := true
	var drag_flat := false
	for info in dragged:
		var a2: Vector2 = info["start"]
		var b2: Vector2 = info["end"]
		var folded := _folded_edge_deg(a2, b2)
		if folded > 0.5 and absf(folded - 60.0) > 0.5:
			all_hv60 = false
		if absf(a2.y - b2.y) <= 1e-3:
			drag_flat = true
	check(all_hv60 and drag_flat,
			"dragged 10° hex snaps: every edge within 0.5° of horizontal or 60°, and |dy|<=1e-3 on one edge")
	var drag_status := _joined_status()
	check(drag_status.contains("flats horizontal"),
			"dragged status contains flats horizontal (log: %s)" % drag_status)

	print("-- vertex variant at 10° does not snap")
	var after_drag: PackedStringArray = sm.sketch.entity_ids()
	var vtx_c := Vector2(160.0, 0.0)
	var vtx_p := vtx_c + Vector2.from_angle(deg_to_rad(10.0)) * 20.0
	sm.set_tool_variant("vertex")
	sm.click(vtx_c)
	sm.click(vtx_p)
	var vertex_lines := _polygon_lines(sm, after_drag)
	var unsnapped := false
	for info in vertex_lines:
		var folded_v := _folded_edge_deg(info["start"], info["end"])
		if folded_v > 1.0 and absf(folded_v - 60.0) > 1.0:
			unsnapped = true
			break
	check(unsnapped,
			"vertex variant at 10° does not snap (some edge > 1° from 0° and 60°)")
	sm.set_tool_variant("across_flats")
	sm.snap_enabled = true
	await _shutdown(main)


func test_second_hex_at_ring() -> void:
	# Walk 7 A13: AF hex then a 30° vertex hex at the Ø33 ring (x=240).
	print("-- AF hex then 30° vertex hex at ring x=240")
	var main = await _boot()
	var sm: SketchMode = main.sketch_mode
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = suite
	await FilmUI.ensure_test_viewport(ctx)
	await FilmUI.enter_sketch(ctx)
	sm.snap_enabled = false
	sm.set_tool(SketchMode.Tool.CIRCLE)
	sm.click(Vector2(240, 0))
	sm.click(Vector2(256.5, 0))
	sm.set_tool(SketchMode.Tool.POLYGON)
	sm.set_tool_variant("across_flats")
	sm.click(Vector2(240, 0))
	sm.click(Vector2(240, 25.0 / sqrt(3.0)))
	var after_af := sm.sketch.entity_ids()
	var n_af := _polygon_lines(sm).size()
	# Walk 7 A13: the ring 60° callout sits on the shared centre. Click 1
	# must still place the vertex hex, not open that editor.
	sm.dimensions.append({
		"type": "angle",
		"ids": [],
		"value": deg_to_rad(60.0),
		"label_pos": Vector2(240, 0),
	})
	sm.set_tool_variant("vertex")
	var r_v := 25.0 / sqrt(3.0)
	var ang := deg_to_rad(30.0)
	sm.click(Vector2(240, 0))
	sm.click(Vector2(240.0 + r_v * cos(ang), r_v * sin(ang)))
	var n_all := _polygon_lines(sm).size()
	var added := _polygon_lines(sm, after_af).size()
	check(n_af >= 6, "AF hex at ring has 6 sides (got %d)" % n_af)
	check(added >= 6, "second hex added 6 sides (got %d, total %d)" % [added, n_all])
	sm.snap_enabled = true
	await _shutdown(main)


func _polygon_lines(sm: SketchMode, skip: PackedStringArray = PackedStringArray()) -> Array[Dictionary]:
	var skip_set := {}
	for id in skip:
		skip_set[id] = true
	var out: Array[Dictionary] = []
	if sm.sketch == null:
		return out
	for id in sm.sketch.entity_ids():
		if skip_set.has(id):
			continue
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		out.append(info)
	return out


func _bbox(lines: Array[Dictionary]) -> Vector4:
	var min_x := INF
	var min_y := INF
	var max_x := -INF
	var max_y := -INF
	for info in lines:
		for p in [info["start"], info["end"]]:
			var v: Vector2 = p
			min_x = minf(min_x, v.x)
			min_y = minf(min_y, v.y)
			max_x = maxf(max_x, v.x)
			max_y = maxf(max_y, v.y)
	return Vector4(min_x, min_y, max_x, max_y)


func _folded_edge_deg(a: Vector2, b: Vector2) -> float:
	var d: Vector2 = b - a
	if d.length_squared() < 1e-12:
		return 0.0
	var deg := absf(rad_to_deg(d.angle()))
	if deg > 90.0:
		deg = 180.0 - deg
	return deg


func _joined_status() -> String:
	if status_log.is_empty():
		return ""
	return " | ".join(status_log)


func _boot():
	var main = load("res://scenes/main.tscn").instantiate()
	suite.root.add_child(main)
	await suite.process_frame
	await suite.process_frame
	status_log.clear()
	main.sketch_mode.status.connect(_on_status)
	return main




func _shutdown(main) -> void:
	main.queue_free()
	await suite.process_frame
	await suite.process_frame
