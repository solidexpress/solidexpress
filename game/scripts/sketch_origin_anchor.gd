class_name SketchOriginAnchor
extends RefCounted
## Pins a centre-drawn shape that already sits on the sketch origin.
## One RULES row per tool. Callers pass the tool key; they do not branch.


const ORIGIN_PIN_TOL := 0.5

## tool → lock. `enabled` is the opt-in column: a suite whose DOF must stay
## free turns that row off instead of growing a special case in sketch_mode.
const RULES: Array[Dictionary] = [
	{"tool": "rect.center", "lock": "diagonal", "enabled": true},
	{"tool": "circle.center", "lock": "centre", "enabled": true},
	{"tool": "polygon.af", "lock": "centre", "enabled": true},
	{"tool": "ellipse", "lock": "centre", "enabled": true},
]


static func apply(sketch, entity_ids: Array, tool_key: String, centre: Vector2) -> void:
	if sketch == null or centre.length() > ORIGIN_PIN_TOL:
		return
	for row in RULES:
		if str(row.get("tool", "")) != tool_key:
			continue
		if not bool(row.get("enabled", true)):
			return
		match str(row.get("lock", "")):
			"diagonal":
				_lock_rect(sketch, entity_ids)
			"centre":
				_lock_centre(sketch, entity_ids)
		return


## Line from the sketch origin: Fix+coincident so a later DogLeg cannot
## translate the axis (walk 6 Exit Sketch saved y=−5.68 and opened the loop).
static func pin_vertex_at_origin(sketch, line_id: String = "") -> void:
	if sketch == null:
		return
	var best_id := ""
	var best_role := ""
	var best := ORIGIN_PIN_TOL * ORIGIN_PIN_TOL
	var ids: Array = sketch.entity_ids() if line_id == "" else [line_id]
	for raw in ids:
		var id := str(raw)
		var info: Dictionary = sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		for role in ["start", "end"]:
			var p: Vector2 = info[role]
			var d := p.length_squared()
			if d <= best:
				best = d
				best_id = id
				best_role = role
	if best_id == "":
		return
	# Prefer an existing origin point (centre rect / circle). Do not mint a
	# new construction point: snap tests count entity_ids() and treat that
	# extra point as a third entity.
	var origin := _find_origin_point(sketch)
	if origin != "":
		if not _already_coincident(sketch, best_id, origin):
			sketch.add_constraint("coincident", [
				{"entity": origin, "role": "self"},
				{"entity": best_id, "role": best_role}], 0.0)
		return
	if _has_any_fix(sketch):
		return
	# Pin only that vertex. Fix-self froze the whole line so Horizontal
	# could not flatten a sloped origin edge (ui_tests quad).
	sketch.add_constraint("fix", [{"entity": best_id, "role": best_role}], 0.0)


## Construction CL that passes through the origin (neither end on it):
## point-on-line so a leftover start-to-start length cannot translate the
## axis. film_spanner Dim 17 typed into the mm spin minted 17 mm between
## the H and 17° CL starts (click 22→23); the 17° CL then missed origin
## and Mirror's axis_17() pick left selected=[] (click 55).
static func pin_line_through_origin(sketch, line_id: String) -> void:
	if sketch == null or line_id == "":
		return
	if not sketch.is_construction(line_id):
		return
	var info: Dictionary = sketch.entity_info(line_id)
	if str(info.get("type", "")) != "line":
		return
	var a: Vector2 = info["start"]
	var b: Vector2 = info["end"]
	var d: Vector2 = b - a
	var len2 := d.length_squared()
	if len2 < 1e-12:
		return
	var t := -a.dot(d) / len2
	if t < -0.05 or t > 1.05:
		return
	var on: Vector2 = a + d * t
	if on.length() > ORIGIN_PIN_TOL:
		return
	var origin := _ensure_origin_point(sketch)
	if origin == "":
		return
	if _already_point_on_line(sketch, origin, line_id):
		return
	sketch.add_constraint("point_on_line", [
		{"entity": origin, "role": "self"},
		{"entity": line_id, "role": "self"}], 0.0)


## Construction diagonal through opposite corners. Its midpoint is the
## origin anchor, same idea as the jaw's centre pin, so the profile stays
## one loop.
static func _lock_rect(sketch, entity_ids: Array) -> void:
	var ends: Array = []
	for raw in entity_ids:
		var id := str(raw)
		var info: Dictionary = sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		ends.append({"id": id, "role": "start", "p": info["start"]})
		ends.append({"id": id, "role": "end", "p": info["end"]})
	var best := -1.0
	var ia := -1
	var ib := -1
	for i in ends.size():
		for j in range(i + 1, ends.size()):
			var d: float = (ends[i]["p"] as Vector2).distance_to(ends[j]["p"])
			if d > best:
				best = d
				ia = i
				ib = j
	if ia < 0 or best < 1e-6:
		return
	var a: Dictionary = ends[ia]
	var b: Dictionary = ends[ib]
	var pa: Vector2 = a["p"]
	var pb: Vector2 = b["p"]
	var diag: String = sketch.add_line(pa.x, pa.y, pb.x, pb.y)
	if diag == "":
		return
	sketch.set_construction(diag, true)
	sketch.add_constraint("coincident", [
		{"entity": str(a["id"]), "role": str(a["role"])},
		{"entity": diag, "role": "start"}], 0.0)
	sketch.add_constraint("coincident", [
		{"entity": str(b["id"]), "role": str(b["role"])},
		{"entity": diag, "role": "end"}], 0.0)
	var anchor := _ensure_origin_point(sketch)
	if anchor == "":
		return
	sketch.add_constraint("midpoint", [
		{"entity": anchor, "role": "self"},
		{"entity": diag, "role": "self"}], 0.0)


## Circle/ellipse: fix or coincident the centre. Loop (AF hex): origin point
## only; the inscribed construction circle pins the loop, without a diagonal.
static func _lock_centre(sketch, entity_ids: Array) -> void:
	if entity_ids.is_empty():
		return
	var info: Dictionary = sketch.entity_info(str(entity_ids[0]))
	var kind := str(info.get("type", ""))
	if kind == "circle" or kind == "ellipse" or kind == "elliptical_arc":
		_lock_circle(sketch, entity_ids)
		return
	_ensure_origin_point(sketch)


## Centre-only fix, or coincident to an origin anchor that already exists.
## A centre-distance dimension must not invent that point (T14). Ellipse at
## the origin always coincidents to an origin point (tutorial); Fix-on-center
## used to return an id and not hold.
static func _lock_circle(sketch, entity_ids: Array) -> void:
	if entity_ids.is_empty():
		return
	var id := str(entity_ids[0])
	var kind := str(sketch.entity_info(id).get("type", ""))
	if kind == "ellipse" or kind == "elliptical_arc":
		var origin := _ensure_origin_point(sketch)
		if origin == "":
			if not _has_constraint(sketch, id, "fix"):
				sketch.add_constraint("fix", [{"entity": id, "role": "center"}], 0.0)
			return
		if _already_coincident(sketch, id, origin):
			return
		sketch.add_constraint("coincident", [
			{"entity": id, "role": "center"},
			{"entity": origin, "role": "self"}], 0.0)
		return
	var anchor := _find_origin_point(sketch)
	if anchor == "":
		if not _has_constraint(sketch, id, "fix"):
			sketch.add_constraint("fix", [{"entity": id, "role": "center"}], 0.0)
		return
	if _already_coincident(sketch, id, anchor):
		return
	sketch.add_constraint("coincident", [
		{"entity": id, "role": "center"},
		{"entity": anchor, "role": "self"}], 0.0)


static func _ensure_origin_point(sketch) -> String:
	var found := _find_origin_point(sketch)
	if found != "":
		return found
	var origin: String = sketch.add_point(0.0, 0.0)
	if origin == "":
		return ""
	sketch.set_construction(origin, true)
	sketch.add_constraint("fix", [{"entity": origin, "role": "self"}], 0.0)
	return origin


static func _find_origin_point(sketch) -> String:
	for id in sketch.entity_ids():
		var info: Dictionary = sketch.entity_info(id)
		if str(info.get("type", "")) != "point" or not sketch.is_construction(id):
			continue
		if not _has_constraint(sketch, str(id), "fix"):
			continue
		var pos: Vector2 = info.get("position", Vector2.INF)
		if pos.length() <= ORIGIN_PIN_TOL:
			return str(id)
	return ""


static func _has_any_fix(sketch) -> bool:
	for cid in sketch.constraint_ids():
		if str(sketch.constraint_info(cid).get("type", "")) == "fix":
			return true
	return false


static func _has_constraint(sketch, entity_id: String, type_name: String) -> bool:
	if entity_id == "":
		return false
	for cid in sketch.constraint_ids():
		var info: Dictionary = sketch.constraint_info(cid)
		if str(info.get("type", "")) != type_name:
			continue
		for ref in info.get("refs", []):
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			if str(ref.get("entity", "")) == entity_id:
				return true
	return false


static func _already_point_on_line(sketch, point_id: String, line_id: String) -> bool:
	for cid in sketch.constraint_ids():
		var info: Dictionary = sketch.constraint_info(cid)
		if str(info.get("type", "")) != "point_on_line":
			continue
		var refs: Array = info.get("refs", [])
		if refs.size() != 2:
			continue
		var a := str(refs[0].get("entity", ""))
		var b := str(refs[1].get("entity", ""))
		if (a == point_id and b == line_id) or (a == line_id and b == point_id):
			return true
	return false


static func _already_coincident(sketch, id: String, anchor: String) -> bool:
	for cid in sketch.constraint_ids():
		var info: Dictionary = sketch.constraint_info(cid)
		if str(info.get("type", "")) != "coincident":
			continue
		var refs: Array = info.get("refs", [])
		if refs.size() != 2:
			continue
		var a := str(refs[0].get("entity", ""))
		var b := str(refs[1].get("entity", ""))
		if (a == id and b == anchor) or (a == anchor and b == id):
			return true
	return false
