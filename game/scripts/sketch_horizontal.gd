class_name SketchHorizontal
extends RefCounted
## Horizontal relation: lines, or two endpoints (the R20 hook).
## sketch_mode.constrain calls apply; it does not branch on entity kind.


## True when the current selection can take a Horizontal constraint.
static func offers(sketch, ids: Array, roles: Array) -> bool:
	if sketch == null or ids.is_empty():
		return false
	if ids.size() == 1:
		return str(sketch.entity_info(ids[0]).get("type", "")) == "line"
	var pair := _endpoint_pair(ids, roles)
	if pair.size() >= 2:
		return true
	return false


static func apply(sketch, ids: Array, roles: Array) -> String:
	if sketch == null or ids.is_empty():
		return ""
	if _any_endpoint(roles):
		var pair := _endpoint_pair(ids, roles)
		if pair.size() >= 2:
			return str(sketch.add_constraint("horizontal", pair, 0.0))
		return ""
	var cid := ""
	for id in ids:
		if str(sketch.entity_info(id).get("type", "")) == "line":
			cid = str(sketch.add_constraint("horizontal", [{"entity": id, "role": "self"}], 0.0))
	return cid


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
