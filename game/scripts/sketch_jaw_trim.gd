class_name SketchJawTrim
extends RefCounted
## Tutorial-shaped opening-trim helpers, moved verbatim. Due for generic
## replacement; do not extend this file with new specials.

var host: Node


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



func is_jaw_armed() -> bool:
	var sm = host
	return sm._jaw_armed



## Rail "Jaw" button: Rectangle tool, Center Three Point variant.
func start_jaw_tool() -> void:
	var sm = host
	sm._arming_jaw = true
	sm.set_tool(SketchMode.Tool.RECT)
	sm.set_tool_variant("center_three_point")



## Line directions are defined mod 180°. Fold into (−90°, 90°] and then take
## the unsigned angle from the horizontal, so a wall read from the other end
## (−135° or 135°) records 45° and a label never carries a minus.
func _normalize_jaw_angle_rad(rad: float) -> float:
	var sm = host
	var deg = rad_to_deg(rad)
	while deg <= -180.0:
		deg += 360.0
	while deg > 180.0:
		deg -= 360.0
	if deg > 90.0:
		deg -= 180.0
	elif deg <= -90.0:
		deg += 180.0
	if deg < 0.0:
		deg = -deg
	return deg_to_rad(deg)



func _jaw_angle_from_direction(dir: Vector2) -> float:
	var sm = host
	if dir.length_squared() < 1e-12:
		return 0.0
	return rad_to_deg(_normalize_jaw_angle_rad(Vector2(1, 0).angle_to(dir)))



func _ids_are_jaw_angle(ids: Array) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	var saw_datum = false
	var saw_wall = false
	for id in ids:
		var info: Dictionary = sm.sketch.entity_info(str(id))
		if str(info.get("type", "")) != "line":
			continue
		if sm.sketch.is_construction(str(id)):
			var d: Vector2 = info["end"] - info["start"]
			if absf(d.y) <= maxf(1e-4, absf(d.x) * 1e-3):
				saw_datum = true
		else:
			saw_wall = true
	return saw_datum and saw_wall



func _dimension_is_jaw_angle(dim: Dictionary) -> bool:
	var sm = host
	if str(dim.get("callout", "")) == "jaw_angle":
		return true
	if str(dim.get("type", "")) != "angle":
		return false
	return _ids_are_jaw_angle(dim.get("ids", []))



## Move each wall/cutter hit along its wall onto the line through the cap
## centre along the cutter. Width is unchanged for parallel jaw sides.
func _snap_jaw_hits_through_centre(walls: Array, cc: Vector2, cutter_dir: Vector2) -> void:
	var sm = host
	if walls.size() != 2 or cutter_dir.length_squared() < 1e-12:
		return
	var cd = cutter_dir.normalized()
	for w in walls:
		var hit: Vector2 = w["hit"]
		var keep: Vector2 = w["keep"]
		var wd: Vector2 = keep - hit
		if wd.length_squared() < 1e-12:
			wd = keep - cc
		if wd.length_squared() < 1e-12:
			continue
		w["hit"] = sm._ensure_trim()._line_line_intersect(hit, wd, cc, cd)



func _add_keep_side_arc(center: Vector2, radius: float, p0: Vector2, p1: Vector2, keep_dir: Vector2) -> String:
	var sm = host
	var a0 = (p0 - center).angle()
	var a1 = (p1 - center).angle()
	var mid = (a0 + a1) * 0.5
	if a1 < a0:
		mid += PI
	if Vector2.from_angle(mid).dot(keep_dir) < 0.0:
		var swap = a0
		a0 = a1
		a1 = swap
	var arc_id: String = sm.sketch.add_arc(center.x, center.y, radius, a0, a1)
	sm._ensure_draw()._set_arc_ends(arc_id, center, radius, a0, a1)
	return arc_id



func _dirs_within_deg(a: Vector2, b: Vector2, deg: float) -> bool:
	var sm = host
	if a.length_squared() < 1e-12 or b.length_squared() < 1e-12:
		return false
	return absf(a.normalized().dot(b.normalized())) >= cos(deg_to_rad(deg))



func _longest_profile_dir() -> Vector2:
	var sm = host
	var best = Vector2.ZERO
	var best_len = 0.0
	if sm.sketch == null:
		return best
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var d: Vector2 = info["end"] - info["start"]
		var L = d.length()
		if L > best_len:
			best_len = L
			best = d
	return best


func _jaw_cap_circle(a: Vector2, b: Vector2) -> Dictionary:
	var sm = host
	var best: Dictionary = {}
	var best_r = 0.0
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "circle":
			continue
		var c: Vector2 = info["center"]
		var r = float(info.get("radius", 0.0))
		if _jaw_cutter_crosses_disc(c, r, a, b) and r > best_r:
			best = {"id": id, "center": c, "radius": r}
			best_r = r
	if not best.is_empty():
		return best
	for mc in sm._ensure_trim()._model_circles():
		var c2: Vector2 = mc["center"]
		var r2 = float(mc["radius"])
		if _jaw_cutter_crosses_disc(c2, r2, a, b) and r2 > best_r:
			best = {"id": "", "center": c2, "radius": r2}
			best_r = r2
	return best


const JAW_CUTTER_MAX_RIM_FRACTION = 0.9



func _jaw_cutter_crosses_disc(c: Vector2, r: float, a: Vector2, b: Vector2) -> bool:
	var sm = host
	if r < 1e-6:
		return false
	if SketchGeom.point_line_distance(c, a, b) > JAW_CUTTER_MAX_RIM_FRACTION * r:
		return false
	return SketchGeom.point_segment_distance(c, a, b) <= r + 1.0



func _jaw_no_cap_status(a: Vector2, b: Vector2) -> String:
	var sm = host
	var best_r = 0.0
	var best_d = INF
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "circle":
			continue
		var r = float(info.get("radius", 0.0))
		if r > best_r:
			best_r = r
			best_d = SketchGeom.point_line_distance(info["center"], a, b)
	for mc in sm._ensure_trim()._model_circles():
		var r2 = float(mc["radius"])
		if r2 > best_r:
			best_r = r2
			best_d = SketchGeom.point_line_distance(mc["center"], a, b)
	if best_r < 1e-6:
		return "Trim failed — no head circle: redraw the Ø45 head circle on this sketch"
	return "Trim failed — the centreline is %.1f mm from the Ø%.0f head centre (limit %.1f mm): draw it closer to the head centre" % [
			best_d, best_r * 2.0, JAW_CUTTER_MAX_RIM_FRACTION * best_r]



## Two similar-length parallel profile lines that are not collinear.
## A long regular-Line cutter must not steal the jaw direction from the walls.
func _jaw_long_sides() -> Array:
	var sm = host
	if sm.sketch == null:
		return []
	var lines: Array = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info["start"]
		var b: Vector2 = info["end"]
		var d = b - a
		var L = d.length()
		if L < 1.0:
			continue
		# Shaft Lines carry a tangent pin and are ~200 mm. A 20 mm jaw wall
		# may also pick up Tangent to the head circle; those stay walls.
		if sm._ensure_constrain()._entity_has_constraint(id, "tangent") and L > 80.0:
			continue
		lines.append({"id": id, "a": a, "b": b, "len": L, "dir": d})
	var best: Array = []
	var best_score = 0.0
	for i in range(lines.size()):
		for j in range(i + 1, lines.size()):
			var li: Dictionary = lines[i]
			var lj: Dictionary = lines[j]
			var di: Vector2 = li["dir"]
			var dj: Vector2 = lj["dir"]
			if not _dirs_within_deg(di, dj, 2.0):
				continue
			var n = Vector2(-di.y, di.x)
			if n.length_squared() < 1e-12:
				continue
			n = n.normalized()
			if absf(((lj["a"] as Vector2) - (li["a"] as Vector2)).dot(n)) < 1.0:
				continue
			var l1 = float(li["len"])
			var l2 = float(lj["len"])
			var mx = maxf(l1, l2)
			if mx < 1e-6:
				continue
			var score = minf(l1, l2) * (minf(l1, l2) / mx)
			if score > best_score:
				best_score = score
				best = [li, lj]
	return best



func _jaw_profile_dir() -> Vector2:
	var sm = host
	var sides = _jaw_long_sides()
	if sides.size() == 2:
		return (sides[0]["b"] as Vector2) - (sides[0]["a"] as Vector2)
	return _longest_profile_dir()



## Proper segment-segment intersection, or null.
func _segment_intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Variant:
	var sm = host
	var r = b - a
	var s = d - c
	var denom = r.x * s.y - r.y * s.x
	if absf(denom) < 1e-9:
		return null
	var t = ((c.x - a.x) * s.y - (c.y - a.y) * s.x) / denom
	var u = ((c.x - a.x) * r.y - (c.y - a.y) * r.x) / denom
	if t < -1e-4 or t > 1.0 + 1e-4 or u < -1e-4 or u > 1.0 + 1e-4:
		return null
	return a + r * t



func _cutter_crosses_both_sides(a: Vector2, b: Vector2, sides: Array) -> bool:
	var sm = host
	if sides.size() != 2:
		return false
	return _segment_intersect(a, b, sides[0]["a"], sides[0]["b"]) != null \
			and _segment_intersect(a, b, sides[1]["a"], sides[1]["b"]) != null



## True when the cutter crosses the interior of both long sides (not a cap
## that only meets them at the rectangle corners).
func _cutter_crosses_both_side_interiors(a: Vector2, b: Vector2, sides: Array) -> bool:
	var sm = host
	if sides.size() != 2:
		return false
	return _side_interior_hit(a, b, sides[0]["a"], sides[0]["b"]) \
			and _side_interior_hit(a, b, sides[1]["a"], sides[1]["b"])



func _side_interior_hit(cut_a: Vector2, cut_b: Vector2, side_a: Vector2, side_b: Vector2) -> bool:
	var sm = host
	var r = cut_b - cut_a
	var s = side_b - side_a
	var denom = r.x * s.y - r.y * s.x
	if absf(denom) < 1e-9:
		return false
	var t = ((side_a.x - cut_a.x) * s.y - (side_a.y - cut_a.y) * s.x) / denom
	var u = ((side_a.x - cut_a.x) * r.y - (side_a.y - cut_a.y) * r.x) / denom
	return t >= -1e-4 and t <= 1.0 + 1e-4 and u > 0.005 and u < 0.995



func _jaw_aabb_expanded(sides: Array, pad: float) -> Rect2:
	var sm = host
	var mn = Vector2(INF, INF)
	var mx = Vector2(-INF, -INF)
	for s in sides:
		mn = mn.min(s["a"]).min(s["b"])
		mx = mx.max(s["a"]).max(s["b"])
	return Rect2(mn - Vector2(pad, pad), (mx - mn) + Vector2(pad, pad) * 2.0)



## True when this line is a jaw cutter candidate: crosses both long sides,
## or runs along the jaw inside the jaw box.
func _line_is_jaw_cutter_candidate(a: Vector2, b: Vector2, sides: Array) -> bool:
	var sm = host
	if sides.size() != 2:
		return false
	var dir: Vector2 = sides[0]["b"] - sides[0]["a"]
	if _cutter_crosses_both_sides(a, b, sides):
		return true
	var mid = (a + b) * 0.5
	return _dirs_within_deg(b - a, dir, 2.0) and _jaw_aabb_expanded(sides, 2.0).has_point(mid)



func _jaw_cutter_for_click(pos2: Vector2) -> Dictionary:
	var sm = host
	var sides = _jaw_long_sides()
	var jaw_dir = _jaw_profile_dir()
	var best: Dictionary = {}
	var best_d = INF
	var side_ids = {}
	for s in sides:
		side_ids[str(s["id"])] = true
	if sides.size() == 2:
		for id in sm.sketch.entity_ids():
			if sm._ensure_draw()._is_angle_datum_line(id) or side_ids.has(str(id)):
				continue
			var info: Dictionary = sm.sketch.entity_info(id)
			if str(info.get("type", "")) != "line":
				continue
			var a: Vector2 = info["start"]
			var b: Vector2 = info["end"]
			if jaw_dir.length_squared() > 1e-8 and _dirs_within_deg(b - a, jaw_dir, 2.0):
				continue
			var is_con = sm.sketch.is_construction(id)
			var crosses = false
			if is_con:
				crosses = _cutter_crosses_both_sides(a, b, sides)
			else:
				# Interiors only: a slot-wall + at the origin is a full-side
				# cross but not a mouth cutter (sx037). Walk 1 A9 Line across
				# the jaw hits the 0.02–0.98 band; corner jitter uses 0.005.
				crosses = _cutter_crosses_both_side_interiors(a, b, sides)
			if not crosses:
				continue
			var d = SketchGeom.point_segment_distance(pos2, a, b)
			if d < best_d:
				best_d = d
				best = {"id": id, "a": a, "b": b}
	if not best.is_empty() and _jaw_click_reaches_cutter(pos2, best_d, sides):
		return best
	# Include along-jaw construction so _trim_open_jaw can name the leftover.
	return sm._ensure_trim()._nearest_construction_line(pos2, 40.0)



func _jaw_click_reaches_cutter(pos2: Vector2, cutter_d: float, sides: Array) -> bool:
	var sm = host
	if cutter_d <= 40.0:
		return true
	if sides.size() != 2:
		return false
	for s in sides:
		if SketchGeom.point_segment_distance(pos2, s["a"], s["b"]) <= SketchMode.PICK_TOLERANCE * 2.0:
			return true
	return _jaw_aabb_expanded(sides, 8.0).has_point(pos2)



## When the pointer is on the cutter, discard the shaft-side cap (closer to
## the origin) so a drag across the line still opens the wrench jaw.
func _jaw_discard_side_on_cutter(origin_a: Vector2, normal: Vector2) -> float:
	var sm = host
	var sides = _jaw_long_sides()
	if sides.size() != 2:
		return 0.0
	var jaw_dir: Vector2 = (sides[0]["b"] as Vector2) - (sides[0]["a"] as Vector2)
	var across = Vector2(-jaw_dir.y, jaw_dir.x)
	var side_ids = {}
	for s in sides:
		side_ids[str(s["id"])] = true
	var best_dist = INF
	var best_sign = 0.0
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id) or side_ids.has(str(id)):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var s: Vector2 = info["start"]
		var e: Vector2 = info["end"]
		if not _dirs_within_deg(e - s, across, 15.0):
			continue
		var ss = (s - origin_a).dot(normal)
		var es = (e - origin_a).dot(normal)
		if ss * es < 0.0:
			continue
		var d = ((s + e) * 0.5).length()
		if d < best_dist:
			best_dist = d
			best_sign = 1.0 if (ss + es) > 0.0 else -1.0
	return best_sign



## True when Power Trim is aimed at an ellipse / remaining elliptical arc.
func _ellipse_under_trim(pos2: Vector2) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	var hit = sm._ensure_click_targets()._nearest_entity_at(pos2)
	if hit == "":
		return false
	var kind = str(sm.sketch.entity_info(hit).get("type", ""))
	return kind == "ellipse" or kind == "elliptical_arc"



## Click on one side of a construction centreline: drop that half, keep the
## other, close it with a floor on the cutter and the keep-side arc of the
## circle centred on the cutter. The Ø10 (centre far from the cutter) stays.
func _profile_has_type(kind: String) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) == kind:
			return true
	return false



func _trim_open_jaw(pos2: Vector2) -> bool:
	var sm = host
	# Jaw mouth trim is two long parallel walls plus a centreline. A tangent
	# path circle (hex key) is ordinary trim-to-closest, not this opener.
	# An ellipse under the pointer is the spanner C, not a wrench-jaw opener.
	if _ellipse_under_trim(pos2):
		return false
	# Spanner C is an elliptical arc; the pliers jaw opener has none. With
	# the C present, Power Trim at Ø33 is hex 12-point, not a mouth cut.
	if _profile_has_type("elliptical_arc") or _profile_has_type("ellipse"):
		return false
	var sides = _jaw_long_sides()
	if sides.size() != 2:
		return false
	# C jaws at the origin plus a CL through Ø33 at x=240 used to steal hex
	# Power Trim: the opener saw the 17° pair as walls and Ø33 as the head.
	var near_wall = false
	for side in sides:
		var wa: Vector2 = side["a"]
		var wb: Vector2 = side["b"]
		if SketchGeom.point_segment_distance(pos2, wa, wb) <= 40.0:
			near_wall = true
			break
	if not near_wall:
		return false
	# After the mouth is open the cutter is gone. A later Trim on the walls
	# must not fall through to kernel trim (that reports a plain "Trimmed").
	if _jaw_ids_alive():
		sm._ensure_snap_infer()._hide_infer_hint()
		sm.status.emit("Jaw is already open — nothing left to trim here")
		return true
	var cutter = _jaw_cutter_for_click(pos2)
	if cutter.is_empty():
		return false
	var a: Vector2 = cutter["a"]
	var b: Vector2 = cutter["b"]
	var dir = b - a
	if dir.length() < 1e-6:
		return false
	dir = dir.normalized()
	var normal = Vector2(-dir.y, dir.x)
	const EPS = 0.05
	const CAP_DEG = 2.0
	var long_dir = _jaw_profile_dir()
	if long_dir.length_squared() > 1e-8 and _dirs_within_deg(dir, long_dir, CAP_DEG):
		if sm.sketch.is_construction(str(cutter["id"])):
			sm.status.emit("Trim failed — the construction line nearest your click runs along the jaw (from %.1f,%.1f to %.1f,%.1f); draw a centreline across the jaw or delete the along-jaw line" % [a.x, a.y, b.x, b.y])
			return true
		# Profile along the walls is ordinary trim (sx037 + across a slot),
		# not the leftover-centreline refusal.
		return false
	var cap = _jaw_cap_circle(a, b)
	if cap.is_empty():
		if sm.sketch.is_construction(str(cutter["id"])):
			sm.status.emit(_jaw_no_cap_status(a, b))
			return true
		return false
	var side = (pos2 - a).dot(normal)
	if absf(side) < 1e-4:
		side = _jaw_discard_side_on_cutter(a, normal)
	if absf(side) < 1e-4:
		# Pointer is on the cutter: do not kernel-trim the line (that shortens
		# it and then the jaw can no longer open). A later sample of the same
		# Power Trim stroke still opens the jaw once it leaves the line.
		return true
	var discard = 1.0 if side > 0.0 else -1.0
	var cc: Vector2 = cap["center"]
	# The mouth is the side of the cutter away from the head centre (the stub
	# past the rim). Dragging Trim across that stub must cut the same opening
	# as dragging the shaft side. A cutter through the centre keeps the click.
	var center_side = (cc - a).dot(normal)
	if absf(center_side) > 0.05:
		discard = 1.0 if center_side > 0.0 else -1.0
	var keep_dir = normal * (-discard)
	var cr: float = float(cap["radius"])
	var circ_id: String = str(cap["id"])
	var to_delete: Array[String] = []
	var walls: Array = []
	for id in sm.sketch.entity_ids():
		if id == str(cutter["id"]) or sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var s: Vector2 = info["start"]
		var e: Vector2 = info["end"]
		var side_dir = e - s
		var is_cap = _dirs_within_deg(side_dir, dir, CAP_DEG)
		var ss = (s - a).dot(normal)
		var es = (e - a).dot(normal)
		var s_disc = ss * discard > EPS
		var e_disc = es * discard > EPS
		var s_keep = ss * discard < -EPS
		var e_keep = es * discard < -EPS
		# Shaft lines (longer than the cutter) sit entirely on one side of a
		# head-mouth cutter. They are not the discarded jaw half.
		var shaft_like = side_dir.length() > a.distance_to(b) * 1.25
		if is_cap:
			# Caps stay off the wall list even when a slight skew puts their
			# endpoints on opposite sides of the cutter.
			if (s_disc or absf(ss) <= EPS) and (e_disc or absf(es) <= EPS) and (s_disc or e_disc):
				if not shaft_like:
					to_delete.append(id)
			elif s_keep and e_keep and not shaft_like:
				to_delete.append(id)
			continue
		if (s_disc or absf(ss) <= EPS) and (e_disc or absf(es) <= EPS) and (s_disc or e_disc):
			if not shaft_like:
				to_delete.append(id)
			continue
		if s_keep and e_keep:
			if not shaft_like:
				to_delete.append(id)
			continue
		if not ((s_disc and e_keep) or (e_disc and s_keep) or (absf(ss) <= EPS and e_keep) \
				or (absf(es) <= EPS and s_keep)):
			continue
		var hit = sm._ensure_trim()._line_cross_cutter(s, e, a, normal)
		var keep_pt: Vector2 = s if ss * discard < es * discard else e
		walls.append({"id": id, "hit": hit, "keep": keep_pt})
	if walls.size() != 2:
		if sm.sketch.is_construction(str(cutter["id"])):
			sm.status.emit("Trim failed — the construction line nearest your click runs along the jaw (from %.1f,%.1f to %.1f,%.1f); draw a centreline across the jaw or delete the along-jaw line" % [a.x, a.y, b.x, b.y])
			return true
		return false
	# Typed width/angle win over the geometry the snap is about to move.
	# Capture from the live records that name the short side / a wall+datum;
	# if the jaw was never labelled, round the current measure to 1e-4.
	var wall_ids = {}
	for w in walls:
		wall_ids[str(w["id"])] = true
	var drop_ids = {}
	for id in to_delete:
		drop_ids[str(id)] = true
	var jaw_width = 0.0
	var have_width = false
	var jaw_angle = 0.0
	var have_angle = false
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		if str(dim.get("callout", "")) == "jaw_width":
			jaw_width = float(dim.get("value", 0.0))
			have_width = true
			break
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		var dtype = str(dim.get("type", ""))
		var dids: Array = dim.get("ids", [])
		if dtype == "distance" and not have_width:
			for id in dids:
				if drop_ids.has(str(id)):
					jaw_width = float(dim.get("value", 0.0))
					have_width = true
					break
		elif dtype == "angle" and not have_angle:
			var names_wall = false
			var names_datum = false
			for id in dids:
				if wall_ids.has(str(id)):
					names_wall = true
				if sm._ensure_draw()._is_angle_datum_line(str(id)):
					names_datum = true
			if names_wall or names_datum:
				jaw_angle = float(dim.get("value", 0.0))
				have_angle = true
	if not have_width:
		jaw_width = walls[0]["hit"].distance_to(walls[1]["hit"])
	jaw_width = snappedf(jaw_width, 0.01)
	if not have_angle:
		var md: Vector2 = walls[0]["keep"] - walls[0]["hit"]
		if md.length_squared() < 1e-12:
			md = keep_dir
		jaw_angle = snappedf(Vector2(1, 0).angle_to(md), 1e-4)
	if jaw_width < 0.1:
		jaw_width = 10.0
	var wall_along = Vector2.from_angle(jaw_angle)
	if wall_along.dot(keep_dir) < 0.0:
		wall_along = -wall_along
	# An offset cutter (leftover retry, >15% of radius) still caps on this
	# circle. The midpoint constraint wants the floor through `cc`; apply
	# that geometrically so DogLeg cannot leave the floor on the offset
	# line (checker u=3 / floor-from-u=10).
	_snap_jaw_hits_through_centre(walls, cc, dir)
	for w in walls:
		var hit: Vector2 = w["hit"]
		var keep: Vector2 = sm._ensure_trim()._ray_circle_point(hit, wall_along, cc, cr)
		w["keep"] = keep
		sm.sketch.set_entity_geometry(str(w["id"]), {"start": hit, "end": keep})
	for id in to_delete:
		sm.sketch.remove_entity(id)
	var h0: Vector2 = walls[0]["hit"]
	var h1: Vector2 = walls[1]["hit"]
	var k0: Vector2 = walls[0]["keep"]
	var k1: Vector2 = walls[1]["keep"]
	var w0: Vector2 = walls[0]["keep"] - walls[0]["hit"]
	if w0.length_squared() > 1e-8:
		var fdir = Vector2(-w0.y, w0.x).normalized()
		var across: Vector2 = walls[1]["hit"] - walls[0]["hit"]
		if fdir.dot(across) < 0.0:
			fdir = -fdir
		var half = jaw_width * 0.5
		if half < 0.1:
			half = 10.0
		h0 = cc - fdir * half
		h1 = cc + fdir * half
		walls[0]["hit"] = h0
		walls[1]["hit"] = h1
		for w in walls:
			var hit2: Vector2 = w["hit"]
			var keep2: Vector2 = sm._ensure_trim()._ray_circle_point(hit2, wall_along, cc, cr)
			w["keep"] = keep2
			sm.sketch.set_entity_geometry(str(w["id"]), {"start": hit2, "end": keep2})
		k0 = walls[0]["keep"]
		k1 = walls[1]["keep"]
	var floor_id: String = sm.sketch.add_line(h0.x, h0.y, h1.x, h1.y)
	var arc_id = _add_keep_side_arc(cc, cr, k0, k1, keep_dir)
	_weld_jaw_profile(floor_id, walls, arc_id)
	sm._jaw_floor_id = floor_id
	sm._jaw_arc_id = arc_id
	sm._jaw_wall_ids.clear()
	for w in walls:
		sm._jaw_wall_ids.append(str(w["id"]))
	if circ_id != "":
		sm.sketch.remove_entity(circ_id)
	var anchor = sm._ensure_trim()._lock_projected_circle(cc, cr)
	if anchor != "":
		sm.sketch.add_constraint("concentric", [
			{"entity": arc_id, "role": "center"},
			{"entity": anchor, "role": "center"}], 0.0)
	var arc_rad_cid: String = sm.sketch.add_constraint(
			"radius", [{"entity": arc_id, "role": "self"}], cr)
	sm._ensure_dimension_values()._record_dimension("radius", [arc_id], cr, arc_rad_cid)
	var width = jaw_width
	var dist_cid: String = sm.sketch.add_constraint("distance", [
		{"entity": floor_id, "role": "start"},
		{"entity": floor_id, "role": "end"}], width)
	sm._ensure_dimension_values()._record_dimension("distance", [floor_id], width, dist_cid, "jaw_width")
	sm.sketch.add_constraint("midpoint", [
		{"entity": arc_id, "role": "center"},
		{"entity": floor_id, "role": "self"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": str(walls[0]["id"]), "role": "start"},
		{"entity": floor_id, "role": "start"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": str(walls[1]["id"]), "role": "start"},
		{"entity": floor_id, "role": "end"}], 0.0)
	var ainfo: Dictionary = sm.sketch.entity_info(arc_id)
	var a_start: Vector2 = ainfo["start"]
	var w0_role = "start" if k0.distance_to(a_start) <= k1.distance_to(a_start) else "end"
	var w1_role = "end" if w0_role == "start" else "start"
	sm.sketch.add_constraint("coincident", [
		{"entity": str(walls[0]["id"]), "role": "end"},
		{"entity": arc_id, "role": w0_role}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": str(walls[1]["id"]), "role": "end"},
		{"entity": arc_id, "role": w1_role}], 0.0)
	sm.sketch.add_constraint("perpendicular", [
		{"entity": str(walls[0]["id"]), "role": "self"},
		{"entity": floor_id, "role": "self"}], 0.0)
	if not sm._ensure_constrain()._entity_has_constraint(str(walls[0]["id"]), "parallel"):
		sm.sketch.add_constraint("parallel", [
			{"entity": str(walls[0]["id"]), "role": "self"},
			{"entity": str(walls[1]["id"]), "role": "self"}], 0.0)
	var ang = jaw_angle
	# The rectangle already drives this wall. A second angle is a second 45°
	# and a redundant solve. Keep the one the user edited; it is the one
	# Save restores. Add a constraint only when the wall has none.
	var ang_cid = ""
	for cid in sm.sketch.constraint_ids():
		var cinfo: Dictionary = sm.sketch.constraint_info(str(cid))
		if cinfo.is_empty() or str(cinfo.get("type", "")) != "angle":
			continue
		for ref in cinfo.get("refs", []):
			if typeof(ref) == TYPE_DICTIONARY and wall_ids.has(str(ref.get("entity", ""))):
				ang_cid = str(cid)
				break
		if ang_cid != "":
			break
	if ang_cid == "":
		var hx: String = sm.sketch.add_line(cc.x - 8.0, cc.y, cc.x + 8.0, cc.y)
		sm.sketch.set_construction(hx, true)
		sm._angle_datum_lines[hx] = true
		sm.sketch.add_constraint("horizontal", [{"entity": hx, "role": "self"}], 0.0)
		ang_cid = sm.sketch.add_constraint("angle", [
			{"entity": hx, "role": "self"},
			{"entity": str(walls[0]["id"]), "role": "self"}], ang)
		sm._ensure_dimension_values()._record_dimension("angle", [hx, str(walls[0]["id"])], _normalize_jaw_angle_rad(ang), ang_cid, "jaw_angle")
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "circle" or sm.sketch.is_construction(id):
			continue
		if (info["center"] as Vector2).distance_to(Vector2.ZERO) > 1.0:
			continue
		var hole_r = float(info.get("radius", 1.0))
		if not sm._ensure_constrain()._entity_has_constraint(id, "radius"):
			var hole_cid: String = sm.sketch.add_constraint(
					"radius", [{"entity": id, "role": "self"}], hole_r)
			sm._ensure_dimension_values()._record_dimension("radius", [id], hole_r, hole_cid)
		var oanchor = sm._ensure_trim()._lock_projected_circle(Vector2.ZERO, maxf(hole_r, 1.0))
		if oanchor != "":
			sm.sketch.add_constraint("concentric", [
				{"entity": id, "role": "center"},
				{"entity": oanchor, "role": "center"}], 0.0)
	_drop_stale_dimensions()
	# One label per fact: drop any other floor-width or wall-angle record
	# that survived because a wall kept its id.
	var kept_dims: Array = []
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		var keep_type = str(dim.get("type", ""))
		var keep_ids: Array = dim.get("ids", [])
		var keep_cid = str(dim.get("cid", ""))
		if keep_type == "distance":
			var names_floor = false
			for id in keep_ids:
				if str(id) == floor_id:
					names_floor = true
					break
			if names_floor and keep_cid != dist_cid:
				continue
		elif keep_type == "angle":
			var names_keep_wall = false
			for id in keep_ids:
				if wall_ids.has(str(id)):
					names_keep_wall = true
					break
			if names_keep_wall and keep_cid != ang_cid:
				continue
		kept_dims.append(dim)
	sm.dimensions = kept_dims
	var cutter_id = str(cutter["id"])
	if cutter_id != "" and not sm.sketch.is_construction(cutter_id) \
			and not sm.sketch.entity_info(cutter_id).is_empty():
		sm.sketch.remove_entity(cutter_id)
	sm.run_solve()
	var winfo: Dictionary = sm.sketch.entity_info(str(walls[0]["id"]))
	var finfo: Dictionary = sm.sketch.entity_info(floor_id)
	if not winfo.is_empty() and not finfo.is_empty():
		var wd: Vector2 = (winfo["end"] as Vector2) - (winfo["start"] as Vector2)
		var fd: Vector2 = (finfo["end"] as Vector2) - (finfo["start"] as Vector2)
		if wd.length_squared() > 1e-12 and fd.length_squared() > 1e-12:
			if absf(wd.normalized().dot(fd.normalized())) > 0.0009:
				sm.run_solve()
	_weld_jaw_profile(floor_id, walls, arc_id)
	sm._undo_note("Trim")
	_drop_stale_dimensions()
	sm._coincident_keep.clear()
	var empty_ids: Array[String] = []
	sm._ensure_click_targets()._set_selected(empty_ids)
	sm._redraw()
	sm._ensure_contour()._redraw_selected()
	sm._trim_jaw_done_in_drag = true
	sm._ensure_snap_infer()._hide_infer_hint()
	# Pre-trim region picks ([0,1] on the face) skip seal at Extrude and
	# leave the Ø45 head uncut (AF 40.3). Empty = all closed regions.
	var chrome = sm._sketch_chrome()
	if chrome != null and chrome.has_method("_restore_contour_selection"):
		chrome._restore_contour_selection([])
	sm.status.emit("Trimmed open jaw")
	return true



## CCW sweep from start to end, in (0, 2π]. The profile builder uses that
## sweep as the bulge, so the angles have to name the same points.
func _jaw_ccw_angles(center: Vector2, p_start: Vector2, p_end: Vector2) -> Vector2:
	var sm = host
	var sa = (p_start - center).angle()
	var ea = (p_end - center).angle()
	var sweep = wrapf(ea - sa, 0.0, TAU)
	if sweep < 1e-6:
		sweep = TAU
	return Vector2(sa, sa + sweep)



## Arc start/end and the wall/floor corners must be the same points. Angle
## reconstruction in float32 drifts past the 1e-6 wire tolerance.
func _weld_jaw_profile(floor_id: String, walls: Array, arc_id: String) -> void:
	var sm = host
	if sm.sketch == null or arc_id == "" or floor_id == "" or walls.size() != 2:
		return
	var ainfo: Dictionary = sm.sketch.entity_info(arc_id)
	if ainfo.is_empty():
		return
	var pa: Vector2 = ainfo["start"]
	var pb: Vector2 = ainfo["end"]
	var w0: Vector2 = walls[0]["keep"]
	var w1: Vector2 = walls[1]["keep"]
	var s0 = pa if w0.distance_to(pa) + w1.distance_to(pb) <= w0.distance_to(pb) + w1.distance_to(pa) else pb
	var s1 = pb if s0 == pa else pa
	var h0: Vector2 = walls[0]["hit"]
	var h1: Vector2 = walls[1]["hit"]
	sm.sketch.set_entity_geometry(str(walls[0]["id"]), {"start": h0, "end": s0})
	sm.sketch.set_entity_geometry(str(walls[1]["id"]), {"start": h1, "end": s1})
	sm.sketch.set_entity_geometry(floor_id, {"start": h0, "end": h1})
	var center: Vector2 = ainfo["center"]
	# CCW from the wall-matched ends is the long way around the head when the
	# mouth is the short cap. That bulge cuts the head down to the wall tips
	# (231×31 instead of 232.5×45). Keep the minor sweep, and retarget the
	# coincident roles so the next solve does not flip the bulge back.
	var ang = _jaw_ccw_angles(center, s0, s1)
	var sweep = wrapf(ang.y - ang.x, 0.0, TAU)
	if sweep > PI:
		ang = _jaw_ccw_angles(center, s1, s0)
		var swapped: Vector2 = s0
		s0 = s1
		s1 = swapped
	sm.sketch.set_entity_geometry(arc_id, {
		"start": s0,
		"end": s1,
		"start_angle": ang.x,
		"end_angle": ang.y,
	})
	_rebind_arc_wall_ends(arc_id, walls)



## Point each arc end at the wall tip it actually sits on. A minor-sweep swap
## changes which end is start; leaving the old coincident roles makes the
## next solve walk the bulge the long way around the head.
func _rebind_arc_wall_ends(arc_id: String, walls: Array) -> void:
	var sm = host
	if sm.sketch == null or walls.size() != 2 or not sm.sketch.has_method("constraint_ids"):
		return
	var ainfo: Dictionary = sm.sketch.entity_info(arc_id)
	if ainfo.is_empty():
		return
	var start: Vector2 = ainfo["start"]
	var endp: Vector2 = ainfo["end"]
	var ids: PackedStringArray = sm.sketch.constraint_ids()
	for cid in ids:
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		if info.is_empty() or str(info.get("type", "")) != "coincident":
			continue
		var refs: Array = info.get("refs", [])
		var names_end = false
		for ref in refs:
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			if str(ref.get("entity", "")) == arc_id and str(ref.get("role", "")) in ["start", "end"]:
				names_end = true
				break
		if names_end:
			sm.sketch.remove_constraint(str(cid))
	var w0 = str(walls[0]["id"])
	var w1 = str(walls[1]["id"])
	var e0: Vector2 = sm.sketch.entity_info(w0)["end"]
	var start_on_w0 = start.distance_to(e0) <= endp.distance_to(e0)
	sm.sketch.add_constraint("coincident", [
		{"entity": arc_id, "role": "start" if start_on_w0 else "end"},
		{"entity": w0, "role": "end"}], 0.0)
	sm.sketch.add_constraint("coincident", [
		{"entity": arc_id, "role": "end" if start_on_w0 else "start"},
		{"entity": w1, "role": "end"}], 0.0)



## Delete a leftover full circle that is concentric with a jaw arc trim
## already added (same centre and radius within 0.5 mm). The arc is the cap.
## The Ø10 hole at the origin is not concentric with that arc.
func _drop_circles_concentric_with_jaw_arcs() -> void:
	var sm = host
	if sm.sketch == null:
		return
	var arcs: Array = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "arc":
			continue
		arcs.append({
			"c": info["center"],
			"r": float(info.get("radius", 0.0)),
		})
	if arcs.is_empty():
		return
	var to_drop: Array[String] = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "circle":
			continue
		var c: Vector2 = info["center"]
		var r = float(info.get("radius", 0.0))
		for arc in arcs:
			if c.distance_to(arc["c"]) <= 0.5 and absf(r - float(arc["r"])) <= 0.5:
				to_drop.append(id)
				break
	for id in to_drop:
		sm.sketch.remove_entity(id)



## Re-weld the last trimmed jaw after an extrude-time solve. Float drift
## from DogLeg can open the 1e-6 joints between the floor, walls, and arc.
## Snap line ends onto nearby arc / elliptical-arc ends so a 0.05 mm gap
## (the open-profile weld) does not leave the C or handle strip open.
func _weld_nearby_curve_joints(tol: float = 0.05) -> void:
	var sm = host
	if sm.sketch == null:
		return
	var curves: Array = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "arc" and kind != "elliptical_arc":
			continue
		if not info.has("start") or not info.has("end"):
			continue
		curves.append({"id": id, "a": info["start"], "b": info["end"]})
	if curves.is_empty():
		return
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var s: Vector2 = info["start"]
		var e: Vector2 = info["end"]
		var ns = s
		var ne = e
		var changed = false
		for curve in curves:
			if s.distance_to(curve["a"]) <= tol and s.distance_to(curve["a"]) > 1e-9:
				ns = curve["a"]
				changed = true
			elif s.distance_to(curve["b"]) <= tol and s.distance_to(curve["b"]) > 1e-9:
				ns = curve["b"]
				changed = true
			if e.distance_to(curve["a"]) <= tol and e.distance_to(curve["a"]) > 1e-9:
				ne = curve["a"]
				changed = true
			elif e.distance_to(curve["b"]) <= tol and e.distance_to(curve["b"]) > 1e-9:
				ne = curve["b"]
				changed = true
		if changed:
			sm.sketch.set_entity_geometry(id, {"start": ns, "end": ne})



func _jaw_loop_present() -> bool:
	var sm = host
	_discover_jaw_entities()
	return sm._jaw_floor_id != "" and sm._jaw_arc_id != "" and sm._jaw_wall_ids.size() == 2



func _reweld_jaw_profile() -> void:
	var sm = host
	if sm.sketch == null:
		return
	_discover_jaw_entities()
	if sm._jaw_floor_id == "" or sm._jaw_arc_id == "" or sm._jaw_wall_ids.size() != 2:
		return
	if sm.sketch.entity_info(sm._jaw_floor_id).is_empty() \
			or sm.sketch.entity_info(sm._jaw_arc_id).is_empty():
		return
	var finfo: Dictionary = sm.sketch.entity_info(sm._jaw_floor_id)
	var walls: Array = []
	for wid in sm._jaw_wall_ids:
		var winfo: Dictionary = sm.sketch.entity_info(wid)
		if winfo.is_empty() or str(winfo.get("type", "")) != "line":
			return
		var s: Vector2 = winfo["start"]
		var e: Vector2 = winfo["end"]
		var f0: Vector2 = finfo["start"]
		var f1: Vector2 = finfo["end"]
		var s_floor = minf(s.distance_to(f0), s.distance_to(f1))
		var e_floor = minf(e.distance_to(f0), e.distance_to(f1))
		var hit = s if s_floor <= e_floor else e
		var keep = e if s_floor <= e_floor else s
		walls.append({"id": wid, "hit": hit, "keep": keep})
	_weld_jaw_profile(sm._jaw_floor_id, walls, sm._jaw_arc_id)



## Recover floor / wall / arc ids when trim stored them, or find the only
## non-construction jaw loop (one arc, two walls on its ends, one floor).
func _discover_jaw_entities() -> void:
	var sm = host
	if sm.sketch == null:
		return
	if _jaw_ids_alive():
		return
	sm._jaw_floor_id = ""
	sm._jaw_arc_id = ""
	sm._jaw_wall_ids.clear()
	var arc_id = ""
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		if str(sm.sketch.entity_info(id).get("type", "")) == "arc":
			arc_id = id
			break
	if arc_id == "":
		return
	var ainfo: Dictionary = sm.sketch.entity_info(arc_id)
	var a0: Vector2 = ainfo["start"]
	var a1: Vector2 = ainfo["end"]
	var walls: Array[String] = []
	var floor_id = ""
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id) or id == arc_id:
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var s: Vector2 = info["start"]
		var e: Vector2 = info["end"]
		var on_arc = s.distance_to(a0) <= 0.5 or s.distance_to(a1) <= 0.5 \
				or e.distance_to(a0) <= 0.5 or e.distance_to(a1) <= 0.5
		if on_arc:
			walls.append(id)
		else:
			# Candidate floor: both ends near the non-arc ends of the walls.
			if floor_id == "":
				floor_id = id
	if walls.size() != 2:
		return
	if floor_id == "" or not _line_joins_walls(floor_id, walls):
		floor_id = _find_floor_for_walls(walls)
	if floor_id == "":
		return
	sm._jaw_arc_id = arc_id
	sm._jaw_floor_id = floor_id
	sm._jaw_wall_ids = walls



func _jaw_ids_alive() -> bool:
	var sm = host
	if sm.sketch == null or sm._jaw_floor_id == "" or sm._jaw_arc_id == "" \
			or sm._jaw_wall_ids.size() != 2:
		return false
	if sm.sketch.entity_info(sm._jaw_floor_id).is_empty():
		return false
	if sm.sketch.entity_info(sm._jaw_arc_id).is_empty():
		return false
	for wid in sm._jaw_wall_ids:
		if sm.sketch.entity_info(wid).is_empty():
			return false
	return true



func _line_joins_walls(floor_id: String, walls: Array[String]) -> bool:
	var sm = host
	var finfo: Dictionary = sm.sketch.entity_info(floor_id)
	if finfo.is_empty():
		return false
	var f0: Vector2 = finfo["start"]
	var f1: Vector2 = finfo["end"]
	var hits = 0
	for wid in walls:
		var winfo: Dictionary = sm.sketch.entity_info(wid)
		if winfo.is_empty():
			continue
		var s: Vector2 = winfo["start"]
		var e: Vector2 = winfo["end"]
		if s.distance_to(f0) <= 0.5 or s.distance_to(f1) <= 0.5 \
				or e.distance_to(f0) <= 0.5 or e.distance_to(f1) <= 0.5:
			hits += 1
	return hits == 2



func _find_floor_for_walls(walls: Array[String]) -> String:
	var sm = host
	if walls.size() != 2:
		return ""
	var ends: Array[Vector2] = []
	for wid in walls:
		var winfo: Dictionary = sm.sketch.entity_info(wid)
		if winfo.is_empty():
			return ""
		ends.append(winfo["start"])
		ends.append(winfo["end"])
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		if walls.has(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var s: Vector2 = info["start"]
		var e: Vector2 = info["end"]
		var s_hit = false
		var e_hit = false
		for p in ends:
			if s.distance_to(p) <= 0.5:
				s_hit = true
			if e.distance_to(p) <= 0.5:
				e_hit = true
		if s_hit and e_hit:
			return id
	return ""



## Names the entity that still opens the wire. One sentence with
## `breaks the chain` so a refused cut is inspectable.
func _chain_breaker_status() -> String:
	var sm = host
	var p: Variant = sm._ensure_constrain()._open_profile_point()
	var breaker_id = ""
	var breaker_type = "entity"
	if p is Vector2:
		var pt: Vector2 = p
		var best = 1.0e9
		for id in sm.sketch.entity_ids():
			if sm.sketch.is_construction(id):
				continue
			var info: Dictionary = sm.sketch.entity_info(id)
			var kind = str(info.get("type", ""))
			var pts: Array = []
			match kind:
				"line", "arc":
					pts = [info.get("start", Vector2.ZERO), info.get("end", Vector2.ZERO)]
				_:
					continue
			for q in pts:
				if typeof(q) != TYPE_VECTOR2:
					continue
				var d = pt.distance_to(q)
				if d < best:
					best = d
					breaker_id = id
					breaker_type = kind
		if breaker_id != "":
			return "%s at (%.1f, %.1f) breaks the chain — delete or trim it" % [
				breaker_type.capitalize(), pt.x, pt.y]
		return "open profile at (%.1f, %.1f) breaks the chain" % [pt.x, pt.y]
	return "open profile breaks the chain"



## Lines that end on a circle turn that circle into a hole when the planar
## split also uses it as the outer cap. Keep the outer arc — the cap away
## from the lines — and drop the full circle so the boss stays solid.
func _seal_tangent_bosses() -> void:
	var sm = host
	if sm.sketch == null:
		return
	var circles: Array = []
	var lines: Array = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		match str(info.get("type", "")):
			"circle":
				circles.append({
					"id": id,
					"c": info["center"],
					"r": float(info.get("radius", 0.0)),
				})
			"line":
				lines.append({
					"id": id,
					"a": info["start"],
					"b": info["end"],
				})
	if circles.is_empty() or lines.size() < 2:
		return
	for circ in circles:
		var c: Vector2 = circ["c"]
		var rad: float = float(circ["r"])
		if rad < 1e-6:
			continue
		var hits: Array = []
		for ln in lines:
			for role in ["a", "b"]:
				var p: Vector2 = ln[role]
				if absf(p.distance_to(c) - rad) > SketchMode.INFER_TOL:
					continue
				var other: Vector2 = ln["b"] if role == "a" else ln["a"]
				# Stadium bosses (wrench Ø45 chord + Ø20 tangent). A lone
				# chord (spanner handle on Ø33, far end on the ellipse) stays
				# a circle so the ring remains a hole.
				if not _far_end_on_other_circle(other, c, circles, SketchMode.INFER_TOL):
					continue
				hits.append({
					"p": p,
					"other": other,
					"line": str(ln["id"]),
					"role": "start" if role == "a" else "end",
				})
		if hits.size() < 2:
			continue
		var h0: Dictionary = hits[0]
		var h1: Dictionary = hits[1]
		var best: float = (h0["p"] as Vector2).distance_to(h1["p"])
		for i in range(hits.size()):
			for j in range(i + 1, hits.size()):
				var d: float = (hits[i]["p"] as Vector2).distance_to(hits[j]["p"])
				if d > best:
					best = d
					h0 = hits[i]
					h1 = hits[j]
		var shaft: Vector2 = ((h0["other"] as Vector2) + (h1["other"] as Vector2)) * 0.5
		var away = c - shaft
		if away.length_squared() < 1e-8:
			away = Vector2.RIGHT
		var through = c + away.normalized() * rad
		var p0: Vector2 = h0["p"]
		var p1: Vector2 = h1["p"]
		var a0 = (p0 - c).angle()
		var a1 = (p1 - c).angle()
		var at = (through - c).angle()
		if not _angle_in_sweep(a0, a1, at):
			var swap = a0
			a0 = a1
			a1 = swap
			var sp: Vector2 = p0
			p0 = p1
			p1 = sp
			var sh: Dictionary = h0
			h0 = h1
			h1 = sh
		var arc_id: String = sm.sketch.add_arc(c.x, c.y, rad, a0, a1)
		sm._ensure_draw()._set_arc_ends(arc_id, c, rad, a0, a1)
		var ainfo: Dictionary = sm.sketch.entity_info(arc_id)
		var as_: Vector2 = ainfo["start"]
		var ae: Vector2 = ainfo["end"]
		var l0: Dictionary = sm.sketch.entity_info(str(h0["line"]))
		var l1: Dictionary = sm.sketch.entity_info(str(h1["line"]))
		if str(h0["role"]) == "start":
			sm.sketch.set_entity_geometry(str(h0["line"]), {"start": as_, "end": l0["end"]})
		else:
			sm.sketch.set_entity_geometry(str(h0["line"]), {"start": l0["start"], "end": as_})
		l1 = sm.sketch.entity_info(str(h1["line"]))
		if str(h1["role"]) == "start":
			sm.sketch.set_entity_geometry(str(h1["line"]), {"start": ae, "end": l1["end"]})
		else:
			sm.sketch.set_entity_geometry(str(h1["line"]), {"start": l1["start"], "end": ae})
		sm.sketch.add_constraint("radius", [{"entity": arc_id, "role": "self"}], rad)
		sm.sketch.add_constraint("coincident", [
			{"entity": str(h0["line"]), "role": str(h0["role"])},
			{"entity": arc_id, "role": "start"}], 0.0)
		sm.sketch.add_constraint("coincident", [
			{"entity": str(h1["line"]), "role": str(h1["role"])},
			{"entity": arc_id, "role": "end"}], 0.0)
		sm.sketch.remove_entity(str(circ["id"]))



## True when `other` lies on a different circle than `self_c` (the far boss
## of a two-circle stadium). Chord hits whose far end is not on a circle
## (handle on Ø33) must not seal.
func _far_end_on_other_circle(other: Vector2, self_c: Vector2, circles: Array, tol: float) -> bool:
	var sm = host
	for circ in circles:
		if typeof(circ) != TYPE_DICTIONARY:
			continue
		var oc: Vector2 = circ["c"]
		if oc.distance_to(self_c) <= tol:
			continue
		if absf(other.distance_to(oc) - float(circ["r"])) <= tol:
			return true
	return false



func _angle_in_sweep(start: float, end_a: float, target: float) -> bool:
	var sm = host
	var sweep = fposmod(end_a - start, TAU)
	var rel = fposmod(target - start, TAU)
	return rel <= sweep + 1e-4



func _drop_stale_dimensions() -> void:
	var sm = host
	var live = {}
	for id in sm.sketch.entity_ids():
		live[str(id)] = true
	var kept: Array = []
	for dim in sm.dimensions:
		if typeof(dim) != TYPE_DICTIONARY:
			continue
		var ok = true
		for id in dim.get("ids", []):
			if not live.has(str(id)):
				ok = false
				break
		if ok:
			kept.append(dim)
	sm.dimensions = kept



## Kept for jaw-cutter replacement. Do not call from Line/Centerline commit:
## rung 7 needs the horizontal CL and the 17° construction together.
func _delete_other_non_datum_construction_lines() -> void:
	var sm = host
	if sm.sketch == null:
		return
	var to_drop: Array[String] = []
	for id in sm.sketch.entity_ids():
		if not sm.sketch.is_construction(id):
			continue
		if sm._angle_datum_lines.has(id):
			continue
		if str(sm.sketch.entity_info(id).get("type", "")) != "line":
			continue
		to_drop.append(id)
	for id in to_drop:
		sm.sketch.remove_entity(id)



## When a new centreline is a jaw cutter, drop the previous leftover cutter
## (along-jaw or an earlier offset). Angle-datum lines and the rung 7 CL / 17°
## construction are not cutter candidates, so they stay.
func _drop_replaced_jaw_cutter_construction(keep_id: String) -> void:
	var sm = host
	if sm.sketch == null or keep_id == "":
		return
	var sides = _jaw_long_sides()
	if sides.size() != 2:
		return
	var keep_info: Dictionary = sm.sketch.entity_info(keep_id)
	if str(keep_info.get("type", "")) != "line":
		return
	if not _line_is_jaw_cutter_candidate(keep_info["start"], keep_info["end"], sides):
		return
	var drop: Array[String] = []
	for id in sm.sketch.entity_ids():
		if id == keep_id or sm._angle_datum_lines.has(id):
			continue
		if not sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		if _line_is_jaw_cutter_candidate(info["start"], info["end"], sides):
			drop.append(id)
	for id in drop:
		sm.sketch.remove_entity(id)



func _append_jaw_preview(im: ImmediateMesh, tip: Vector2) -> void:
	var sm = host
	if sm._tool_points.is_empty():
		return
	var ctr: Vector2 = sm._tool_points[0]
	var along: Vector2
	var half_w: float
	if sm._tool_points.size() == 1:
		along = tip - ctr
		# A pointer still on the centre used to draw nothing (and surface_end
		# with zero vertices). Keep a 1.5 mm half-length and half-width.
		if along.length() < SketchMode.JAW_PREVIEW_MIN_HALF_W_MM:
			along = Vector2(SketchMode.JAW_PREVIEW_MIN_HALF_W_MM, 0.0) if along.length() <= 1e-6 \
					else along.normalized() * SketchMode.JAW_PREVIEW_MIN_HALF_W_MM
		half_w = maxf(along.length() * SketchMode.JAW_PREVIEW_ASPECT, SketchMode.JAW_PREVIEW_MIN_HALF_W_MM)
	else:
		along = sm._tool_points[1] - ctr
		if along.length() <= 1e-6:
			sm._ensure_draw()._append_preview_seg(im, ctr, tip)
			return
		var n0 = Vector2(-along.y, along.x).normalized()
		half_w = maxf(absf((tip - ctr).dot(n0)), SketchMode.JAW_PREVIEW_MIN_HALF_W_MM)
	var dir = along.normalized()
	var nrm = Vector2(-dir.y, dir.x)
	var u = dir * along.length()
	var v = nrm * half_w
	var ra = ctr - u - v
	var rb = ctr + u - v
	var rc = ctr + u + v
	var rd = ctr - u + v
	sm._ensure_draw()._append_preview_seg(im, ra, rb)
	sm._ensure_draw()._append_preview_seg(im, rb, rc)
	sm._ensure_draw()._append_preview_seg(im, rc, rd)
	sm._ensure_draw()._append_preview_seg(im, rd, ra)
