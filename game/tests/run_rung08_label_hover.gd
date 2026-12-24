# Rung 8 label-click rule (Andy, Dec 15): hover restyles a dimension
# without growing the hit rect; pad shrinks when labels sit close.
# Run: GODOT_BIN=tools/godot/godot packaging/ci/run_suites.sh --jobs 1 --only rung08_label_hover.suite
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("rung08 label hover hit area")
	FilmUI.reset_fail_count()
	await _run()
	finish()


func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = self
	await FilmUI.ensure_test_viewport(ctx, ROOT_SIZE)
	await FilmUI.enter_sketch(ctx)
	var sm: SketchMode = main.sketch_mode
	check(sm != null and sm.active, "sketch session")
	var a: String = sm.sketch.add_line(0.0, 0.0, 80.0, 0.0)
	var b: String = sm.sketch.add_line(0.0, 0.0, 0.0, 40.0)
	var cid_a: String = sm.sketch.add_constraint("distance", [
		{"entity": a, "role": "start"},
		{"entity": a, "role": "end"}], 80.0)
	var cid_b: String = sm.sketch.add_constraint("distance", [
		{"entity": b, "role": "start"},
		{"entity": b, "role": "end"}], 40.0)
	sm.dimensions.append({
		"type": "distance", "ids": [a], "value": 80.0, "cid": cid_a, "text": "80",
	})
	sm.dimensions.append({
		"type": "distance", "ids": [b], "value": 40.0, "cid": cid_b, "text": "40",
	})
	sm.run_solve()
	sm.set_tool(SketchMode.Tool.SELECT)
	sm._ensure_label_layout()._rebuild_dimension_labels()
	await process_frame
	await process_frame
	check(sm.dimensions.size() >= 1, "at least one dimension label")
	if sm.dimensions.is_empty():
		main.queue_free()
		await process_frame
		return

	var hit := 0
	var rect_idle: Rect2 = sm.dimension_label_hit_rect(hit)
	check(rect_idle.size.x > 1.0 and rect_idle.size.y > 1.0,
			"idle hit rect is non-empty %s" % str(rect_idle))
	var font_idle := _label_font(sm, hit)

	# Hover the label centre in sketch UV.
	var cam: Camera3D = sm.get_viewport().get_camera_3d()
	var lp: Variant = sm.dimensions[hit].get("label_pos", null)
	check(lp is Vector2, "label has a plane position")
	if lp is Vector2:
		sm.hover(lp as Vector2)
	await process_frame
	check(sm.hovered_dimension_index() == hit,
			"hover selects the label under the pointer (got %d)" % sm.hovered_dimension_index())
	var rect_hover: Rect2 = sm.dimension_label_hit_rect(hit)
	check(rect_idle.is_equal_approx(rect_hover),
			"hit rect is unchanged with hover (idle %s hover %s)" % [str(rect_idle), str(rect_hover)])
	var font_hover := _label_font(sm, hit)
	check(font_idle == font_hover and font_hover == SketchMode.DIM_LABEL_FONT,
			"hover does not change font_size (idle %d hover %d want %d)" % [
				font_idle, font_hover, SketchMode.DIM_LABEL_FONT])
	var lab := _label_node(sm, hit)
	check(lab != null and lab.modulate != Color.WHITE,
			"hovered label changes colour")
	check(lab != null and lab.outline_size > 4,
			"hovered outline may overflow the hit rect")

	# Tight stack: pad must not stay at the full 8 px when boxes almost touch.
	if sm.dimensions.size() >= 2:
		var pad0 := sm._ensure_label_layout()._dimension_pad_px(0)
		var pad1 := sm._ensure_label_layout()._dimension_pad_px(1)
		check(pad0 >= SketchMode.DIM_LABEL_PAD_MIN_PX and pad1 >= SketchMode.DIM_LABEL_PAD_MIN_PX,
				"pad stays at least 1 px")
		var r0 := sm.dimension_label_hit_rect(0)
		var r1 := sm.dimension_label_hit_rect(1)
		var gap := sm._rect_gap(r0, r1)
		if gap < SketchMode.DIM_LABEL_PAD_PX * 2.0:
			check(pad0 <= gap * 0.5 + 0.01 or pad1 <= gap * 0.5 + 0.01,
					"pad shrinks in a tight stack (gap %.2f pad %.2f/%.2f)" % [gap, pad0, pad1])

	check(FilmUI.fail_count == 0, "FilmUI stayed on screen")
	main.queue_free()
	await process_frame


func _label_node(sm: SketchMode, hit: int) -> Label3D:
	if sm._dimension_labels == null:
		return null
	for child in sm._dimension_labels.get_children():
		var lab := child as Label3D
		if lab != null and int(lab.get_meta("dim_index", -1)) == hit:
			return lab
	return null


func _label_font(sm: SketchMode, hit: int) -> int:
	var lab := _label_node(sm, hit)
	return lab.font_size if lab != null else -1
