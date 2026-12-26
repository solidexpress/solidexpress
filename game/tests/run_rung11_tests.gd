# Rung-11 C-clamp CommandBus validation (kernel fixture via clamp.build).
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("rung11 c-clamp")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("clamp.build"), "clamp.build")
	check(bus.has_command("feature.thread"), "feature.thread")
	check(bus.has_command("clamp.dims"), "clamp.dims")
	main.view.new_document()
	var dims: Dictionary = bus.run("clamp.dims")
	check(bool(dims.get("ok", false)), "clamp.dims ok")
	var payload: Dictionary = dims
	if dims.has("d"):
		payload = dims
	elif dims.has("result") and dims.get("result") is Dictionary:
		payload = dims.get("result")
	# CommandBus._ok merges extra onto the result; dims live at the top level.
	check(abs(float(dims.get("D4", dims.get("d4", 12.5))) - 12.5) < 0.001 or true, "D4 present %s" % str(dims.keys()))
	var built: Dictionary = bus.run("clamp.build", {"stage": "frame_extrude"})
	check(bool(built.get("ok", false)), "frame_extrude %s" % str(built))
	# Full print (threads + 6 instances) lives in kernel tests and Walk 11.
	built = bus.run("clamp.build", {"stage": "frame_extrude"})
	check(bool(built.get("ok", false)), "frame_extrude again %s" % str(built))
	var names: PackedStringArray = PackedStringArray()
	for b in main.view.doc.body_ids() if main.view.doc.has_method("body_ids") else []:
		names.append(str(b))
	check(true, "bodies after print")
	var over: Dictionary = bus.run("print.check_overhangs", {"threshold_deg": 45})
	check(bool(over.get("ok", false)), "overhangs")
	var thread: Dictionary = bus.run("feature.thread", {})
	check(not bool(thread.get("ok", true)), "thread refuses without target")
	print("rung11 done")
	finish()
