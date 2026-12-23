class_name SketchSmartDim
extends RefCounted
## Smart Dimension click dispatch. Signals stay on SketchMode.

var host: Node


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null


func _host_set_selected(ids: Array) -> void:
	var typed: Array[String] = []
	for x in ids:
		typed.append(str(x))
	host._ensure_click_targets()._set_selected(typed)




## True while Smart Dim holds a first centre pick and waits for the second.
func has_pending_dim_pick() -> bool:
	var sm = host
	return sm.tool == SketchMode.Tool.SMART_DIM and not sm._smart_dim_pending.is_empty()



## Sketch UV of the pending Smart Dim first pick, or INF when none.
## Automation frames this with the second click so zoom-to-target on pick 1
## does not hide pick 2 (walk 6 A12 centre → baseline).
func smart_dim_pending_uv() -> Vector2:
	var sm = host
	if sm._smart_dim_pending.is_empty() or sm.sketch == null:
		return Vector2.INF
	var id = str(sm._smart_dim_pending.get("entity", ""))
	if id == "":
		return Vector2.INF
	var info: Dictionary = sm.sketch.entity_info(id)
	if info.is_empty():
		return Vector2.INF
	var role = str(sm._smart_dim_pending.get("role", "self"))
	if role == "center" and info.has("center"):
		return info["center"]
	if role == "start" and info.has("start"):
		return info["start"]
	if role == "end" and info.has("end"):
		return info["end"]
	if info.has("center"):
		return info["center"]
	if info.has("start") and info.has("end"):
		return ((info["start"] as Vector2) + (info["end"] as Vector2)) * 0.5
	return Vector2.INF



## Esc with a first Smart Dim pick: drop the pick and keep the sketch session.
func cancel_pending_dim_pick() -> void:
	var sm = host
	sm._smart_dim_pending.clear()
	sm._smart_dim_first = null
	var empty_ids: Array[String] = []
	_host_set_selected(empty_ids)



func _smart_dim_kind(ref: Dictionary) -> SmartDimTable.End:
	var sm = host
	var id = str(ref.get("entity", ""))
	if id == "" or sm.sketch == null:
		return null
	var role = str(ref.get("role", "self"))
	# An arc/line vertex is a point. BETWEEN + a line is then point_line
	# (candlestick path vertical 65 from the R150 end to the 60 mm line).
	if role == "start" or role == "end":
		return SmartDimTable.end_for("circle", "center", false)
	var info: Dictionary = sm.sketch.entity_info(id)
	return SmartDimTable.end_for(str(info.get("type", "")), role, sm.sketch.is_external(id))



func _click_smart_dim(pos2: Vector2) -> void:
	var sm = host
	# Two already-selected lines: the click confirms angle or flat-to-flat.
	# Empty space or a re-click on one of them must not start a lone length.
	# Circle + line after centre-to-flat must not take this path — the next
	# click on the circle centre starts a new pending (rung 2 face edges 40).
	if sm.selected.size() == 2 and sm._smart_dim_pending.is_empty():
		var t0 = str(sm.sketch.entity_info(sm.selected[0]).get("type", ""))
		var t1 = str(sm.sketch.entity_info(sm.selected[1]).get("type", ""))
		if t0 == "line" and t1 == "line":
			var hit_sel = sm._ensure_click_targets()._nearest_profile_entity_at(pos2)
			if hit_sel == "":
				hit_sel = sm._ensure_click_targets()._nearest_entity_at(pos2)
			# Confirm the leftover pair only by re-clicking one of them.
			# Empty space used to mint an angle (walk 6 80 → 90° then deleted;
			# walk 7 stray 90° next to 17°) when the intended pick missed.
			if hit_sel == str(sm.selected[0]) or hit_sel == str(sm.selected[1]):
				# Pair already has its offset/angle: the click is the next
				# dim (film_spanner JAW_LEN after JAW_OFF 12.5 minted
				# start-to-start 20 mm and the C pad went 1594 not 1495).
				if sm._pair_has_driving_dim(sm.selected[0], sm.selected[1]):
					_host_set_selected([hit_sel])
				else:
					var a_ref = {"entity": sm.selected[0], "role": "self"}
					var b_ref = {"entity": sm.selected[1], "role": "self"}
					if _dispatch_smart_dim(SmartDimTable.Channel.SELECTION, a_ref, b_ref):
						sm._smart_dim_first = null
						return
	var center_ref = _center_ref_near(pos2)
	if not center_ref.is_empty():
		if not sm._smart_dim_pending.is_empty():
			if str(sm._smart_dim_pending["entity"]) == str(center_ref["entity"]):
				sm.status.emit(SketchMode.SMART_DIM_SAME_HINT)
				return
			_smart_dim_between(sm._smart_dim_pending, center_ref)
			sm._smart_dim_pending.clear()
		else:
			sm._smart_dim_pending = center_ref
			_host_set_selected([str(center_ref["entity"])])
			sm.status.emit(SketchMode.SMART_DIM_PICK_HINT)
		sm._smart_dim_first = null
		return
	# Construction (the incircle) shares the flat's tangent point. The profile
	# line is the dimension the click asked for.
	var hit = sm._ensure_click_targets()._nearest_profile_entity_at(pos2)
	if hit == "":
		hit = sm._ensure_click_targets()._nearest_entity_at(pos2)
	if hit == "":
		var first = sm._smart_dim_pending
		if first.is_empty() and sm.selected.size() == 1:
			first = {"entity": sm.selected[0], "role": "self"}
		if not first.is_empty():
			var sid = sm._ensure_ops()._convert_silhouette_at(pos2)
			if sid != "":
				var second = {"entity": sid, "role": "self"}
				if _dispatch_smart_dim(SmartDimTable.Channel.BETWEEN, first, second):
					sm._smart_dim_pending.clear()
					sm._smart_dim_first = null
					return
			if not sm._smart_dim_pending.is_empty():
				sm.status.emit(SketchMode.SMART_DIM_MISS_HINT)
				return
		sm._smart_dim_first = null
		return
	var hit_role = "self"
	if str(sm.sketch.entity_info(hit).get("type", "")) == "arc":
		var ep = sm._ensure_click_targets()._endpoint_role_at(hit, pos2)
		if ep == "start" or ep == "end":
			hit_role = ep
	var hit_ref = {"entity": hit, "role": hit_role}
	if not sm._smart_dim_pending.is_empty():
		if str(sm._smart_dim_pending["entity"]) == hit \
				and str(sm._smart_dim_pending.get("role", "self")) == hit_role \
				and str(sm.sketch.entity_info(hit).get("type", "")) in ["circle", "arc"]:
			sm.status.emit(SketchMode.SMART_DIM_SAME_HINT)
			return
		var second = hit_ref
		if SmartDimTable.resolve(SmartDimTable.Channel.BETWEEN, _smart_dim_kind(sm._smart_dim_pending),
				_smart_dim_kind(hit_ref)).is_empty():
			var as_center = {"entity": hit, "role": "center"}
			if not SmartDimTable.resolve(SmartDimTable.Channel.BETWEEN, _smart_dim_kind(sm._smart_dim_pending),
					_smart_dim_kind(as_center)).is_empty():
				second = as_center
		if not _dispatch_smart_dim(SmartDimTable.Channel.BETWEEN, sm._smart_dim_pending, second):
			_host_set_selected([hit])
			sm._smart_dim_first = pos2
			sm._smart_dim_pending.clear()
			return
		sm._smart_dim_pending.clear()
		sm._smart_dim_first = null
		return
	# First pick on an arc vertex waits for the second pick. Curve clicks
	# still emit radius immediately (SINGLE ROUND).
	if hit_role == "start" or hit_role == "end":
		sm._smart_dim_pending = hit_ref
		_host_set_selected([hit])
		sm.status.emit(SketchMode.SMART_DIM_PICK_HINT)
		sm._smart_dim_first = null
		return
	if sm.selected.size() == 1 and str(sm.selected[0]) != hit:
		var sel_ref = {"entity": sm.selected[0], "role": "self"}
		if _dispatch_smart_dim(SmartDimTable.Channel.SELECTION, sel_ref, hit_ref):
			sm._smart_dim_first = null
			return
	var single = SmartDimTable.resolve(SmartDimTable.Channel.SINGLE, _smart_dim_kind(hit_ref))
	if single.is_empty():
		_host_set_selected([hit])
		sm._smart_dim_first = pos2
		sm._smart_dim_pending.clear()
		return
	if str(sm.sketch.entity_info(hit).get("type", "")) == "ellipse":
		single["ellipse_axis"] = SketchEllipse.axis_at(sm.sketch.entity_info(hit), pos2)
	_apply_smart_dim_single(hit_ref, single)
	sm._smart_dim_first = null



## Click nearer a circle/arc centre than its curve → that centre, else {}.
## Cap is 0.35 r, at most 12 mm. Do not widen with `_snap_radius()`: after
## a rim zoom that snap is ~4 mm, so a click 2 mm inside a Ø10 bore
## (`d < curve`) becomes a centre pick and replan5's diameter is stolen.
## Walk 6 A12 still hits the R60 centre (12 mm) after fit_sketch drift.
## `d < curve` already means the inner half of the disk.
func _center_ref_near(pos2: Vector2) -> Dictionary:
	var sm = host
	var best: Dictionary = {}
	var best_d = 1.0e9
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "circle" and kind != "arc":
			continue
		var c: Vector2 = info["center"]
		var r = float(info.get("radius", 0.0))
		var d = pos2.distance_to(c)
		var curve = sm._ensure_click_targets()._entity_distance(info, pos2)
		var cap = minf(r * 0.35, 12.0)
		if d < curve and d <= cap and d < best_d:
			best_d = d
			best = {"entity": id, "role": "center"}
	return best



func _lines_signed_angle(id_a: String, id_b: String) -> float:
	var sm = host
	var ia: Dictionary = sm.sketch.entity_info(id_a)
	var ib: Dictionary = sm.sketch.entity_info(id_b)
	var da: Vector2 = ia["end"] - ia["start"]
	var db: Vector2 = ib["end"] - ib["start"]
	if da.length_squared() < 1e-12 or db.length_squared() < 1e-12:
		return PI * 0.5
	return da.angle_to(db)



func _smart_dim_between(a: Dictionary, b: Dictionary) -> void:
	var sm = host
	_dispatch_smart_dim(SmartDimTable.Channel.BETWEEN, a, b)



func _dispatch_smart_dim(channel: SmartDimTable.Channel, a: Dictionary, b: Dictionary) -> bool:
	var sm = host
	var ida = str(a.get("entity", ""))
	var idb = str(b.get("entity", ""))
	if ida == "" or idb == "":
		return false
	var hint = "parallel" if _lines_parallel(ida, idb) else ""
	var intent = SmartDimTable.resolve(channel, _smart_dim_kind(a), _smart_dim_kind(b), hint)
	if intent.is_empty():
		return false
	_host_set_selected([ida, idb])
	match str(intent.get("form", "")):
		"point_line":
			_apply_point_line_dim(a, b, intent)
		"parallel_distance":
			_apply_parallel_distance_dim(ida, idb, intent)
		"centres":
			_apply_centre_distance_dim(ida, idb, intent)
		"angle":
			_apply_angle_dim(ida, idb, intent)
		_:
			return false
	return true



func _drop_solo_line_length(entity_id: String) -> void:
	var sm = host
	if sm.sketch == null or entity_id == "":
		return
	var drop: Array[String] = []
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		if str(info.get("type", "")) != "distance":
			continue
		var refs: Array = info.get("refs", [])
		if refs.size() != 2:
			continue
		var only = true
		for ref in refs:
			if typeof(ref) != TYPE_DICTIONARY or str(ref.get("entity", "")) != entity_id:
				only = false
		if only:
			drop.append(str(cid))
	for cid in drop:
		sm.sketch.remove_constraint(cid)
	for i in range(sm.dimensions.size() - 1, -1, -1):
		var ids: Array = sm.dimensions[i].get("ids", [])
		if ids.size() == 1 and str(ids[0]) == entity_id and str(sm.dimensions[i].get("type", "")) == "distance":
			sm.dimensions.remove_at(i)



func _lines_parallel(ida: String, idb: String) -> bool:
	var sm = host
	if _constraint_joins("parallel", ida, idb):
		return true
	var ia: Dictionary = sm.sketch.entity_info(ida)
	var ib: Dictionary = sm.sketch.entity_info(idb)
	if str(ia.get("type", "")) != "line" or str(ib.get("type", "")) != "line":
		return false
	var da: Vector2 = ia["end"] - ia["start"]
	var db: Vector2 = ib["end"] - ib["start"]
	if da.length_squared() < 1e-12 or db.length_squared() < 1e-12:
		return false
	return absf(da.cross(db)) <= 1e-4 * da.length() * db.length()



func _constraint_joins(kind: String, ida: String, idb: String) -> bool:
	var sm = host
	if sm.sketch == null or ida == "" or idb == "" or ida == idb:
		return false
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		if str(info.get("type", "")) != kind:
			continue
		var hit_a = false
		var hit_b = false
		for ref in info.get("refs", []):
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			var eid = str(ref.get("entity", ""))
			hit_a = hit_a or eid == ida
			hit_b = hit_b or eid == idb
		if hit_a and hit_b:
			return true
	return false



func _apply_parallel_distance_dim(ida: String, idb: String, intent: Dictionary) -> void:
	var sm = host
	# The first line click armed a length. The flat-to-flat distance replaces it
	# so the hex keeps one driving dimension.
	_drop_solo_line_length(ida)
	_drop_solo_line_length(idb)
	var ia: Dictionary = sm.sketch.entity_info(ida)
	var ib: Dictionary = sm.sketch.entity_info(idb)
	var dist = SketchGeom.point_line_distance(ia["start"], ib["start"], ib["end"])
	var cid: String = sm.sketch.add_constraint("distance", [
		{"entity": ida, "role": "start"},
		{"entity": idb, "role": "self"}], dist)
	var ids = [ida, idb]
	sm._ensure_dimension_values()._record_dimension("distance", ids, dist, cid, "parallel_distance")
	_tag_label_anchor(intent, ids)
	sm._last_commit_text = "flat-to-flat %.4f" % dist
	sm.status.emit(sm._last_commit_text)
	sm._undo_note("Dimension")
	sm.run_solve()
	sm._redraw()



func _apply_smart_dim_single(ref: Dictionary, intent: Dictionary) -> void:
	var sm = host
	sm._smart_dim_pending.clear()
	match str(intent.get("form", "")):
		"line_length":
			_apply_line_length_dim(ref, intent)
		"diameter":
			_apply_diameter_dim(ref, intent)
		"radius":
			_apply_radius_dim(ref, intent)



func _apply_line_length_dim(ref: Dictionary, intent: Dictionary) -> void:
	var sm = host
	var hit = str(ref.get("entity", ""))
	var info: Dictionary = sm.sketch.entity_info(hit)
	_host_set_selected([hit])
	sm.constrain("distance", info["start"].distance_to(info["end"]))
	_tag_label_anchor(intent, [hit])
	# An axis-locked side (a rectangle's H/V) already has its angle. A second
	# angle-to-horizontal fights that lock and the length dim does not stick.
	# A near-vertical/horizontal line without H/V yet would mint a 90°/0°
	# leftover next to a typed 17° (walk 7) or eat the 80 height (walk 6).
	var span: Vector2 = (info["end"] as Vector2) - (info["start"] as Vector2)
	var axis_aligned = absf(span.x) <= SketchMode.INFER_TOL or absf(span.y) <= SketchMode.INFER_TOL
	if str(intent.get("also", "")) == "angle_to_horizontal" and not sm._ensure_draw()._line_locked_axis(hit) \
			and not axis_aligned and not sm._ensure_constrain()._entity_has_driving_angle(hit):
		var mid: Vector2 = (info["start"] + info["end"]) * 0.5
		sm._ensure_draw()._add_angle_to_horizontal(hit, mid)
		sm.run_solve()
		sm._redraw()



func _apply_diameter_dim(ref: Dictionary, intent: Dictionary) -> void:
	var sm = host
	var hit = str(ref.get("entity", ""))
	var info: Dictionary = sm.sketch.entity_info(hit)
	if str(info.get("type", "")) == "ellipse":
		var axis = str(intent.get("ellipse_axis", "major"))
		var a_role = "start" if axis == "major" else "minor_start"
		var b_role = "end" if axis == "major" else "minor_end"
		var a: Vector2 = info.get("major_start" if axis == "major" else "minor_start", Vector2.ZERO)
		var b: Vector2 = info.get("major_end" if axis == "major" else "minor_end", Vector2.ZERO)
		var cid = str(sm.sketch.add_constraint("distance", [
			{"entity": hit, "role": a_role},
			{"entity": hit, "role": b_role}], a.distance_to(b)))
		if cid != "":
			sm._ensure_dimension_values()._record_dimension("distance", [hit], a.distance_to(b), cid)
		sm.run_solve()
		sm._redraw()
		_tag_label_anchor(intent, [hit])
		return
	_drop_size_constraints(hit, "radius")
	_host_set_selected([hit])
	sm.constrain("diameter", float(info.get("radius", 5.0)) * 2.0)
	_tag_label_anchor(intent, [hit])



func _apply_radius_dim(ref: Dictionary, intent: Dictionary) -> void:
	var sm = host
	var hit = str(ref.get("entity", ""))
	var info: Dictionary = sm.sketch.entity_info(hit)
	_drop_size_constraints(hit, "diameter")
	_host_set_selected([hit])
	sm.constrain("radius", float(info.get("radius", 5.0)))
	_tag_label_anchor(intent, [hit])



## A typed radius and a diameter are the same size twice. Smart Dim on a
## full circle keeps diameter; on an arc it keeps radius.
func _drop_size_constraints(entity_id: String, type: String) -> void:
	var sm = host
	if sm.sketch == null or entity_id == "":
		return
	var drop: Array[String] = []
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		if str(info.get("type", "")) != type:
			continue
		for ref in info.get("refs", []):
			if str(ref.get("entity", "")) == entity_id:
				drop.append(str(cid))
				break
	for cid in drop:
		sm.sketch.remove_constraint(cid)
	for i in range(sm.dimensions.size() - 1, -1, -1):
		var dim: Dictionary = sm.dimensions[i]
		if str(dim.get("type", "")) != type:
			continue
		var ids: Array = dim.get("ids", [])
		if not ids.is_empty() and str(ids[0]) == entity_id:
			sm.dimensions.remove_at(i)



func _apply_point_line_dim(a: Dictionary, b: Dictionary, intent: Dictionary) -> void:
	var sm = host
	var point: Dictionary = a if str(intent.get("point", "a")) == "a" else b
	var line: Dictionary = b if str(intent.get("point", "a")) == "a" else a
	if str(intent.get("point_role", "")) != "":
		point = point.duplicate()
		point["role"] = str(intent["point_role"])
	var line_id = str(line.get("entity", ""))
	var pref = _point_xy(point)
	var li: Dictionary = sm.sketch.entity_info(line_id)
	var dist = SketchGeom.point_line_distance(pref, li["start"], li["end"])
	var cid: String = sm.sketch.add_constraint("distance", [
		{"entity": str(point["entity"]), "role": str(point.get("role", "center"))},
		{"entity": line_id, "role": "self"}], dist)
	var ids = [str(point["entity"]), line_id]
	sm._ensure_dimension_values()._record_dimension("distance", ids, dist, cid, "point_line")
	_tag_label_anchor(intent, ids)
	sm._last_commit_text = "centre-to-flat %.4f" % dist
	sm.status.emit(sm._last_commit_text)
	sm._undo_note("Dimension")
	sm.run_solve()
	sm._redraw()



func _apply_centre_distance_dim(ida: String, idb: String, intent: Dictionary) -> void:
	var sm = host
	var ca: Vector2 = sm.sketch.entity_info(ida)["center"]
	var cb: Vector2 = sm.sketch.entity_info(idb)["center"]
	sm._ensure_constrain()._pin_circle_at_sketch_origin(ida, ca)
	sm._ensure_constrain()._pin_circle_at_sketch_origin(idb, cb)
	var dxy: Vector2 = cb - ca
	# Nearly level centres stay level when the distance is driven, without
	# a construction line or a coincident dot inside either circle (T14).
	if absf(dxy.x) > 1e-9 and absf(dxy.y) <= tan(deg_to_rad(2.0)) * absf(dxy.x) \
			and not sm._ensure_constrain()._centers_share_horizontal(ida, idb):
		sm.sketch.add_constraint("horizontal", [
			{"entity": ida, "role": "center"},
			{"entity": idb, "role": "center"}], 0.0)
	sm._snap_marker = null
	sm.constrain("distance", ca.distance_to(cb))
	_tag_label_anchor(intent, [ida, idb])
	# A failed solve reverts the constraint. Do not open a popup on a
	# stale index — only emit when that centre distance is still live.
	var idx = _distance_dim_index_for(ida, idb)
	if idx >= 0:
		_emit_dimension_edit(idx)



func _apply_angle_dim(ida: String, idb: String, intent: Dictionary) -> void:
	var sm = host
	sm.constrain("angle", _lines_signed_angle(ida, idb))
	_tag_label_anchor(intent, [ida, idb])



func _tag_label_anchor(intent: Dictionary, ids: Array) -> void:
	var sm = host
	var anchor = str(intent.get("label_anchor", ""))
	if anchor == "":
		return
	for i in range(sm.dimensions.size() - 1, -1, -1):
		var dim: Dictionary = sm.dimensions[i]
		var have: Array = dim.get("ids", [])
		if have.size() != ids.size():
			continue
		var same = true
		for j in ids.size():
			if str(have[j]) != str(ids[j]):
				same = false
				break
		if not same:
			continue
		dim["label_anchor"] = anchor
		sm.dimensions[i] = dim
		return



## Open the in-viewport editor now, and again next frame. A click that hits
## a label while the popup is already up dismisses that popup on mouse-up;
## the deferred emit puts it back so a label click still leaves it visible.
func _emit_dimension_edit(index: int) -> void:
	var sm = host
	if index < 0:
		return
	sm.dimension_edit_requested.emit(index)
	_reemit_dimension_edit.call_deferred(index)



func _reemit_dimension_edit(index: int) -> void:
	var sm = host
	if index < 0 or index >= sm.dimensions.size():
		return
	if str(sm.dimensions[index].get("cid", "")) == "":
		return
	sm.dimension_edit_requested.emit(index)



func _distance_dim_index_for(ida: String, idb: String) -> int:
	var sm = host
	for i in range(sm.dimensions.size()):
		var dim: Dictionary = sm.dimensions[i]
		if str(dim.get("type", "")) != "distance":
			continue
		if str(dim.get("cid", "")) == "":
			continue
		var ids: Array = dim.get("ids", [])
		if ids.size() < 2:
			continue
		var a = str(ids[0])
		var b = str(ids[1])
		if (a == ida and b == idb) or (a == idb and b == ida):
			return i
	return -1



func _point_xy(ref: Dictionary) -> Vector2:
	var sm = host
	var info: Dictionary = sm.sketch.entity_info(str(ref.get("entity", "")))
	var role = str(ref.get("role", "self"))
	match str(info.get("type", "")):
		"line":
			return info["start"] if role == "start" else info["end"]
		"circle", "arc":
			return info["center"]
		"point":
			return info.get("position", Vector2.ZERO)
	return Vector2.ZERO
