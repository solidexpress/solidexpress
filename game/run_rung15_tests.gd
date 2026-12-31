# Rung-15 print split + checklist CommandBus validation.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("rung15 print split")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("print.auto_split_for_bed"), "print.auto_split_for_bed")
	check(bus.has_command("print.split_colour_bands"), "print.split_colour_bands")
	check(bus.has_command("print.make_printable_checklist"), "print.make_printable_checklist")
	check(bus.has_command("feature.dovetail_connector"), "feature.dovetail_connector")
	check(bus.has_command("print.place_sign"), "print.place_sign")
	main.view.new_document()
	var setup: Dictionary = bus.run("print.setup", {"bed": [256, 256, 256]})
	check(bool(setup.get("ok", false)), "print.setup")
	var sign: Dictionary = bus.run("print.place_sign", {})
	check(bool(sign.get("ok", false)), "place sign %s" % str(sign.get("message", "")))
	var before: Dictionary = bus.run("print.make_printable_checklist", {})
	check(before.get("steps", []).size() == 6, "six checklist steps")
	check(not bool(before.get("fits_bed", true)), "fits_bed false before split")
	var split: Dictionary = bus.run("print.auto_split_for_bed", {
		"connector": "dovetail", "clearance_fit": "snug",
	})
	check(bool(split.get("ok", false)), "auto split %s" % str(split.get("message", "")))
	var after: Dictionary = bus.run("print.make_printable_checklist", {})
	check(bool(after.get("fits_bed", false)), "fits_bed true after split")
	var bands: Dictionary = bus.run("print.split_colour_bands", {"bands": 3})
	check(bool(bands.get("ok", false)), "colour bands %s" % str(bands.get("message", "")))
	check(int(bands.get("colour_count", 0)) >= 3, "colour count")
	main.view.new_document()
	var lib: Dictionary = bus.run("feature_lib.instantiate", {"id": "dovetail_connector"})
	check(str(lib.get("code", "")) != "macro.placeholder", "dovetail not placeholder %s" % str(lib))
	check(bool(lib.get("ok", false)), "dovetail instantiate %s" % str(lib.get("message", "")))
	print("rung15 done")
	finish()
