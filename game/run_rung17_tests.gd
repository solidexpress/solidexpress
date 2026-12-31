# Rung-17 threaded manifold CommandBus validation.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("rung17 threaded manifold")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("manifold.build"), "manifold.build")
	check(bus.has_command("manifold.check_channels"), "manifold.check_channels")
	check(bus.has_command("feature.heat_set_insert"), "feature.heat_set_insert")
	check(bus.has_command("feature.captive_nut"), "feature.captive_nut")
	check(bus.has_command("catalog.insert_and_mate"), "catalog.insert_and_mate")
	main.view.new_document()
	var dims: Dictionary = bus.run("manifold.dims")
	check(bool(dims.get("ok", false)), "manifold.dims ok")
	var lib_h: Dictionary = bus.run("feature_lib.get", {"id": "heat_set_insert"})
	var fh: Dictionary = lib_h.get("feature", {})
	check(bool(lib_h.get("ok", false)) and not bool(fh.get("placeholder", true)), "heat_set_insert live")
	var lib_n: Dictionary = bus.run("feature_lib.get", {"id": "captive_nut"})
	var fn: Dictionary = lib_n.get("feature", {})
	check(bool(lib_n.get("ok", false)) and not bool(fn.get("placeholder", true)), "captive_nut live")
	var built: Dictionary = bus.run("manifold.build", {
		"cut_threads": true, "cut_pockets": true,
	})
	check(bool(built.get("ok", false)), "manifold.build %s" % str(built.get("message", "")))
	var chk: Dictionary = bus.run("manifold.check_channels", {"nozzle_mm": 0.4})
	check(bool(chk.get("ok", false)), "check_channels %s" % str(chk.get("message", "")))
	check(bool(chk.get("connected", false)), "ports connected")
	check(float(chk.get("min_wall_mm", 0.0)) + 0.000001 >= 0.80, "min wall")
	var cat: Dictionary = bus.run("catalog.fitting", {"id": "ptc_m5_straight"})
	check(bool(cat.get("ok", false)), "catalog.fitting")
	var refs: Array = cat.get("mate_refs", [])
	var names: Array = []
	for r in refs:
		if r is Dictionary:
			names.append(str(r.get("name", "")))
	check(names.has("port_axis") and names.has("seat_face"), "mate_refs")
	var mate: Dictionary = bus.run("catalog.insert_and_mate", {
		"fitting": "ptc_m5_straight", "port": "outlet_0",
	})
	check(bool(mate.get("ok", false)), "insert_and_mate %s" % str(mate.get("message", "")))
	var hoop: Dictionary = bus.run("sim.quick.hoop", {
		"pressure_mpa": 0.6,
		"radius_mm": float(built.get("gallery_radius_mm", 3.0)),
		"thickness_mm": float(chk.get("min_wall_mm", 8.0)),
		"material": "PETG",
	})
	check(bool(hoop.get("ok", true)), "hoop")
	var desc: Dictionary = bus.run("describe", {"compact": true})
	check(bool(desc.get("ok", true)), "describe")
	print("rung17 done")
	finish()
