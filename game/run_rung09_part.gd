# Rung 9 WP1 — kernel-built Tutor2 part, check_rung09 at every stage.
# Lives next to game/ so the test_lines ratchet does not grow.
# Validation may call the kernel (export + SxChecker). Paths are globalized.
extends "res://tests/lib/sx_suite.gd"

const SxChecker = preload("res://tests/lib/sx_checker.gd")

const STAGES := ["t2_base", "t2_fillet", "t2_shell", "t2_rim_cut"]
const SIDE := 120.0
const HALF := 60.0
const H := 90.0
const R := 5.0
const WALL := 4.0
const OFFSET := 2.0
const CUT := 20.0


func _init() -> void:
	print("rung09 part check")
	_run()
	finish()


func _run() -> void:
	var doc := SxDocument.new()
	var base_ex := _build_base(doc)
	check(base_ex != "", "base extrude feature")
	if base_ex == "":
		return
	_export_and_check(doc, "t2_base")

	var body := _only_body(doc)
	var verts := _vertical_edges(doc, body)
	check(verts.size() == 4, "four vertical corners (got %d)" % verts.size())
	var fil := doc.graph_add_fillet(base_ex, verts, R)
	check(fil != "", "R5 fillet feature")
	if fil == "":
		return
	_export_and_check(doc, "t2_fillet")

	body = _only_body(doc)
	var front := _front_face(doc, body)
	check(front != "", "front face z=90")
	if front == "":
		return
	var faces := PackedStringArray([front])
	var sh := doc.graph_add_shell(base_ex, faces, WALL)
	check(sh != "", "Shell feature")
	if sh == "":
		return
	_export_and_check(doc, "t2_shell")

	var lip := _build_lip_cut(doc, base_ex)
	check(lip != "", "lip cut feature")
	if lip == "":
		return
	_export_and_check(doc, "t2_rim_cut")
	_export_and_check(doc, "final")


func _build_base(doc: SxDocument) -> String:
	var sk := SxSketch.new()
	sk.add_line(-HALF, -HALF, HALF, -HALF)
	sk.add_line(HALF, -HALF, HALF, HALF)
	sk.add_line(HALF, HALF, -HALF, HALF)
	sk.add_line(-HALF, HALF, -HALF, -HALF)
	var sk_fid := doc.graph_add_sketch(sk)
	if sk_fid == "":
		return ""
	return doc.graph_add_extrude(sk_fid, H, false, "new", "")


func _add_rounded_rect(sk: SxSketch, half: float, r: float) -> void:
	var s := half - r
	sk.add_line(-s, -half, s, -half)
	sk.add_arc(s, -s, r, -PI / 2.0, 0.0)
	sk.add_line(half, -s, half, s)
	sk.add_arc(s, s, r, 0.0, PI / 2.0)
	sk.add_line(s, half, -s, half)
	sk.add_arc(-s, s, r, PI / 2.0, PI)
	sk.add_line(-half, s, -half, -s)
	sk.add_arc(-s, -s, r, PI, 1.5 * PI)


func _build_lip_cut(doc: SxDocument, target: String) -> String:
	var sk := SxSketch.new()
	sk.set_plane(Vector3(0, 0, H), Vector3(1, 0, 0), Vector3(0, 1, 0))
	_add_rounded_rect(sk, HALF, R)
	_add_rounded_rect(sk, HALF - OFFSET, R - OFFSET)
	var sk_fid := doc.graph_add_sketch(sk)
	if sk_fid == "":
		return ""
	return doc.graph_add_extrude(sk_fid, -CUT, false, "cut", target, "blind")


func _export_and_check(doc: SxDocument, stage: String) -> void:
	var tmp := "user://rung09_%s.3mf" % stage
	var path := ProjectSettings.globalize_path(tmp)
	check(not path.begins_with("user://") and not path.begins_with("res://"),
			"%s path is globalized (%s)" % [stage, path])
	check(doc.export_3mf(path), "export_3mf %s" % stage)
	var result := SxChecker.run("rung09", [stage, path])
	var code := int(result["code"])
	var text := str(result["text"])
	check(code == 0, "check_rung09.py %s exit 0 (got %d)" % [stage, code])
	check(text.contains("PASS") or text.contains("passed"),
			"check_rung09.py %s has PASS lines" % stage)
	print("  stage %s checker exit %d" % [stage, code])


func _only_body(doc: SxDocument) -> String:
	var ids: PackedStringArray = doc.body_ids()
	if ids.size() != 1:
		return ""
	return str(ids[0])


func _edge_mid(pts: PackedVector3Array) -> Vector3:
	if pts.is_empty():
		return Vector3.ZERO
	if pts.size() == 1:
		return pts[0]
	return pts[0].lerp(pts[pts.size() - 1], 0.5)


func _vertical_edges(doc: SxDocument, body: String) -> PackedStringArray:
	var lines: Dictionary = doc.get_edge_lines(body)
	var vertical := PackedStringArray()
	for eid in lines.keys():
		var pts: PackedVector3Array = lines[eid]
		if pts.size() < 2:
			continue
		var mid := _edge_mid(pts)
		var length := float(doc.measure_edge_length(str(eid)))
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[pts.size() - 1]
		var dir := (b - a).normalized()
		if absf(dir.z) > 0.99 and absf(length - H) < 0.5:
			if absf(absf(mid.x) - HALF) < 0.5 and absf(absf(mid.y) - HALF) < 0.5:
				vertical.append(str(eid))
	print("  vertical edges %d" % vertical.size())
	return vertical


func _front_face(doc: SxDocument, body: String) -> String:
	var hit: Dictionary = doc.pick(Vector3(0, 0, H + 10.0), Vector3(0, 0, -1))
	if not hit.is_empty():
		return str(hit.get("face", ""))
	for face_id in doc.get_face_ids(body):
		var fid := str(face_id)
		var pt: Vector3 = FacePick.point(doc, fid)
		if absf(pt.z - H) < 0.5:
			return fid
	return ""
