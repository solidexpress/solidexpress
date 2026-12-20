# Fast suite: PanelLayout overlap_pair empty per mode × 3 sizes; target clear.
# Lives next to game/ so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const SIZES: Array[Vector2i] = [Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(1024, 700)]
const MODES: Array[int] = [0, 1, 2, 3, 4, 5]


func _init() -> void:
	print("panel layout modes")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	await _run()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, SIZES[0])
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	await _busy_document(ctx)
	for mode in MODES:
		ctx.main._work_mode = mode
		if ctx.main.has_method("_update_mode_overlays"):
			ctx.main._update_mode_overlays()
		for size in SIZES:
			await _case(ctx, size, "mode%d %dx%d" % [mode, size.x, size.y])
	ctx.main.queue_free()
	await process_frame


func _busy_document(ctx: FilmContext) -> void:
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
	if ids.is_empty():
		return
	view.select_entity(str(ids[0]), "")
	doc.add_instance(str(ids[0]), Vector3(0, 80, 0), Vector3(0, 0, 1), 0.0, "Box-1")
	view.graph_changed()
	await process_frame
	main.show_timeline = true
	main._update_panel_visibility()
	if main.timeline != null:
		main.timeline.refresh()
	if main.camera != null:
		main.camera.frame_contents()
	for _i in 4:
		await process_frame


func _case(ctx: FilmContext, size: Vector2i, tag: String) -> void:
	print("- %s" % tag)
	await FilmUI.ensure_test_viewport(ctx, size)
	var main = ctx.main
	if main.has_method("_reflow_left_stack"):
		main._reflow_left_stack()
	if main.has_method("_apply_chrome_docks"):
		main._apply_chrome_docks()
	for _i in 3:
		await process_frame
	var layout = main.panel_layout
	check(layout != null, "%s layout bound" % tag)
	if layout == null:
		return
	layout.reflow(main)
	await process_frame
	var pair: PackedStringArray = layout.overlap_pair()
	check(pair.is_empty(), "%s overlap_pair empty (got %s)" % [tag, ",".join(pair)])
	var ids: PackedStringArray = ctx.view.doc.body_ids()
	if ids.is_empty():
		return
	var bb: Dictionary = ctx.view.doc.measure_bbox(str(ids[0]))
	if bb.is_empty():
		return
	var mid: Vector3 = (bb["min"] + bb["max"]) * 0.5
	var cam: OrbitCamera = main.camera
	var ms = main.get("model_space")
	if cam == null or ms == null:
		return
	cam.frame_contents()
	cam.keep_world_in_canvas(ms.to_global(mid), layout.free_rect())
	var screen: Vector2 = cam.unproject_position(ms.to_global(mid))
	var covers: PackedStringArray = layout.covers_point(screen)
	check(covers.is_empty(), "%s panels do not cover selection target (%s)" % [tag, ",".join(covers)])
