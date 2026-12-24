# SOURCE: run_rung01_replan9_dim.gd
# Rung 1 replan 9 WP2 — Smart Dim keeps its first pick through a miss, says so, and Esc drops it without leaving the sketch.
# Run: tools/godot/godot --headless --path game --script tests/run_rung01_replan9_dim.gd
extends "res://tests/lib/topic_chunk.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)



func run_chunk() -> void:
	print("rung01 replan9 WP2 smart dim second pick")
	FilmUI.reset_fail_count()
	await test_centre_then_centre()
	await test_centre_then_edge()
	await test_esc_drops_pick()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	pass  # topic runner finishes
func _two_circles(ctx: FilmContext) -> Array[String]:
	var sm: SketchMode = ctx.main.sketch_mode
	var a: String = sm.sketch.add_circle(0.0, 0.0, 10.0)
	var b: String = sm.sketch.add_circle(200.0, 0.0, 22.5)
	await _zoom(ctx, Vector3(100, 0, 0), 280.0)
	await FilmUI.select_sketch_tool(ctx, sm, SketchMode.Tool.SMART_DIM)
	return [a, b]


func test_centre_then_centre() -> void:
	var ctx := await _boot()
	await FilmUI.enter_sketch(ctx)
	var sm: SketchMode = ctx.main.sketch_mode
	var vp: Viewport = ctx.main.get_viewport()
	var ids := await _two_circles(ctx)
	var edits: Array[int] = []
	sm.dimension_edit_requested.connect(func(i: int) -> void: edits.append(i))

	status_log.clear()
	await _click_uv(ctx, vp, Vector2.ZERO)
	check(_pending(sm), "the first centre click sets a pending pick")
	check(sm.selected.size() == 1 and sm.selected[0] == ids[0], "the first circle is selected")
	check(_status_has("Smart Dim: first pick set"), "the first pick says what to click next (log: %s)" % str(status_log))

	status_log.clear()
	await _click_uv(ctx, vp, Vector2(100.0, 80.0))
	check(_pending(sm), "a click on empty canvas keeps the first pick")
	check(sm.selected.size() == 1 and sm.selected[0] == ids[0], "the first circle stays selected after the miss")
	check(_status_has("first pick kept"), "the miss is named in the status (log: %s)" % str(status_log))

	status_log.clear()
	await _click_uv(ctx, vp, Vector2.ZERO)
	check(_pending(sm), "a second click on the same circle keeps the first pick")
	check(_status_has("pick a different circle"), "the same-circle click is named (log: %s)" % str(status_log))
	check(_distance_near(sm, 0.0, 0.5) < 0, "no zero-length distance dimension was made")

	await _click_uv(ctx, vp, Vector2(200.0, 0.0))
	await suite.process_frame
	await suite.process_frame
	check(not _pending(sm), "the second centre click completes the pick")
	check(sm.selected.size() == 2, "both circles are selected after the dimension (got %d)" % sm.selected.size())
	check(_distance_near(sm, 200.0, 0.5) >= 0, "a centre distance of 200 was dimensioned")
	check(not edits.is_empty(), "the dimension editor was requested")
	var geom := sm.get_node_or_null("DimensionGeometry") as MeshInstance3D
	check(geom != null and geom.mesh != null, "dimension draws witness geometry")
	await _shutdown(ctx)


func test_centre_then_edge() -> void:
	var ctx := await _boot()
	await FilmUI.enter_sketch(ctx)
	var sm: SketchMode = ctx.main.sketch_mode
	var vp: Viewport = ctx.main.get_viewport()
	var ids := await _two_circles(ctx)
	await _click_uv(ctx, vp, Vector2.ZERO)
	check(_pending(sm), "first centre pick is pending")
	await _click_uv(ctx, vp, Vector2(200.0, 22.5))
	await suite.process_frame
	await suite.process_frame
	check(not _pending(sm), "an edge click on the second circle completes the pick")
	check(sm.selected.size() == 2 and sm.selected.has(ids[0]) and sm.selected.has(ids[1]), "both circles are selected")
	check(_distance_near(sm, 200.0, 0.5) >= 0, "the edge pick dimensions the centre distance, 200")
	await _shutdown(ctx)


func test_esc_drops_pick() -> void:
	var ctx := await _boot()
	await FilmUI.enter_sketch(ctx)
	var sm: SketchMode = ctx.main.sketch_mode
	var vp: Viewport = ctx.main.get_viewport()
	await _two_circles(ctx)
	await _click_uv(ctx, vp, Vector2.ZERO)
	check(_pending(sm), "first centre pick is pending before Esc")
	status_log.clear()
	await _x11_key(vp, KEY_ESCAPE)
	check(sm.active, "Esc with a pending Smart Dim pick keeps the sketch open")
	check(not _pending(sm), "Esc drops the pending pick")
	check(sm.selected.is_empty(), "Esc clears the first-pick selection")
	check(_status_has("Smart Dim pick dropped"), "Esc says the pick was dropped (log: %s)" % str(status_log))
	check(sm.sketch.entity_ids().size() == 2, "both circles are still in the sketch")
	for _i in 3:
		if not sm.active:
			break
		await _x11_key(vp, KEY_ESCAPE)
	check(not sm.active, "Esc with nothing pending still exits the sketch (after the selection and tool rungs)")
	await _shutdown(ctx)


func _pending(sm: SketchMode) -> bool:
	return sm.has_method("has_pending_dim_pick") and bool(sm.call("has_pending_dim_pick"))


func _distance_near(sm: SketchMode, value: float, tol: float) -> int:
	for i in sm.dimensions.size():
		var d: Dictionary = sm.dimensions[i]
		if str(d.get("type", "")) == "distance" and absf(float(d.get("value", -1.0)) - value) <= tol:
			return i
	return -1


func _status_has(needle: String) -> bool:
	for s in status_log:
		if s.contains(needle):
			return true
	return false


func _boot() -> FilmContext:
	var main = load("res://scenes/main.tscn").instantiate()
	suite.root.add_child(main)
	await suite.process_frame
	await suite.process_frame
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = suite
	await FilmUI.ensure_test_viewport(ctx, ROOT_SIZE)
	check(suite.root.size == ROOT_SIZE, "root is 1280×800 (got %s)" % str(suite.root.size))
	status_log.clear()
	listen_status(main)
	return ctx




func _shutdown(ctx: FilmContext) -> void:
	ctx.main.queue_free()
	await suite.process_frame
	await suite.process_frame


func _x11_click(ctrl: Control) -> void:
	var pos := ctrl.get_global_rect().get_center()
	await _x11_click_screen(ctrl.get_viewport(), pos)


func _x11_key(vp: Viewport, keycode: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = keycode
	down.physical_keycode = keycode
	down.pressed = true
	vp.push_input(down)
	var up := InputEventKey.new()
	up.keycode = keycode
	up.physical_keycode = keycode
	up.pressed = false
	vp.push_input(up)
	await suite.process_frame
