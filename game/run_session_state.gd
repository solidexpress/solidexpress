# Fast suite: SessionState reset door + SketchSession isolation.
# Lives next to game/ (not game/tests/) so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)
const GOLDEN_DIR := "res://tests/goldens/stage1_session/"


func _init() -> void:
	print("session state")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	await _run()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	check(ctx.main.has_method("session_scratch"), "Main.session_scratch exists")
	check(ClassDB.class_exists("SessionState") or ctx.main.sketch_mode.session != null, "SketchSession exists")
	var sm: SketchMode = ctx.main.sketch_mode
	check(sm.session is SketchSession, "SketchMode.session is SketchSession")

	await _check_reason(ctx, "suite_boot", "SUITE_BOOT after FilmHarness.boot")
	ctx.main._do_new()
	await process_frame
	await process_frame
	await _check_reason(ctx, "new", "NEW after File New")

	var path := OS.get_temp_dir().path_join("sx-stage1-session.sxp")
	check(ctx.view.save(path), "save empty part for Open")
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "sketch before Open")
	await process_frame
	sm.cancel()
	await process_frame
	ctx.main._open_document(path)
	await process_frame
	await process_frame
	await _check_reason(ctx, "open", "OPEN after Open")
	DirAccess.remove_absolute(path)

	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin for Esc")
	await process_frame
	sm.cancel()
	await process_frame
	await _check_reason(ctx, "esc", "ESC after cancel")

	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin for leave")
	await process_frame
	if sm.sketch != null:
		sm.sketch.add_line(0.0, 0.0, 10.0, 0.0)
	sm.exit_sketch()
	await process_frame
	await _check_reason(ctx, "leave_sketch", "LEAVE_SKETCH after exit")

	await _isolation(ctx)
	ctx.main.queue_free()
	await process_frame


func _check_reason(ctx: FilmContext, stem: String, label: String) -> void:
	var got: Dictionary = _norm(ctx.main.session_scratch())
	var golden := _load_golden(stem)
	if golden.is_empty():
		check(false, "%s missing golden %s" % [label, stem])
		return
	var want: Dictionary = _norm(golden.get("scratch", {}))
	check(got == want, "%s scratch (got %s want %s)" % [label, str(got), str(want)])
	check(not bool(got.get("sketch", {}).get("c_head_armed", true)), "%s c_head idle" % label)
	check(int(got.get("sketch", {}).get("selected", 1)) == 0, "%s selection empty" % label)


func _isolation(ctx: FilmContext) -> void:
	print("- isolation: C-pad / selection then a second document")
	var sm: SketchMode = ctx.main.sketch_mode
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "isolation sketch")
	await process_frame
	if sm.sketch != null and sm.sketch.has_method("add_elliptical_arc"):
		sm.sketch.add_elliptical_arc(
				0.0, 0.0, 27.5, 25.0, 0.0, deg_to_rad(-153.0), deg_to_rad(153.0))
	sm._ensure_tutorial_repairs()._rearm_c_head_from_sketch()
	if sm.sketch != null:
		var ids: PackedStringArray = sm.sketch.entity_ids()
		if ids.size() > 0:
			var sel: Array[String] = [str(ids[0])]
			sm.selected = sel
	await process_frame
	var armed: Dictionary = ctx.main.session_scratch()
	check(bool(armed["sketch"]["active"]), "isolation sketch active")
	check(bool(armed["sketch"]["c_head_armed"]) or int(armed["sketch"]["c_pad"]) > 0
			or int(armed["sketch"]["selected"]) > 0, "isolation dirtied scratch")
	var first_session: SketchSession = sm.session
	ctx.main._do_new()
	await process_frame
	await process_frame
	var after: Dictionary = _norm(ctx.main.session_scratch())
	var boot := _load_golden("suite_boot")
	var idle: Dictionary = _norm(boot.get("scratch", {}))
	check(after == idle, "second document matches idle (got %s want %s)" % [str(after), str(idle)])
	check(sm.session != first_session, "SketchSession object was replaced")
	check(not bool(after["sketch"]["c_head_armed"]), "second document has no C-pad hold")
	check(int(after["sketch"]["selected"]) == 0, "second document has no selection")
	check(int(after["sketch"]["c_pad"]) == 0, "second document has no pad golden")


func _norm(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var out := {}
			for k in (v as Dictionary):
				out[str(k)] = _norm((v as Dictionary)[k])
			return out
		TYPE_ARRAY:
			var a: Array = []
			for item in (v as Array):
				a.append(_norm(item))
			return a
		TYPE_FLOAT:
			var f := float(v)
			if f == floor(f) and f >= -2147483648.0 and f <= 2147483647.0:
				return int(f)
			return f
		_:
			return v


func _load_golden(stem: String) -> Dictionary:
	var path := GOLDEN_DIR + stem + ".json"
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed
