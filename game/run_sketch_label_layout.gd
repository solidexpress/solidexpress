# Fast suite: SketchLabelLayout label/glyph screen rects for 5 fixed sketches.
# Lives next to game/ so the test_lines ratchet does not grow.
# SX_DUMP_LABEL_GOLDENS=1 writes game/tests/goldens/stage1_labels/rects.json.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)
const GOLDEN := "res://tests/goldens/stage1_labels/rects.json"


func _init() -> void:
	print("sketch label layout")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	await _run()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	var sm: SketchMode = ctx.main.sketch_mode
	check(sm.has_method("dimension_label_screen_rects"), "dimension_label_screen_rects")
	check(sm.has_method("constraint_glyph_screen_rects"), "constraint_glyph_screen_rects")
	var got: Dictionary = {}
	var builders: Array = [
		["wrench_head", Callable(self, "_sk_wrench_head")],
		["spanner_open_end", Callable(self, "_sk_spanner_open_end")],
		["slot", Callable(self, "_sk_slot")],
		["circle_with_radius", Callable(self, "_sk_circle_radius")],
		["tight_angle", Callable(self, "_sk_tight_angle")],
	]
	for row in builders:
		var name := str(row[0])
		print("- %s" % name)
		got[name] = await _capture(ctx, row[1])
		check(not (got[name] as Dictionary).is_empty(), "%s produced rects" % name)
	if OS.get_environment("SX_DUMP_LABEL_GOLDENS") == "1":
		_dump(got)
		check(true, "dumped goldens")
	else:
		var want := _load_golden()
		check(not want.is_empty(), "golden rects present")
		for row in builders:
			var name := str(row[0])
			_compare(name, want.get(name, {}), got.get(name, {}))
	ctx.main.queue_free()
	await process_frame


func _capture(ctx: FilmContext, builder: Callable) -> Dictionary:
	var sm := await _open_sketch(ctx)
	builder.call(sm)
	if sm.sketch != null:
		sm.sketch.solve()
	sm._ensure_label_layout()._rebuild_dimension_labels()
	sm._ensure_label_layout()._rebuild_constraint_glyphs()
	for _f in 3:
		await process_frame
	var snap := _dump_rects(sm)
	sm.cancel()
	await process_frame
	return snap


func _open_sketch(ctx: FilmContext) -> SketchMode:
	var sm: SketchMode = ctx.main.sketch_mode
	if sm.active:
		sm.cancel()
		await process_frame
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin sketch")
	await process_frame
	sm.snap_enabled = false
	return sm


func _ref(id: String, role: String) -> Dictionary:
	return {"entity": id, "role": role}


func _sk_wrench_head(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	var head: String = sk.add_circle(200.0, 0.0, 22.5)
	var hole: String = sk.add_circle(0.0, 0.0, 5.0)
	var cid: String = sk.add_constraint("radius", [_ref(head, "self")], 22.5)
	sm._ensure_dimension_values()._record_dimension("radius", [head], 22.5, cid)
	var hid: String = sk.add_constraint("radius", [_ref(hole, "self")], 5.0)
	sm._ensure_dimension_values()._record_dimension("radius", [hole], 5.0, hid)


func _sk_spanner_open_end(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	var a: String = sk.add_line(0.0, 0.0, 40.0, 12.0)
	var b: String = sk.add_line(0.0, 0.0, 40.0, -12.0)
	sk.add_constraint("coincident", [_ref(a, "start"), _ref(b, "start")], 0)
	var wid: String = sk.add_constraint("distance", [_ref(a, "end"), _ref(b, "end")], 24.0)
	sm._ensure_dimension_values()._record_dimension("distance", [a, b], 24.0, wid, "jaw_width")
	var aid: String = sk.add_constraint("angle", [_ref(a, "self"), _ref(b, "self")], deg_to_rad(33.4))
	sm._ensure_dimension_values()._record_dimension("angle", [a, b], deg_to_rad(33.4), aid, "jaw_angle")


func _sk_slot(sm: SketchMode) -> void:
	sm._ensure_draw()._add_slot(Vector2(0.0, 0.0), Vector2(40.0, 0.0), 5.0)


func _sk_circle_radius(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	var c: String = sk.add_circle(0.0, 0.0, 10.0)
	var cid: String = sk.add_constraint("radius", [_ref(c, "self")], 10.0)
	sm._ensure_dimension_values()._record_dimension("radius", [c], 10.0, cid)


func _sk_tight_angle(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	var a: String = sk.add_line(0.0, 0.0, 30.0, 0.0)
	var b: String = sk.add_line(0.0, 0.0, 29.66, 4.53)
	sk.add_constraint("coincident", [_ref(a, "start"), _ref(b, "start")], 0)
	sk.add_constraint("horizontal", [_ref(a, "self")], 0)
	var aid: String = sk.add_constraint("angle", [_ref(a, "self"), _ref(b, "self")], deg_to_rad(8.7))
	sm._ensure_dimension_values()._record_dimension("angle", [a, b], deg_to_rad(8.7), aid)


func _dump_rects(sm: SketchMode) -> Dictionary:
	var labels: Array = []
	for item in sm.dimension_label_screen_rects():
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var r: Rect2 = item.get("rect", Rect2())
		labels.append({
			"text": str(item.get("text", "")),
			"index": int(item.get("index", -1)),
			"x": snappedf(r.position.x, 0.01),
			"y": snappedf(r.position.y, 0.01),
			"w": snappedf(r.size.x, 0.01),
			"h": snappedf(r.size.y, 0.01),
		})
	var glyphs: Array = []
	for g in sm.constraint_glyph_screen_rects():
		if typeof(g) != TYPE_DICTIONARY:
			continue
		var gr: Rect2 = g.get("rect", Rect2())
		glyphs.append({
			"type": str(g.get("type", "")),
			"x": snappedf(gr.position.x, 0.01),
			"y": snappedf(gr.position.y, 0.01),
			"w": snappedf(gr.size.x, 0.01),
			"h": snappedf(gr.size.y, 0.01),
		})
	return {"labels": labels, "glyphs": glyphs}


func _compare(name: String, want: Variant, got: Variant) -> void:
	var a := JSON.stringify(_canon(want))
	var b := JSON.stringify(_canon(got))
	check(a == b, "%s rects match golden" % name)
	if a != b:
		printerr("  want %s" % a)
		printerr("  got  %s" % b)


func _canon(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var d := {}
			var keys: Array = (v as Dictionary).keys()
			keys.sort()
			for k in keys:
				d[str(k)] = _canon(v[k])
			return d
		TYPE_ARRAY:
			var a: Array = []
			for item in v:
				a.append(_canon(item))
			return a
		TYPE_FLOAT, TYPE_INT:
			return snappedf(float(v), 0.01)
	return v


func _load_golden() -> Dictionary:
	if not FileAccess.file_exists(GOLDEN):
		return {}
	var f := FileAccess.open(GOLDEN, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func _dump(got: Dictionary) -> void:
	var abs := ProjectSettings.globalize_path(GOLDEN)
	DirAccess.make_dir_recursive_absolute(abs.get_base_dir())
	var f := FileAccess.open(abs, FileAccess.WRITE)
	if f == null:
		printerr("could not write %s" % abs)
		check(false, "write golden")
		return
	f.store_string(JSON.stringify(got, "\t"))
	print("wrote %s" % abs)
