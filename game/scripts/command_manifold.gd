class_name CommandManifold
extends RefCounted
## Threaded pneumatic manifold, channel check, insert/nut pockets, catalog fittings.

var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("manifold.build", "Model", "manifold.build", "part",
			Callable(self, "_build"), [
				a.call("length_mm", "length", "mm"), a.call("width_mm", "length", "mm"),
				a.call("height_mm", "length", "mm"), a.call("gallery_dia_mm", "length", "mm"),
				a.call("inlet_thread", "text"), a.call("outlet_thread", "text"),
				a.call("inlet_major_mm", "length", "mm"), a.call("inlet_pitch_mm", "length", "mm"),
				a.call("outlet_major_mm", "length", "mm"), a.call("outlet_pitch_mm", "length", "mm"),
				a.call("outlet_count", "int"), a.call("nozzle_mm", "length", "mm"),
				a.call("clearance_fit", "enum"), a.call("cut_threads", "bool"),
				a.call("cut_pockets", "bool"), a.call("insert_size", "text"),
				a.call("nut_size", "text"),
			], "Parametric threaded pneumatic manifold")
	bus._register("manifold.check_channels", "Model", "manifold.check_channels", "none",
			Callable(self, "_check"), [
				a.call("body", "id"), a.call("ports", "list"), a.call("nozzle_mm", "length", "mm"),
			], "Port connectivity and wall-to-channel thickness")
	bus._register("manifold.dims", "Model", "manifold.dims", "none",
			Callable(self, "_dims"), [], "Named manifold dimensions")
	bus._register("feature.heat_set_insert", "Model", "feature.heat_set_insert", "part",
			Callable(self, "_heat_set"), [
				a.call("target", "id"), a.call("size", "enum"), a.call("origin", "point"),
				a.call("z_dir", "vector"), a.call("x_dir", "vector"),
				a.call("clearance_fit", "enum"),
			], "Brass heat-set insert pocket")
	bus._register("feature.captive_nut", "Model", "feature.captive_nut", "part",
			Callable(self, "_captive"), [
				a.call("target", "id"), a.call("size", "enum"), a.call("origin", "point"),
				a.call("z_dir", "vector"), a.call("x_dir", "vector"),
				a.call("slot_dir", "vector"), a.call("clearance_fit", "enum"),
			], "Captive hex nut trap")
	bus._register("catalog.insert_and_mate", "Model", "catalog.insert_and_mate", "part",
			Callable(self, "_insert_mate"), [
				a.call("fitting", "text"), a.call("id", "text"), a.call("port", "text"),
				a.call("origin", "point"), a.call("axis", "vector"), a.call("target", "id"),
			], "Insert a catalog fitting on a named mate ref")
	bus._register("catalog.fitting", "Model", "catalog.fitting", "none",
			Callable(self, "_fitting"), [a.call("id", "text")], "Catalog fitting with mate_refs")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _refresh() -> void:
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	elif view != null:
		view.refresh()


func _build(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("manifold.build", "no document", {"code": "manifold.failed"})
	var r: Dictionary = doc.build_manifold(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("manifold.build", str(r.get("message", "manifold failed")), {
			"code": str(r.get("code", "manifold.failed")),
			"ids": r.get("ids", []),
		})
	_refresh()
	return bus._ok(r)


func _check(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("manifold.check_channels", "no document", {"code": "manifold.failed"})
	var r: Dictionary = doc.check_manifold_channels(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("manifold.check_channels", str(r.get("message", "channel check failed")), {
			"code": str(r.get("code", "manifold.failed")),
			"ids": r.get("ids", []),
			"disconnected": r.get("disconnected", []),
			"min_wall_mm": r.get("min_wall_mm", 0.0),
			"wall_limit_mm": r.get("wall_limit_mm", 0.8),
		})
	return bus._ok(r)


func _dims(_args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("manifold.dims", "no document", {"code": "manifold.failed"})
	return bus._ok(doc.manifold_dims())


func _heat_set(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.heat_set_insert", "no document", {"code": "heat_set.failed"})
	var r: Dictionary = doc.insert_heat_set_insert(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.heat_set_insert", str(r.get("message", "heat-set failed")), r)
	_refresh()
	return bus._ok(r)


func _captive(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.captive_nut", "no document", {"code": "captive_nut.failed"})
	var r: Dictionary = doc.insert_captive_nut(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.captive_nut", str(r.get("message", "captive nut failed")), r)
	_refresh()
	return bus._ok(r)


func _insert_mate(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("catalog.insert_and_mate", "no document", {"code": "mate.incomplete"})
	var r: Dictionary = doc.catalog_insert_and_mate(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("catalog.insert_and_mate", str(r.get("message", "insert failed")), r)
	_refresh()
	return bus._ok(r)


func _fitting(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("catalog.fitting", "no document", {"code": "catalog.unknown"})
	var r: Dictionary = doc.catalog_fitting(str(args.get("id", args.get("fitting", ""))))
	if not bool(r.get("ok", false)):
		return bus.refuse("catalog.fitting", "unknown fitting", r)
	return bus._ok(r)
