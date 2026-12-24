class_name SketchDimensionValues
extends RefCounted
## Dimension records and set_dimension_value. Signals stay on SketchMode.

var host: Node


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



## Length of a line / radius of a circle/arc / distance between two entities.
## Uses `ids` when non-empty; otherwise the current selection. 0 when N/A.
func measured_value(ids: Array = []) -> float:
	var sm = host
	if sm.sketch == null:
		return 0.0
	var sel: Array = ids if not ids.is_empty() else sm.selected
	if sel.size() == 1:
		var info: Dictionary = sm.sketch.entity_info(str(sel[0]))
		match info.get("type", ""):
			"line":
				return (info["end"] - info["start"]).length()
			"circle", "arc":
				return info["radius"]
	elif sel.size() == 2:
		var pair = sm._ensure_constrain()._closest_endpoints(str(sel[0]), str(sel[1]))
		if pair.size() == 2:
			return sm._ensure_constrain()._endpoint_pos(str(sel[0]), pair[0]).distance_to(
				sm._ensure_constrain()._endpoint_pos(str(sel[1]), pair[1]))
	return 0.0



func _record_dimension(type: String, ids: Array, value: float, cid: String = "",
		callout: String = "") -> void:
	var sm = host
	if type == "angle" and callout == "jaw_angle":
		value = sm._ensure_jaw_trim()._normalize_jaw_angle_rad(value)
	var id_list: Array = []
	for id in ids:
		id_list.append(str(id))
	for i in range(sm.dimensions.size()):
		var d: Dictionary = sm.dimensions[i]
		if d.get("type", "") != type:
			continue
		var existing: Array = d.get("ids", [])
		if existing.size() == id_list.size():
			var same = true
			for j in range(id_list.size()):
				if str(existing[j]) != id_list[j]:
					same = false
					break
			if same:
				var kept_callout = callout if callout != "" else str(d.get("callout", ""))
				var rec = {"type": type, "ids": id_list, "value": value,
					"cid": cid if cid != "" else d.get("cid", "")}
				if kept_callout != "":
					rec["callout"] = kept_callout
				sm.dimensions[i] = rec
				return
	var fresh = {"type": type, "ids": id_list, "value": value, "cid": cid}
	if callout != "":
		fresh["callout"] = callout
	sm.dimensions.append(fresh)




## PlaneGCS stores angles in radians. The label and the edit popup speak degrees,
## so a typed 45 (larger than π) is degrees. Smaller numbers stay radians.
func _dimension_value_for_solver(dim: Dictionary, value: float) -> float:
	var sm = host
	if str(dim.get("type", "")) == "angle" and absf(value) > PI:
		return deg_to_rad(value)
	# Radius constraints store the radius. A diameter constraint stores the
	# diameter. The label and the editor both speak that stored value.
	return value



## Change the value of a recorded dimensional constraint (by index into
## `dimensions`) and re-solve. Returns the solve status ("" on bad index).
## Move a driving dimension in steps of at most 25 % so a wide jaw does not
## jump onto another solver branch. A failed step restores the snapshot.
func _commit_dimension_stepwise(index: int, dim: Dictionary, cid: String, target: float) -> bool:
	var sm = host
	if str(dim.get("type", "")) == "radius":
		var ids: Array = dim.get("ids", [])
		if ids.size() >= 1:
			var eid = str(ids[0])
			var einfo: Dictionary = sm.sketch.entity_info(eid)
			if str(einfo.get("type", "")) == "arc":
				if SketchTangentArc.rebuild_keep_ends(sm.sketch, eid, target):
					if not sm.sketch.set_constraint_value(cid, target):
						return false
					dim["value"] = target
					dim.erase("expr")
					sm.dimensions[index] = dim
					# Do not Fix-pin the ends. pin_ends inferred 90° and
					# stretched walk 6 (A12 80) and walk 7 C. Geometry is
					# already at `target` through the clicked ends.
					einfo = sm.sketch.entity_info(eid)
					if absf(float(einfo.get("radius", target)) - target) > 1e-3:
						SketchTangentArc.rebuild_keep_ends(sm.sketch, eid, target)
						sm.sketch.set_constraint_value(cid, target)
					sm._redraw()
					return true
	var previous = target
	if sm.sketch.has_method("constraint_info"):
		previous = float(sm.sketch.constraint_info(cid).get("value", target))
	var snap = sm.sketch.snapshot() if sm.sketch.has_method("snapshot") else ""
	var dims_before: Array = sm.dimensions.duplicate(true)
	var cur = previous
	var guard = 0
	while guard < 48:
		guard += 1
		var room = 0.25 * maxf(absf(cur), 1.0)
		var step = target
		if absf(target - cur) > room + 1e-6:
			step = clampf(target, cur - room, cur + room)
		if not sm.sketch.set_constraint_value(cid, step):
			_reject_dimension_step(snap, dims_before)
			return false
		dim["value"] = step
		dim.erase("expr")
		sm.dimensions[index] = dim
		_keep_angle_dims_driving()
		var res = sm.run_solve()
		if str(res.get("status", "")) == "failed":
			_reject_dimension_step(snap, dims_before)
			return false
		cur = step
		if absf(target - cur) <= 1e-4:
			break
	if str(dim.get("type", "")) == "distance":
		_restore_driving_angles()
	return true



func _reject_dimension_step(snap: String, dims_before: Array) -> void:
	var sm = host
	if snap != "" and sm.sketch != null and sm.sketch.has_method("restore"):
		sm.sketch.restore(snap)
	sm.dimensions = dims_before
	sm.run_solve()
	sm._redraw()
	sm._ensure_contour()._redraw_selected()
	sm._ensure_label_layout()._rebuild_dimension_labels()
	sm.status.emit("Dimension rejected — constraints could not be satisfied")



func set_dimension_value(index: int, value_or_expr: Variant) -> String:
	var sm = host
	if index < 0 or index >= sm.dimensions.size():
		return ""
	var dim: Dictionary = sm.dimensions[index]
	var cid: String = dim.get("cid", "")
	if cid == "":
		return ""
	if typeof(value_or_expr) == TYPE_STRING:
		var expr = str(value_or_expr).strip_edges()
		if expr.begins_with("=") or (not expr.is_valid_float() and expr.length() > 0):
			if not expr.begins_with("="):
				expr = "=" + expr
			sm.sketch.set_constraint_expr(cid, expr)
			dim["expr"] = expr
		else:
			var value = _dimension_value_for_solver(dim, float(expr))
			if not _commit_dimension_stepwise(index, dim, cid, value):
				return "failed"
			dim = sm.dimensions[index]
	else:
		var value = _dimension_value_for_solver(dim, float(value_or_expr))
		if not _commit_dimension_stepwise(index, dim, cid, value):
			return "failed"
		dim = sm.dimensions[index]
	# Resolve expressions from document variables before solve.
	if sm.sketch.has_method("set_constraint_weak"):
		sm.sketch.set_constraint_weak(cid, false)
	if sm.view != null and sm.view.doc != null:
		var env2 = {}
		for entry in sm.view.doc.list_variables():
			if typeof(entry) == TYPE_DICTIONARY and entry.has("value"):
				var vv = entry["value"]
				if typeof(vv) == TYPE_FLOAT or typeof(vv) == TYPE_INT:
					env2[str(entry.get("name", ""))] = float(vv)
		if not env2.is_empty():
			sm.sketch.resolve_expressions(env2)
	if dim.has("expr"):
		dim["value"] = sm.sketch.constraint_info(cid).get("value", dim.get("value", 0.0))
	sm.dimensions[index] = dim
	sm._undo_note("Dimension")
	# The centre pick cross is not a sketch point. Drop it when the value lands.
	sm._snap_marker = null
	sm._sync_pick_marker()
	# A width edit must not drop the centre-rect angle to a reference dim.
	_keep_angle_dims_driving()
	var res = sm.run_solve()
	if str(dim.get("type", "")) == "distance":
		_restore_driving_angles()
	# The sketch is already a feature (reopened, or saved by a previous extrude).
	# Push it back so the cut/extrude downstream rebuilds.
	if sm.editing_fid != "" and sm.view != null and sm.view.doc != null:
		if not sm.view.doc.graph_update_sketch(sm.editing_fid, sm.sketch):
			if sm._reload_editing_sketch():
				sm._redraw()
				sm._ensure_contour()._redraw_selected()
				sm._ensure_label_layout()._rebuild_dimension_labels()
				return res["status"]
			sm._end_sketch_session()
			sm._emit_discard_status()
			return ""
		# The graph already has this profile. Exit must not push a second
		# identical snapshot, or one Undo lands on the edit instead of before it.
		if sm.sketch.has_method("snapshot"):
			sm._edit_baseline = sm.sketch.snapshot()
	sm._redraw()
	sm._ensure_contour()._redraw_selected()
	sm._ensure_label_layout()._rebuild_dimension_labels()
	return res["status"]



## Angle-to-horizontal on a centre-3-pt rectangle stays driving when a
## distance (jaw width) is the value that just changed.
func _keep_angle_dims_driving() -> void:
	var sm = host
	if sm.sketch == null:
		return
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		if str(dim.get("type", "")) != "angle":
			continue
		var acid = str(dim.get("cid", ""))
		if acid == "":
			continue
		sm.sketch.set_constraint_driving(acid, true)



func _restore_driving_angles() -> void:
	var sm = host
	_keep_angle_dims_driving()
	if sm.sketch == null:
		return
	var need = false
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		if str(dim.get("type", "")) != "angle":
			continue
		var acid = str(dim.get("cid", ""))
		if acid == "":
			continue
		var ids: Array = dim.get("ids", [])
		if ids.size() < 2:
			continue
		var want = float(dim.get("value", 0.0))
		var got = sm._ensure_smart_dim()._lines_signed_angle(str(ids[0]), str(ids[1]))
		var err = absf(got - want)
		err = minf(err, absf(err - TAU))
		if err > deg_to_rad(0.05):
			sm.sketch.set_constraint_value(acid, want)
			need = true
	if need:
		sm.run_solve()



## Driving dims live in the kernel once the sketch is a feature. Reopening a
## session (begin / begin_edit) rebuilds the label list from those constraints.
func _restore_dimensions_from_sketch() -> void:
	var sm = host
	if sm.sketch == null:
		return
	var prior: Array = sm.dimensions.duplicate(true)
	sm.dimensions = _merge_dimension_records(_dimension_records_from_sketch(), prior)
	sm._ensure_label_layout()._rebuild_dimension_labels()



## One label record per dimensional constraint, deduped by
## (type, sorted ids, value rounded to 1e-4). Display text is not a key:
## two driving lengths that both read "120" are two labels.
func _dimension_records_from_sketch() -> Array:
	var sm = host
	var out: Array = []
	if sm.sketch == null:
		return out
	var seen_fact = {}
	for cid in sm.sketch.constraint_ids():
		var rec = _dimension_record_from_cid(str(cid))
		if rec.is_empty():
			continue
		var key = _dimension_fact_key(rec)
		if seen_fact.has(key):
			continue
		seen_fact[key] = true
		out.append(rec)
	return out



func _dimension_record_from_cid(cid: String) -> Dictionary:
	var sm = host
	if sm.sketch == null or cid == "":
		return {}
	var info: Dictionary = sm.sketch.constraint_info(cid)
	var t = str(info.get("type", ""))
	if t != "distance" and t != "radius" and t != "diameter" and t != "angle":
		return {}
	var refs: Array = info.get("refs", [])
	var ids: Array = []
	for ref in refs:
		if typeof(ref) != TYPE_DICTIONARY:
			continue
		var eid = str(ref.get("entity", ""))
		if eid != "" and eid not in ids:
			ids.append(eid)
	if ids.is_empty():
		return {}
	# Construction projected-circle anchors are not user dimensions.
	if (t == "radius" or t == "diameter") and sm.sketch.is_construction(str(ids[0])):
		return {}
	var value = float(info.get("value", 0.0))
	var rec = {
		"type": t,
		"ids": ids,
		"value": value,
		"cid": cid,
		"driving": bool(info.get("driving", true)),
		"weak": bool(info.get("weak", false)),
	}
	if t == "angle" and sm._ensure_jaw_trim()._ids_are_jaw_angle(ids):
		rec["callout"] = "jaw_angle"
		rec["value"] = sm._ensure_jaw_trim()._normalize_jaw_angle_rad(value)
	return rec



func _dimension_fact_key(dim: Dictionary) -> String:
	var sm = host
	var ids: Array = []
	for id in dim.get("ids", []):
		ids.append(str(id))
	ids.sort()
	return "%s|%s|%.4f" % [str(dim.get("type", "")), ",".join(ids),
			snappedf(float(dim.get("value", 0.0)), 0.0001)]



## Keep Smart Dim / Jaw / Trim fields (label_text, cid, drag override) when
## the same constraint is rebuilt. `kept` wins by cid, then by fact key.
func _merge_dimension_records(built: Array, kept: Array) -> Array:
	var sm = host
	var by_cid = {}
	var by_key = {}
	for dim in kept:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		var cid = str(dim.get("cid", ""))
		if cid != "":
			by_cid[cid] = dim
		by_key[_dimension_fact_key(dim)] = dim
	var out: Array = []
	var used = {}
	for rec in built:
		if typeof(rec) != TYPE_DICTIONARY:
			continue
		var cid = str(rec.get("cid", ""))
		var keep: Variant = null
		if cid != "" and by_cid.has(cid):
			keep = by_cid[cid]
		elif by_key.has(_dimension_fact_key(rec)):
			keep = by_key[_dimension_fact_key(rec)]
		if keep != null:
			var merged: Dictionary = (keep as Dictionary).duplicate(true)
			merged["type"] = rec["type"]
			merged["ids"] = rec["ids"]
			merged["value"] = rec["value"]
			if str(merged.get("callout", "")) == "jaw_angle":
				merged["value"] = sm._ensure_jaw_trim()._normalize_jaw_angle_rad(float(rec["value"]))
			merged["cid"] = cid
			out.append(merged)
			if cid != "":
				used[cid] = true
		else:
			out.append(rec)
			if cid != "":
				used[cid] = true
	return out



## Re-apply the live label list after Save's exit / begin_edit cycle.
func reapply_dimension_records(kept: Array) -> void:
	var sm = host
	if sm.sketch == null:
		return
	sm.dimensions = _merge_dimension_records(_dimension_records_from_sketch(), kept)
	sm._ensure_label_layout()._rebuild_dimension_labels()
	sm._label_restack_hold = 0



func _sync_missing_radius_records() -> void:
	var sm = host
	if sm.sketch == null:
		return
	# Label every dimensional constraint the kernel already has. Do not add
	# new radius constraints here — that makes Shaft Lines / infer conflict.
	sm.dimensions = _merge_dimension_records(_dimension_records_from_sketch(), sm.dimensions)




## Approximate "%.4g" (GDScript's % operator has no g specifier).
func _format_dimension(v: float) -> String:
	var sm = host
	if not is_finite(v):
		return str(v)
	if absf(v) < 1e-12:
		return "0"
	# 2×r=59.9999 is Ø60 on the callout, not six decimals (rung03_offset).
	if absf(v - snappedf(v, 0.001)) < 5e-4:
		v = snappedf(v, 0.001)
	var s = "%.6f" % v
	if s.contains("."):
		while s.ends_with("0"):
			s = s.substr(0, s.length() - 1)
		if s.ends_with("."):
			s = s.substr(0, s.length() - 1)
	return s



## Drop dimension annotations whose entity ids no longer exist (e.g. after trim).
func _prune_orphan_dimensions() -> void:
	var sm = host
	if sm.sketch == null:
		sm.dimensions.clear()
		return
	var alive = {}
	for id in sm.sketch.entity_ids():
		alive[str(id)] = true
	var kept: Array = []
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		var ids: Array = dim.get("ids", [])
		var ok = not ids.is_empty()
		for eid in ids:
			if not alive.has(str(eid)):
				ok = false
				break
		if ok:
			kept.append(dim)
	sm.dimensions = kept
