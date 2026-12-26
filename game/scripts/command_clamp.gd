class_name CommandClamp
extends RefCounted
## Rung-11 C-clamp + printable thread CommandBus verbs. Bound from CommandMcp
## so command_mcp.gd stays under the file-size ratchet.

var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("feature.thread", "Model", "feature.thread", "part",
			Callable(self, "_feature_thread"), [
				a.call("target", "id"), a.call("designation", "text"),
				a.call("form", "enum"), a.call("internal", "bool"),
				a.call("fit", "enum"), a.call("major_diameter_mm", "length", "mm"),
				a.call("pitch_mm", "length", "mm"), a.call("turns", "number"),
				a.call("chamfer_mm", "length", "mm"), a.call("bed_flats", "bool"),
				a.call("axis_point", "point"), a.call("axis_dir", "vector"),
			], "Printable ISO 60° or trapezoidal thread")
	bus._register("clamp.build", "Model", "clamp.build", "part",
			Callable(self, "_clamp_build"), [a.call("stage", "enum")],
			"Build C-clamp kernel fixture stage")
	bus._register("clamp.dims", "Model", "clamp.dims", "none",
			Callable(self, "_clamp_dims"), [], "C-clamp named dimensions")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _feature_thread(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.thread", "no document")
	var target := str(args.get("target", ""))
	var view = bus._view()
	if target == "" and view != null:
		target = str(view.selected_body)
	if target == "":
		return bus.refuse("feature.thread", "select a body", {"code": "thread.target"})
	args = args.duplicate()
	args["target"] = target
	var r: Dictionary = doc.add_printable_thread(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.thread", str(r.get("message", "thread failed")),
			{"code": str(r.get("code", "thread.failed")), "ids": [target]})
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	return bus._ok(r)


func _clamp_build(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("clamp.build", "no document")
	var stage := str(args.get("stage", "print"))
	var r: Dictionary = doc.build_c_clamp(stage)
	if not bool(r.get("ok", false)):
		return bus.refuse("clamp.build", str(r.get("message", "clamp failed")),
			{"code": str(r.get("code", "clamp.failed")), "state": stage})
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	return bus._ok(r)


func _clamp_dims(_args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("clamp.dims", "no document")
	return bus._ok(doc.c_clamp_dims())
