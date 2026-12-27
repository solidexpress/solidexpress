class_name SxQuery
extends RefCounted
## Read-only product query API. FilmHarness, MCP, and tests read this instead
## of reaching through sketch_mode / ViewportInteraction internals.


static func state_snapshot(main: Node) -> Dictionary:
	return SxStateSnapshot.capture(main)


static func session_scratch(main: Node) -> Dictionary:
	if main != null and main.has_method("session_scratch"):
		return main.session_scratch()
	return {}


static func dimension_label_screen_rects(main: Node) -> Array:
	var sm = _sketch(main)
	if sm == null or not sm.has_method("dimension_label_screen_rects"):
		return []
	var rects: Variant = sm.dimension_label_screen_rects()
	return rects if rects is Array else []


static func constraint_glyph_screen_rects(main: Node) -> Array:
	var sm = _sketch(main)
	if sm == null or not sm.has_method("constraint_glyph_screen_rects"):
		return []
	var rects: Variant = sm.constraint_glyph_screen_rects()
	return rects if rects is Array else []


static func panels(main: Node) -> Dictionary:
	var snap := SxStateSnapshot.capture(main)
	var ui: Variant = snap.get("ui", {})
	return ui if ui is Dictionary else {}


static func describe(main: Node, compact: bool = false) -> Dictionary:
	var snap := SxStateSnapshot.capture(main)
	var view = main.get("view") if main != null else null
	var doc = view.doc if view != null else null
	var model := {}
	if doc != null:
		var raw := ""
		if compact and doc.has_method("describe_model_compact_json"):
			raw = str(doc.describe_model_compact_json())
		elif doc.has_method("describe_model_json"):
			raw = str(doc.describe_model_json())
		var parsed: Variant = JSON.parse_string(raw) if raw != "" else null
		if parsed is Dictionary:
			model = parsed
			if compact:
				model["compact"] = true
	if view != null and model.has("bodies") and model["bodies"] is Array:
		for b in model["bodies"]:
			if b is Dictionary:
				var hid := bool(view.hidden_bodies.has(str(b.get("id", ""))))
				b["hidden"] = hid
				if not compact:
					_stamp_visible(view, b)
	var sm = _sketch(main)
	var out := {
		"snapshot": snap,
		"model": model,
		"selection": snap.get("selection", {}),
		"camera": snap.get("camera", {}),
		"tool": snap.get("tool", {}),
		"mode": "sketch" if sm != null and bool(sm.active) else "model",
		"sketches": _sketches_rich(main, snap),
	}
	if sm != null and bool(sm.active):
		out["sketch"] = sketch_describe(main)
	out["assembly"] = assembly_describe(main)
	var rail = main.get("sim_rail") if main != null else null
	if rail != null:
		var last: Variant = rail.get("last_report")
		if last is Dictionary and not (last as Dictionary).is_empty():
			out["sim"] = last
	var bus = main.get("command_bus") if main != null else null
	if bus != null and bus.get("mcp") != null:
		var rec = bus.mcp.get("_macro")
		if rec != null:
			var st: Dictionary = rec._status({})
			out["feature_library"] = {
				"recording": bool(st.get("recording", false)),
				"count": int(st.get("count", 0)),
				"categories": st.get("categories", []),
			}
	return out


static func snapshot(main: Node) -> Dictionary:
	return describe(main)


static func sketch_describe(main: Node) -> Dictionary:
	var sm = _sketch(main)
	if sm == null or sm.sketch == null:
		return {"active": false, "entities": [], "constraints": [], "regions": []}
	var sk = sm.sketch
	var d := {}
	if sk.has_method("describe_json"):
		var parsed: Variant = JSON.parse_string(sk.describe_json())
		if parsed is Dictionary:
			d = parsed
	if d.is_empty():
		d = SxStateSnapshot.capture(main).get("sketch_live", {})
	d["active"] = true
	d["host_face"] = str(sm.get("host_face_id"))
	d["host_plane"] = {
		"origin": sm.plane_origin if sm.get("plane_origin") != null else Vector3.ZERO,
		"x": sm.plane_x if sm.get("plane_x") != null else Vector3.RIGHT,
		"y": sm.plane_y if sm.get("plane_y") != null else Vector3.UP,
	}
	d["offset"] = 0.0
	if sk.has_method("contour_outlines"):
		var regions: Array = []
		for row in sk.contour_outlines():
			if row is Dictionary:
				regions.append(row)
		if not regions.is_empty():
			d["regions"] = regions
	if sk.has_method("solve"):
		var solved: Dictionary = sk.solve() if not d.has("dof") else {}
		if not solved.is_empty():
			d["dof"] = int(solved.get("dofs", d.get("dof", -1)))
			d["conflicting"] = solved.get("conflicting", d.get("conflicting", []))
			d["redundant"] = solved.get("redundant", d.get("redundant", []))
	if sk.has_method("analyze") and not d.has("issues"):
		d["issues"] = sk.analyze()
	d["entity_count"] = sk.entity_ids().size() if sk.has_method("entity_ids") else int(d.get("entity_count", 0))
	return d


static func assembly_describe(main: Node) -> Dictionary:
	var view = main.get("view") if main != null else null
	var doc = view.doc if view != null else null
	if doc == null:
		return {"instances": [], "mates": []}
	var inst: Array = doc.instance_list() if doc.has_method("instance_list") else []
	var mates: Array = doc.mate_list() if doc.has_method("mate_list") else []
	var joints: Array = doc.joint_list() if doc.has_method("joint_list") else []
	var couplers: Array = doc.coupler_list() if doc.has_method("coupler_list") else []
	var clashes: Array = []
	if inst.size() >= 2 and doc.has_method("interference_volume"):
		for i in range(inst.size()):
			for j in range(i + 1, inst.size()):
				var ia: Dictionary = inst[i]
				var ib: Dictionary = inst[j]
				var vol := float(doc.interference_volume(str(ia.get("source_body", "")), str(ib.get("source_body", ""))))
				if vol > 1e-6:
					clashes.append({"a": ia.get("id", ""), "b": ib.get("id", ""), "volume": vol})
	var dof := maxi(0, inst.size() * 6 - mates.size() * 3)
	var report := {}
	if inst.size() >= 2 and doc.has_method("aki_interference"):
		report = doc.aki_interference(0.0, 0.5)
	return {
		"instances": inst,
		"mates": mates,
		"joints": joints,
		"couplers": couplers,
		"remaining_dof": dof,
		"clashes": clashes,
		"interference": report,
	}


static func verify(main: Node, spec: Dictionary) -> Dictionary:
	var view = main.get("view") if main != null else null
	var doc = view.doc if view != null else null
	if doc == null:
		return {"ok": false, "pass": false, "message": "no document", "diffs": []}
	if doc.has_method("verify_spec_json"):
		var parsed: Variant = JSON.parse_string(doc.verify_spec_json(JSON.stringify(spec)))
		if parsed is Dictionary:
			return parsed
	return {"ok": false, "pass": false, "message": "verify unbound", "diffs": []}


static func _stamp_visible(view, body: Dictionary) -> void:
	var cam = view.get_viewport().get_camera_3d() if view != null and view.get_viewport() != null else null
	if cam == null:
		return
	if body.has("faces") and body["faces"] is Array:
		for f in body["faces"]:
			if f is Dictionary:
				f["visible"] = true
	if body.has("edges") and body["edges"] is Array:
		for e in body["edges"]:
			if e is Dictionary:
				e["visible"] = true


static func _sketches_rich(main: Node, snap: Dictionary) -> Array:
	var rows: Array = snap.get("sketches", [])
	if rows is Array:
		return rows
	return []


static func _sketch(main: Node) -> Node:
	if main == null:
		return null
	return main.get("sketch_mode") as Node
