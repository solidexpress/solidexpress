class_name CommandSim
extends RefCounted
## Simulator Stage A CommandBus verbs (MCP parity).

var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	bus._register("sim.stability", "Model", "sim.stability", "none",
			Callable(self, "_stability"), [
				bus._arg("bodies", "ids"),
				bus._arg("frame", "enum"),
				bus._arg("gravity", "list"),
				bus._arg("contact_tol_mm", "length", "mm"),
				bus._arg("material", "text"),
			], "COM, support polygon, tip-over")
	bus._register("sim.motion", "Model", "sim.motion", "none",
			Callable(self, "_motion"), [
				bus._arg("joint", "id"),
				bus._arg("from", "number"),
				bus._arg("to", "number"),
				bus._arg("steps", "number"),
			], "Drive one joint over AKI; flag first clash")
	bus._register("sim.motion.run", "Model", "sim.motion.run", "none",
			Callable(self, "_motion"), [
				bus._arg("joint", "id"),
				bus._arg("from", "number"),
				bus._arg("to", "number"),
				bus._arg("steps", "number"),
			])
	bus._register("sim.drop", "Model", "sim.drop", "none",
			Callable(self, "_drop"), [
				bus._arg("bodies", "ids"),
				bus._arg("frame", "enum"),
				bus._arg("height_mm", "length", "mm"),
			], "Jolt drop/settle payload")
	bus._register("sim.quick.cantilever", "Model", "sim.quick.cantilever", "none",
			Callable(self, "_cantilever"), [
				bus._arg("force_n", "number"),
				bus._arg("length_mm", "length", "mm"),
				bus._arg("e_mpa", "number"),
				bus._arg("width_mm", "length", "mm"),
				bus._arg("thickness_mm", "length", "mm"),
				bus._arg("body", "id"),
			], "Cantilever snap strain / tip deflection")
	bus._register("sim.quick.hoop", "Model", "sim.quick.hoop", "none",
			Callable(self, "_hoop"), [
				bus._arg("pressure_mpa", "number"),
				bus._arg("radius_mm", "length", "mm"),
				bus._arg("thickness_mm", "length", "mm"),
				bus._arg("material", "text"),
				bus._arg("yield_mpa", "number"),
			], "Thin-wall hoop stress p r / t")
	bus._register("sim.quick.beam", "Model", "sim.quick.beam", "none",
			Callable(self, "_beam"), [
				bus._arg("force_n", "number"),
				bus._arg("length_mm", "length", "mm"),
				bus._arg("e_mpa", "number"),
				bus._arg("i_mm4", "number"),
			], "Euler-Bernoulli beam deflection")


func _doc():
	var view = bus._view()
	if view == null:
		return null
	return view.doc


func _body_ids(args: Dictionary) -> PackedStringArray:
	var raw: Variant = args.get("bodies", PackedStringArray())
	var out := PackedStringArray()
	if raw is PackedStringArray:
		out = raw
	elif raw is Array:
		for x in raw:
			out.append(str(x))
	if out.is_empty() and _doc() != null:
		out = _doc().body_ids()
	return out


func _gravity(args: Dictionary) -> PackedFloat64Array:
	var g := PackedFloat64Array([0.0, 0.0, -1.0])
	var raw: Variant = args.get("gravity", args.get("gravity_dir", null))
	if raw is PackedFloat64Array and (raw as PackedFloat64Array).size() >= 3:
		return raw
	if raw is Array and (raw as Array).size() >= 3:
		return PackedFloat64Array([float(raw[0]), float(raw[1]), float(raw[2])])
	if raw is Vector3:
		return PackedFloat64Array([raw.x, raw.y, raw.z])
	return g


func _stability(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("sim.stability", "no document", {"code": "sim.no_document"})
	var bodies := _body_ids(args)
	if bodies.is_empty():
		return bus.refuse("sim.stability", "no bodies", {"code": "sim.no_bodies"})
	var r: Dictionary = doc.sim_stability(
			bodies, str(args.get("frame", "as_placed")), _gravity(args),
			float(args.get("contact_tol_mm", 0.05)), str(args.get("material", "")))
	if r.is_empty():
		return bus.refuse("sim.stability", "stability failed", {"code": "sim.stability.failed"})
	return bus._ok(r)


func _motion(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("sim.motion", "no document", {"code": "sim.no_document"})
	var jid := str(args.get("joint", ""))
	if jid == "":
		return bus.refuse("sim.motion", "joint required", {"code": "joint.missing"})
	var r: Dictionary = doc.sim_motion(jid, float(args.get("from", 0.0)), float(args.get("to", 0.0)),
			int(args.get("steps", 24)))
	return bus._ok(r)


func _drop(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("sim.drop", "no document", {"code": "sim.no_document"})
	var r: Dictionary = doc.sim_drop(
			_body_ids(args), str(args.get("frame", "print")), float(args.get("height_mm", 50.0)))
	if bus.main != null and bus.main.get("sim_physics") != null:
		bus.main.sim_physics.prepare(r)
	return bus._ok(r)


func _cantilever(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("sim.quick.cantilever", "no document", {"code": "sim.no_document"})
	var body := str(args.get("body", ""))
	if body != "" and not args.has("length_mm"):
		var bb: Dictionary = doc.measure_bbox(body)
		if bb.is_empty():
			return bus.refuse("sim.quick.cantilever", "no bbox", {"code": "sim.no_bbox", "ids": [body]})
		var size: Vector3 = bb["max"] - bb["min"]
		args["length_mm"] = maxf(size.x, maxf(size.y, size.z))
		args["width_mm"] = size.x
		args["thickness_mm"] = size.y
		var mat: String = doc.body_material(body)
		for m in doc.material_list():
			if str(m.get("name", "")) == mat and float(m.get("young_mpa", m.get("youngs_modulus_mpa", 0.0))) > 0.0:
				args["e_mpa"] = float(m.get("young_mpa", m.get("youngs_modulus_mpa", 0.0)))
	var r: Dictionary = doc.sim_quick_cantilever(
			float(args.get("force_n", 100.0)), float(args.get("length_mm", 100.0)),
			float(args.get("e_mpa", 200000.0)), float(args.get("width_mm", 10.0)),
			float(args.get("thickness_mm", 5.0)))
	return bus._ok(r)


func _hoop(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("sim.quick.hoop", "no document", {"code": "sim.no_document"})
	var yield_mpa := float(args.get("yield_mpa", 0.0))
	var mat := str(args.get("material", "PETG"))
	if yield_mpa <= 0.0 and doc != null:
		for m in doc.material_list():
			if str(m.get("name", "")).to_lower() == mat.to_lower() or str(m.get("id", "")).to_lower() == mat.to_lower():
				yield_mpa = float(m.get("yield_strength_mpa", 0.0))
				if yield_mpa <= 0.0:
					yield_mpa = float(m.get("sigma_t_xy_mpa", m.get("sigma_t", 0.0)))
				break
		if yield_mpa <= 0.0:
			yield_mpa = 50.0 if mat.to_lower() in ["petg", "pla"] else 0.0
	var r: Dictionary = doc.sim_quick_hoop(
			float(args.get("pressure_mpa", 1.0)), float(args.get("radius_mm", 10.0)),
			float(args.get("thickness_mm", 1.0)))
	var stress := float(r.get("value", 0.0))
	if yield_mpa > 0.0 and stress > 0.0:
		r["yield_mpa"] = yield_mpa
		r["safety_factor"] = yield_mpa / stress
		r["material"] = mat
	return bus._ok(r)


func _beam(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("sim.quick.beam", "no document", {"code": "sim.no_document"})
	var r: Dictionary = doc.sim_quick_beam(
			float(args.get("force_n", 100.0)), float(args.get("length_mm", 100.0)),
			float(args.get("e_mpa", 200000.0)), float(args.get("i_mm4", 833.333)))
	return bus._ok(r)
