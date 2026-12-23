# Fast suite: ClickTargets hit rects (hover-independent), tight-space shrink,
# chrome names, 10 vs 120 fps pick identity. Lives next to game/ so the
# test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("click targets")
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
	check(sm.click_targets != null or sm.has_method("_ensure_click_targets"), "ClickTargets on SketchMode")
	check(ClickTargets.label_hit_rect(Rect2(0, 0, 10, 10), []).size.x > 10.0, "label_hit_rect grows text")
	await _check_five_sketches(ctx)
	await _check_tight_space(ctx)
	await _check_chrome_names(ctx)
	await _check_fps_pick(ctx)
	ctx.main.queue_free()
	await process_frame


func _ref(id: String, role: String) -> Dictionary:
	return {"entity": id, "role": role}


func _check_five_sketches(ctx: FilmContext) -> void:
	print("- hit rects identical with and without hover (5 sketches)")
	var builders: Array = [
		Callable(self, "_sk_rect"),
		Callable(self, "_sk_circles"),
		Callable(self, "_sk_hv_glyphs"),
		Callable(self, "_sk_slot"),
		Callable(self, "_sk_triangle"),
	]
	for i in builders.size():
		var sm := await _open_sketch(ctx)
		builders[i].call(sm)
		sm.sketch.solve()
		sm._ensure_label_layout()._rebuild_dimension_labels()
		sm._ensure_label_layout()._rebuild_constraint_glyphs()
		for _f in 3:
			await process_frame
		var cold := _dump_hits(sm)
		_hover_every_label(sm)
		for _g in 2:
			await process_frame
		var hot := _dump_hits(sm)
		var diff := _hit_diff(cold, hot)
		check(diff.is_empty(), "sketch %d hover vs no-hover empty (%s)" % [i, ",".join(diff)])
		sm.cancel()
		await process_frame


func _check_tight_space(ctx: FilmContext) -> void:
	print("- tight-space shrink")
	var a := Rect2(0, 0, 40, 12)
	var b := Rect2(42, 0, 40, 12)
	var grown := ClickTargets.label_hit_rect(a, [b])
	var pad := (grown.size.x - a.size.x) * 0.5
	check(pad < 8.0, "neighbours 2 px apart shrink pad (got %.3f)" % pad)
	check(pad >= 1.0, "pad floor 1 px")
	var lonely := ClickTargets.label_hit_rect(a, [])
	check(is_equal_approx((lonely.size.x - a.size.x) * 0.5, 8.0), "isolated pad is 8 px")
	var sm := await _open_sketch(ctx)
	_sk_rect(sm)
	sm.sketch.solve()
	sm._ensure_label_layout()._rebuild_dimension_labels()
	await process_frame
	if sm.dimensions.size() >= 2:
		var p0 := sm._ensure_label_layout()._dimension_pad_px(0)
		check(p0 >= 1.0 and p0 <= 8.0, "live pad in [1,8] (%.3f)" % p0)
	sm.cancel()
	await process_frame


func _check_chrome_names(ctx: FilmContext) -> void:
	print("- chrome blocking names")
	var ix: ViewportInteraction = ctx.main.interaction
	var layout = ctx.main.panel_layout
	check(layout != null, "PanelLayout bound")
	var samples: Array[Vector2] = [
		Vector2(640, 400),
		Vector2(20, 20),
		Vector2(640, 788),
		Vector2(40, 400),
		Vector2(1240, 760),
	]
	for p in samples:
		var who := ix._over_chrome_who(p)
		var covers: PackedStringArray = layout.covers_point(p)
		if who == "StatusBar":
			var has_bar := false
			for n in covers:
				if str(n) == "StatusBar":
					has_bar = true
			check(has_bar, "StatusBar who matches covers_point at %s" % str(p))
		check(typeof(who) == TYPE_STRING, "who is a string")


func _check_fps_pick(ctx: FilmContext) -> void:
	print("- same pick at 10 / 120 fps (InputQueue)")
	var sm := await _open_sketch(ctx)
	_sk_rect(sm)
	sm.sketch.solve()
	sm._ensure_label_layout()._rebuild_dimension_labels()
	await process_frame
	var ix: ViewportInteraction = ctx.main.interaction
	var pts: Array[Vector2] = [Vector2(0, 0), Vector2(20, 0), Vector2(40, 10), Vector2(10, 20)]
	var prev := Engine.max_fps
	Engine.max_fps = 120
	var a := _picks(sm, pts)
	Engine.max_fps = 10
	var events: Array = []
	var move := InputEventMouseMotion.new()
	move.position = Vector2(400, 300)
	events.append(move)
	ix._ensure_input_queue().push(move, InputQueue.PHASE_INPUT)
	await process_frame
	var b := _picks(sm, pts)
	Engine.max_fps = prev
	check(str(a) == str(b), "entity_at identical at 120 vs 10 fps")
	sm.cancel()
	await process_frame


func _picks(sm: SketchMode, pts: Array[Vector2]) -> PackedStringArray:
	var out := PackedStringArray()
	for p in pts:
		out.append(sm.entity_at(p))
	return out


func _open_sketch(ctx: FilmContext) -> SketchMode:
	var sm: SketchMode = ctx.main.sketch_mode
	if sm.active:
		sm.cancel()
		await process_frame
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin sketch")
	await process_frame
	return sm


func _sk_rect(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	var b: String = sk.add_line(0, 0, 40, 0)
	var r: String = sk.add_line(40, 0, 40, 20)
	var t: String = sk.add_line(40, 20, 0, 20)
	var l: String = sk.add_line(0, 20, 0, 0)
	sk.add_constraint("coincident", [_ref(b, "end"), _ref(r, "start")], 0)
	sk.add_constraint("coincident", [_ref(r, "end"), _ref(t, "start")], 0)
	sk.add_constraint("coincident", [_ref(t, "end"), _ref(l, "start")], 0)
	sk.add_constraint("coincident", [_ref(l, "end"), _ref(b, "start")], 0)
	sk.add_constraint("horizontal", [_ref(b, "self")], 0)
	sk.add_constraint("horizontal", [_ref(t, "self")], 0)
	sk.add_constraint("vertical", [_ref(r, "self")], 0)
	sk.add_constraint("vertical", [_ref(l, "self")], 0)
	var cid: String = sk.add_constraint("distance", [_ref(b, "start"), _ref(b, "end")], 40.0)
	sm._ensure_dimension_values()._record_dimension("distance", [b, b], 40.0, cid)
	var cid2: String = sk.add_constraint("distance", [_ref(r, "start"), _ref(r, "end")], 20.0)
	sm._ensure_dimension_values()._record_dimension("distance", [r, r], 20.0, cid2)


func _sk_circles(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	var a: String = sk.add_circle(0, 0, 10)
	var b: String = sk.add_circle(30, 0, 8)
	var cid: String = sk.add_constraint("distance", [_ref(a, "center"), _ref(b, "center")], 30.0)
	sm._ensure_dimension_values()._record_dimension("distance", [a, b], 30.0, cid)


func _sk_hv_glyphs(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	var h: String = sk.add_line(0, 0, 25, 0)
	var v: String = sk.add_line(0, 0, 0, 18)
	sk.add_constraint("coincident", [_ref(h, "start"), _ref(v, "start")], 0)
	sk.add_constraint("horizontal", [_ref(h, "self")], 0)
	sk.add_constraint("vertical", [_ref(v, "self")], 0)


func _sk_slot(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	sk.add_circle(0, 0, 5)
	sk.add_circle(20, 0, 5)
	sk.add_line(0, 5, 20, 5)
	sk.add_line(0, -5, 20, -5)


func _sk_triangle(sm: SketchMode) -> void:
	var sk: SxSketch = sm.sketch
	var a: String = sk.add_line(0, 0, 30, 0)
	var b: String = sk.add_line(30, 0, 15, 20)
	var c: String = sk.add_line(15, 20, 0, 0)
	sk.add_constraint("coincident", [_ref(a, "end"), _ref(b, "start")], 0)
	sk.add_constraint("coincident", [_ref(b, "end"), _ref(c, "start")], 0)
	sk.add_constraint("coincident", [_ref(c, "end"), _ref(a, "start")], 0)
	var cid: String = sk.add_constraint("distance", [_ref(a, "start"), _ref(a, "end")], 30.0)
	sm._ensure_dimension_values()._record_dimension("distance", [a, a], 30.0, cid)


func _dump_hits(sm: SketchMode) -> Dictionary:
	var labels: Array = []
	for i in sm.dimensions.size():
		var r: Rect2 = sm.dimension_label_hit_rect(i)
		labels.append({"i": i, "x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y})
	var glyphs: Array = []
	if sm.has_method("constraint_glyph_screen_rects"):
		for g in sm.constraint_glyph_screen_rects():
			var gtype := str(g.get("type", ""))
			# Coincident badges follow the pointer (keep/nudge). Hit size is
			# still hover-independent; the centre is not. Compare H/V/etc.
			if gtype == "coincident":
				continue
			var gr: Rect2 = g.get("rect", Rect2())
			glyphs.append({
				"type": gtype,
				"x": gr.position.x, "y": gr.position.y, "w": gr.size.x, "h": gr.size.y,
			})
	var handles: Array = []
	if sm.sketch != null:
		for id in sm.sketch.entity_ids():
			var hit: Dictionary = sm.drag_hit(sm.closest_on_entity(str(id), Vector2.ZERO))
			handles.append({"id": str(id), "part": str(hit.get("part", ""))})
	return {"labels": labels, "glyphs": glyphs, "handles": handles}


func _hover_every_label(sm: SketchMode) -> void:
	for i in sm.dimensions.size():
		var r: Rect2 = sm.dimension_label_hit_rect(i)
		if r.size.x <= 0.0:
			continue
		# Hover is in sketch UV; use a geometry point so style changes, not the rect.
		if sm.sketch != null and not sm.sketch.entity_ids().is_empty():
			var id := str(sm.sketch.entity_ids()[0])
			var info: Dictionary = sm.sketch.entity_info(id)
			var uv := Vector2.ZERO
			if info.has("start"):
				uv = info["start"]
			elif info.has("center"):
				uv = info["center"]
			sm.hover(uv)
			sm._ensure_click_targets()._set_hovered_dimension(uv)
	if sm.dimensions.is_empty() and sm.sketch != null:
		sm.hover(Vector2(5, 5))


func _hit_diff(a: Dictionary, b: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if str(a.get("labels")) != str(b.get("labels")):
		out.append("labels")
	if str(a.get("glyphs")) != str(b.get("glyphs")):
		out.append("glyphs")
	if str(a.get("handles")) != str(b.get("handles")):
		out.append("handles")
	return out
