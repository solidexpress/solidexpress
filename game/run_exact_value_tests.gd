# F2 ExactValue — parser + field + CommandBus typed args.
# Lives next to game/ so the test_lines ratchet does not grow.
# Run: GODOT_BIN=tools/godot/godot packaging/ci/run_suites.sh --jobs 1 --only exact_value_tests.suite
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("exact value tests")
	_check_parser()
	await _check_field_step()
	await _check_command_bus()
	finish()


func _bits_equal(got: float, want: float, label: String) -> void:
	check(got == want, "%s bit-equal (got %s want %s)" % [label, str(got), str(want)])


func _check_parser() -> void:
	print("- SxExact decimals / inches / math")
	check(ClassDB.class_exists("SxExact"), "SxExact registered")
	for t in ["9.525", "12.34", "1.2", "2.54"]:
		var r: Dictionary = SxExact.parse(t, {}, "length")
		check(bool(r.get("ok", false)), "parse %s" % t)
		var bits: PackedFloat64Array = r.get("value64", PackedFloat64Array())
		check(bits.size() == 1, "%s value64" % t)
		if bits.size() == 1:
			_bits_equal(bits[0], float(t), t)
	var inch_cases := [
		["3/8 in", (3.0 / 8.0) * 25.4],
		["1/8 in", (1.0 / 8.0) * 25.4],
		["1/32 in", (1.0 / 32.0) * 25.4],
		["1/2 in", 0.5 * 25.4],
		["1 1/2 in", 1.5 * 25.4],
	]
	for row in inch_cases:
		var r2: Dictionary = SxExact.parse(str(row[0]), {}, "length")
		check(bool(r2.get("ok", false)), "parse %s" % str(row[0]))
		var bits2: PackedFloat64Array = r2.get("value64", PackedFloat64Array())
		if bits2.size() == 1:
			_bits_equal(bits2[0], float(row[1]), str(row[0]))
	var env := {"nozzle": 0.4, "jaw_af": 10.0, "clearance": 0.2}
	var n: Dictionary = SxExact.parse("3*nozzle", env, "length")
	check(bool(n.get("ok", false)), "3*nozzle")
	var n64: PackedFloat64Array = n.get("value64", PackedFloat64Array())
	if n64.size() == 1:
		_bits_equal(n64[0], 3.0 * 0.4, "3*nozzle")
	var j: Dictionary = SxExact.parse("jaw_af+clearance", env, "length")
	check(bool(j.get("ok", false)), "jaw_af+clearance")
	var j64: PackedFloat64Array = j.get("value64", PackedFloat64Array())
	if j64.size() == 1:
		_bits_equal(j64[0], 10.0 + 0.2, "jaw_af+clearance")
	var bad: Dictionary = SxExact.parse("3/", {}, "length")
	check(not bool(bad.get("ok", false)), "3/ errors")
	var abc: Dictionary = SxExact.parse("abc", {}, "length")
	check(not bool(abc.get("ok", false)), "abc errors")


func _check_field_step() -> void:
	print("- field with Range step 0.5 stores 12.34")
	var spin := SpinBox.new()
	root.add_child(spin)
	await process_frame
	spin.min_value = 0
	spin.max_value = 100
	spin.step = 0.5
	spin.value = 10
	var edit := spin.get_line_edit()
	edit.text = "3/8 in"
	var frac: Dictionary = ExactField.commit(spin, {}, "length")
	check(bool(frac.get("ok", false)), "commit 3/8 in")
	_bits_equal(float(frac.get("value", 0.0)), (3.0 / 8.0) * 25.4, "3/8 in value")
	_bits_equal(spin.value, (3.0 / 8.0) * 25.4, "spin stores 9.525 not Range snap")
	edit.text = "12.34"
	var r: Dictionary = ExactField.commit(spin, {}, "length")
	check(bool(r.get("ok", false)), "commit 12.34")
	_bits_equal(float(r.get("value", 0.0)), float("12.34"), "commit value")
	_bits_equal(spin.value, float("12.34"), "spin stores 12.34 not 12.5")
	edit.text = "3/"
	var keep := spin.value
	var bad: Dictionary = ExactField.commit(spin, {}, "length")
	check(not bool(bad.get("ok", false)), "3/ does not commit")
	check(spin.value == keep, "bad input leaves previous value")
	check(str(spin.get_meta("_sx_exact_error", "")) != "", "error in place")
	spin.queue_free()


func _check_command_bus() -> void:
	print("- CommandBus typed args")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	var spec: Dictionary = bus._handlers.get("extrude", {})
	var coerced: Dictionary = bus._coerce_typed_args(spec, {"distance": "3/8 in"})
	check(not coerced.has("error"), "3/8 in coerces")
	var args: Dictionary = coerced.get("args", {})
	_bits_equal(float(args.get("distance", 0.0)), (3.0 / 8.0) * 25.4, "bus 3/8 in")
	var bad: Dictionary = bus._coerce_typed_args(spec, {"distance": "abc"})
	check(bad.has("error"), "bus abc errors")
	main.queue_free()
