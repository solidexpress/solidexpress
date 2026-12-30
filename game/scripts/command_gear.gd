class_name CommandGear
extends RefCounted
## Involute spur/herringbone gears and print-in-place planetary gearbox.

var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("feature.gear", "Model", "feature.gear", "part",
			Callable(self, "_gear"), [
				a.call("teeth", "int"), a.call("module_mm", "length", "mm"),
				a.call("pressure_angle_deg", "angle", "deg"),
				a.call("height_mm", "length", "mm"),
				a.call("bore_diameter_mm", "length", "mm"),
				a.call("helix_angle_deg", "angle", "deg"),
				a.call("helix_hand", "int"),
				a.call("backlash_mm", "length", "mm"),
				a.call("clearance_fit", "enum"),
				a.call("internal", "bool"),
				a.call("outer_radius_mm", "length", "mm"),
				a.call("kind", "enum"), a.call("name", "text"),
			], "Involute spur or herringbone gear (external or internal ring)")
	bus._register("gearbox.planetary", "Model", "gearbox.planetary", "part",
			Callable(self, "_planetary"), [
				a.call("z_sun", "int"), a.call("z_planet", "int"), a.call("z_ring", "int"),
				a.call("num_planets", "int"), a.call("module_mm", "length", "mm"),
				a.call("pressure_angle_deg", "angle", "deg"),
				a.call("helix_angle_deg", "angle", "deg"),
				a.call("height_mm", "length", "mm"),
				a.call("backlash_mm", "length", "mm"),
				a.call("clearance_fit", "enum"),
				a.call("carrier", "bool"),
			], "Print-in-place planetary gearbox (sun, planets, ring, optional carrier)")
	bus._register("gearbox.dims", "Model", "gearbox.dims", "none",
			Callable(self, "_dims"), [], "Named planetary gearbox dimensions")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _refresh() -> void:
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	elif view != null:
		view.refresh()


func _gear(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("feature.gear", "no document", {"code": "gear.invalid_params"})
	var r: Dictionary = doc.add_gear(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature.gear", str(r.get("message", "gear failed")), {
			"code": str(r.get("code", "gear.invalid_params")),
			"ids": r.get("ids", []),
		})
	_refresh()
	return bus._ok(r)


func _planetary(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("gearbox.planetary", "no document", {"code": "gear.invalid_params"})
	var r: Dictionary = doc.build_planetary(args)
	if not bool(r.get("ok", false)):
		return bus.refuse("gearbox.planetary", str(r.get("message", "gearbox failed")), {
			"code": str(r.get("code", "gear.invalid_params")),
			"ids": r.get("ids", []),
		})
	_refresh()
	return bus._ok(r)


func _dims(_args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("gearbox.dims", "no document", {"code": "gear.invalid_params"})
	return bus._ok(doc.gearbox_dims())
