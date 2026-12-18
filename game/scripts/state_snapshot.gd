class_name SxStateSnapshot
extends RefCounted
## Dump of app + model state. Used by the automation bridge
## (`state_snapshot`), walks (`tools/state_snapshot`), and isolation
## tests. Ids stay for in-session diffs; Python canonicalizes them for
## golden / boundary comparison. Camera is included so a Top-ortho leak
## (walk 1 N17) is visible; canonicalize drops it.


static func capture(main: Node) -> Dictionary:
	if main == null:
		return {}
	var sm = main.get("sketch_mode")
	var view = main.get("view")
	var ix = main.get("interaction")
	var out := {
		"kind": _kind(view),
		"units": str(view.get("units")) if view != null else "",
		"status": _status(main),
		"dof": _dof(main),
		"tool": _tool(sm),
		"finish": _finish(main),
		"sketch_live": _live_sketch(sm),
		"sketches": _all_sketches(view, sm),
		"dims": _dims(sm),
		"features": _features(view),
		"bodies": _bodies(view),
		"selection": _selection(view, sm),
		"scratch": _scratch(main),
		"undo": _undo(sm, view),
		"infer": _infer(sm),
		"hover": _hover(sm),
		"instances": _instances(view),
		"mates": _mates(view),
		"hidden_bodies": _hidden(view),
		"edit_component": _edit_component(main),
		"ui": _ui_flags(main, ix, sm),
		"input": _input_scratch(),
		"camera": _camera(main),
		"panels": _panels(main),
	}
	return out


static func _kind(view) -> String:
	if view == null or view.doc == null or not view.doc.has_method("kind"):
		return "part"
	return str(view.doc.kind())


static func _camera(main: Node) -> Dictionary:
	var cam = main.get("camera")
	if cam == null:
		return {}
	var pos: Vector3 = cam.global_position
	var target: Vector3 = cam.pivot
	var ms = main.get("model_space")
	if ms != null and cam.is_inside_tree():
		var inv: Transform3D = ms.global_transform.affine_inverse()
		pos = inv * pos
		target = inv * target
	var proj := "perspective"
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		proj = "orthogonal"
	return {
		"projection": proj,
		"yaw": snappedf(float(cam.yaw), 0.0001),
		"pitch": snappedf(float(cam.pitch), 0.0001),
		"size": snappedf(float(cam.size), 0.0001),
		"target": _v3(target),
		"distance": snappedf(float(cam.distance), 0.0001),
		"position": _v3(pos),
		"ortho": cam.projection == Camera3D.PROJECTION_ORTHOGONAL,
	}


static func _status(main: Node) -> String:
	var label = main.get("status_label")
	return str(label.text) if label != null else ""


static func _dof(main: Node) -> String:
	var label = main.get("dof_label")
	return str(label.text) if label != null else ""


static func _tool(sm) -> Dictionary:
	if sm == null:
		return {}
	return {
		"id": int(sm.tool),
		"name": str(sm.tool_variant),
		"variant": str(sm.tool_variant),
		"jaw": bool(sm.get("_jaw_armed")),
		"active": bool(sm.active),
		"editing_fid": str(sm.editing_fid),
	}


static func _finish(main: Node) -> Dictionary:
	var chrome = main.get("sketch_chrome")
	var contours: Array = []
	if chrome != null:
		for v in chrome.get("_selected_contours"):
			contours.append(int(v))
	var sweep = main.get("sweep_boss")
	return {
		"contours": contours,
		"sweep_armed": sweep != null and sweep.has_method("armed") and sweep.armed(),
		"extrude_distance": float(main.extrude_distance.value) if main.get("extrude_distance") != null else 0.0,
	}


static func _live_sketch(sm) -> Dictionary:
	if sm == null or not bool(sm.active) or sm.sketch == null:
		return {"active": false}
	var out := _dump_sketch(sm.sketch)
	out["active"] = true
	out["editing_fid"] = str(sm.editing_fid)
	out["tool_points"] = _vec2_list(sm.get("_tool_points"))
	out["intersection_n"] = (sm.intersection_points as Array).size() if sm.get("intersection_points") != null else 0
	out["snap"] = _v2(sm.get("_snap_marker"))
	return out


static func _all_sketches(view, sm) -> Array:
	var out: Array = []
	if view == null or view.doc == null or not view.doc.has_method("graph_features"):
		return out
	var live_fid := str(sm.editing_fid) if sm != null else ""
	for f in view.doc.graph_features():
		if not (f is Dictionary):
			continue
		if str(f.get("type", "")) != "sketch":
			continue
		var fid := str(f.get("id", ""))
		var rec := {
			"fid": fid,
			"name": str(f.get("name", "")),
			"live": fid != "" and fid == live_fid,
		}
		if fid != "" and fid == live_fid and sm != null and sm.sketch != null:
			rec.merge(_dump_sketch(sm.sketch))
		elif view.doc.has_method("graph_get_sketch"):
			var sk: SxSketch = view.doc.graph_get_sketch(fid)
			if sk != null:
				rec.merge(_dump_sketch(sk))
		out.append(rec)
	return out


static func _dump_sketch(sk) -> Dictionary:
	var entities: Array = []
	var constraints: Array = []
	if sk == null:
		return {"entities": entities, "constraints": constraints, "entity_count": 0}
	for raw in sk.entity_ids():
		var id := str(raw)
		var info: Dictionary = sk.entity_info(id)
		var rec := {
			"id": id,
			"type": str(info.get("type", "")),
			"construction": bool(info.get("construction", false)) or (sk.has_method("is_construction") and sk.is_construction(id)),
		}
		for key in ["start", "end", "center", "position"]:
			if info.has(key) and info[key] is Vector2:
				rec[key] = _v2(info[key])
		for key in ["radius", "rx", "ry", "start_angle", "end_angle"]:
			if info.has(key):
				rec[key] = _f(info[key])
		entities.append(rec)
	if sk.has_method("constraint_ids"):
		for cid in sk.constraint_ids():
			var cinfo: Dictionary = sk.constraint_info(str(cid))
			var refs: Array = []
			for r in cinfo.get("refs", []):
				if r is Dictionary:
					refs.append({
						"entity": str(r.get("entity", "")),
						"role": str(r.get("role", "")),
					})
			constraints.append({
				"id": str(cid),
				"type": str(cinfo.get("type", "")),
				"value": _f(cinfo.get("value", 0.0)),
				"driving": bool(cinfo.get("driving", true)),
				"weak": bool(cinfo.get("weak", false)),
				"expr": str(cinfo.get("expr", "")),
				"refs": refs,
			})
	return {
		"entities": entities,
		"constraints": constraints,
		"entity_count": entities.size(),
		"constraint_count": constraints.size(),
	}


static func _dims(sm) -> Array:
	var out: Array = []
	if sm == null:
		return out
	var i := 0
	for dim in sm.dimensions:
		if not (dim is Dictionary):
			i += 1
			continue
		var d: Dictionary = dim
		out.append({
			"i": i,
			"type": str(d.get("type", "")),
			"value": _f(d.get("value", 0.0)),
			"ids": _str_list(d.get("ids", [])),
			"constraint": str(d.get("constraint", d.get("cid", ""))),
			"driving": bool(d.get("driving", true)),
			"expr": str(d.get("expr", "")),
			"text": str(d.get("text", "")),
		})
		i += 1
	return out


static func _features(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null or not view.doc.has_method("graph_features"):
		return out
	for f in view.doc.graph_features():
		if not (f is Dictionary):
			continue
		out.append({
			"id": str(f.get("id", "")),
			"name": str(f.get("name", "")),
			"type": str(f.get("type", "")),
			"suppressed": bool(f.get("suppressed", false)),
			"failed": bool(f.get("failed", false)),
			"output_body": str(f.get("output_body", "")),
		})
	return out


static func _bodies(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null:
		return out
	for bid in view.doc.body_ids():
		var bb: Dictionary = view.doc.measure_bbox(bid)
		var rec := {
			"id": str(bid),
			"name": str(view.doc.body_name(bid)),
			"volume": _f(view.doc.body_volume(bid)),
		}
		if bb.has("min") and bb.has("max"):
			rec["min"] = _v3(bb["min"])
			rec["max"] = _v3(bb["max"])
		out.append(rec)
	return out


static func _selection(view, sm) -> Dictionary:
	var out := {
		"bodies": [],
		"faces": [],
		"edges": [],
		"sketch": [],
		"constraint": "",
		"body": "",
		"face": "",
	}
	if view != null:
		out["body"] = str(view.selected_body)
		out["face"] = str(view.selected_face)
		out["faces"] = _str_list(view.selected_faces)
		out["edges"] = _str_list(view.selected_edges)
		if view.get("selected_bodies") != null:
			out["bodies"] = _str_list(view.selected_bodies)
	if sm != null:
		out["sketch"] = _str_list(sm.selected)
		out["constraint"] = str(sm.selected_constraint)
	return out


static func _scratch(main: Node) -> Dictionary:
	if main.has_method("session_scratch"):
		return main.session_scratch()
	return {}


static func _undo(sm, view) -> Dictionary:
	var sketch_n := 0
	var sketch_redo := 0
	if sm != null:
		var u: Array = sm.get("_undo_stack") if sm.get("_undo_stack") != null else []
		var r: Array = sm.get("_redo_stack") if sm.get("_redo_stack") != null else []
		sketch_n = u.size()
		sketch_redo = r.size()
	var doc_n := 0
	var doc_redo := 0
	if view != null and view.doc != null:
		if view.doc.has_method("undo_labels"):
			doc_n = view.doc.undo_labels().size()
		if view.doc.has_method("redo_labels"):
			doc_redo = view.doc.redo_labels().size()
	return {
		"sketch": sketch_n,
		"sketch_redo": sketch_redo,
		"doc": doc_n,
		"doc_redo": doc_redo,
	}


static func _infer(sm) -> Dictionary:
	if sm == null:
		return {"visible": false, "text": ""}
	var lab: Label3D = sm.get("_infer_label")
	if lab == null:
		return {"visible": false, "text": ""}
	return {"visible": lab.visible, "text": str(lab.text)}


static func _hover(sm) -> Dictionary:
	if sm == null:
		return {}
	return {
		"uv": _v2(sm.get("_hover")),
		"snap": _v2(sm.get("_snap_marker")),
		"length_override": _f(sm.get("_length_override")),
	}


static func _instances(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null or not view.doc.has_method("instance_list"):
		return out
	for inst in view.doc.instance_list():
		if not (inst is Dictionary):
			continue
		out.append({
			"id": str(inst.get("id", "")),
			"name": str(inst.get("name", "")),
			"source_body": str(inst.get("source_body", "")),
			"source_path": str(inst.get("source_path", "")),
			"translation": _v3(inst.get("translation", Vector3.ZERO)),
			"rotation_axis": _v3(inst.get("rotation_axis", Vector3(0, 0, 1))),
			"rotation_angle_deg": _f(inst.get("rotation_angle_deg", 0.0)),
			"fixed": bool(inst.get("fixed", false)),
		})
	return out


static func _mates(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null or not view.doc.has_method("mate_list"):
		return out
	for mate in view.doc.mate_list():
		if not (mate is Dictionary):
			continue
		out.append({
			"id": str(mate.get("id", "")),
			"type": str(mate.get("type", "")),
			"instance_a": str(mate.get("instance_a", "")),
			"face_a": str(mate.get("face_a", "")),
			"instance_b": str(mate.get("instance_b", "")),
			"face_b": str(mate.get("face_b", "")),
			"offset": _f(mate.get("offset", 0.0)),
			"flip": bool(mate.get("flip", false)),
			"name": str(mate.get("name", "")),
		})
	return out


static func _hidden(view) -> Array:
	var out: Array = []
	if view == null or not (view is DocumentView):
		return out
	for bid in (view as DocumentView).hidden_bodies.keys():
		out.append(str(bid))
	out.sort()
	return out


static func _edit_component(main: Node) -> Dictionary:
	var ec = main.get("edit_component")
	if ec == null or not ec.has_method("snapshot"):
		return {"on": false, "pending": false, "instance": "", "source": ""}
	return ec.snapshot()


static func _panels(main: Node) -> Dictionary:
	var layout = main.get("panel_layout") if main != null else null
	if layout == null or not layout.has_method("report"):
		return {}
	var items: Array = []
	for rec in layout.report():
		var r: Rect2 = rec["rect"]
		items.append({
			"name": str(rec["name"]),
			"rect": [_f(r.position.x), _f(r.position.y), _f(r.size.x), _f(r.size.y)],
		})
	var overlap: Array = []
	if layout.has_method("overlap_pair"):
		for n in layout.overlap_pair():
			overlap.append(str(n))
	var free := Rect2()
	if layout.has_method("free_rect"):
		free = layout.free_rect()
	return {
		"items": items,
		"overlap": overlap,
		"free": [_f(free.position.x), _f(free.position.y), _f(free.size.x), _f(free.size.y)],
	}


static func _ui_flags(main: Node, ix, sm) -> Dictionary:
	return {
		"snap": bool(sm.snap_enabled) if sm != null else true,
		"infer_constraints": bool(sm.infer_enabled) if sm != null else true,
		"placing": ix != null and ix.has_method("is_placing") and ix.is_placing(),
		"preview_typed": str(ix.get("_preview_length_typed")) if ix != null else "",
		"path_fid": str(main.get("selected_path_fid")),
		"selected_pads": (main.selected_sketch_pads as Array).size() if main.get("selected_sketch_pads") != null else 0,
	}


static func _input_scratch() -> Dictionary:
	return SxUi.input_scratch()


static func _v2(v: Variant) -> Array:
	if v is Vector2:
		return [_f(v.x), _f(v.y)]
	if v == null:
		return []
	return []


static func _v3(v: Variant) -> Array:
	if v is Vector3:
		return [_f(v.x), _f(v.y), _f(v.z)]
	return [0.0, 0.0, 0.0]


static func _f(v: Variant) -> float:
	return snappedf(float(v), 0.0001)


static func _str_list(v: Variant) -> Array:
	var out: Array = []
	if v == null:
		return out
	for s in v:
		out.append(str(s))
	return out


static func _vec2_list(v: Variant) -> Array:
	var out: Array = []
	if v == null:
		return out
	for p in v:
		out.append(_v2(p))
	return out
