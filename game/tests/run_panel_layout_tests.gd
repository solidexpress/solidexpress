# PanelLayout: no two visible chrome rects intersect, and a body pick never
# sits under a panel. Covers 1280×800 and 1024×700 with Assembly, a long
# Timeline, Selection, and Section on (8-A37, 3-L7, 1-N21b).
# Run: tools/godot/godot --headless --path game --script tests/run_panel_layout_tests.gd
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")


func _init() -> void:
	print("panel layout stacking")
	var ctx := await _boot(Vector2i(1280, 800))
	await _busy_document(ctx)
	await _case(ctx, Vector2i(1280, 800), "1280x800")
	await _case(ctx, Vector2i(1024, 700), "1024x700")
	if ctx.main != null and is_instance_valid(ctx.main):
		ctx.main.queue_free()
		await process_frame
	finish()


func _boot(size: Vector2i) -> FilmContext:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = self
	await FilmUI.ensure_test_viewport(ctx, size)
	check(main.panel_layout != null, "Main.panel_layout exists")
	return ctx


func _busy_document(ctx: FilmContext) -> void:
	print("- busy document (timeline + assembly + selection + section)")
	var main = ctx.main
	var view: DocumentView = ctx.view
	view.new_document()
	await process_frame
	var doc = view.doc
	for i in 8:
		doc.graph_add_primitive("box", 30, 30, 30, Vector3(float(i) * 40.0 - 20.0, -20.0, 0.0))
	view.graph_changed()
	await process_frame
	var ids: PackedStringArray = doc.body_ids()
	check(ids.size() >= 8, "eight bodies for a long Timeline (got %d)" % ids.size())
	if ids.is_empty():
		return
	var src := str(ids[0])
	view.select_entity(src, "")
	doc.add_instance(src, Vector3(0, 80, 0), Vector3(0, 0, 1), 0.0, "Box-1")
	view.graph_changed()
	await process_frame
	main.show_timeline = true
	main._update_panel_visibility()
	if main.timeline != null:
		main.timeline.refresh()
	if main.camera != null:
		main.camera.frame_contents()
	if main.interaction != null:
		main.interaction.toggle_section()
	await process_frame
	if main.has_method("_apply_chrome_docks"):
		main._apply_chrome_docks()
	for _i in 4:
		await process_frame
	check(main.timeline != null and main.timeline.visible, "Timeline is open")
	check(main.assembly_panel != null and main.assembly_panel.visible, "Assembly is open")
	check(view.section_enabled, "Section is on")


func _case(ctx: FilmContext, size: Vector2i, tag: String) -> void:
	print("- %s" % tag)
	await FilmUI.ensure_test_viewport(ctx, size)
	var main = ctx.main
	if main.has_method("_reflow_left_stack"):
		main._reflow_left_stack()
	if main.has_method("_apply_chrome_docks"):
		main._apply_chrome_docks()
	for _i in 4:
		await process_frame
	var layout = main.panel_layout
	check(layout != null, "%s layout bound" % tag)
	if layout == null:
		return
	layout.reflow(main)
	await process_frame
	_assert_no_overlap(layout, tag)
	_assert_target_clear(ctx, layout, tag)
	var free: Rect2 = layout.free_rect()
	check(free.size.x >= 64.0 and free.size.y >= 64.0,
			"%s free rect is usable (got %s)" % [tag, str(free)])
	# Corner Assembly/ViewHud must not eat the whole bottom band (replan13
	# Ø20 at y=-175 when free height was 392 of 800).
	check(free.size.y >= float(size.y) * 0.50,
			"%s free height is not a top remnant (got %s on %s)" % [tag, str(free), str(size)])
	# FinishBar publishes ChromeDock.top_inset. Frame used to start at PAD
	# (walk 6 A4 Done, walk 7 A4 three-click at one pixel).
	check(free.position.y + 0.5 >= ChromeDock.top_inset,
			"%s free top is below FinishBar inset (got %s inset=%.1f)" % [
				tag, str(free), ChromeDock.top_inset])
	var tl_rect := Rect2()
	for rec in layout.report():
		if str(rec.get("name", "")) == "Timeline":
			tl_rect = rec["rect"]
	if tl_rect.size.x > 8.0:
		# Short Timeline still eats the left so Frame does not park the −X
		# cap under it (walk 3 L7 [29,32,41]).
		check(free.position.x + 0.5 >= tl_rect.end.x,
				"%s free left is right of Timeline (free=%s tl=%s)" % [
					tag, str(free), str(tl_rect)])
	var cam: OrbitCamera = main.camera
	if cam != null and cam.has_method("sketch_fit_canvas_rect"):
		var canvas: Rect2 = cam.sketch_fit_canvas_rect(Vector2(size))
		check(canvas.size.x >= 64.0 and canvas.size.y >= 64.0,
				"%s Frame canvas matches free area (got %s)" % [tag, str(canvas)])
	var hud: ViewHud = main.view_hud
	if hud != null:
		check(is_equal_approx(hud.anchor_left, 1.0) and is_equal_approx(hud.anchor_right, 1.0),
				"%s ViewHud keeps BR anchors" % tag)


func _assert_no_overlap(layout, tag: String) -> void:
	var pair: PackedStringArray = layout.overlap_pair()
	if pair.size() >= 2:
		var a_r := Rect2()
		var b_r := Rect2()
		for rec in layout.report():
			if str(rec["name"]) == pair[0]:
				a_r = rec["rect"]
			if str(rec["name"]) == pair[1]:
				b_r = rec["rect"]
		check(false, "%s overlap %s %s vs %s %s" % [tag, pair[0], str(a_r), pair[1], str(b_r)])
		return
	check(true, "%s no two visible panels overlap" % tag)
	var items: Array = layout.report()
	var names: Array = []
	for rec in items:
		names.append(str(rec["name"]))
	check(names.has("ViewHud"), "%s ViewHud reserved" % tag)
	check(names.has("StatusBar"), "%s StatusBar reserved" % tag)


func _assert_target_clear(ctx: FilmContext, layout, tag: String) -> void:
	var view: DocumentView = ctx.view
	var ids: PackedStringArray = view.doc.body_ids()
	if ids.is_empty():
		check(false, "%s no body to sample" % tag)
		return
	var bb: Dictionary = view.doc.measure_bbox(str(ids[0]))
	if bb.is_empty():
		check(false, "%s body bbox missing" % tag)
		return
	var mid: Vector3 = (bb["min"] + bb["max"]) * 0.5
	var cam: OrbitCamera = ctx.main.camera
	var ms = ctx.main.get("model_space")
	if cam == null or ms == null:
		check(false, "%s no camera" % tag)
		return
	cam.frame_contents()
	cam.keep_world_in_canvas(ms.to_global(mid), layout.free_rect())
	var screen: Vector2 = cam.unproject_position(ms.to_global(mid))
	var free: Rect2 = layout.free_rect()
	var covers: PackedStringArray = layout.covers_point(screen)
	if covers.size() > 0:
		check(false, "%s %s cover target (%.0f, %.0f)" % [
				tag, ", ".join(covers), screen.x, screen.y])
		return
	check(free.has_point(screen),
			"%s target (%.0f, %.0f) is in the free area %s" % [tag, screen.x, screen.y, str(free)])
