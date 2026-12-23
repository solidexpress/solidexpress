# SOURCE: run_rung01_replan9_dirty.gd
# Rung 1 replan 9 WP3 — the 60 s autosave must not mark the document saved: File > New still asks before it discards.
# Run: tools/godot/godot --headless --path game --script tests/run_rung01_replan9_dirty.gd
extends "res://tests/lib/topic_chunk.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)



func run_chunk() -> void:
	print("rung01 replan9 WP3 autosave keeps the document dirty")
	FilmUI.reset_fail_count()
	await test_autosave_dirty()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	pass  # topic runner finishes
func test_autosave_dirty() -> void:
	var ctx := await _boot()
	var main = ctx.main
	await FilmUI.enter_sketch(ctx)
	var sm: SketchMode = main.sketch_mode
	sm.sketch.add_circle(0.0, 0.0, 10.0)
	sm.finish_extrude(10.0, "new", "blind")
	await suite.process_frame
	await suite.process_frame
	var doc = ctx.view.doc
	check(doc.body_ids().size() == 1, "one body exists")
	check(main._document_is_dirty(), "a fresh extrude makes the document dirty")

	var autosave_path := ProjectSettings.globalize_path("user://autosave.sxp")
	if FileAccess.file_exists(autosave_path):
		DirAccess.remove_absolute(autosave_path)
	main._autosave()
	check(FileAccess.file_exists(autosave_path), "the autosave wrote user://autosave.sxp")
	check(main._document_is_dirty(), "the autosave does not mark the document saved")
	main._autosave()
	check(main._document_is_dirty(), "a second autosave still does not mark the document saved")

	main._on_file_menu(0)
	await suite.process_frame
	await suite.process_frame
	check(main.confirm_dialog.visible, "File > New after an autosave asks to discard unsaved changes")
	check(doc.body_ids().size() == 1, "the body is still there while the prompt is up")
	main.confirm_dialog.hide()
	await suite.process_frame
	check(doc.body_ids().size() == 1, "Cancel keeps the document")

	var save_path := "/tmp/replan9_dirty.sxp"
	main.current_path = save_path
	main._save_current()
	await suite.process_frame
	check(not main._document_is_dirty(), "a real Save marks the document clean")
	main._on_file_menu(0)
	await suite.process_frame
	await suite.process_frame
	check(not main.confirm_dialog.visible, "File > New after a real Save does not ask")
	check(ctx.view.doc.body_ids().size() == 0, "File > New after a real Save gives an empty part")
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	await _shutdown(ctx)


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
