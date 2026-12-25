extends "res://tests/lib/sx_suite.gd"

func _init() -> void:
	print("aki document API")
	test_slider_limits()
	test_coupler_refuse()
	test_two_instance_interference()
	finish()


func test_slider_limits() -> void:
	print("- slider 1..54 mm")
	var doc := SxDocument.new()
	var box_fid: String = doc.graph_add_primitive("box", 8, 8, 8, Vector3.ZERO)
	var body := _out(doc, box_fid)
	var inst: String = doc.add_instance(body, Vector3.ZERO, Vector3(0, 0, 1), 0.0, "Bar-1")
	var jid: String = doc.add_joint("slider", "", "", inst, "", "slide")
	if jid == "":
		print("  skip joint (needs faces)")
		return
	check(doc.set_joint_limits(jid, 1.0, 54.0, true), "limits")
	doc.set_joint_value(jid, -10.0)
	check(absf(_joint_value(doc, jid) - 1.0) < 0.01, "min 1.0")
	doc.set_joint_value(jid, 90.0)
	check(absf(_joint_value(doc, jid) - 54.0) < 0.01, "max 54.0")


func test_coupler_refuse() -> void:
	print("- coupler missing joints")
	var doc := SxDocument.new()
	var cid: String = doc.add_coupler("nope", "nope", 1.5, "rot_to_trans", "x")
	check(cid == "", "coupler refuse")


func test_two_instance_interference() -> void:
	print("- instance interference pairs")
	var doc := SxDocument.new()
	var a_fid: String = doc.graph_add_primitive("box", 10, 10, 10, Vector3.ZERO)
	var b_fid: String = doc.graph_add_primitive("box", 10, 10, 10, Vector3(20, 0, 0))
	var a := _out(doc, a_fid)
	var b := _out(doc, b_fid)
	var ia: String = doc.add_instance(a, Vector3.ZERO, Vector3(0, 0, 1), 0.0, "A")
	var ib: String = doc.add_instance(b, Vector3(20, 0, 0), Vector3(0, 0, 1), 0.0, "B")
	var r: Dictionary = doc.aki_interference(0.0, 0.5)
	var pairs: Array = r.get("pairs", [])
	check(pairs.size() >= 1, "one pair")
	if pairs.size() >= 1 and pairs[0] is Dictionary:
		check(str(pairs[0].get("class", "")) != "", "classified")
		check(str(pairs[0].get("a", "")) != "" or str(pairs[0].get("b", "")) != "", "ids")
	var gap: Dictionary = doc.aki_clearance(ia, ib)
	check(not gap.is_empty(), "clearance")


func _out(doc: SxDocument, fid: String) -> String:
	for f in doc.graph_features():
		if str(f.get("id", "")) == fid:
			return str(f.get("output_body", ""))
	return fid


func _joint_value(doc: SxDocument, id: String) -> float:
	for j in doc.joint_list():
		if str(j.get("id", "")) == id:
			return float(j.get("value", 0.0))
	return 0.0
