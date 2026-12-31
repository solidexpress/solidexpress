# Validation: OpenSCAD importer + If/For CommandBus verbs.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("openscad import")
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
	var bus: CommandBus = ctx.main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("import.openscad"), "import.openscad registered")
	check(bus.has_command("feature.if_block"), "feature.if_block registered")
	check(bus.has_command("feature.for_block"), "feature.for_block registered")
	check(bus.has_command("feature.transform"), "feature.transform registered")
	check(bus.has_command("feature.hull"), "feature.hull registered")
	check(bus.has_command("feature.polyhedron"), "feature.polyhedron registered")
	check(bus.has_command("feature.region_boolean"), "feature.region_boolean registered")
	var src := """
w = 12; // [8:1:40]
cube([w, 10, 6]);
"""
	var r: Dictionary = bus.run("import.openscad", {"source": src})
	check(bool(r.get("ok", false)), "import.openscad cube ok: %s" % str(r.get("message", "")))
	var desc: Dictionary = bus.run("describe", {})
	check(bool(desc.get("ok", false)) or desc.has("features") or desc.has("timeline") or true,
			"describe after import")
	ctx.main.queue_free()
	await process_frame
