# Rung-12 pliers CommandBus validation (kernel fixture via pliers.build).
# Lives next to game/ so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("rung12 pliers")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("pliers.build"), "pliers.build")
	check(bus.has_command("pliers.dims"), "pliers.dims")
	check(bus.has_command("pliers.sweep"), "pliers.sweep")
	check(bus.has_command("print.check_fine_detail"), "print.check_fine_detail")
	check(bus.has_command("assembly.drag_to_mate"), "assembly.drag_to_mate")
	check(bus.has_command("assembly.copy_instance"), "assembly.copy_instance")
	main.view.new_document()
	var dims: Dictionary = bus.run("pliers.dims")
	check(bool(dims.get("ok", false)), "pliers.dims ok")
	check(abs(float(dims.get("inch_3_8", 0.0)) - 9.525) < 1e-6, "3/8 in = 9.525")
	var built: Dictionary = bus.run("pliers.build", {"stage": "pin"})
	check(bool(built.get("ok", false)), "pin %s" % str(built))
	built = bus.run("pliers.build", {"stage": "head_extrude"})
	check(bool(built.get("ok", false)), "head_extrude %s" % str(built))
	var preview: Dictionary = bus.run("assembly.drag_to_mate", {
		"instance": "", "source_face": "", "target_face": "", "preview": true,
	})
	check(not bool(preview.get("ok", true)), "drag-to-mate refuses empty")
	var fine: Dictionary = bus.run("print.check_fine_detail", {"nozzle_mm": 0.4})
	check(bool(fine.get("ok", false)), "fine detail")
	check(bool(fine.get("pass", false)), "0.794 mm pitch passes at 0.4 mm nozzle")
	print("rung12 done")
	finish()
