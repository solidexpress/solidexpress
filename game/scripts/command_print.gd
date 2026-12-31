class_name CommandPrint
extends RefCounted
## Print workspace: auto-split, colour bands, printable checklist, dovetail.


var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("print.auto_split_for_bed", "Model", "print.auto_split_for_bed", "part",
			Callable(self, "_auto_split"), [
				a.call("body", "id"), a.call("bodies", "ids"), a.call("target", "id"),
				a.call("margin_mm", "length", "mm"), a.call("connector", "enum"),
				a.call("kind", "enum"), a.call("width", "length", "mm"),
				a.call("depth", "length", "mm"), a.call("waist", "length", "mm"),
				a.call("taper", "length", "mm"), a.call("height", "length", "mm"),
				a.call("clearance_fit", "enum"),
			], "Split bodies that exceed the print bed and place mating connectors")
	bus._register("print.split_colour_bands", "Model", "print.split_colour_bands", "part",
			Callable(self, "_colour"), [
				a.call("body", "id"), a.call("bands", "int"),
				a.call("include_flush_inlays", "bool"),
			], "Split solids into height-band colour bodies")
	bus._register("print.assign_colour_regions", "Model", "print.assign_colour_regions", "part",
			Callable(self, "_colour"), [
				a.call("body", "id"), a.call("bands", "int"),
			], "Alias of print.split_colour_bands")
	bus._register("print.make_printable_checklist", "Model", "print.make_printable_checklist", "none",
			Callable(self, "_checklist"), [],
			"Six-step Make it printable audit")
	bus._register("print.place_sign", "Model", "print.place_sign", "part",
			Callable(self, "_place_sign"), [
				a.call("length", "length", "mm"), a.call("width", "length", "mm"),
				a.call("height", "length", "mm"),
			], "Place a sign plate sized from PrintSetup.bed (default 1.5 × bed_x)")
	bus._register("feature.dovetail_connector", "Model", "feature.dovetail_connector", "part",
			Callable(self, "_dovetail"), [
				a.call("target", "id"), a.call("mate", "id"),
				a.call("width", "length", "mm"), a.call("depth", "length", "mm"),
				a.call("waist", "length", "mm"), a.call("taper", "length", "mm"),
				a.call("height", "length", "mm"), a.call("clearance_fit", "enum"),
				a.call("origin", "point"), a.call("normal", "vector"),
			], "Mating male/female dovetail")
	bus._register("feature.peg_connector", "Model", "feature.peg_connector", "part",
			Callable(self, "_peg"), [
				a.call("target", "id"), a.call("mate", "id"),
				a.call("waist", "length", "mm"), a.call("depth", "length", "mm"),
				a.call("height", "length", "mm"), a.call("clearance_fit", "enum"),
			], "Mating peg and hole")
	bus._register("feature.dowel_connector", "Model", "feature.dowel_connector", "part",
			Callable(self, "_dowel"), [
				a.call("target", "id"), a.call("mate", "id"),
				a.call("waist", "length", "mm"), a.call("depth", "length", "mm"),
				a.call("clearance_fit", "enum"),
			], "Mating dowel pin and hole")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _refresh() -> void:
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	elif view != null:
		view.refresh()


func _auto_split(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("print.auto_split_for_bed", "no document", {"code": "print.split_failed"})
	var r: Dictionary = doc.auto_split_for_bed(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("print.auto_split_for_bed", str(r.get("message", "split failed")), r)
	_refresh()
	return bus._ok(r)


func _colour(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("print.split_colour_bands", "no document", {"code": "print.colour_none"})
	var r: Dictionary = doc.split_colour_bands(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("print.split_colour_bands", str(r.get("message", "colour split failed")), r)
	_refresh()
	return bus._ok(r)


func _checklist(_args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("print.make_printable_checklist", "no document")
	var r: Dictionary = doc.make_printable_checklist()
	r["ok"] = true
	return bus._ok(r)


func _place_sign(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("print.place_sign", "no document")
	var setup: Dictionary = doc.print_setup() if doc.has_method("print_setup") else {}
	var bed_x := float(setup.get("bed_x", 256.0))
	if bed_x < 1.0:
		bed_x = 256.0
	var length := float(args.get("length", bed_x * 1.5))
	var width := float(args.get("width", 90.0))
	var height := float(args.get("height", 12.0))
	var body: String = doc.add_box(length, width, height, Vector3.ZERO)
	if body == "":
		return bus.refuse("print.place_sign", "could not place sign", {"code": "print.sign_failed"})
	doc.rename_body(body, "sign")
	_refresh()
	return bus._ok({"body": body, "length": length, "width": width, "height": height,
		"bed_x": bed_x})


func _dovetail(args: Dictionary) -> Dictionary:
	return _connector("feature.dovetail_connector", args, "dovetail")


func _peg(args: Dictionary) -> Dictionary:
	var a: Dictionary = args.duplicate()
	a["kind"] = "peg"
	return _connector("feature.peg_connector", a, "peg")


func _dowel(args: Dictionary) -> Dictionary:
	var a: Dictionary = args.duplicate()
	a["kind"] = "dowel"
	return _connector("feature.dowel_connector", a, "dowel")


func _connector(cmd: String, args: Dictionary, kind: String) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse(cmd, "no document", {"code": "dovetail.failed"})
	var spec: Dictionary = args.duplicate()
	if str(spec.get("kind", "")) == "":
		spec["kind"] = kind
	var r: Dictionary = doc.insert_dovetail_connector(spec)
	if not bool(r.get("ok", false)):
		return bus.refuse(cmd, str(r.get("message", "connector failed")), r)
	_refresh()
	return bus._ok(r)
