class_name SketchPadOverlay
extends Node3D
## Translucent pads for committed Sketch features (extents + 20%).
## Closed profiles: SW-grey fill / rim / strokes (inactive sketches, VS #14).
## Open rails: cyan fill / rim / strokes (path merge). Clickable when not editing.

## Fill is deliberately thin (1/10 of the previous 0.28 alpha).
const PAD_COLOR_CLOSED := Color(0.55, 0.58, 0.62, 0.03)
const PAD_COLOR_OPEN := Color(0.25, 0.85, 0.95, 0.035)
const EDGE_COLOR_CLOSED := Color(0.62, 0.65, 0.68, 1.0)
const EDGE_COLOR_OPEN := Color(0.45, 0.92, 1.0, 1.0)
## Opaque profile so the 2D shape reads clearly on the pad in 3D.
const PROFILE_COLOR_CLOSED := Color(0.55, 0.58, 0.62, 1.0)
const PROFILE_COLOR_OPEN := Color(0.35, 0.88, 1.0, 1.0)
const CONSTRUCTION_COLOR := Color(0.85, 0.7, 0.25, 0.45)
const PAD_FRAC := 0.2
## A pad whose plane is within this distance of the solid surface under the
## cursor is "on" that surface. It only wins if the cursor is on its ink.
const PAD_FACE_EPS_MM := 0.6
const PAD_INK_TOL_MM := 1.5
## Rim half-width in sketch-plane units (mm); ~1/3 of the original 0.35.
const EDGE_HALF := 0.35 / 3.0
## Profile curve half-width in sketch-plane units (mm) — world-space so it stays readable when orbiting.
const PROFILE_HALF := 0.28

## DocumentView (avoid typed cycle).
var view: Node
## fid -> {mesh, edge, profile, origin, x, y, min2, max2, normal, closed}
var _pads: Dictionary = {}
var _mat_closed: StandardMaterial3D
var _mat_open: StandardMaterial3D
var _edge_mat_closed: StandardMaterial3D
var _edge_mat_open: StandardMaterial3D
var _profile_mat: StandardMaterial3D
## Feature id currently being edited (hide that pad); "" = show all.
var _hidden_fid := ""


func _ready() -> void:
	_mat_closed = _make_pad_mat(PAD_COLOR_CLOSED)
	_mat_open = _make_pad_mat(PAD_COLOR_OPEN)
	_edge_mat_closed = _make_edge_mat(EDGE_COLOR_CLOSED)
	_edge_mat_open = _make_edge_mat(EDGE_COLOR_OPEN)

	_profile_mat = StandardMaterial3D.new()
	_profile_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_profile_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_profile_mat.albedo_color = Color.WHITE
	_profile_mat.vertex_color_use_as_albedo = true
	_profile_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_profile_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED


func _make_pad_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


func _make_edge_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.albedo_color = col
	m.metallic = 1.0
	m.roughness = 0.08
	m.metallic_specular = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.rim_enabled = true
	m.rim = 0.85
	m.rim_tint = 0.4
	return m


## Rebuild pads from graph sketch features. Pass editing_fid to hide that pad
## (use a non-empty sentinel like "_active" for a brand-new session).
func refresh(doc: SxDocument, editing_fid: String = "") -> void:
	_hidden_fid = editing_fid
	_clear()
	if doc == null:
		return
	var consumed := _consumed_sketch_ids(doc)
	for feat in doc.graph_features():
		if str(feat.get("type", "")) != "sketch":
			continue
		var fid: String = str(feat.get("id", ""))
		if fid == "" or fid == editing_fid:
			continue
		var sk: SxSketch = doc.graph_get_sketch(fid)
		if sk == null or sk.entity_ids().is_empty():
			continue
		# A sketch that already feeds a solid keeps its pad for picks, but
		# draws nothing. Profile strokes are the yellow jaw outline, circles,
		# and shaft lines left on the part after Extrude (new or cut).
		_add_pad(fid, sk, not consumed.has(fid))


func _clear() -> void:
	for fid in _pads.keys():
		var entry: Dictionary = _pads[fid]
		for key in ["mesh", "edge", "profile"]:
			var mesh: MeshInstance3D = entry.get(key)
			if mesh != null and is_instance_valid(mesh):
				mesh.queue_free()
	_pads.clear()


## Sketch ids referenced by an extrude, revolve, sweep, or loft.
func _consumed_sketch_ids(doc: SxDocument) -> Dictionary:
	var used := {}
	for feat in doc.graph_features():
		var kind := str(feat.get("type", ""))
		if kind != "extrude" and kind != "revolve" and kind != "sweep" and kind != "loft":
			continue
		var parsed = JSON.parse_string(str(feat.get("params", "{}")))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		_note_sketch_ref(parsed.get("sketch", null), used)
		for key in ["sketches", "guides", "profiles"]:
			var arr = parsed.get(key, null)
			if typeof(arr) != TYPE_ARRAY:
				continue
			for item in arr:
				_note_sketch_ref(item, used)
	return used


func _note_sketch_ref(value: Variant, used: Dictionary) -> void:
	if typeof(value) == TYPE_STRING and str(value) != "":
		used[str(value)] = true


func _add_pad(fid: String, sk: SxSketch, draw_lines: bool = true) -> void:
	var pi: Dictionary = sk.plane_info()
	if pi.is_empty():
		return
	var origin: Vector3 = pi["origin"]
	var x_dir: Vector3 = (pi["x_dir"] as Vector3).normalized()
	var y_dir: Vector3 = (pi["y_dir"] as Vector3).normalized()
	var normal: Vector3 = (pi["normal"] as Vector3).normalized()
	var closed := SketchMode.profile_is_closed(sk)
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for id in sk.entity_ids():
		var info: Dictionary = sk.entity_info(id)
		match str(info.get("type", "")):
			"line":
				var a: Vector2 = info["start"]
				var b: Vector2 = info["end"]
				mn = mn.min(a).min(b)
				mx = mx.max(a).max(b)
			"circle", "arc":
				var c: Vector2 = info["center"]
				var r: float = float(info.get("radius", 0.0))
				mn = mn.min(c - Vector2(r, r))
				mx = mx.max(c + Vector2(r, r))
			"ellipse", "elliptical_arc":
				var bb := SketchEllipse.aabb(info)
				if bb.size.x > 0.0 and bb.size.y > 0.0:
					mn = mn.min(bb.position)
					mx = mx.max(bb.position + bb.size)
			"point":
				var p: Vector2 = info["position"]
				mn = mn.min(p)
				mx = mx.max(p)
			"spline":
				var fits: Array = info.get("fit_points", [])
				for fp in fits:
					var pv: Vector2 = fp as Vector2
					mn = mn.min(pv)
					mx = mx.max(pv)
			_:
				pass
	if not is_finite(mn.x):
		return
	var size := mx - mn
	var pad := size * PAD_FRAC * 0.5
	pad.x = maxf(pad.x, 2.0)
	pad.y = maxf(pad.y, 2.0)
	mn -= pad
	mx += pad
	# Slight offset along normal so pad sits above the face.
	var lift := normal * 0.05
	var corners := [
		origin + x_dir * mn.x + y_dir * mn.y + lift,
		origin + x_dir * mx.x + y_dir * mn.y + lift,
		origin + x_dir * mx.x + y_dir * mx.y + lift,
		origin + x_dir * mn.x + y_dir * mx.y + lift,
	]

	var mesh: MeshInstance3D = null
	var edge: MeshInstance3D = null
	var profile: MeshInstance3D = null
	if draw_lines:
		var pad_col := PAD_COLOR_CLOSED if closed else PAD_COLOR_OPEN
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(pad_col)
		# Two triangles (both windings via CULL_DISABLED).
		st.add_vertex(corners[0])
		st.add_vertex(corners[1])
		st.add_vertex(corners[2])
		st.add_vertex(corners[0])
		st.add_vertex(corners[2])
		st.add_vertex(corners[3])
		mesh = MeshInstance3D.new()
		mesh.mesh = st.commit()
		mesh.material_override = _mat_closed if closed else _mat_open
		mesh.name = "SketchPad_%s" % fid.substr(0, 8)
		add_child(mesh)
		edge = _make_edge_mesh(corners, normal, closed)
		edge.name = "SketchPadEdge_%s" % fid.substr(0, 8)
		add_child(edge)
		profile = _make_profile_mesh(sk, origin, x_dir, y_dir, normal, closed)
		if profile != null:
			profile.name = "SketchPadProfile_%s" % fid.substr(0, 8)
			add_child(profile)

	_pads[fid] = {
		"mesh": mesh,
		"edge": edge,
		"profile": profile,
		"origin": origin,
		"x": x_dir,
		"y": y_dir,
		"normal": normal,
		"min2": mn,
		"max2": mx,
		"closed": closed,
		"ink": _collect_ink(sk),
	}


## Non-construction strokes of a sketch in plane (u, v) units, for hit tests.
func _collect_ink(sk: SxSketch) -> Array:
	var ink: Array = []
	for id in sk.entity_ids():
		var info: Dictionary = sk.entity_info(id)
		if bool(info.get("construction", false)):
			continue
		match str(info.get("type", "")):
			"line":
				ink.append({"k": "line", "a": info["start"], "b": info["end"]})
			"circle":
				ink.append({"k": "circle", "c": info["center"], "r": float(info["radius"])})
			"arc":
				ink.append({"k": "circle", "c": info["center"], "r": float(info["radius"])})
			"ellipse", "elliptical_arc":
				ink.append({"k": "ellipse", "info": info})
			"spline":
				ink.append({"k": "poly", "pts": info.get("polyline", info.get("fit_points", []))})
			_:
				pass
	return ink


func _ink_distance(ink: Array, p: Vector2) -> float:
	var best := INF
	for seg in ink:
		var d := INF
		if str(seg["k"]) == "line":
			var a: Vector2 = seg["a"]
			var b: Vector2 = seg["b"]
			var ab := b - a
			var len2 := ab.length_squared()
			var t := 0.0 if len2 < 1e-12 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
			d = p.distance_to(a + ab * t)
		elif str(seg["k"]) == "ellipse":
			d = SketchEllipse.distance(seg["info"], p)
		elif str(seg["k"]) == "poly":
			d = SketchGeom.polyline_distance(p, seg.get("pts", []))
		else:
			d = absf(p.distance_to(seg["c"] as Vector2) - float(seg["r"]))
		best = minf(best, d)
	return best


## Reflective rim: thin quads around the pad perimeter (screen-stable width in mm).
## Odd-numbered sides extend by full line thickness so corners overlap cleanly
## instead of leaving a jagged notch where ribbons meet.
func _make_edge_mesh(corners: Array, normal: Vector3, closed: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Lift the rim a hair above the fill so it wins depth without z-fight.
	var rim_lift := normal * 0.01
	var thickness := EDGE_HALF * 2.0
	for i in range(4):
		var a: Vector3 = corners[i] + rim_lift
		var b: Vector3 = corners[(i + 1) % 4] + rim_lift
		var along := (b - a)
		if along.length_squared() < 1e-12:
			continue
		var dir := along.normalized()
		# Edges 1 and 3 overlap even edges at corners by one full thickness.
		if i % 2 == 1:
			a -= dir * thickness
			b += dir * thickness
		var outward := dir.cross(normal).normalized()
		# Keep the rim centered on the boundary.
		var o0 := a + outward * EDGE_HALF
		var o1 := b + outward * EDGE_HALF
		var i0 := a - outward * EDGE_HALF
		var i1 := b - outward * EDGE_HALF
		st.set_normal(normal)
		st.add_vertex(i0)
		st.add_vertex(o0)
		st.add_vertex(o1)
		st.add_vertex(i0)
		st.add_vertex(o1)
		st.add_vertex(i1)
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	mesh.material_override = _edge_mat_closed if closed else _edge_mat_open
	return mesh


## Draw the sketch's lines / circles / arcs on the pad so the profile is readable in 3D.
## Gold = closed (loft/extrude); cyan = open rail (path merge).
func _make_profile_mesh(sk: SxSketch, origin: Vector3, x_dir: Vector3, y_dir: Vector3,
		normal: Vector3, closed: bool) -> MeshInstance3D:
	var lift := normal * 0.07
	var to3 := func(p: Vector2) -> Vector3:
		return origin + x_dir * p.x + y_dir * p.y + lift
	var stroke := PROFILE_COLOR_CLOSED if closed else PROFILE_COLOR_OPEN

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has := false
	for id in sk.entity_ids():
		var info: Dictionary = sk.entity_info(id)
		var col := CONSTRUCTION_COLOR if bool(info.get("construction", false)) else stroke
		match str(info.get("type", "")):
			"line":
				has = true
				_add_profile_seg(st, to3.call(info["start"]), to3.call(info["end"]),
						normal, col)
			"circle":
				has = true
				var c: Vector2 = info["center"]
				var r: float = float(info["radius"])
				var steps := 48
				for i in range(steps):
					var a0 := TAU * float(i) / float(steps)
					var a1 := TAU * float(i + 1) / float(steps)
					_add_profile_seg(st,
							to3.call(c + Vector2(cos(a0), sin(a0)) * r),
							to3.call(c + Vector2(cos(a1), sin(a1)) * r),
							normal, col)
			"arc":
				has = true
				var c2: Vector2 = info["center"]
				var r2: float = float(info["radius"])
				var s: float = float(info["start_angle"])
				var e: float = float(info["end_angle"])
				if e < s:
					e += TAU
				var steps2 := 32
				for i in range(steps2):
					var a0 := s + (e - s) * float(i) / float(steps2)
					var a1 := s + (e - s) * float(i + 1) / float(steps2)
					_add_profile_seg(st,
							to3.call(c2 + Vector2(cos(a0), sin(a0)) * r2),
							to3.call(c2 + Vector2(cos(a1), sin(a1)) * r2),
							normal, col)
			"point":
				has = true
				var pt: Vector2 = info["position"]
				const MARK := 0.8
				_add_profile_seg(st, to3.call(pt + Vector2(-MARK, 0)),
						to3.call(pt + Vector2(MARK, 0)), normal, col)
				_add_profile_seg(st, to3.call(pt + Vector2(0, -MARK)),
						to3.call(pt + Vector2(0, MARK)), normal, col)
			"spline":
				var poly: Array = info.get("polyline", info.get("fit_points", []))
				if poly.size() >= 2:
					has = true
					for i in range(poly.size() - 1):
						_add_profile_seg(st, to3.call(poly[i] as Vector2),
								to3.call(poly[i + 1] as Vector2), normal, col)
			"ellipse", "elliptical_arc":
				var pts := SketchEllipse.polyline(info, 48)
				if pts.size() >= 2:
					has = true
					for i in range(pts.size() - 1):
						_add_profile_seg(st, to3.call(pts[i]), to3.call(pts[i + 1]),
								normal, col)
			_:
				pass
	if not has:
		return null
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	mesh.material_override = _profile_mat
	return mesh


func _add_profile_seg(st: SurfaceTool, a: Vector3, b: Vector3, normal: Vector3,
		col: Color) -> void:
	var along := b - a
	if along.length_squared() < 1e-12:
		return
	var sideways := along.cross(normal).normalized() * PROFILE_HALF
	var i0 := a - sideways
	var i1 := b - sideways
	var o0 := a + sideways
	var o1 := b + sideways
	st.set_normal(normal)
	st.set_color(col)
	st.add_vertex(i0)
	st.add_vertex(o0)
	st.add_vertex(o1)
	st.add_vertex(i0)
	st.add_vertex(o1)
	st.add_vertex(i1)


## Ray-pick a sketch pad. When several pads stack in depth (face-hosted over
## ground), prefer the hit closest to that pad's own center — not merely the
## nearest plane — so a click aimed at a back pad still resolves correctly.
func pick_pad(ray_origin: Vector3, ray_dir: Vector3) -> String:
	var best_score := INF
	var best_fid := ""
	for fid in _pads:
		var e: Dictionary = _pads[fid]
		var n: Vector3 = e["normal"]
		var denom := ray_dir.dot(n)
		if absf(denom) < 1e-9:
			continue
		var origin: Vector3 = e["origin"]
		var t := (origin - ray_origin).dot(n) / denom
		if t < 0.0:
			continue
		var hit: Vector3 = ray_origin + ray_dir * t
		var local := hit - origin
		var u := local.dot(e["x"] as Vector3)
		var v := local.dot(e["y"] as Vector3)
		var mn2: Vector2 = e["min2"]
		var mx2: Vector2 = e["max2"]
		if u < mn2.x or u > mx2.x or v < mn2.y or v > mx2.y:
			continue
		var center := (mn2 + mx2) * 0.5
		var extent := (mx2 - mn2).length()
		var radial := Vector2(u, v).distance_to(center)
		# Normalize by pad size; tiny depth bias so equal scores prefer nearer.
		var score := radial / maxf(extent, 1.0) + t * 1e-4
		if score < best_score:
			best_score = score
			best_fid = fid
	return best_fid


## Like pick_pad, but aware of the solid under the same ray. `solid_t` is the
## distance along `ray_dir` (unit length) to the first solid hit, INF when the
## ray misses every solid. A pad behind that surface never wins. A pad on that
## surface (a face sketch) only wins when the cursor is on its drawn ink, so a
## click elsewhere on the face still reaches the face. `strict` always requires
## the hit to lie within PAD_INK_TOL_MM of the sketch ink, including a miss
## (`solid_t` INF) and a ray that crosses the pad plane above a deeper solid.
func pick_pad_visible(ray_origin: Vector3, ray_dir: Vector3, solid_t: float = INF, strict: bool = false) -> String:
	var d := ray_dir.normalized() if ray_dir.length_squared() > 1e-12 else ray_dir
	var best_score := INF
	var best_fid := ""
	for fid in _pads:
		var e: Dictionary = _pads[fid]
		var n: Vector3 = e["normal"]
		var denom := d.dot(n)
		if absf(denom) < 1e-9:
			continue
		var origin: Vector3 = e["origin"]
		var t := (origin - ray_origin).dot(n) / denom
		if t < 0.0:
			continue
		var hit: Vector3 = ray_origin + d * t
		var local := hit - origin
		var u := local.dot(e["x"] as Vector3)
		var v := local.dot(e["y"] as Vector3)
		var mn2: Vector2 = e["min2"]
		var mx2: Vector2 = e["max2"]
		if u < mn2.x or u > mx2.x or v < mn2.y or v > mx2.y:
			continue
		if is_finite(solid_t):
			if t > solid_t + PAD_FACE_EPS_MM:
				continue
			if not strict and t >= solid_t - PAD_FACE_EPS_MM \
					and _ink_distance(e["ink"] as Array, Vector2(u, v)) > PAD_INK_TOL_MM:
				continue
		if strict and _ink_distance(e["ink"] as Array, Vector2(u, v)) > PAD_INK_TOL_MM:
			continue
		var center := (mn2 + mx2) * 0.5
		var extent := (mx2 - mn2).length()
		var radial := Vector2(u, v).distance_to(center)
		var score := radial / maxf(extent, 1.0) + t * 1e-4
		if score < best_score:
			best_score = score
			best_fid = fid
	return best_fid

func pad_frames() -> Array:
	var out: Array = []
	for fid in _pads.keys():
		var p: Dictionary = _pads[fid]
		out.append({
			"fid": fid,
			"origin": p["origin"],
			"x": p["x"],
			"y": p["y"],
			"normal": p["normal"],
			"min2": p["min2"],
			"max2": p["max2"],
		})
	return out


func pad_screen_aabb(fid: String, camera: Camera3D, model_space: Node3D) -> Rect2:
	if not _pads.has(fid) or camera == null:
		return Rect2()
	var e: Dictionary = _pads[fid]
	var origin: Vector3 = e["origin"]
	var x: Vector3 = e["x"]
	var y: Vector3 = e["y"]
	var mn2: Vector2 = e["min2"]
	var mx2: Vector2 = e["max2"]
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	var any := false
	for u in [mn2.x, mx2.x]:
		for v in [mn2.y, mx2.y]:
			var model: Vector3 = origin + x * u + y * v
			var world: Vector3 = model_space.to_global(model) if model_space != null else model
			if camera.is_position_behind(world):
				continue
			var s: Vector2 = camera.unproject_position(world)
			mn = mn.min(s)
			mx = mx.max(s)
			any = true
	if not any:
		return Rect2()
	return Rect2(mn, mx - mn)
