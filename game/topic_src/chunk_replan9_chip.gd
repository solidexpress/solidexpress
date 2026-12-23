# SOURCE: run_rung01_replan9_chip.gd
# Rung 1 replan 9 WP1 — exactly one variant chip is highlighted: the active one (Jaw highlights Center Three Point).
# Run: tools/godot/godot --headless --path game --script tests/run_rung01_replan9_chip.gd
extends "res://tests/lib/topic_chunk.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)



func run_chunk() -> void:
	print("rung01 replan9 WP1 variant chip highlight")
	FilmUI.reset_fail_count()
	await test_chip_highlight()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	pass  # topic runner finishes
func test_chip_highlight() -> void:
	var ctx := await _boot()
	await FilmUI.enter_sketch(ctx)
	await suite.process_frame
	var sm: SketchMode = ctx.main.sketch_mode
	var vp: Viewport = ctx.main.get_viewport()
	check(sm.active, "sketch is active")

	await _x11_click(FilmUI.find_sketch_tool_button(ctx.main, "Rect"))
	await suite.process_frame
	check(_pressed(ctx) == ["Corner"], "Rect: only Corner is highlighted (got %s)" % str(_pressed(ctx)))

	await _x11_click(FilmUI.find_sketch_tool_button(ctx.main, "Jaw"))
	await suite.process_frame
	check(sm.tool_variant == "center_three_point", "Jaw sets the Center Three Point variant")
	var jaw_bar := _variant_bar(ctx) as Control
	check(jaw_bar == null or not jaw_bar.visible,
			"Jaw shows no variant chip row (visible=%s chips=%s)" % [
				str(jaw_bar.visible) if jaw_bar != null else "missing", str(_chip_names(ctx))])
	var chip := _chip(ctx, "Center Three Point")
	check(chip == null or not chip.is_visible_in_tree(), "the Center Three Point chip is not visible after Jaw")
	var corner_chip := _chip(ctx, "Corner")
	check(corner_chip == null or not corner_chip.is_visible_in_tree(), "Jaw does not show the Corner chip")
	var para_chip := _chip(ctx, "Parallelogram")
	check(para_chip == null or not para_chip.is_visible_in_tree(), "Jaw does not show the Parallelogram chip")

	await _x11_click(FilmUI.find_sketch_tool_button(ctx.main, "Rect"))
	await suite.process_frame
	check(_pressed(ctx) == ["Corner"], "Rect after Jaw: only Corner is highlighted (got %s)" % str(_pressed(ctx)))
	await _x11_click(_chip(ctx, "Parallelogram"))
	await suite.process_frame
	check(sm.tool_variant == "parallelogram", "clicking Parallelogram sets the variant")
	check(_pressed(ctx) == ["Parallelogram"], "Parallelogram click: only Parallelogram is highlighted (got %s)" % str(_pressed(ctx)))
	await _x11_click(_chip(ctx, "Parallelogram"))
	await suite.process_frame
	check(_pressed(ctx) == ["Parallelogram"], "clicking the active chip again keeps it highlighted (got %s)" % str(_pressed(ctx)))
	await _x11_click(_chip(ctx, "Corner"))
	await suite.process_frame
	check(_pressed(ctx) == ["Corner"], "Corner click moves the highlight back (got %s)" % str(_pressed(ctx)))

	await _x11_click(FilmUI.find_sketch_tool_button(ctx.main, "Circle"))
	await suite.process_frame
	check(_pressed(ctx) == ["Center"], "Circle: only Center is highlighted (got %s)" % str(_pressed(ctx)))
	await _x11_click(_chip(ctx, "Perimeter"))
	await suite.process_frame
	check(_pressed(ctx) == ["Perimeter"], "Perimeter click: only Perimeter is highlighted (got %s)" % str(_pressed(ctx)))

	await _x11_click(FilmUI.find_sketch_tool_button(ctx.main, "Line"))
	await suite.process_frame
	check(_pressed(ctx) == ["Line"], "Line: only Line is highlighted (got %s)" % str(_pressed(ctx)))
	await _x11_click(_chip(ctx, "Centerline"))
	await suite.process_frame
	check(sm.tool == SketchMode.Tool.CENTERLINE, "clicking Centerline switches the tool")
	check(_pressed(ctx) == ["Centerline"], "Centerline click: only Centerline is highlighted (got %s)" % str(_pressed(ctx)))

	await _x11_click(FilmUI.find_sketch_tool_button(ctx.main, "Polygon"))
	await suite.process_frame
	await _x11_click(_chip(ctx, "Across Flats"))
	await suite.process_frame
	check(_pressed(ctx) == ["Across Flats"], "Polygon: Across Flats click highlights only Across Flats (got %s)" % str(_pressed(ctx)))

	await _x11_click(FilmUI.find_sketch_tool_button(ctx.main, "Jaw"))
	await suite.process_frame
	await _zoom(ctx, Vector3(0, 0, 0), 120.0)
	await _click_uv(ctx, vp, Vector2.ZERO)
	await _click_uv(ctx, vp, Vector2(30.0, 0.0))
	await _click_uv(ctx, vp, Vector2(0.0, 10.0))
	await suite.process_frame
	var lines := 0
	for id in sm.sketch.entity_ids():
		if not sm.sketch.is_construction(id) and str(sm.sketch.entity_info(id).get("type", "")) == "line":
			lines += 1
	check(lines == 4, "Jaw still draws a four-line rectangle after the highlight change (got %d)" % lines)
	await _shutdown(ctx)


func _variant_bar(ctx: FilmContext) -> Node:
	return ctx.main.sketch_chrome.find_child("VariantBar", true, false)


func _chip(ctx: FilmContext, text: String) -> Button:
	var bar := _variant_bar(ctx)
	if bar == null:
		return null
	for c in bar.get_children():
		var b := c as Button
		if b != null and b.text == text:
			return b
	return null


func _chip_names(ctx: FilmContext) -> Array[String]:
	var out: Array[String] = []
	var bar := _variant_bar(ctx)
	if bar == null:
		return out
	for c in bar.get_children():
		var b := c as Button
		if b != null:
			out.append(b.text)
	return out


func _pressed(ctx: FilmContext) -> Array[String]:
	var out: Array[String] = []
	var bar := _variant_bar(ctx)
	if bar == null:
		return out
	for c in bar.get_children():
		var b := c as Button
		if b != null and b.button_pressed:
			out.append(b.text)
	return out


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
