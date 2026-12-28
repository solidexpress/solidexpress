# Rung-13 print-in-place hinge CommandBus validation.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("rung13 hinge")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("feature.offset_faces_clearance"), "feature.offset_faces_clearance")
	check(bus.has_command("print.bed_edge_chamfer"), "print.bed_edge_chamfer")
	check(bus.has_command("hinge.build"), "hinge.build")
	check(bus.has_command("hinge.dims"), "hinge.dims")
	main.view.new_document()
	var dims: Dictionary = bus.run("hinge.dims")
	check(bool(dims.get("ok", false)), "hinge.dims ok")
	check(abs(float(dims.get("leaf_length_mm", 0.0)) - 36.0) < 1e-6, "leaf 36")
	var box: String = main.view.doc.add_box(10, 10, 10, Vector3.ZERO)
	check(box != "", "box")
	var faces: PackedStringArray = main.view.doc.get_face_ids(box)
	check(faces.size() >= 1, "faces")
	var off: Dictionary = bus.run("feature.offset_faces_clearance", {
		"faces": [faces[0]], "fit": "free",
	})
	check(bool(off.get("ok", false)), "offset %s" % str(off))
	var bad: Dictionary = bus.run("feature.offset_faces_clearance", {
		"faces": [faces[0]], "fit": "running",
	})
	check(not bool(bad.get("ok", true)), "unknown fit refused")
	check(str(bad.get("code", "")) == "fit.unknown", "fit.unknown code")
	main.view.new_document()
	var built: Dictionary = bus.run("hinge.build", {"stage": "leaves"})
	check(bool(built.get("ok", false)), "leaves %s" % str(built))
	built = bus.run("hinge.build", {"stage": "print"})
	check(bool(built.get("ok", false)), "print hinge %s" % str(built.get("message", "")))
	check(str(built.get("leaf_a", "")) != "", "leaf_a")
	check(str(built.get("leaf_b", "")) != "", "leaf_b")
	main.view.new_document()
	var lib: Dictionary = bus.run("feature_lib.instantiate", {"id": "print_in_place_hinge"})
	# Second instantiate on the same doc may add another pair; still must not be placeholder.
	check(str(lib.get("code", "")) != "macro.placeholder", "library not placeholder %s" % str(lib))
	print("rung13 done")
	finish()
