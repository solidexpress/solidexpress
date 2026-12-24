# Rung 9 WP2 — edge coincident mate (generic) + two face mates; slide free.
# Lives next to game/ so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("rung09 assembly mates")
	_run()
	finish()


func _run() -> void:
	var doc := SxDocument.new()
	var a: String = doc.add_box(40.0, 20.0, 10.0, Vector3.ZERO)
	var b: String = doc.add_box(40.0, 20.0, 10.0, Vector3.ZERO)
	check(a != "" and b != "", "two boxes")
	var inst: String = doc.add_instance(b, Vector3(100, 50, 30), Vector3(0, 0, 1), 0.0, "B-1")
	check(inst != "", "instance B-1")
	var ea := _linear_edge_near(doc, a, Vector3(20, 20, 10), Vector3(1, 0, 0))
	var eb := _linear_edge_near(doc, b, Vector3(20, 20, 10), Vector3(1, 0, 0))
	check(ea != "" and eb != "", "linear edges")
	var mid: String = doc.add_mate("edge_coincident", "", ea, inst, eb, 0.0, false, "hinge")
	check(mid != "", "edge coincident mate id")
	check(doc.solve_mates(), "solve edge coincident")
	var t0: Vector3 = _inst_t(doc, inst)
	check(doc.set_instance_transform(inst, t0 + Vector3(8, 0, 0), Vector3(0, 0, 1), 0.0),
			"slide along edge")
	check(doc.solve_mates(), "solve after slide")
	var t1: Vector3 = _inst_t(doc, inst)
	check(absf(t1.x - (t0.x + 8.0)) < 1e-3, "axial slide kept (got x=%.4f want %.4f)" % [t1.x, t0.x + 8.0])
	check(absf(t1.y - t0.y) < 1e-3 and absf(t1.z - t0.z) < 1e-3, "radial locked after slide")

	var faces_refuse := SxDocument.new()
	var fa_body: String = faces_refuse.add_box(40.0, 20.0, 10.0, Vector3.ZERO)
	var fb_body: String = faces_refuse.add_box(40.0, 20.0, 10.0, Vector3.ZERO)
	var ib: String = faces_refuse.add_instance(fb_body, Vector3(80, 0, 0), Vector3(0, 0, 1), 0.0, "B-1")
	var fa := _planar_z(faces_refuse, fa_body, 10.0)
	var fb := _planar_z(faces_refuse, fb_body, 10.0)
	var bad: String = faces_refuse.add_mate("edge_coincident", "", fa, ib, fb, 0.0, false, "faces")
	check(bad != "", "edge type accepted as a row")
	check(not faces_refuse.solve_mates(), "two faces refuse edge coincident apply")

	var top_a := _planar_z(doc, a, 10.0)
	var top_b := _planar_z(doc, b, 10.0)
	var right_a := _planar_n(doc, a, Vector3(1, 0, 0))
	var right_b := _planar_n(doc, b, Vector3(1, 0, 0))
	check(top_a != "" and top_b != "" and right_a != "" and right_b != "", "face ids")
	check(doc.add_mate("plane_coincident", "", right_a, inst, right_b, 0.0, false, "right") != "",
			"right faces coincident")
	check(doc.add_mate("plane_coincident", "", top_a, inst, top_b, 0.0, false, "top") != "",
			"top faces coincident")
	check(doc.solve_mates(), "fully defined after three mates")
	check(doc.mate_list().size() == 3, "three mates (got %d)" % doc.mate_list().size())


func _inst_t(doc: SxDocument, iid: String) -> Vector3:
	for inst in doc.instance_list():
		if str(inst.get("id", "")) == iid:
			return inst.get("translation", Vector3.ZERO) as Vector3
	return Vector3.ZERO


func _linear_edge_near(doc: SxDocument, body: String, want: Vector3, dir: Vector3) -> String:
	var lines: Dictionary = doc.get_edge_lines(body)
	var best := ""
	var best_d := 4.0
	var dnorm := dir.normalized()
	for eid in lines.keys():
		var pts: PackedVector3Array = lines[eid]
		if pts.size() < 2:
			continue
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[pts.size() - 1]
		var ed := (b - a).normalized()
		if absf(absf(ed.dot(dnorm)) - 1.0) > 0.02:
			continue
		var mid: Vector3 = a.lerp(b, 0.5)
		var d: float = mid.distance_to(want)
		if d < best_d:
			best_d = d
			best = str(eid)
	return best


func _planar_z(doc: SxDocument, body: String, z: float) -> String:
	for fid in doc.get_face_ids(body):
		var bb: Dictionary = doc.measure_bbox(str(fid))
		if bb.is_empty():
			continue
		var mn: Vector3 = bb["min"]
		var mx: Vector3 = bb["max"]
		if absf(mx.z - mn.z) > 0.2:
			continue
		var zmid := 0.5 * (mn.z + mx.z)
		if absf(zmid - z) < 0.2:
			return str(fid)
	return ""


func _planar_n(doc: SxDocument, body: String, n: Vector3) -> String:
	var best := ""
	var best_dot := -1.0
	for fid in doc.get_face_ids(body):
		var hit: Dictionary = doc.pick(
			n * 100.0 + Vector3(20, 10, 5), -n)
		if hit.is_empty():
			continue
		var got := str(hit.get("face", ""))
		if got == "":
			continue
		best = got
		best_dot = 1.0
		break
	if best != "":
		return best
	for fid in doc.get_face_ids(body):
		var bb: Dictionary = doc.measure_bbox(str(fid))
		if bb.is_empty():
			continue
		var ext: Vector3 = (bb["max"] as Vector3) - (bb["min"] as Vector3)
		if n.x > 0.5 and ext.x < 0.2 and absf(bb["max"].x - 40.0) < 0.2:
			return str(fid)
		if n.y > 0.5 and ext.y < 0.2:
			return str(fid)
	return best
