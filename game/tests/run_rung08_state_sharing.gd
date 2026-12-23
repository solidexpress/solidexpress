# Rung 8 — mode teardown and suite-order isolation.
# Enter/Esc each mode, File→New / Open, and reverse+shuffle sequences
# must leave SketchMode / place / fillet / sweep at the boot baseline.
# Run: LD_LIBRARY_PATH=/opt/occt-8.0.1/lib tools/godot/godot --headless \
#   --path game --script tests/run_rung08_state_sharing.gd
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)
const MODES: Array[String] = ["sketch", "c_pad", "place", "fillet", "sweep"]


func _init() -> void:
	print("rung08 state sharing")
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
	var baseline := _scratch(ctx)
	_assert_idle(ctx, baseline, "boot")
	await _escape_each_mode(ctx, baseline)
	await _document_switch(ctx, baseline)
	await _order_pass(ctx, baseline, _reversed(MODES), "reverse")
	await _order_pass(ctx, baseline, _shuffled(MODES, 8), "shuffle-8")
	await _order_pass(ctx, baseline, _shuffled(MODES, 19), "shuffle-19")
	ctx.main.queue_free()
	await process_frame


func _escape_each_mode(ctx: FilmContext, baseline: Dictionary) -> void:
	print("- enter/escape each mode")
	for name in MODES:
		await _enter_mode(ctx, name)
		_assert_armed(ctx, name)
		await _escape_mode(ctx)
		_assert_idle(ctx, baseline, "esc %s" % name)


func _document_switch(ctx: FilmContext, baseline: Dictionary) -> void:
	print("- File New / Open")
	await _enter_mode(ctx, "c_pad")
	_assert_armed(ctx, "c_pad")
	ctx.main._do_new()
	await process_frame
	await process_frame
	_assert_idle(ctx, baseline, "File New after C-pad")

	var path := OS.get_temp_dir().path_join("sx-rung08-state-sharing.sxp")
	check(ctx.view.save(path), "save empty part for Open")
	await _enter_mode(ctx, "place")
	_assert_armed(ctx, "place")
	ctx.main._open_document(path)
	await process_frame
	await process_frame
	_assert_idle(ctx, baseline, "Open after place")
	DirAccess.remove_absolute(path)


func _order_pass(ctx: FilmContext, baseline: Dictionary, names: Array[String], label: String) -> void:
	print("- suite order %s: %s" % [label, ",".join(names)])
	for name in names:
		await _enter_mode(ctx, name)
		await _escape_mode(ctx)
		_assert_idle(ctx, baseline, "%s after %s" % [label, name])
		ctx.main._do_new()
		await process_frame
		_assert_idle(ctx, baseline, "%s File New after %s" % [label, name])


func _enter_mode(ctx: FilmContext, name: String) -> void:
	var sm: SketchMode = ctx.main.sketch_mode
	match name:
		"sketch":
			check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin sketch")
			await process_frame
		"c_pad":
			check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin C-pad sketch")
			await process_frame
			if sm.sketch != null:
				# Closed ellipse is not a C pad (mouth not open). Golden is
				# the remaining elliptical_arc after Power Trim (walk 7 A18).
				if sm.sketch.has_method("add_elliptical_arc"):
					sm.sketch.add_elliptical_arc(
							0.0, 0.0, 27.5, 25.0, 0.0, deg_to_rad(-153.0),
							deg_to_rad(153.0))
				else:
					sm.sketch.add_ellipse(0.0, 0.0, 27.5, 25.0, 0.0)
			sm._ensure_tutorial_repairs()._rearm_c_head_from_sketch()
			await process_frame
		"place":
			ctx.main.interaction.insert_at_center("box")
			await process_frame
		"fillet":
			var body: String = ctx.view.doc.add_box(40, 20, 10, Vector3.ZERO)
			ctx.view.graph_changed()
			await process_frame
			ctx.view.select_entity(body, "")
			await process_frame
			ctx.main.ops_panel.arm_or_apply_fillet()
			await process_frame
		"sweep":
			ctx.main.sweep_boss.arm()
			await process_frame
		_:
			check(false, "unknown mode %s" % name)


func _escape_mode(ctx: FilmContext) -> void:
	var sm: SketchMode = ctx.main.sketch_mode
	if sm != null and sm.active:
		sm.cancel()
		await process_frame
		return
	var vp: Viewport = ctx.main.get_viewport()
	for _i in 4:
		await _esc(vp)
		if _is_idle(ctx):
			return


func _assert_armed(ctx: FilmContext, name: String) -> void:
	var s := _scratch(ctx)
	match name:
		"sketch":
			check(bool(s["sketch"]["active"]), "sketch mode is active")
		"c_pad":
			check(bool(s["sketch"]["active"]), "C-pad session is active")
			check(bool(s["sketch"]["c_head_armed"]), "C-pad hold is armed")
			check(int(s["sketch"]["c_pad"]) > 0, "C-pad golden captured")
		"place":
			check(bool(s["interaction"]["placing"]), "place is armed")
		"fillet":
			check(int(s["interaction"]["pending"]) != 0, "fillet pending is armed")
		"sweep":
			check(bool(s["sweep_armed"]), "swept boss is armed")


func _assert_idle(ctx: FilmContext, baseline: Dictionary, when: String) -> void:
	var now := _scratch(ctx)
	check(now == baseline, "baseline after %s (got %s want %s)" % [when, str(now), str(baseline)])


func _is_idle(ctx: FilmContext) -> bool:
	var s := _scratch(ctx)
	if bool(s["sketch"]["active"]) or bool(s["sketch"]["c_head_armed"]):
		return false
	if bool(s["interaction"]["placing"]) or int(s["interaction"]["pending"]) != 0:
		return false
	if bool(s["sweep_armed"]):
		return false
	return true


func _scratch(ctx: FilmContext) -> Dictionary:
	return ctx.main.session_scratch()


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
	await process_frame


func _reversed(names: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for i in range(names.size() - 1, -1, -1):
		out.append(names[i])
	return out


func _shuffled(names: Array[String], seed: int) -> Array[String]:
	var out: Array[String] = names.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := out[i]
		out[i] = out[j]
		out[j] = tmp
	return out
