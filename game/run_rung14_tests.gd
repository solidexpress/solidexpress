# Rung-14 snap-fit enclosure + text CommandBus validation.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("rung14 enclosure")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("feature.text"), "feature.text")
	check(bus.has_command("feature.snap_tab"), "feature.snap_tab")
	check(bus.has_command("feature.project_cut"), "feature.project_cut")
	check(bus.has_command("enclosure.build"), "enclosure.build")
	check(bus.has_command("feature.split_body"), "feature.split_body")
	check(bus.has_command("in_context.lip"), "in_context.lip")
	main.view.new_document()
	var empty: Dictionary = bus.run("feature.text", {"text": "", "target": "missing"})
	check(not bool(empty.get("ok", true)), "empty text refused")
	check(str(empty.get("code", "")) == "text.empty" or str(empty.get("code", "")) == "text.invalid_target",
			"empty code %s" % str(empty.get("code", "")))
	var box: String = main.view.doc.add_box(40, 20, 8, Vector3.ZERO)
	check(box != "", "box")
	var txt: Dictionary = bus.run("feature.text", {
		"text": "SX-14", "mode": "raise", "target": box,
		"height": 6.0, "depth": 0.8, "stroke_mm": 0.8,
		"origin": [4, 4, 8],
	})
	check(bool(txt.get("ok", false)), "raise text %s" % str(txt))
	check(bool(txt.get("printable_stroke", false)), "printable stroke")
	check(float(txt.get("min_stroke_mm", 0.0)) >= 0.4, "min stroke")
	main.view.new_document()
	var built: Dictionary = bus.run("enclosure.build", {"stage": "sim", "path": "/tmp/sx-rung14-board.step"})
	check(bool(built.get("ok", false)), "enclosure %s" % str(built.get("message", "")))
	check(str(built.get("base", "")) != "", "base")
	check(str(built.get("lid", "")) != "", "lid")
	check(abs(float(built.get("lip_gap_mm", 0.0)) - 0.20) < 0.02, "lip gap")
	check(float(built.get("safety_factor", 0.0)) > 1.0, "cantilever SF")
	main.view.new_document()
	var lib: Dictionary = bus.run("feature_lib.instantiate", {"id": "snap_tab"})
	check(str(lib.get("code", "")) != "macro.placeholder", "snap_tab not placeholder %s" % str(lib))
	check(bool(lib.get("ok", false)), "snap_tab instantiate %s" % str(lib.get("message", "")))
	print("rung14 done")
	finish()
