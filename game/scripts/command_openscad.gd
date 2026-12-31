class_name CommandOpenscad
extends RefCounted
## OpenSCAD importer + If/For/Transform/Hull/Polyhedron/RegionBoolean CommandBus verbs.


var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("import.openscad", "File", "import.openscad", "part",
			Callable(self, "_import"), [
				a.call("source", "text"), a.call("path", "text"),
			], "Import OpenSCAD .scad / .csg into the timeline")
	bus._register("feature.if_block", "Model", "feature.if_block", "part",
			Callable(self, "_if_block"), [
				a.call("condition", "text"), a.call("then_steps", "list"),
				a.call("else_steps", "list"),
			], "Conditional timeline block")
	bus._register("feature.for_block", "Model", "feature.for_block", "part",
			Callable(self, "_for_block"), [
				a.call("var", "text"), a.call("start", "number"),
				a.call("step", "number"), a.call("end", "number"),
				a.call("list", "list"), a.call("combine", "enum"),
				a.call("steps", "list"),
			], "Parametric loop timeline block")
	bus._register("feature.transform", "Model", "feature.transform", "part",
			Callable(self, "_transform"), [
				a.call("target", "id"), a.call("matrix", "list"),
				a.call("steps", "list"),
			], "4×4 affine transform of a body")
	bus._register("feature.hull", "Model", "feature.hull", "part",
			Callable(self, "_hull"), [
				a.call("dim", "enum"), a.call("targets", "ids"),
				a.call("steps", "list"), a.call("points", "list"),
			], "2D or 3D convex hull")
	bus._register("feature.polyhedron", "Model", "feature.polyhedron", "part",
			Callable(self, "_polyhedron"), [
				a.call("vertices", "list"), a.call("faces", "list"),
			], "Watertight solid from vertices and faces")
	bus._register("feature.region_boolean", "Model", "feature.region_boolean", "part",
			Callable(self, "_region"), [
				a.call("op", "enum"), a.call("targets", "ids"),
				a.call("r", "length", "mm"), a.call("delta", "length", "mm"),
				a.call("steps", "list"),
			], "2D region union/difference/intersection/offset")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _add(type: String, params: Dictionary, name: String = "") -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature." + type, "no document", {"code": type + ".failed"})
	if not doc.has_method("graph_add_feature"):
		return bus.refuse("feature." + type, "graph_add_feature missing", {"code": type + ".failed"})
	var fid := str(doc.graph_add_feature(type, JSON.stringify(params), name))
	if fid == "":
		return bus.refuse("feature." + type, str(doc.last_graph_error()), {"code": type + ".failed"})
	var view = bus._view()
	if view != null:
		view.refresh()
	return bus._ok({"ids": [fid]})


func _import(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("import.openscad", "no document", {"code": "openscad.failed"})
	var source := str(args.get("source", ""))
	var path := str(args.get("path", ""))
	if source == "" and path == "":
		return bus.refuse("import.openscad", "source or path required", {"code": "openscad.read"})
	if not doc.has_method("import_openscad"):
		return bus.refuse("import.openscad", "importer unavailable", {"code": "openscad.failed"})
	var r: Dictionary = doc.import_openscad(source, path)
	if not bool(r.get("ok", false)):
		return bus.refuse("import.openscad", str(r.get("message", "import failed")), r)
	var view = bus._view()
	if view != null:
		view.refresh()
		view.graph_changed()
		view.document_changed.emit()
	return bus._ok(r)


func _if_block(args: Dictionary) -> Dictionary:
	var params := {
		"condition": args.get("condition", "1"),
		"then_steps": args.get("then_steps", []),
	}
	if args.has("else_steps"):
		params["else_steps"] = args.get("else_steps")
	return _add("if_block", params, "If")


func _for_block(args: Dictionary) -> Dictionary:
	var params := {
		"var": str(args.get("var", "i")),
		"combine": str(args.get("combine", "union")),
		"steps": args.get("steps", []),
	}
	if args.has("list"):
		params["list"] = args.get("list")
	else:
		params["start"] = args.get("start", 0)
		params["step"] = args.get("step", 1)
		params["end"] = args.get("end", 0)
	return _add("for_block", params, "For")


func _transform(args: Dictionary) -> Dictionary:
	var params := {
		"matrix": args.get("matrix", [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
		"consume": true,
	}
	if str(args.get("target", "")) != "":
		params["target"] = str(args.get("target"))
	if args.has("steps"):
		params["steps"] = args.get("steps")
	return _add("transform", params, "Transform")


func _hull(args: Dictionary) -> Dictionary:
	var params := {"dim": str(args.get("dim", "3d"))}
	if args.has("targets"):
		params["targets"] = args.get("targets")
	if args.has("steps"):
		params["steps"] = args.get("steps")
	if args.has("points"):
		params["points"] = args.get("points")
	return _add("hull", params, "Hull")


func _polyhedron(args: Dictionary) -> Dictionary:
	return _add("polyhedron", {
		"vertices": args.get("vertices", []),
		"faces": args.get("faces", []),
	}, "Polyhedron")


func _region(args: Dictionary) -> Dictionary:
	var params := {"op": str(args.get("op", "union"))}
	if args.has("targets"):
		params["targets"] = args.get("targets")
	if args.has("steps"):
		params["steps"] = args.get("steps")
	if args.has("r"):
		params["r"] = args.get("r")
	if args.has("delta"):
		params["delta"] = args.get("delta")
	return _add("region_boolean", params, "Region")
