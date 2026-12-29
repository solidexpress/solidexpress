class_name CommandHinge
extends RefCounted
## Print-in-place cone-knuckle hinge plus reusable print clearance commands.

var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("feature.offset_faces_clearance", "Model", "feature.offset_faces_clearance", "part",
			Callable(self, "_offset"), [
				a.call("faces", "ids"), a.call("face", "id"), a.call("selector", "text"),
				a.call("fit", "enum"), a.call("distance", "length", "mm"),
				a.call("inward", "bool"),
			], "Offset faces by a named fit (mm per side) or explicit millimetres")
	bus._register("print.bed_edge_chamfer", "Model", "print.bed_edge_chamfer", "part",
			Callable(self, "_bed_chamfer"), [
				a.call("distance", "length", "mm"),
			], "Chamfer edges of faces that touch the print bed")
	bus._register("hinge.build", "Model", "hinge.build", "part",
			Callable(self, "_hinge_build"), [
				a.call("stage", "enum"), a.call("leaf_length_mm", "length", "mm"),
				a.call("leaf_width_mm", "length", "mm"),
				a.call("leaf_thickness_mm", "length", "mm"),
				a.call("knuckle_count", "int"), a.call("cone_angle_deg", "angle", "deg"),
				a.call("leaf_fit", "enum"), a.call("cone_fit", "enum"),
				a.call("fillet_mm", "length", "mm"), a.call("bed_chamfer_mm", "length", "mm"),
			], "Build the print-in-place cone-knuckle hinge")
	bus._register("hinge.dims", "Model", "hinge.dims", "none",
			Callable(self, "_hinge_dims"), [], "Named print-in-place hinge dimensions")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _ids(raw: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if raw is PackedStringArray:
		return raw
	if raw is Array:
		for x in raw:
			out.append(str(x))
	elif str(raw) != "":
		out.append(str(raw))
	return out


func _offset(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.offset_faces_clearance", "no document", {"code": "face.missing"})
	var faces := _ids(args.get("faces", []))
	if str(args.get("face", "")) != "":
		faces.append(str(args.get("face")))
	var sel := str(args.get("selector", ""))
	if sel != "":
		var r: Dictionary = doc.eval_selector(sel)
		if bool(r.get("ok", false)):
			var extra: PackedStringArray = r.get("ids", PackedStringArray())
			for id in extra:
				faces.append(str(id))
	if faces.is_empty():
		var view = bus._view()
		if view != null and str(view.selected_face) != "":
			faces.append(str(view.selected_face))
	if faces.is_empty():
		return bus.refuse("feature.offset_faces_clearance", "no faces", {"code": "face.missing"})
	var fit := str(args.get("fit", ""))
	var dist := float(args.get("distance", args.get("distance_mm", -1.0)))
	var r: Dictionary = doc.offset_faces_clearance(faces, fit, dist)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.offset_faces_clearance", str(r.get("message", "offset failed")), {
			"code": str(r.get("code", "offset.failed")),
			"ids": r.get("ids", faces),
			"fit": r.get("fit", fit),
			"distance_mm": r.get("distance_mm", 0.0),
			"unit": r.get("unit", "mm per side"),
		})
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	return bus._ok(r)


func _bed_chamfer(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("print.bed_edge_chamfer", "no document", {"code": "bed_edge.none"})
	var dist := float(args.get("distance", -1.0))
	var r: Dictionary = doc.print_bed_edge_chamfer(dist)
	if not bool(r.get("ok", false)):
		return bus.refuse("print.bed_edge_chamfer", str(r.get("message", "no bed edges")), {
			"code": str(r.get("code", "bed_edge.none")),
			"ids": r.get("ids", PackedStringArray()),
			"distance_mm": r.get("distance_mm", 0.0),
		})
	var view = bus._view()
	if view != null:
		if view.has_method("graph_changed"):
			view.graph_changed()
		else:
			view.refresh()
	return bus._ok(r)


func _hinge_build(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("hinge.build", "no document", {"code": "hinge.failed"})
	var stage := str(args.get("stage", "print"))
	var r: Dictionary = doc.build_hinge(stage, args)
	if not bool(r.get("ok", false)):
		return bus.refuse("hinge.build", str(r.get("message", "hinge failed")), {
			"code": str(r.get("code", "hinge.failed")),
			"state": stage,
			"ids": r.get("ids", []),
		})
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	return bus._ok(r)


func _hinge_dims(_args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("hinge.dims", "no document")
	return bus._ok(doc.hinge_dims())
