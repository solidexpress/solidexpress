class_name FacePick
extends RefCounted
## A point on a face, and which parallel face a normal names.
## Callers use these; they do not recompute a UV midpoint.


const ALIGN := 0.999


static func point(doc, face_id: String) -> Vector3:
	if doc == null or face_id == "" or not doc.has_method("face_pick_point"):
		return Vector3.ZERO
	var got: Variant = doc.face_pick_point(face_id)
	return got if got is Vector3 else Vector3.ZERO


## Walk 1 N17: nearest-to-camera-position picked an edge-on side wall under
## Top ortho (`aim.z = 5`), so the click ray missed and deselected. Ortho
## uses depth along the view dir; skip faces with |n·fwd| ≤ 0.2; prefer a
## sample under the look target so a zoomed Top view still hits the top
## face; verify the click ray hits this body on-canvas. `fwd` is Godot
## camera forward (−basis.z).
static func aim_on_camera(view, body_id: String, cam: Camera3D, ms: Node3D) -> Vector3:
	if view == null or view.doc == null or body_id == "" or cam == null or ms == null:
		return Vector3.ZERO
	var fwd: Vector3 = -cam.global_transform.basis.z
	if fwd.length_squared() < 1e-12:
		return Vector3.ZERO
	fwd = fwd.normalized()
	var cam_pos: Vector3 = cam.global_position
	var ortho := cam.projection == Camera3D.PROJECTION_ORTHOGONAL
	var pivot_model: Vector3 = ms.to_local(cam.pivot) if cam.get("pivot") != null else ms.to_local(cam_pos)
	var ranked: Array = []
	for fid in view.doc.get_face_ids(body_id):
		var n_model: Vector3 = Vector3.ZERO
		if view.has_method("face_normal"):
			n_model = view.face_normal(body_id, str(fid))
		if n_model.length_squared() < 1e-12:
			continue
		n_model = n_model.normalized()
		var n_world: Vector3 = (ms.global_transform.basis * n_model).normalized()
		if absf(n_world.dot(fwd)) <= 0.2:
			continue
		var pick := point(view.doc, str(fid))
		if pick == Vector3.ZERO:
			continue
		var samples: Array[Vector3] = [pick]
		if view.doc.has_method("face_midpoint"):
			var mid: Vector3 = view.doc.face_midpoint(str(fid))
			if mid != Vector3.ZERO and mid.distance_squared_to(pick) > 1e-4:
				samples.append(mid)
		var on_plane: Vector3 = pivot_model - n_model * (pivot_model - pick).dot(n_model)
		if on_plane.distance_squared_to(pick) > 1e-4:
			samples.append(on_plane)
		for sample in samples:
			var world_pick: Vector3 = ms.to_global(sample)
			var score := 0.0
			if ortho:
				score = (world_pick - cam_pos).dot(fwd)
			else:
				score = world_pick.distance_squared_to(cam_pos)
			# More-facing faces first so a silhouette wall cannot beat the top.
			var facing := -absf(n_world.dot(fwd))
			ranked.append({"pick": sample, "score": score, "facing": facing})
	ranked.sort_custom(_aim_better)
	for rec in ranked:
		var aim: Vector3 = rec["pick"]
		if _screen_hits_body(view, cam, ms, aim, body_id):
			return aim
	return Vector3.ZERO


static func _aim_better(a, b) -> bool:
	if absf(float(a["facing"]) - float(b["facing"])) > 1e-4:
		return float(a["facing"]) < float(b["facing"])
	return float(a["score"]) < float(b["score"])


static func _screen_on_canvas(cam: Camera3D, screen: Vector2) -> bool:
	var vp := cam.get_viewport()
	if vp == null:
		return true
	var r: Rect2 = vp.get_visible_rect()
	# Top chrome / left rail / status bar. A silhouette sample at y=798
	# passed pick_info but the click landed on StatusBar (walk 1 N17).
	var pad := Vector2(72, 56)
	var inner := Rect2(r.position + pad, r.size - pad * 2.0)
	if inner.size.x < 8.0 or inner.size.y < 8.0:
		inner = r.grow(-8.0)
	return inner.has_point(screen)


static func _screen_hits_body(view, cam: Camera3D, ms: Node3D, aim: Vector3, body_id: String) -> bool:
	var screen: Vector2 = cam.unproject_position(ms.to_global(aim))
	if not _screen_on_canvas(cam, screen):
		return false
	var world_origin: Vector3 = cam.project_ray_origin(screen)
	var world_dir: Vector3 = cam.project_ray_normal(screen)
	var inv: Transform3D = ms.global_transform.affine_inverse()
	if not view.has_method("pick_info"):
		return true
	var hit: Dictionary = view.pick_info(inv * world_origin, inv.basis * world_dir)
	return str(hit.get("body", "")) == body_id


## Signed offset of the face plane: n · pick, in millimetres.
static func plane_offset(normal: Vector3, pick: Vector3) -> float:
	if normal.length_squared() < 1e-12:
		return 0.0
	return normal.normalized().dot(pick)


## Faces whose unit normal meets ALIGN against `want`.
## No `plane`: the one furthest along `want` (centre · want), first on a tie.
## `plane` set: the one whose plane offset is nearest that value.
static func match_normal(faces: Array, want: Vector3, plane: Variant = null) -> Dictionary:
	if want.length_squared() < 1e-8:
		return {}
	want = want.normalized()
	var use_plane := plane != null
	var want_plane := float(plane) if use_plane else 0.0
	var best := {}
	var best_along := -1.0e30
	var best_plane := 1.0e30
	for face in faces:
		if not (face is Dictionary):
			continue
		var normal := _vec3(face.get("normal", []))
		if normal.length_squared() < 1e-12:
			continue
		normal = normal.normalized()
		if normal.dot(want) < ALIGN:
			continue
		var centre := _vec3(face.get("centre", []))
		var along := Vector3(
				snappedf(centre.x, 0.001),
				snappedf(centre.y, 0.001),
				snappedf(centre.z, 0.001)).dot(want)
		if use_plane:
			var off := float(face.get("plane", plane_offset(normal, _vec3(face.get("pick", [])))))
			var gap := absf(off - want_plane)
			if best.is_empty() or gap < best_plane - 1e-6 \
					or (absf(gap - best_plane) <= 1e-6 and along > best_along):
				best = face
				best_plane = gap
				best_along = along
		elif best.is_empty() or along > best_along:
			best = face
			best_along = along
	return best


static func _vec3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO
