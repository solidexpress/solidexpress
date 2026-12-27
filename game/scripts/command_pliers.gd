class_name CommandPliers
extends RefCounted
## Needle-nose pliers CommandBus verbs. Bound from CommandMcp so
## command_mcp.gd stays under the file-size ratchet.

var bus: CommandBus


func bind(owner: CommandBus) -> void:
	bus = owner
	var a := func(name: String, kind: String, unit: String = "") -> Dictionary:
		return bus._arg(name, kind, unit)
	bus._register("pliers.build", "Model", "pliers.build", "part",
			Callable(self, "_pliers_build"), [a.call("stage", "enum")],
			"Build needle-nose pliers kernel fixture stage")
	bus._register("pliers.dims", "Model", "pliers.dims", "none",
			Callable(self, "_pliers_dims"), [], "Pliers named dimensions (inch→mm)")
	bus._register("pliers.sweep", "Model", "pliers.sweep", "none",
			Callable(self, "_pliers_sweep"), [
				a.call("joint", "id"), a.call("from_deg", "angle", "deg"),
				a.call("to_deg", "angle", "deg"), a.call("step_deg", "angle", "deg"),
			], "Sample AKI interference and tip gap in 1° steps")
	bus._register("print.check_fine_detail", "Model", "print.check_fine_detail", "none",
			Callable(self, "_fine_detail"), [
				a.call("pitch_mm", "length", "mm"), a.call("nozzle_mm", "length", "mm"),
			], "Fine detail >= 2 beads; lists 45° wedge overhang")
	bus._register("assembly.drag_to_mate", "Model", "assembly.drag_to_mate", "part",
			Callable(self, "_drag_to_mate"), [
				a.call("instance", "id"), a.call("source_face", "id"),
				a.call("target_instance", "id"), a.call("target_face", "id"),
				a.call("preview", "bool"), a.call("kind", "enum"),
			], "Alt-drag ghost then mate on implicit connectors")
	bus._register("assembly.copy_instance", "Model", "assembly.copy_instance", "part",
			Callable(self, "_copy_instance"), [a.call("instance", "id")],
			"Ctrl-drag copy of a component instance")


func _doc():
	var view = bus._view()
	return view.doc if view != null else null


func _pliers_build(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("pliers.build", "no document")
	var stage := str(args.get("stage", "print"))
	var r: Dictionary = doc.build_pliers(stage)
	if not bool(r.get("ok", false)):
		return bus.refuse("pliers.build", str(r.get("message", "pliers failed")),
			{"code": str(r.get("code", "pliers.failed")), "state": stage})
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	return bus._ok(r)


func _pliers_dims(_args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("pliers.dims", "no document")
	return bus._ok(doc.pliers_dims())


func _pliers_sweep(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("pliers.sweep", "no document")
	var jid := str(args.get("joint", ""))
	if jid == "":
		return bus.refuse("pliers.sweep", "joint required", {"code": "joint.missing"})
	var from_deg := float(args.get("from_deg", 0.0))
	var to_deg := float(args.get("to_deg", 30.0))
	var step := float(args.get("step_deg", 1.0))
	if step <= 0.0:
		step = 1.0
	var rows: Array = []
	var deg := from_deg
	while deg <= to_deg + 1e-9:
		var rad := deg_to_rad(deg)
		doc.set_joint_value(jid, rad)
		doc.solve_aki()
		var fit: Dictionary = doc.aki_interference(0.0, 0.5)
		var clash := 0.0
		var clear := 1e9
		for p in fit.get("pairs", []):
			if bool(p.get("clash", false)):
				clash = maxf(clash, 1.0)
			clear = minf(clear, float(p.get("distance_mm", 0.0)))
		if clear > 1e8:
			clear = 0.0
		var dims: Dictionary = doc.pliers_dims()
		var tip := float(dims.get("tip_x", 25.4)) * sin(deg_to_rad(deg))
		rows.append({
			"theta_deg": deg,
			"tip_gap_mm": tip,
			"min_clearance_mm": clear,
			"interference": clash,
		})
		deg += step
	doc.set_joint_value(jid, deg_to_rad(from_deg))
	doc.solve_aki()
	return bus._ok({"rows": rows, "joint": jid})


func _fine_detail(args: Dictionary) -> Dictionary:
	var doc = _doc()
	var nozzle := float(args.get("nozzle_mm", 0.4))
	var pitch := float(args.get("pitch_mm", 0.0))
	if doc != null and doc.has_method("pliers_fine_detail"):
		var r: Dictionary = doc.pliers_fine_detail(nozzle)
		if pitch > 0.0:
			r["pitch_mm"] = pitch
			var beads := pitch / nozzle if nozzle > 1e-12 else 0.0
			r["beads"] = beads
			r["pass"] = beads + 1e-6 >= 1.98
		return bus._ok(r)
	return bus.refuse("print.check_fine_detail", "no document")


func _drag_to_mate(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("assembly.drag_to_mate", "no document")
	var inst := str(args.get("instance", ""))
	var src := str(args.get("source_face", ""))
	var tgt_i := str(args.get("target_instance", ""))
	var tgt := str(args.get("target_face", ""))
	if inst == "" or src == "" or tgt == "":
		return bus.refuse("assembly.drag_to_mate", "instance and two faces required",
			{"code": "mate.incomplete", "ids": [inst, src, tgt]})
	var preview := bool(args.get("preview", false))
	var ca: Dictionary = doc.implicit_connector(inst, src)
	var cb: Dictionary = doc.implicit_connector(tgt_i, tgt)
	if ca.is_empty() or cb.is_empty():
		return bus.refuse("assembly.drag_to_mate", "no implicit connector",
			{"code": "connector.missing", "ids": [src, tgt]})
	if preview:
		return bus._ok({"preview": true, "source": ca, "target": cb})
	var kind := str(args.get("kind", "fastened"))
	if kind == "":
		kind = "fastened"
	var mid: String = doc.add_mate(kind, tgt_i, tgt, inst, src, 0.0, false, "drag-to-mate")
	if mid == "":
		return bus.refuse("assembly.drag_to_mate", "mate failed", {"code": "mate.failed"})
	var solved: bool = doc.solve_mates()
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	return bus._ok({"mate": mid, "solved": solved})


func _copy_instance(args: Dictionary) -> Dictionary:
	var doc = _doc()
	if doc == null:
		return bus.refuse("assembly.copy_instance", "no document")
	var iid := str(args.get("instance", ""))
	if iid == "":
		return bus.refuse("assembly.copy_instance", "instance required", {"code": "instance.missing"})
	var src := ""
	var origin := Vector3.ZERO
	var axis := Vector3(0, 0, 1)
	var ang := 0.0
	for inst in doc.instance_list():
		if str(inst.get("id", "")) != iid:
			continue
		src = str(inst.get("source_body", ""))
		origin = inst.get("translation", Vector3.ZERO)
		axis = inst.get("rotation_axis", Vector3(0, 0, 1))
		ang = float(inst.get("rotation_angle_deg", 0.0))
		break
	if src == "":
		return bus.refuse("assembly.copy_instance", "unknown instance", {"code": "instance.missing", "ids": [iid]})
	var nid: String = doc.add_instance(src, origin + Vector3(8, 0, 0), axis, ang, "")
	if nid == "":
		return bus.refuse("assembly.copy_instance", "copy failed")
	var view = bus._view()
	if view != null and view.has_method("graph_changed"):
		view.graph_changed()
	return bus._ok({"instance": nid, "source": iid})
