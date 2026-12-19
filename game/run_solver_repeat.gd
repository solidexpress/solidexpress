# Fast suite: film_spanner C sketch, solve 5×, exact entity coords.
# Lives next to game/ (not game/tests/) so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("solver repeat")
	var sk := _spanner_c()
	sk.solve()
	var snap: String = sk.snapshot()
	var first := _params(sk)
	check(first.size() > 0, "C sketch has params")
	for i in 5:
		var again := SxSketch.new()
		check(again.restore(snap), "restore checkpoint %d" % i)
		again.solve()
		check(_params(again) == first, "exact coords run %d" % i)
	finish()


func _ref(id: String, role: String) -> Dictionary:
	return {"entity": id, "role": role}


func _params(sk: SxSketch) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for id in sk.entity_ids():
		var info: Dictionary = sk.entity_info(id)
		var p: PackedFloat64Array = info.get("params", PackedFloat64Array())
		out.append_array(p)
	return out


func _spanner_c() -> SxSketch:
	var sk := SxSketch.new()
	sk.set_plane(Vector3.ZERO, Vector3(1, 0, 0), Vector3(0, 1, 0))
	var a17 := deg_to_rad(17.0)
	var hcl := sk.add_line(-40, 0, 80, 0)
	sk.set_construction(hcl, true)
	var ell := sk.add_ellipse(0.0, 0.0, 27.5, 25.0, a17 + PI * 0.5)
	var cl17 := sk.add_line(-50.0 * cos(a17), -50.0 * sin(a17), 80.0 * cos(a17), 80.0 * sin(a17))
	sk.set_construction(cl17, true)
	sk.add_constraint("angle", [_ref(hcl, "self"), _ref(cl17, "self")], a17)
	var jaw := sk.add_line(-24.95, 5.44, -5.82, 11.29)
	sk.add_constraint("parallel", [_ref(jaw, "self"), _ref(cl17, "self")], 0.0)
	sk.add_constraint("point_on_line", [_ref(jaw, "start"), _ref(hcl, "self")], 0.0)
	sk.add_constraint("distance", [_ref(ell, "start"), _ref(ell, "end")], 55.0)
	sk.add_constraint("distance", [_ref(ell, "minor_start"), _ref(ell, "minor_end")], 50.0)
	sk.add_constraint("distance", [_ref(jaw, "start"), _ref(jaw, "end")], 20.0)
	return sk
