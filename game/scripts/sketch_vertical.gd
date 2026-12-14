class_name SketchVertical
extends RefCounted
## Vertical relation: lines, endpoint pairs, or two circle centres.
## sketch_mode.constrain calls apply; it does not branch on entity kind.


const CENTRE_KINDS := ["circle", "arc"]


## True when the current selection can take a Vertical constraint.
static func offers(sketch, ids: Array, roles: Array) -> bool:
	if sketch == null or ids.is_empty():
		return false
	if ids.size() == 1:
		var role := str(roles[0]) if roles.size() >= 1 else "self"
		return role != "self"
	var pair := _endpoint_pair(ids, roles)
	if pair.size() >= 2:
		return true
	# Walk 5 A12 film 015-A12.png: Ø130 + Ø10 + a leftover still need V.
	return _circle_pair(sketch, ids).size() >= 2


static func apply(sketch, ids: Array, roles: Array) -> String:
	if sketch == null or ids.is_empty():
		return ""
	if _any_endpoint(roles):
		var pair := _endpoint_pair(ids, roles)
		if pair.size() >= 2:
			return PolygonPose.vertical_pair(sketch, pair[0], pair[1])
		# One hex vertex: do not fall through to "this line is vertical",
		# which rotates the loop (rung04_vertical one-endpoint refuse).
		return ""
	var circ := _circle_pair(sketch, ids)
	if circ.size() >= 2:
		return str(sketch.add_constraint("vertical", [
			{"entity": circ[0], "role": "center"},
			{"entity": circ[1], "role": "center"}], 0.0))
	var cid := ""
	for id in ids:
		if str(sketch.entity_info(id).get("type", "")) == "line":
			cid = str(sketch.add_constraint("vertical", [{"entity": id, "role": "self"}], 0.0))
	return cid


## First two circle/arc ids. Extra lines/dims (walk 5 A12) are ignored.
static func _circle_pair(sketch, ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		if str(sketch.entity_info(id).get("type", "")) in CENTRE_KINDS:
			out.append(id)
			if out.size() == 2:
				break
	return out


## Walk 4 A5 after-fix film `build/films/walk4-vertical-after/008-A5.png`:
## two hex vertices sit on the inscribed circle, so Select also keeps the
## circle. Vertical still uses the two endpoint roles.
static func _endpoint_pair(ids: Array, roles: Array) -> Array:
	var out: Array = []
	var n := mini(ids.size(), roles.size())
	for i in n:
		var role := str(roles[i])
		if role == "start" or role == "end":
			out.append({"entity": ids[i], "role": role})
			if out.size() == 2:
				break
	return out


static func _any_endpoint(roles: Array) -> bool:
	for role in roles:
		var r := str(role)
		if r == "start" or r == "end":
			return true
	return false
