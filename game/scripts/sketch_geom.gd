class_name SketchGeom
extends RefCounted
## Segment and rect distances. Zero-length segments measure to the first endpoint
## (Geometry2D / Geometry3D do the same).


static func point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


## Distance to a kernel polyline (spline samples). Empty / one-point → INF.
static func polyline_distance(p: Vector2, pts: Array) -> float:
	if pts.size() < 2:
		return INF if pts.is_empty() else p.distance_to(pts[0] as Vector2)
	var best := INF
	for i in range(pts.size() - 1):
		best = minf(best, point_segment_distance(p, pts[i] as Vector2, pts[i + 1] as Vector2))
	return best


static func polyline_closest(p: Vector2, pts: Array) -> Vector2:
	if pts.is_empty():
		return p
	if pts.size() == 1:
		return pts[0] as Vector2
	var best := p
	var best_d := INF
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i] as Vector2
		var b: Vector2 = pts[i + 1] as Vector2
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(q)
		if d < best_d:
			best_d = d
			best = q
	return best


## Perpendicular distance to the infinite line through `a` and `b`.
static func point_line_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len := ab.length()
	if len < 1e-9:
		return p.distance_to(a)
	return absf((p - a).cross(ab)) / len


## Power Trim pick: on the segment, or a short overflow past an end that is
## not already on a cutting curve (same rule as kernel click_hits_trim_line).
static func trim_line_pick_distance(p: Vector2, a: Vector2, b: Vector2,
		on_mm: float = 3.0, overflow_mm: float = 25.0,
		start_on_curve: bool = false, end_on_curve: bool = false) -> float:
	var perp := point_line_distance(p, a, b)
	if perp > on_mm:
		return point_segment_distance(p, a, b)
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 1e-12:
		return p.distance_to(a)
	var t := (p - a).dot(ab) / len2
	if t >= 0.0 and t <= 1.0:
		return perp
	var past := p.distance_to(a) if t < 0.0 else p.distance_to(b)
	var blocked := start_on_curve if t < 0.0 else end_on_curve
	if past <= overflow_mm and not blocked:
		return perp
	return point_segment_distance(p, a, b)


static func point_rect_distance(p: Vector2, rect: Rect2) -> float:
	var c := Vector2(
		clampf(p.x, rect.position.x, rect.end.x),
		clampf(p.y, rect.position.y, rect.end.y))
	return p.distance_to(c)


static func segment_rect_distance(a: Vector2, b: Vector2, rect: Rect2) -> float:
	if rect.has_point(a) or rect.has_point(b):
		return 0.0
	var corners: Array[Vector2] = [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	]
	for i in corners.size():
		if Geometry2D.segment_intersects_segment(a, b, corners[i], corners[(i + 1) % corners.size()]) != null:
			return 0.0
	var best := point_rect_distance(a, rect)
	best = minf(best, point_rect_distance(b, rect))
	for c in corners:
		best = minf(best, point_segment_distance(c, a, b))
	return best


static func closest_point_on_segment_3d(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(p, a, b)


static func point_segment_distance_3d(p: Vector3, a: Vector3, b: Vector3) -> float:
	return p.distance_to(closest_point_on_segment_3d(p, a, b))
