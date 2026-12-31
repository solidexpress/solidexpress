# Rung-16 planetary gearbox CommandBus validation.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("rung16 planetary gearbox")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("feature.gear"), "feature.gear")
	check(bus.has_command("gearbox.planetary"), "gearbox.planetary")
	check(bus.has_command("gearbox.dims"), "gearbox.dims")
	main.view.new_document()
	var dims: Dictionary = bus.run("gearbox.dims")
	check(bool(dims.get("ok", false)), "gearbox.dims ok")
	check(abs(float(dims.get("carrier_sun_ratio", 0.0)) - 0.25) < 0.001, "dims ratio")
	var bad: Dictionary = bus.run("gearbox.planetary", {
		"z_sun": 12, "z_planet": 12, "z_ring": 35, "num_planets": 3,
	})
	check(not bool(bad.get("ok", true)), "invalid ratio refused")
	check(str(bad.get("code", "")) == "gear.invalid_ratio", "gear.invalid_ratio")
	var gear: Dictionary = bus.run("feature.gear", {
		"teeth": 16, "module_mm": 2.0, "height_mm": 6.0, "kind": "spur",
	})
	check(bool(gear.get("ok", false)), "feature.gear %s" % str(gear.get("message", "")))
	main.view.new_document()
	var built: Dictionary = bus.run("gearbox.planetary", {
		"z_sun": 12, "z_planet": 12, "z_ring": 36, "num_planets": 3,
		"helix_angle_deg": 25.0, "clearance_fit": "free",
	})
	check(bool(built.get("ok", false)), "planetary %s" % str(built.get("message", "")))
	check(int(built.get("z_ring", 0)) == 36, "z_ring")
	var desc: Dictionary = bus.run("describe", {"compact": true})
	check(bool(desc.get("ok", true)), "describe")
	print("rung16 done")
	finish()
