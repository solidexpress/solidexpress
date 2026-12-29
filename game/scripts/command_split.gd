class_name CommandSplit
extends RefCounted
## Split body (live cutters) and in-context multi-part links / lips.


var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("feature.split_body", "Model", "feature.split_body", "part",
			Callable(self, "_split"), [
				a.call("target", "id"), a.call("cutter", "enum"),
				a.call("plane_point", "point"), a.call("plane_normal", "point"),
				a.call("datum_id", "id"), a.call("cutter_face", "text"),
				a.call("cutter_body", "id"), a.call("cutter_feature", "id"),
				a.call("keep", "enum"), a.call("keep_cutter", "bool"),
			], "Split a solid by a plane, face, or live cutter body")
	bus._register("feature.update_split_cutter", "Model", "feature.update_split_cutter", "part",
			Callable(self, "_update_cutter"), [
				a.call("feature", "id"), a.call("plane_point", "point"),
				a.call("plane_normal", "point"), a.call("keep", "enum"),
				a.call("cutter_face", "text"), a.call("keep_cutter", "bool"),
			], "Edit a live split cutter and regenerate")
	bus._register("in_context.link", "Model", "in_context.link", "part",
			Callable(self, "_link"), [
				a.call("source", "id"), a.call("consumer", "id"),
				a.call("source_ref", "text"), a.call("mode", "enum"),
				a.call("fit", "enum"), a.call("offset_mm", "length", "mm"),
			], "Create a live or snapshot in-context reference")
	bus._register("in_context.lip", "Model", "in_context.lip", "part",
			Callable(self, "_lip"), [
				a.call("source", "id"), a.call("source_ref", "text"),
				a.call("mode", "enum"), a.call("fit", "enum"),
				a.call("offset_mm", "length", "mm"), a.call("inward", "bool"),
				a.call("lip_height", "length", "mm"), a.call("lip_thickness", "length", "mm"),
			], "Mating lip offset from a source wall by a named fit")
	bus._register("in_context.status", "Model", "in_context.status", "none",
			Callable(self, "_status"), [a.call("id", "id")],
			"Inspect in-context link staleness, fit, and resolved refs")
	bus._register("in_context.update", "Model", "in_context.update", "part",
			Callable(self, "_update"), [a.call("id", "id")],
			"Update a snapshot in-context link and regenerate live consumers")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _split(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.split_body", "no document", {"code": "split.target_not_found"})
	var r: Dictionary = doc.split_body(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.split_body", str(r.get("message", "split failed")), r)
	return bus._ok(r)


func _update_cutter(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.update_split_cutter", "no document", {"code": "split.cutter_not_found"})
	var fid := str(args.get("feature", ""))
	if fid == "":
		return bus.refuse("feature.update_split_cutter", "feature required", {"code": "split.cutter_not_found"})
	var r: Dictionary = doc.update_split_cutter(fid, args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.update_split_cutter", str(r.get("message", "update failed")), r)
	return bus._ok(r)


func _link(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("in_context.link", "no document", {"code": "in_context.source"})
	var r: Dictionary = doc.in_context_link(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("in_context.link", str(r.get("message", "link failed")), r)
	return bus._ok(r)


func _lip(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("in_context.lip", "no document", {"code": "in_context.source"})
	var r: Dictionary = doc.in_context_lip(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("in_context.lip", str(r.get("message", "lip failed")), r)
	return bus._ok(r)


func _status(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("in_context.status", "no document", {"code": "in_context.missing"})
	var r: Dictionary = doc.in_context_status_query(str(args.get("id", "")))
	if not bool(r.get("ok", false)):
		return bus.refuse("in_context.status", str(r.get("message", "missing")), r)
	return bus._ok(r)


func _update(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("in_context.update", "no document", {"code": "in_context.missing"})
	var r: Dictionary = doc.in_context_update(str(args.get("id", "")))
	if not bool(r.get("ok", false)):
		return bus.refuse("in_context.update", str(r.get("message", "update failed")), r)
	return bus._ok(r)
