class_name SketchConstrain
extends RefCounted

const _Diagnostics := preload("res://scripts/diagnostics.gd")
## Constraint verbs and the PlaneGCS solve path. Signals stay on SketchMode.

var host: Node
var last_relation_note := ""
var live_auto_define := false


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



func _constraint_relation_name(type_str: String) -> String:
	var sm = host
	if type_str == "symmetric":
		return "Symmetric (mirror)"
	if type_str == "":
		return ""
	return type_str.replace("_", " ").capitalize()



func _join_relation_names(names: PackedStringArray) -> String:
	var sm = host
	if names.is_empty():
		return ""
	if names.size() == 1:
		return names[0]
	if names.size() == 2:
		return "%s and %s" % [names[0], names[1]]
	var s = names[0]
	for i in range(1, names.size()):
		if i == names.size() - 1:
			s += ", and " + names[i]
		else:
			s += ", " + names[i]
	return s



func _named_relations(ids: Array) -> PackedStringArray:
	var sm = host
	var names: PackedStringArray = PackedStringArray()
	if sm.sketch == null:
		return names
	for cid in ids:
		var t = str(sm.sketch.constraint_info(str(cid)).get("type", ""))
		var n = _constraint_relation_name(t)
		if n != "" and not names.has(n):
			names.append(n)
	return names



func _relation_conflict_message() -> String:
	var sm = host
	var names = _named_relations(sm.last_conflicting)
	if names.is_empty():
		return "Relation did not stick"
	return "Conflicts with " + _join_relation_names(names)



func _relation_redundant_message() -> String:
	var sm = host
	var names = _named_relations(sm.last_redundant)
	if names.is_empty():
		return "Redundant relation"
	return "Redundant: " + _join_relation_names(names)



## Applies a constraint to the current selection. Supported types:
## horizontal/vertical (each selected line), parallel/perpendicular/equal
## (two entities), coincident (nearest endpoints of two lines), distance
## (line length, or nearest endpoints of two entities), radius (circle/arc).
## Solves afterwards; returns the solve status string ("" when nothing done).
func constrain(type: String, value: float = 0.0) -> String:
	var sm = host
	last_relation_note = ""
	if not sm.active or sm.selected.is_empty():
		return ""
	var added = false
	var cid = ""  # id of the (last) constraint added, kept for editable dims
	match type:
		"horizontal", "vertical":
			if type == "vertical":
				cid = SketchVertical.apply(sm.sketch, sm.selected, sm.selected_roles)
				added = cid != ""
				if not added:
					if sm._ensure_click_targets()._endpoint_pick() and sm._ensure_click_targets()._endpoint_count() < 2:
						last_relation_note = "Vertical needs two endpoints"
						sm.status.emit(last_relation_note)
					return ""
			else:
				cid = SketchHorizontal.apply(sm.sketch, sm.selected, sm.selected_roles)
				added = cid != ""
				if not added:
					if sm._ensure_click_targets()._endpoint_pick() and sm._ensure_click_targets()._endpoint_count() < 2:
						last_relation_note = "Horizontal needs two endpoints"
						sm.status.emit(last_relation_note)
					return ""
		"parallel", "perpendicular", "equal":
			if sm.selected.size() == 2:
				cid = sm.sketch.add_constraint(type, [
					{"entity": sm.selected[0], "role": "self"},
					{"entity": sm.selected[1], "role": "self"}], 0.0)
				added = true
		"coincident":
			if sm.selected.size() == 2:
				var pair = _closest_endpoints(sm.selected[0], sm.selected[1])
				if pair.size() == 2:
					cid = sm.sketch.add_constraint("coincident", [
						{"entity": sm.selected[0], "role": pair[0]},
						{"entity": sm.selected[1], "role": pair[1]}], 0.0)
					added = true
			if not added:
				# Handle end on the C: both picks land on the strip, so the
				# ellipse never joins the selection. Weld the end to the curve.
				cid = _coincident_line_to_curve()
				added = cid != ""
		"distance":
			if sm.selected.size() == 1 and sm.sketch.entity_info(sm.selected[0]).get("type", "") == "line":
				cid = sm.sketch.add_constraint("distance", [
					{"entity": sm.selected[0], "role": "start"},
					{"entity": sm.selected[0], "role": "end"}], value)
				added = true
			elif sm.selected.size() == 2:
				var pair2 = _closest_endpoints(sm.selected[0], sm.selected[1])
				if pair2.size() == 2:
					cid = sm.sketch.add_constraint("distance", [
						{"entity": sm.selected[0], "role": pair2[0]},
						{"entity": sm.selected[1], "role": pair2[1]}], value)
					added = true
		"radius":
			for id in sm.selected:
				var k: String = sm.sketch.entity_info(id).get("type", "")
				if k == "circle" or k == "arc":
					cid = sm.sketch.add_constraint("radius", [{"entity": id, "role": "self"}], value)
					added = true
		"diameter":
			for id in sm.selected:
				var kd: String = sm.sketch.entity_info(id).get("type", "")
				if kd == "circle" or kd == "arc":
					cid = sm.sketch.add_constraint("diameter", [{"entity": id, "role": "self"}], value)
					added = true
		"tangent", "angle", "point_on_line":
			if sm.selected.size() == 2:
				var r0 = "self"
				var r1 = "self"
				if type == "tangent":
					var pair_t = _closest_endpoints(sm.selected[0], sm.selected[1])
					if pair_t.size() == 2:
						r0 = pair_t[0]
						r1 = pair_t[1]
				cid = sm.sketch.add_constraint(type, [
					{"entity": sm.selected[0], "role": r0},
					{"entity": sm.selected[1], "role": r1}], value)
				added = true
		"concentric":
			if sm.selected.size() == 2:
				cid = sm.sketch.add_constraint("concentric", [
					{"entity": sm.selected[0], "role": "center"},
					{"entity": sm.selected[1], "role": "center"}], 0.0)
				added = true
		"midpoint":
			# Point is the midpoint of a line (ConstraintType::Midpoint).
			if sm.selected.size() == 2:
				var line_id = sm.selected[0]
				var pt_id = sm.selected[1]
				if sm.sketch.entity_info(line_id).get("type") != "line":
					line_id = sm.selected[1]
					pt_id = sm.selected[0]
				if sm.sketch.entity_info(line_id).get("type") == "line":
					var pt_role = "center" if sm.sketch.entity_info(pt_id).get("type", "") in ["circle", "arc"] else "self"
					cid = sm.sketch.add_constraint("midpoint", [
						{"entity": pt_id, "role": pt_role},
						{"entity": line_id, "role": "self"}], 0.0)
					added = true
		"symmetric":
			sm.status.emit("Symmetric: select two entities then a mirror line (use Mirror tool)")
		"collinear":
			if sm.selected.size() == 2:
				cid = sm.sketch.add_constraint("parallel", [
					{"entity": sm.selected[0], "role": "self"},
					{"entity": sm.selected[1], "role": "self"}], 0.0)
				# Also coincident one endpoint onto the other line.
				sm.sketch.add_constraint("point_on_line", [
					{"entity": sm.selected[0], "role": "start"},
					{"entity": sm.selected[1], "role": "self"}], 0.0)
				added = true
		"fix":
			# Soft fix: lock a line by horizontal+vertical is wrong; emit status.
			sm.status.emit("Fix relation: use dimensions to lock geometry (v1)")
	if not added:
		return ""
	if type == "distance" or type == "radius" or type == "diameter" or type == "angle":
		sm._undo_note("Dimension")
	# Record dimensional constraints (distance/radius, or any with a numeric value).
	if type == "distance" or type == "radius" or type == "diameter" or type == "angle" or absf(value) > 0.0:
		sm._ensure_dimension_values()._record_dimension(type, sm.selected.duplicate(), value, cid)
	var res: Dictionary = run_solve()
	if str(res.get("status", "")) == "failed" and cid != "":
		# Same as a failed drag: drop the relation that did not stick and
		# leave last_solve_status on the previous good solve. Name the
		# diagnose() conflict set before the rollback clears it.
		last_relation_note = _relation_conflict_message()
		if sm.sketch.has_method("remove_constraint"):
			sm.sketch.remove_constraint(cid)
		for i in range(sm.dimensions.size() - 1, -1, -1):
			if str(sm.dimensions[i].get("cid", "")) == cid:
				sm.dimensions.remove_at(i)
		res = run_solve()
		sm.status.emit(last_relation_note)
		sm._redraw()
		sm._ensure_contour()._redraw_selected()
		return "failed"
	# Only name a leftover as redundant when the constraint just added is in
	# that set. A prior Tangent leftover must not overwrite "Vertical".
	if cid != "" and sm.last_redundant.has(cid):
		last_relation_note = _relation_redundant_message()
		sm.status.emit(last_relation_note)
	# Two-entity geometric relations are done. Leaving the pair selected
	# makes the next Smart Dim an angle of those leftovers.
	if type in ["tangent", "parallel", "perpendicular", "equal", "coincident",
			"concentric", "midpoint", "collinear"]:
		var empty_ids: Array[String] = []
		sm._ensure_click_targets()._set_selected(empty_ids)
	sm._redraw()
	sm._ensure_contour()._redraw_selected()
	return res["status"]




func _num_close(a: float, b: float, tol: float) -> bool:
	var sm = host
	var diff = absf(a - b)
	var scale = maxf(absf(a), absf(b))
	return diff <= tol or (scale > 0.0 and diff <= tol * scale)




## Flip construction flag on all selected entities and redraw (construction
## entities use a dimmer gray so the style persists across redraws).
func toggle_construction_selected() -> void:
	var sm = host
	if not sm.active or sm.selected.is_empty():
		sm.status.emit("Select entities to toggle construction")
		return
	var any_on = false
	for id in sm.selected:
		var on = not sm.sketch.is_construction(id)
		sm.sketch.set_construction(id, on)
		if on:
			any_on = true
	var removed = 0
	if any_on:
		var sides = sm._ensure_jaw_trim()._jaw_long_sides()
		if sides.size() == 2:
			var drop: Array[String] = []
			for id in sm.sketch.entity_ids():
				if id in sm.selected:
					continue
				if not sm.sketch.is_construction(id) or sm._angle_datum_lines.has(id):
					continue
				var info: Dictionary = sm.sketch.entity_info(id)
				if str(info.get("type", "")) != "line":
					continue
				if sm._ensure_jaw_trim()._line_is_jaw_cutter_candidate(info["start"], info["end"], sides):
					# Only drop when the line we just turned on is itself a jaw candidate.
					var turned_on_is_candidate = false
					for sel in sm.selected:
						if not sm.sketch.is_construction(sel):
							continue
						var si: Dictionary = sm.sketch.entity_info(sel)
						if str(si.get("type", "")) != "line":
							continue
						if sm._ensure_jaw_trim()._line_is_jaw_cutter_candidate(si["start"], si["end"], sides):
							turned_on_is_candidate = true
					if turned_on_is_candidate:
						drop.append(id)
			for id in drop:
				sm.sketch.remove_entity(id)
				removed += 1
	if removed > 0:
		sm.status.emit("Removed %d jaw construction line(s) — one cutter at a time" % removed)
	else:
		sm.status.emit("Construction " + ("on" if any_on else "off"))
	sm._redraw()
	sm._ensure_contour()._redraw_selected()



func _endpoint_pos(id: String, role: String) -> Vector2:
	var sm = host
	var info: Dictionary = sm.sketch.entity_info(id)
	match info.get("type", ""):
		"line":
			return info["start"] if role == "start" else info["end"]
		"arc":
			if role == "start" and info.has("start"):
				return info["start"]
			if role == "end" and info.has("end"):
				return info["end"]
			return info["center"]
		"ellipse":
			if role == "start" and info.has("major_start"):
				return info["major_start"]
			if role == "end" and info.has("major_end"):
				return info["major_end"]
			return info.get("center", Vector2.ZERO)
		"elliptical_arc":
			if role == "start" and info.has("start"):
				return info["start"]
			if role == "end" and info.has("end"):
				return info["end"]
			return info.get("center", Vector2.ZERO)
		"circle":
			return info["center"]
		"spline":
			var fits: Array = info.get("fit_points", [])
			if role == "start" and not fits.is_empty():
				return fits[0]
			if role == "end" and not fits.is_empty():
				return fits[fits.size() - 1]
			return info.get("start", Vector2.ZERO)
	return info.get("position", Vector2.ZERO)



func _is_curve_kind(kind: String) -> bool:
	var sm = host
	return kind == "circle" or kind == "arc" or kind == "ellipse" or kind == "elliptical_arc"



func _point_roles_for(id: String) -> Array[String]:
	var sm = host
	var k: String = sm.sketch.entity_info(id).get("type", "")
	var out: Array[String] = []
	if k == "line":
		out.assign(["start", "end"])
	elif k == "point":
		out.assign(["self"])
	elif k == "spline":
		out.assign(["start", "end"])
	elif _is_curve_kind(k):
		out.assign(["center"])
	else:
		out.assign(["self"])
	return out



## Roles of the closest endpoint pair between two entities (["end","start"]...).
## A curve Self is point-on-curve when that hit is closer than the centre.
func _closest_endpoints(id_a: String, id_b: String) -> Array[String]:
	var sm = host
	var ka: String = sm.sketch.entity_info(id_a).get("type", "")
	var kb: String = sm.sketch.entity_info(id_b).get("type", "")
	if _is_curve_kind(ka) != _is_curve_kind(kb):
		var curve_id = id_a if _is_curve_kind(ka) else id_b
		var other_id = id_b if _is_curve_kind(ka) else id_a
		var centre = _endpoint_pos(curve_id, "center")
		var best = INF
		var best_role = ""
		var on_curve = false
		for role: String in _point_roles_for(other_id):
			var p = _endpoint_pos(other_id, role)
			var d_curve = sm.closest_on_entity(curve_id, p).distance_to(p)
			if d_curve < best:
				best = d_curve
				best_role = role
				on_curve = d_curve + 1.0e-6 < p.distance_to(centre)
		if best_role == "":
			var none: Array[String] = []
			return none
		var curve_role = "self" if on_curve else "center"
		var roles: Array[String] = []
		if _is_curve_kind(ka):
			roles.assign([curve_role, best_role])
		else:
			roles.assign([best_role, curve_role])
		return roles
	var best = INF
	var pair: Array[String] = []
	for ra: String in _point_roles_for(id_a):
		for rb: String in _point_roles_for(id_b):
			var d = _endpoint_pos(id_a, ra).distance_to(_endpoint_pos(id_b, rb))
			if d < best:
				best = d
				pair = [ra, rb]
	return pair



## Coincident with only a strip selected: weld each end that already sits on
## a circle / arc / ellipse (handle-C at y=±10, handle-Ø33 at the chord).
func _coincident_line_to_curve() -> String:
	var sm = host
	if sm.sketch == null:
		return ""
	const ON_CURVE_MM = 1.25
	var cid = ""
	for id in sm.selected:
		if sm.sketch.is_construction(id):
			continue
		if str(sm.sketch.entity_info(id).get("type", "")) != "line":
			continue
		for role: String in ["start", "end"]:
			var p = _endpoint_pos(id, role)
			var curve_id = ""
			var best_d = ON_CURVE_MM
			for oid in sm.sketch.entity_ids():
				if oid == id or sm.sketch.is_construction(oid):
					continue
				var info: Dictionary = sm.sketch.entity_info(oid)
				if not _is_curve_kind(str(info.get("type", ""))):
					continue
				var d = sm._ensure_click_targets()._entity_distance(info, p)
				if d < best_d:
					best_d = d
					curve_id = str(oid)
			if curve_id == "":
				continue
			cid = sm.sketch.add_constraint("coincident", [
				{"entity": id, "role": role},
				{"entity": curve_id, "role": "self"}], 0.0)
	return cid



# --- constraint inference (automatic relations on creation) ---

## Toolbar DOF chip for the live profile. Empty (no entities) emits dofs < 0,
## which the chip shows as "—". Anything drawn is solved, including a sketch
## just opened for edit or reloaded after part-level undo/redo.
func refresh_dof_state() -> void:
	var sm = host
	if sm.sketch == null or sm.sketch.entity_ids().is_empty():
		sm.last_dofs = -1
		sm.last_solve_status = ""
		sm.last_conflicting.clear()
		sm.last_redundant.clear()
		sm._conflict_entities.clear()
		sm.solve_updated.emit(-1, "", 0)
		return
	run_solve()



## Solve and remember diagnostics; all sketch-mode solves go through here so
## DOF coloring stays current.
func run_solve() -> Dictionary:
	var sm = host
	# An empty profile is not "fully constrained". The chip shows "—", never "OK".
	if sm.sketch == null or sm.sketch.entity_ids().is_empty():
		sm.last_dofs = -1
		sm.last_solve_status = ""
		sm.last_conflicting.clear()
		sm.last_redundant.clear()
		sm._conflict_entities.clear()
		sm.solve_updated.emit(-1, "", 0)
		return {"dofs": -1, "status": "", "residual": 0.0, "conflicting": PackedStringArray(), "redundant": PackedStringArray()}
	# Ring/handle/hex solves at x=240 DogLeg the C jaws. Hold the open-end
	# pad (x < 80) once the mouth is an elliptical_arc and ring/handle
	# geometry exists — not only while a live Ø33 circle is still in the
	# profile (hex trim can drop it), and not while the C is still a
	# closed ellipse (that froze walk-7 R15 at the unconstrained 3-point).
	var c_head = sm._ensure_tutorial_repairs()._snapshot_c_head()
	var res: Dictionary = sm.sketch.solve()
	sm.last_dofs = res["dofs"]
	sm.last_solve_status = res["status"]
	sm.last_conflicting = Array(res.get("conflicting", PackedStringArray()))
	sm.last_redundant = Array(res.get("redundant", PackedStringArray()))
	# F1-c: failed solves write named state + ids onto CommandBus.failure_log.
	# Redundant-while-Success stays off the log (ok() is still true).
	if str(res.get("status", "")) == "failed" and sm.has_method("_ensure_command_bus"):
		var bus: CommandBus = sm._ensure_command_bus()
		if bus != null:
			bus.note_kernel("sketch.solve", res)
	sm._conflict_entities.clear()
	for cid in sm.last_conflicting:
		var cinfo: Dictionary = sm.sketch.constraint_info(str(cid))
		for ref in cinfo.get("refs", []):
			sm._conflict_entities[str(ref["entity"])] = true
	sm.solve_updated.emit(sm.last_dofs, sm.last_solve_status, sm.last_conflicting.size())
	# Use the Diagnostics bound at UI build. Do not _ensure_command_bus on
	# the success path — that rebinds the input queue and drops wall-press
	# / °-label hits (topic_labels).
	var diag = _Diagnostics.current
	if diag != null:
		var failed = str(sm.last_solve_status) == "failed" or sm.last_conflicting.size() > 0
		if failed:
			diag.ingest_solve(sm)
		elif str(diag.named_state) != "":
			var st := str(diag.named_state)
			if st in ["Inconsistent", "Didn't converge", "Redundant", "Too many unknowns", "Under-defined"]:
				diag.clear()
	# A Converged leftover above 1e-6 is not applied. Snap coincident line
	# ends so a 2×40 mm rectangle still closes for contour chips.
	if sm.last_solve_status == "failed":
		_weld_coincident_line_ends()
	if not c_head.is_empty():
		sm._ensure_tutorial_repairs()._restore_c_head_geometry(c_head)
	elif sm._c_head_armed or not sm._c_pad_golden.is_empty() or sm._ensure_tutorial_repairs()._front_c_ring_present():
		sm._ensure_tutorial_repairs()._ensure_c_pad_recipe()
	if live_auto_define:
		_add_live_weak_dims()
	return res


func set_auto_define_live(on: bool) -> void:
	live_auto_define = on
	if on:
		_add_live_weak_dims()
		run_solve()
		host.status.emit("Auto-define live — weak dims; type a value to strengthen")
	else:
		host.status.emit("Auto-define off")


func _add_live_weak_dims() -> int:
	var sm = host
	if sm.view == null or sm.view.doc == null:
		return 0
	if not sm.view.doc.has_method("add_weak_dims"):
		return 0
	return int(sm.view.doc.add_weak_dims())


func auto_define() -> int:
	var sm = host
	if sm.sketch == null:
		return 0
	if not live_auto_define:
		set_auto_define_live(true)
		return _add_live_weak_dims()
	var n = 0
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(cid)
		if info.get("weak", false):
			if sm.sketch.set_constraint_weak(cid, false):
				n += 1
	run_solve()
	sm._redraw()
	var conflicts = sm.last_conflicting.size()
	if conflicts > 0:
		sm.status.emit("Auto-define promoted %d — %d conflict(s) in What's Wrong" % [n, conflicts])
	else:
		sm.status.emit("Auto-define promoted %d dim(s) — DOF %d" % [n, sm.last_dofs])
	return n



func promote_propose(verb: String = "parallel") -> String:
	var sm = host
	if sm.sketch == null:
		return ""
	var want = verb.trim_suffix("?")
	var lines: Array = []
	for eid in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(eid)
		if str(info.get("type", "")) == "line":
			lines.append({"id": eid, "start": info["start"], "end": info["end"]})
	for i in range(lines.size()):
		for j in range(i + 1, lines.size()):
			var da: Vector2 = (lines[i]["end"] as Vector2) - (lines[i]["start"] as Vector2)
			var db: Vector2 = (lines[j]["end"] as Vector2) - (lines[j]["start"] as Vector2)
			if da.length() < 1e-6 or db.length() < 1e-6:
				continue
			var la = da.length()
			var lb = db.length()
			da = da.normalized()
			db = db.normalized()
			var dot = absf(da.dot(db))
			var match_verb = ""
			if want == "parallel" and dot > 0.98:
				match_verb = "parallel"
			elif want == "perpendicular" and dot < 0.15:
				if _entity_has_driving_angle(str(lines[i]["id"])) \
						or _entity_has_driving_angle(str(lines[j]["id"])):
					continue
				match_verb = "perpendicular"
			elif want == "equal" and la > 1e-6 and lb > 1e-6 and absf(la - lb) / maxf(la, lb) < 0.05:
				match_verb = "equal"
			if match_verb == "":
				continue
			var refs = [
				{"entity": lines[i]["id"], "role": "self"},
				{"entity": lines[j]["id"], "role": "self"},
			]
			var cid: String = sm.sketch.add_constraint(match_verb, refs, 0.0)
			run_solve()
			sm._redraw()
			sm.status.emit("Proposed %s" % match_verb)
			return cid
	sm.status.emit("Nothing to propose")
	return ""



## On-canvas “parallel?” / “equal?” chips from the live sketch (Wave 3.9).
func propose_verbs() -> Array:
	var sm = host
	var verbs: Array = []
	if sm.sketch == null:
		return verbs
	var lines: Array = []
	for eid in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(eid)
		if str(info.get("type", "")) == "line":
			lines.append({"start": info["start"], "end": info["end"]})
	for i in range(lines.size()):
		for j in range(i + 1, lines.size()):
			var da: Vector2 = (lines[i]["end"] as Vector2) - (lines[i]["start"] as Vector2)
			var db: Vector2 = (lines[j]["end"] as Vector2) - (lines[j]["start"] as Vector2)
			if da.length() < 1e-6 or db.length() < 1e-6:
				continue
			var la = da.length()
			var lb = db.length()
			da = da.normalized()
			db = db.normalized()
			var dot = absf(da.dot(db))
			if dot > 0.98 and "parallel?" not in verbs:
				verbs.append("parallel?")
			elif dot < 0.15 and "perpendicular?" not in verbs:
				verbs.append("perpendicular?")
			if la > 1e-6 and lb > 1e-6 and absf(la - lb) / maxf(la, lb) < 0.05 \
					and "equal?" not in verbs:
				verbs.append("equal?")
	return verbs



## New line: add horizontal/vertical when near axis-aligned, and coincident
## constraints where its endpoints land on existing line endpoints.
## `pin_tangent` (Shaft Lines): a tangent plus a point-on-circle of the same
## radius is one equation twice, and PlaneGCS paints that as a redundant /
## conflicting H. Pin the contact with a construction radius perpendicular
## to the line instead of the extra distance.
## True when `eid` is named by a driving (non-weak) angle constraint.
## Inferred H/V/perpendicular must not override a typed 17° / 45°.
func _entity_has_driving_angle(eid: String) -> bool:
	var sm = host
	if sm.sketch == null or eid == "":
		return false
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(cid)
		if str(info.get("type", "")) != "angle":
			continue
		if bool(info.get("weak", false)):
			continue
		for ref in info.get("refs", []):
			if typeof(ref) == TYPE_DICTIONARY and str(ref.get("entity", "")) == eid:
				return true
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		if str(dim.get("type", "")) != "angle":
			continue
		for id in dim.get("ids", []):
			if str(id) == eid:
				return true
	return false



## Shaft Lines: keep the tangent, and pin the contact with a construction
## radius perpendicular to the line. A point-on-circle distance of the same
## radius is the same equation as the tangent once the contact is the foot of
## the perpendicular, so PlaneGCS reports one redundant and paints the H
## badges red. The far end (on the larger circle, not tangent) still gets
## `_infer_on_circle`.
func _pin_tangent_contact(lid: String, role: String, circle_id: String, p: Vector2) -> void:
	var sm = host
	if sm.sketch == null or lid == "" or circle_id == "" or sm._ensure_tutorial_repairs()._shaft_has_tangent_pin(lid, role):
		return
	var info: Dictionary = sm.sketch.entity_info(circle_id)
	if info.is_empty():
		return
	var c: Vector2 = info["center"]
	var helper: String = sm.sketch.add_line(c.x, c.y, p.x, p.y)
	if helper == "":
		return
	sm.sketch.set_construction(helper, true)
	sm.sketch.add_constraint("coincident", [
		{"entity": circle_id, "role": "center"},
		{"entity": helper, "role": "start"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": lid, "role": role},
		{"entity": helper, "role": "end"}], 0.0)
	sm.sketch.add_constraint("perpendicular", [
		{"entity": helper, "role": "self"},
		{"entity": lid, "role": "self"}], 0.0)



## Construction radii added by `_pin_tangent_contact` follow the shaft endpoint
## after a flip restore. Other construction lines (centre dimension) are left
## alone.
func _sync_tangent_pins() -> void:
	var sm = host
	if sm.sketch == null:
		return
	for id in sm.sketch.entity_ids():
		if not sm.sketch.is_construction(str(id)):
			continue
		var info: Dictionary = sm.sketch.entity_info(str(id))
		if str(info.get("type", "")) != "line":
			continue
		var bound = _tangent_pin_binding(str(id))
		if bound.is_empty():
			continue
		var cinfo: Dictionary = sm.sketch.entity_info(str(bound["circle"]))
		var linfo: Dictionary = sm.sketch.entity_info(str(bound["shaft"]))
		if cinfo.is_empty() or linfo.is_empty():
			continue
		var c: Vector2 = cinfo["center"]
		var p: Vector2 = linfo["start"] if str(bound["role"]) == "start" else linfo["end"]
		sm.sketch.set_entity_geometry(str(id), {"start": c, "end": p})



func _tangent_pin_binding(helper_id: String) -> Dictionary:
	var sm = host
	var circle_id = ""
	var shaft_id = ""
	var shaft_role = ""
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(cid)
		if str(info.get("type", "")) != "coincident":
			continue
		var refs: Array = info.get("refs", [])
		if refs.size() != 2:
			continue
		var mine: Dictionary = {}
		var other: Dictionary = {}
		if str(refs[0].get("entity", "")) == helper_id:
			mine = refs[0]
			other = refs[1]
		elif str(refs[1].get("entity", "")) == helper_id:
			mine = refs[1]
			other = refs[0]
		else:
			continue
		var oid = str(other.get("entity", ""))
		var oinfo: Dictionary = sm.sketch.entity_info(oid)
		var kind = str(oinfo.get("type", ""))
		if str(mine.get("role", "")) == "start" and str(other.get("role", "")) == "center" \
				and (kind == "circle" or kind == "arc"):
			circle_id = oid
		elif str(mine.get("role", "")) == "end" and kind == "line" \
				and str(other.get("role", "")) in ["start", "end"]:
			shaft_id = oid
			shaft_role = str(other.get("role", ""))
	if circle_id == "" or shaft_id == "":
		return {}
	return {"circle": circle_id, "shaft": shaft_id, "role": shaft_role}



## True when `entity_id` already has a constraint of `type_name`.
func _entity_has_constraint(entity_id: String, type_name: String) -> bool:
	var sm = host
	if sm.sketch == null or entity_id == "":
		return false
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(cid)
		if str(info.get("type", "")) != type_name:
			continue
		for ref in info.get("refs", []):
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			if str(ref.get("entity", "")) == entity_id:
				return true
	return false



## Lock a circle that already has a radius so a later tangent solve cannot
## translate its centre or change that radius. Contact may still slide.
func _lock_sized_circle(id: String) -> void:
	var sm = host
	if sm.sketch == null or id == "":
		return
	var info: Dictionary = sm.sketch.entity_info(id)
	if str(info.get("type", "")) != "circle":
		return
	var r = float(info.get("radius", 0.0))
	if r <= 1e-6:
		return
	if _entity_has_constraint(id, "fix"):
		return
	# A3 already pins the bosses (coincident, or a centre-to-centre distance).
	# A second Fix makes one shaft tangent redundant and paints the H badge.
	if _entity_has_constraint(id, "coincident"):
		return
	if _entity_has_constraint(id, "distance"):
		return
	# Centre only. A full Fix also locks the radius and duplicates the driving
	# radius dimension.
	sm.sketch.add_constraint("fix", [{"entity": id, "role": "center"}], 0.0)



## True when a two-point horizontal already ties these centres together.
func _centers_share_horizontal(ida: String, idb: String) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(cid)
		if str(info.get("type", "")) != "horizontal":
			continue
		var refs: Array = info.get("refs", [])
		if refs.size() < 2:
			continue
		var a = str(refs[0].get("entity", ""))
		var b = str(refs[1].get("entity", ""))
		if (a == ida and b == idb) or (a == idb and b == ida):
			return true
	return false



## Centre-distance dims use the circle.center rule. Draw-time calls are the
## other caller; both go through SketchOriginAnchor so this is not a second pin.
func _pin_circle_at_sketch_origin(id: String, center: Vector2) -> void:
	var sm = host
	SketchOriginAnchor.apply(sm.sketch, [id], "circle.center", center)



## Lock every sized circle (typed radius on the wrench bosses).
func _lock_sized_circles() -> void:
	var sm = host
	if sm.sketch == null:
		return
	for id in sm.sketch.entity_ids():
		_lock_sized_circle(id)



## Snap Distance-pinned on-circle endpoints onto the circle so the 1e-6
## chain and `_seal_tangent_bosses` both see a closed wire. Tangent is a
## mid-edge contact (AF hex, nut hole); do not drag those vertices onto
## the circle.
func _weld_on_circle_endpoints(line_id: String = "") -> void:
	var sm = host
	if sm.sketch == null:
		return
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(cid)
		if str(info.get("type", "")) != "distance":
			continue
		var refs: Array = info.get("refs", [])
		if refs.size() < 2:
			continue
		var lid = ""
		var role = ""
		var circ = ""
		for ref in refs:
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			var eid = str(ref.get("entity", ""))
			var rle = str(ref.get("role", ""))
			var einfo: Dictionary = sm.sketch.entity_info(eid)
			var et = str(einfo.get("type", ""))
			if et == "line" and (rle == "start" or rle == "end"):
				lid = eid
				role = rle
			elif (et == "circle" or et == "arc") and (rle == "center" or rle == "self"):
				circ = eid
		if lid == "" or circ == "":
			continue
		if line_id != "" and lid != line_id:
			continue
		_weld_line_role_to_circle(lid, role, circ)



func _weld_coincident_line_ends() -> void:
	var sm = host
	if sm.sketch == null:
		return
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(cid)
		if str(info.get("type", "")) != "coincident":
			continue
		var refs: Array = info.get("refs", [])
		if refs.size() < 2:
			continue
		var ends: Array = []
		for ref in refs:
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			var role = str(ref.get("role", ""))
			if role != "start" and role != "end":
				continue
			var eid = str(ref.get("entity", ""))
			var einfo: Dictionary = sm.sketch.entity_info(eid)
			if str(einfo.get("type", "")) != "line":
				continue
			ends.append({"id": eid, "role": role, "pos": einfo[role]})
		if ends.size() != 2:
			continue
		var a: Vector2 = ends[0]["pos"]
		var b: Vector2 = ends[1]["pos"]
		var gap = a.distance_to(b)
		if gap < 1e-12 or gap > SketchMode.INFER_TOL:
			continue
		var mid: Vector2 = (a + b) * 0.5
		for end in ends:
			var linfo: Dictionary = sm.sketch.entity_info(str(end["id"]))
			if str(end["role"]) == "start":
				sm.sketch.set_entity_geometry(str(end["id"]), {"start": mid, "end": linfo["end"]})
			else:
				sm.sketch.set_entity_geometry(str(end["id"]), {"start": linfo["start"], "end": mid})



func _weld_line_role_to_circle(lid: String, role: String, circ: String) -> void:
	var sm = host
	var linfo: Dictionary = sm.sketch.entity_info(lid)
	var cinfo: Dictionary = sm.sketch.entity_info(circ)
	if linfo.is_empty() or cinfo.is_empty():
		return
	var c: Vector2 = cinfo["center"]
	var rad = float(cinfo.get("radius", 0.0))
	if rad < 1e-6:
		return
	var p: Vector2 = linfo["start"] if role == "start" else linfo["end"]
	var d = p - c
	var welded: Vector2 = c + Vector2(rad, 0.0) if d.length_squared() < 1e-16 \
			else c + d.normalized() * rad
	if p.distance_to(welded) < 1e-12:
		return
	if role == "start":
		sm.sketch.set_entity_geometry(lid, {"start": welded, "end": linfo["end"]})
	else:
		sm.sketch.set_entity_geometry(lid, {"start": linfo["start"], "end": welded})



func _endpoint_on_a_circle(p: Vector2, circs: Array, tol: float) -> bool:
	var sm = host
	for circ in circs:
		if absf(p.distance_to(circ["c"]) - float(circ["r"])) <= tol:
			return true
	return false



## Status for a still-open extrude. Names the open vertex; does not offer
## Thin wall or Insert Box as the way to finish the blank.
func _open_profile_status() -> String:
	var sm = host
	var p: Variant = _open_profile_point()
	if p is Vector2:
		var v: Vector2 = p
		return "Extrude failed — open profile at (%.1f, %.1f). Close that vertex." % [v.x, v.y]
	return "Extrude failed — open profile at (0.0, 0.0). Close that vertex."



## A degree-1 endpoint, or a tangent contact on a circle that does not yet
## close the wire (only one hit). Null when the sketch is empty.
func _open_profile_point() -> Variant:
	var sm = host
	if sm.sketch == null:
		return null
	var ends: Array[Vector2] = []
	var circs: Array = []
	var segs: Array = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		match str(info.get("type", "")):
			"circle":
				circs.append({"c": info["center"], "r": float(info.get("radius", 0.0))})
			"line":
				var a: Vector2 = info["start"]
				var b: Vector2 = info["end"]
				if a.distance_to(b) > 1e-9:
					ends.append(a)
					ends.append(b)
					segs.append({"a": a, "b": b})
			"arc", "elliptical_arc":
				var pa: Vector2 = info["start"] if info.has("start") else info["center"]
				var pb: Vector2 = info["end"] if info.has("end") else info["center"]
				if pa.distance_to(pb) > 1e-9:
					ends.append(pa)
					ends.append(pb)
					segs.append({"a": pa, "b": pb})
			_:
				pass
	const TOL = 0.05
	var used = {}
	var unmatched: Array[Vector2] = []
	for i in range(ends.size()):
		if used.has(i):
			continue
		var matched = false
		for j in range(i + 1, ends.size()):
			if used.has(j):
				continue
			if ends[i].distance_to(ends[j]) <= TOL:
				used[i] = true
				used[j] = true
				matched = true
				break
		if not matched:
			unmatched.append(ends[i])
	for p in unmatched:
		if _circle_hit_count_at(p, circs, segs, maxf(TOL, 1e-4)) < 2:
			return p
	if not unmatched.is_empty():
		return unmatched[0]
	return null



static func _circle_hit_count_at(p: Vector2, circs: Array, segs: Array, tol: float) -> int:
	var best = -1
	var best_err = tol
	for i in range(circs.size()):
		if typeof(circs[i]) != TYPE_DICTIONARY:
			continue
		var err = absf(p.distance_to(circs[i]["c"]) - float(circs[i]["r"]))
		if err <= best_err:
			best_err = err
			best = i
	if best < 0:
		return 0
	var c: Vector2 = circs[best]["c"]
	var r = float(circs[best]["r"])
	var n = 0
	for s in segs:
		if typeof(s) != TYPE_DICTIONARY:
			continue
		if absf((s["a"] as Vector2).distance_to(c) - r) <= tol:
			n += 1
		if absf((s["b"] as Vector2).distance_to(c) - r) <= tol:
			n += 1
	return n



## True when the sketch's non-construction geometry forms one or more closed
## profiles (circles, closed chains, or open chains whose ends lie on a circle).
## Default chain tolerance matches contour_faces (0.05 mm). Callers that pass a
## looser tol (auto-close at 0.5 mm) keep that tolerance.
static func profile_is_closed(sk: SxSketch, tol: float = 0.05) -> bool:
	if sk == null:
		return false
	var segs: Array = []  # {a: Vector2, b: Vector2}
	var circs: Array = []  # {c: Vector2, r: float}
	var closed_prims = 0
	for id in sk.entity_ids():
		if sk.is_construction(id):
			continue
		var info: Dictionary = sk.entity_info(id)
		match str(info.get("type", "")):
			"circle":
				circs.append({"c": info["center"], "r": float(info.get("radius", 0.0))})
				closed_prims += 1
			"ellipse":
				closed_prims += 1
			"elliptical_arc":
				var pea: Vector2 = info["start"] if info.has("start") else info["center"]
				var peb: Vector2 = info["end"] if info.has("end") else info["center"]
				if pea.distance_to(peb) > 1e-9:
					segs.append({"a": pea, "b": peb, "used": false})
			"line":
				var a: Vector2 = info["start"]
				var b: Vector2 = info["end"]
				if a.distance_to(b) > 1e-9:
					segs.append({"a": a, "b": b, "used": false})
			"arc":
				# Chain the stored endpoints. Rebuilding them from angles in
				# float32 misses the line corners by more than the wire tol.
				var pa: Vector2 = info["start"] if info.has("start") else info["center"]
				var pb: Vector2 = info["end"] if info.has("end") else info["center"]
				if pa.distance_to(pb) > 1e-9:
					segs.append({"a": pa, "b": pb, "used": false})
			"spline":
				var fps: Array = info.get("fit_points", [])
				if fps.size() >= 2:
					var a2: Vector2 = fps[0]
					var b2: Vector2 = fps[fps.size() - 1]
					segs.append({"a": a2, "b": b2, "used": false})
			_:
				pass
	if segs.is_empty():
		return closed_prims > 0
	# Ends of an open chain may lie on a circle (kernel planar-split, 1e-4).
	var on_tol = maxf(tol, 1e-4)
	# Greedy-chain every unused segment. A chain is closed, or both ends sit
	# on some circle (tangent lines between the wrench bosses).
	while true:
		var seed = -1
		for i in range(segs.size()):
			if not segs[i]["used"]:
				seed = i
				break
		if seed < 0:
			break
		segs[seed]["used"] = true
		var loop_start: Vector2 = segs[seed]["a"]
		var cursor: Vector2 = segs[seed]["b"]
		var progressing = true
		while progressing and cursor.distance_to(loop_start) > tol:
			progressing = false
			for j in range(segs.size()):
				if segs[j]["used"]:
					continue
				var sa2: Vector2 = segs[j]["a"]
				var sb2: Vector2 = segs[j]["b"]
				if sa2.distance_to(cursor) <= tol:
					cursor = sb2
				elif sb2.distance_to(cursor) <= tol:
					cursor = sa2
				else:
					continue
				segs[j]["used"] = true
				progressing = true
				break
		if cursor.distance_to(loop_start) <= tol:
			continue
		# Ends on a circle close the chain only when that circle is a
		# two-hit connector (both shaft tangents). One tangent is still open.
		if _point_on_any_circle(loop_start, circs, on_tol) \
				and _point_on_any_circle(cursor, circs, on_tol) \
				and _circle_hit_count_at(loop_start, circs, segs, on_tol) >= 2 \
				and _circle_hit_count_at(cursor, circs, segs, on_tol) >= 2:
			continue
		return false
	return true



static func _point_on_any_circle(p: Vector2, circs: Array, tol: float) -> bool:
	for c in circs:
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var center: Vector2 = c["c"]
		if absf(p.distance_to(center) - float(c["r"])) <= tol:
			return true
	return false
