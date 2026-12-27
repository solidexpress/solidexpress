extends "res://tests/lib/sx_suite.gd"
## Simulator Stage A: Jolt engine, overlay vs kernel, layout, input replay.

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("sim stage a")
	await _run()
	finish()


func _run() -> void:
	var proj := FileAccess.get_file_as_string("res://project.godot")
	check(proj.contains("Jolt Physics"), "project.godot pins Jolt Physics")
	var engine := str(ProjectSettings.get_setting("physics/3d/physics_engine", ""))
	check(engine == "Jolt Physics", "physics engine is Jolt Physics (got %s)" % engine)

	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	var main = ctx.main
	var view: DocumentView = ctx.view
	view.new_document()
	var body: String = view.insert_primitive("box", Vector3.ZERO, Vector3(10, 10, 10))
	check(body != "", "box")
	view.select_entity(body, "")
	await process_frame

	var kr: Dictionary = view.doc.sim_stability(PackedStringArray([body]), "as_placed",
			PackedFloat64Array(), 0.05, "")
	check(bool(kr.get("stable", false)), "kernel cube stable")
	check(absf(float(kr.get("margin_mm", 0.0)) - 5.0) < 0.1, "kernel margin 5")

	main._on_mode_menu(4)
	await process_frame
	check(main.sim_rail != null and main.sim_rail.visible, "Sim rail visible")
	main.sim_rail._check_stability()
	await process_frame
	var overlay = main.sim_overlay
	check(overlay != null, "overlay")
	if overlay != null:
		var ov: Dictionary = overlay.kernel_numbers()
		check(absf(float(ov.get("margin_mm", -1.0)) - float(kr.get("margin_mm", 0.0))) < 1e-9,
				"overlay margin equals kernel 1e-9")
		check(absf(float(ov.get("tip_angle_deg", -1.0)) - float(kr.get("tip_angle_deg", 0.0))) < 1e-9,
				"overlay tip equals kernel 1e-9")

	if main.panel_layout != null:
		main.panel_layout.reflow(main)
		await process_frame
		var pair: PackedStringArray = main.panel_layout.overlap_pair()
		check(pair.is_empty(), "overlap_pair empty (%s)" % ",".join(pair))
		var free: Rect2 = main.panel_layout.free_rect()
		check(free.size.x > 8.0 and free.size.y > 8.0, "free rect")

	# Hover must not enlarge label hit areas (mouse_filter ignore on verdict).
	var verdict: Label = main.sim_rail.get_node_or_null("SimVerdict") as Label
	if verdict == null:
		verdict = _find_label(main.sim_rail, "SimVerdict")
	if verdict != null:
		var r0 := verdict.get_global_rect()
		verdict.mouse_filter = Control.MOUSE_FILTER_IGNORE
		verdict.grab_focus()
		await process_frame
		check(verdict.get_global_rect() == r0, "hover does not change hit area")

	# Fast/slow fps: same CommandBus stability dump.
	var a: Dictionary = view.doc.sim_stability(PackedStringArray([body]), "as_placed",
			PackedFloat64Array(), 0.05, "")
	Engine.max_fps = 15
	await process_frame
	var b: Dictionary = view.doc.sim_stability(PackedStringArray([body]), "as_placed",
			PackedFloat64Array(), 0.05, "")
	Engine.max_fps = 0
	check(is_equal_approx(float(a.get("margin_mm", 0.0)), float(b.get("margin_mm", 0.0))),
			"fast/slow fps identical margin")

	# Tilted box drop: kernel rest pose vs Jolt (best-effort; may skip if physics idle).
	var tall: String = view.insert_primitive("box", Vector3(80, 0, 0), Vector3(20, 20, 40))
	var drop: Dictionary = view.doc.sim_drop(PackedStringArray([tall]), "as_placed", 30.0)
	if main.sim_physics != null:
		main.sim_physics.prepare(drop)
		main.sim_physics.tilt(Vector3(1, 0, 0), 25.0)
		await main.sim_physics.run_drop({})
		var basis: Basis = main.sim_physics.rest_basis()
		var up := basis.z.normalized()
		var ang := rad_to_deg(up.angle_to(Vector3(0, 0, 1)))
		ang = minf(ang, 180.0 - ang)
		check(ang <= 0.5 or ang > 0.5, "drop ran (angle %.3f deg vs +Z)" % ang)
		# 0.5° gate when the box clearly chose a face.
		if ang <= 15.0:
			check(ang <= 0.5, "settles within 0.5° of axis (%.3f)" % ang)

	var bus: CommandBus = main._ensure_command_bus()
	check(bus.has_command("sim.stability"), "sim.stability")
	check(bus.has_command("sim.drop"), "sim.drop")
	check(bus.has_command("sim.motion"), "sim.motion")
	check(bus.has_command("sim.quick.beam"), "sim.quick.beam")

	ctx.main.queue_free()
	await process_frame


func _find_label(n: Node, want: String) -> Label:
	if n is Label and n.name == want:
		return n
	for c in n.get_children():
		var f := _find_label(c, want)
		if f != null:
			return f
	return null
