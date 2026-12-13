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
	if ids.size() != 2:
		return false
	return _both(sketch, ids, CENTRE_KINDS)


static func apply(sketch, ids: Array, roles: Array) -> String:
	if sketch == null or ids.is_empty():
		return ""
	if _any_endpoint(roles):
		var pair := _endpoint_pair(ids, roles)
		if pair.size() >= 2:
			return PolygonPose.vertical_pair(sketch, pair[0], pair[1])
		return ""
	if ids.size() == 2 and _both(sketch, ids, CENTRE_KINDS):
		return str(sketch.add_constraint("vertical", [
			{"entity": ids[0], "role": "center"},
			{"entity": ids[1], "role": "center"}], 0.0))
	var cid := ""
	for id in ids:
		if str(sketch.entity_info(id).get("type", "")) == "line":
			cid = str(sketch.add_constraint("vertical", [{"entity": id, "role": "self"}], 0.0))
	return cid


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


static func _both(sketch, ids: Array, kinds: Array) -> bool:
	for id in ids:
		if str(sketch.entity_info(id).get("type", "")) not in kinds:
			return false
	return true
