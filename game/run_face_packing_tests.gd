# F12B: single-surface body mesh + exact face overlay picking.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("face packing / overlay tests")
	var view := DocumentView.new()
	root.add_child(view)
	await process_frame
	await process_frame

	test_box_single_surface(view)
	await test_gear_pack_and_pick(view)

	print("face packing done")
	finish()


func test_box_single_surface(view: DocumentView) -> void:
	print("- box is one surface")
	view.new_document()
	var box: String = view.insert_primitive("box", Vector3.ZERO)
	var mesh: ArrayMesh = view.doc.get_mesh(box)
	check(mesh != null and mesh.get_surface_count() == 1, "box get_mesh surface count is 1")
	var faces: PackedStringArray = view.doc.get_face_ids(box)
	check(faces.size() == 6, "box has 6 faces")
	var overlay: ArrayMesh = view.doc.get_faces_mesh(box, PackedStringArray([faces[0]]))
	check(overlay.get_surface_count() == 1, "one-face overlay mesh")
	var verts: PackedVector3Array = overlay.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(verts.size() >= 3, "overlay has triangles")
	view.select_entity(box, faces[0])
	var ov: MeshInstance3D = view.face_overlay(box, FaceOverlay.SELECTED)
	check(ov != null and ov.visible and ov.mesh != null, "selected overlay node")
	var ov_verts: PackedVector3Array = ov.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(ov_verts.size() == verts.size(), "overlay matches get_faces_mesh vertex count")
	view.clear_selection()
	view.clear_hover()
	ov = view.face_overlay(box, FaceOverlay.SELECTED)
	check(ov == null or not ov.visible or ov.mesh == null, "selected overlay clears")


func test_gear_pack_and_pick(view: DocumentView) -> void:
	print("- herringbone ring >300 faces")
	view.new_document()
	var r: Dictionary = view.doc.add_gear({
		"teeth": 36,
		"internal": true,
		"module_mm": 2.0,
		"height_mm": 12.0,
		"helix_angle_deg": 25.0,
		"backlash_mm": 0.30,
		"name": "ring",
	})
	check(bool(r.get("ok", false)), "add_gear ok (%s)" % str(r.get("message", "")))
	var body: String = str(r.get("body", ""))
	check(body.length() == 36, "gear body uuid")
	if body == "":
		return
	view.refresh()
	var faces: PackedStringArray = view.doc.get_face_ids(body)
	print("  face count %d" % faces.size())
	check(faces.size() > 300, "ring has more than 300 faces (got %d)" % faces.size())
	var mesh: ArrayMesh = view.doc.get_mesh(body)
	check(mesh != null and mesh.get_surface_count() == 1,
			"gear get_mesh surface count is 1 (got %d)" % (mesh.get_surface_count() if mesh else -1))
	var node := view.body_node(body)
	check(node != null and node.mesh != null and node.mesh.get_surface_count() == 1,
			"viewport body mesh is one surface")

	var idx := 280
	check(faces.size() > idx, "face index 280 exists")
	var fid: String = faces[idx]
	var p: Vector3 = view.doc.face_pick_point(fid)
	if p == Vector3.ZERO:
		p = view.doc.face_midpoint(fid)
	var n: Vector3 = view.face_normal(body, fid)
	if n.length_squared() < 1e-12:
		n = Vector3(0, 0, 1)
	n = n.normalized()
	var hit: Dictionary = view.doc.pick(p + n * 0.75, -n)
	if hit.is_empty() or str(hit.get("face", "")) != fid:
		hit = view.doc.pick(p - n * 0.75, n)
	check(not hit.is_empty(), "kernel pick hits the gear")
	check(str(hit.get("body", "")) == body, "pick reports gear body")
	check(str(hit.get("face", "")) == fid, "pick reports face 280 uuid (got %s)" % str(hit.get("face", "")))

	view.select_entity(body, fid)
	check(view.selected_face == fid, "selected_face is face 280")
	var sel: MeshInstance3D = view.face_overlay(body, FaceOverlay.SELECTED)
	check(sel != null and sel.visible and sel.mesh != null and sel.mesh.get_surface_count() == 1,
			"selected overlay is one surface")
	var only: ArrayMesh = view.doc.get_faces_mesh(body, PackedStringArray([fid]))
	var a: PackedVector3Array = only.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var b: PackedVector3Array = sel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(a.size() == b.size() and a.size() >= 3, "overlay vertices match only that face")
	var two: ArrayMesh = view.doc.get_faces_mesh(body, PackedStringArray([faces[0], fid]))
	var two_n: int = two.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	check(two_n > a.size(), "two-face mesh is larger than the selected overlay")

	var hover_fid: String = faces[min(idx + 1, faces.size() - 1)]
	if hover_fid == fid:
		hover_fid = faces[0]
	view.set_hover(body, hover_fid, "")
	var hov: MeshInstance3D = view.face_overlay(body, FaceOverlay.HOVER)
	check(hov != null and hov.visible and hov.mesh != null, "hover overlay live with selection")
	view._overhang_faces[faces[10]] = true
	view.overhang_paint_enabled = true
	view._apply_selection_materials()
	var oh: MeshInstance3D = view.face_overlay(body, FaceOverlay.OVERHANG)
	check(oh != null and oh.visible and oh.mesh != null, "overhang overlay live")

	view.clear_selection()
	view.clear_hover()
	view.overhang_paint_enabled = false
	view._overhang_faces.clear()
	view._apply_selection_materials()
	sel = view.face_overlay(body, FaceOverlay.SELECTED)
	hov = view.face_overlay(body, FaceOverlay.HOVER)
	oh = view.face_overlay(body, FaceOverlay.OVERHANG)
	check(sel == null or not sel.visible or sel.mesh == null, "selected overlay cleared")
	check(hov == null or not hov.visible or hov.mesh == null, "hover overlay cleared")
	check(oh == null or not oh.visible or oh.mesh == null, "overhang overlay cleared")
	view.new_document()
	check(view.body_node(body) == null, "reset drops the gear node")
