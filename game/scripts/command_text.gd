class_name CommandText
extends RefCounted
## M6 Text feature (raise / cut / flush) plus snap-tab and port cut.


var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("feature.text", "Model", "feature.text", "part",
			Callable(self, "_text"), [
				a.call("text", "text"), a.call("mode", "enum"),
				a.call("target", "id"), a.call("face", "id"),
				a.call("height", "length", "mm"), a.call("depth", "length", "mm"),
				a.call("stroke_mm", "length", "mm"), a.call("origin", "point"),
				a.call("x_dir", "vector"), a.call("y_dir", "vector"),
				a.call("cylinder_radius", "length", "mm"),
				a.call("cylinder_axis", "vector"), a.call("cylinder_origin", "point"),
			], "Raised, cut, or flush inlay text on a face")
	bus._register("feature.snap_tab", "Model", "feature.snap_tab", "part",
			Callable(self, "_snap"), [
				a.call("target", "id"), a.call("arm_length_mm", "length", "mm"),
				a.call("arm_width_mm", "length", "mm"),
				a.call("arm_thickness_mm", "length", "mm"),
				a.call("hook_depth_mm", "length", "mm"),
				a.call("clearance_fit", "enum"), a.call("origin", "point"),
			], "Cantilever snap-fit tab")
	bus._register("feature.project_cut", "Model", "feature.project_cut", "part",
			Callable(self, "_project"), [
				a.call("source", "id"), a.call("target", "id"),
				a.call("fit", "enum"), a.call("axis", "vector"),
			], "Project a source profile through a wall with profile clearance")
	bus._register("enclosure.build", "Model", "enclosure.build", "part",
			Callable(self, "_enclosure"), [
				a.call("stage", "enum"), a.call("path", "text"),
			], "Build the Rung-14 snap-fit enclosure stages")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _text(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.text", "no document", {"code": "text.invalid_target"})
	var r: Dictionary = doc.insert_text(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.text", str(r.get("message", "text failed")), r)
	return bus._ok(r)


func _snap(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.snap_tab", "no document", {"code": "snap_tab.failed"})
	var r: Dictionary = doc.insert_snap_tab(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.snap_tab", str(r.get("message", "snap tab failed")), r)
	return bus._ok(r)


func _project(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.project_cut", "no document", {"code": "project.failed"})
	var r: Dictionary = doc.insert_project_cut(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.project_cut", str(r.get("message", "project cut failed")), r)
	return bus._ok(r)


func _enclosure(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("enclosure.build", "no document", {"code": "enclosure.failed"})
	var r: Dictionary = doc.build_enclosure(str(args.get("stage", "print")), str(args.get("path", "")))
	if not bool(r.get("ok", false)):
		return bus.refuse("enclosure.build", str(r.get("message", "enclosure failed")), r)
	return bus._ok(r)
