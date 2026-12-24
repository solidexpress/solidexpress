extends SceneTree
## Headless tutor1.sxp into SX_RUNG09_FIXTURE_DIR (Lesson 1 kernel replica).


func _init() -> void:
	var out := OS.get_environment("SX_RUNG09_FIXTURE_DIR")
	if out == "":
		out = "/tmp/sx-rung09-fixtures"
	DirAccess.make_dir_recursive_absolute(out)
	var doc := SxDocument.new()
	if _build_tutor1(doc) == "":
		push_error("tutor1 fixture failed: %s" % doc.last_graph_error())
		quit(1)
		return
	var path := out.path_join("tutor1.sxp")
	if not doc.save(path):
		push_error("save tutor1 failed")
		quit(1)
		return
	print("rung09 fixtures %s" % out)
	quit(0)


func _build_tutor1(doc: SxDocument) -> String:
	var sk := SxSketch.new()
	sk.add_line(-60, -60, 60, -60)
	sk.add_line(60, -60, 60, 60)
	sk.add_line(60, 60, -60, 60)
	sk.add_line(-60, 60, -60, -60)
	var sk_fid := doc.graph_add_sketch(sk)
	if sk_fid == "":
		return ""
	var base_ex := doc.graph_add_extrude(sk_fid, 30.0, false, "new", "")
	if base_ex == "":
		return ""
	var boss := SxSketch.new()
	boss.set_plane(Vector3(0, 0, 30), Vector3(1, 0, 0), Vector3(0, 1, 0))
	boss.add_circle(0, 0, 35)
	var boss_fid := doc.graph_add_sketch(boss)
	if boss_fid == "" or doc.graph_add_extrude(boss_fid, 25.0, false, "fuse", base_ex) == "":
		return ""
	var cut := SxSketch.new()
	cut.set_plane(Vector3(0, 0, 55), Vector3(1, 0, 0), Vector3(0, 1, 0))
	cut.add_circle(0, 0, 30)
	var cut_fid := doc.graph_add_sketch(cut)
	if cut_fid == "" or doc.graph_add_extrude(cut_fid, -1.0, false, "cut", base_ex, "through_all") == "":
		return ""
	var body := _only_body(doc)
	var r5 := doc.graph_add_fillet(base_ex, _r5_edges(doc, body), 5.0)
	if r5 == "":
		return ""
	body = _only_body(doc)
	var r15 := doc.graph_add_fillet(base_ex, _annulus_rims(doc, body), 1.5)
	if r15 == "":
		return ""
	body = _only_body(doc)
	var back := _back_face(doc, body)
	if back == "":
		return ""
	if doc.graph_add_shell(base_ex, PackedStringArray([back]), 1.0) == "":
		return ""
	return base_ex


func _only_body(doc: SxDocument) -> String:
	var ids: PackedStringArray = doc.body_ids()
	return str(ids[0]) if ids.size() == 1 else ""


func _edge_mid(pts: PackedVector3Array) -> Vector3:
	if pts.is_empty():
		return Vector3.ZERO
	return pts[0].lerp(pts[pts.size() - 1], 0.5)


func _r5_edges(doc: SxDocument, body: String) -> PackedStringArray:
	var lines: Dictionary = doc.get_edge_lines(body)
	var vertical := PackedStringArray()
	var front := PackedStringArray()
	var root := PackedStringArray()
	for eid in lines.keys():
		var pts: PackedVector3Array = lines[eid]
		if pts.size() < 2:
			continue
		var mid := _edge_mid(pts)
		var length := float(doc.measure_edge_length(str(eid)))
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[pts.size() - 1]
		var dir := (b - a).normalized()
		if absf(dir.z) > 0.99 and absf(length - 30.0) < 0.5:
			if absf(absf(mid.x) - 60.0) < 0.5 and absf(absf(mid.y) - 60.0) < 0.5:
				vertical.append(str(eid))
		elif absf(mid.z - 30.0) < 0.4 and absf(dir.z) < 0.1 and absf(length - 120.0) < 1.0:
			var on_x := absf(absf(mid.x) - 60.0) < 0.5 and absf(mid.y) < 55.0
			var on_y := absf(absf(mid.y) - 60.0) < 0.5 and absf(mid.x) < 55.0
			if on_x or on_y:
				front.append(str(eid))
		elif pts.size() > 8 and absf(mid.z - 30.0) < 0.5:
			if absf(length - (TAU * 35.0)) < 2.0:
				root.append(str(eid))
	var out := PackedStringArray()
	out.append_array(vertical)
	out.append_array(front)
	out.append_array(root)
	return out


func _annulus_rims(doc: SxDocument, body: String) -> PackedStringArray:
	var lines: Dictionary = doc.get_edge_lines(body)
	var out := PackedStringArray()
	for eid in lines.keys():
		var pts: PackedVector3Array = lines[eid]
		if pts.size() < 8:
			continue
		var mid := _edge_mid(pts)
		if absf(mid.z - 55.0) > 0.5:
			continue
		var length := float(doc.measure_edge_length(str(eid)))
		if absf(length - (TAU * 30.0)) < 2.0 or absf(length - (TAU * 35.0)) < 2.0:
			out.append(str(eid))
	return out


func _back_face(doc: SxDocument, body: String) -> String:
	for face_id in doc.get_face_ids(body):
		var fid := str(face_id)
		var pt: Vector3 = FacePick.point(doc, fid)
		if absf(pt.z) < 0.5 and absf(pt.x) > 20.0:
			return fid
	var hit: Dictionary = doc.pick(Vector3(45, 0, -10), Vector3(0, 0, 1))
	return str(hit.get("face", "")) if not hit.is_empty() else ""
