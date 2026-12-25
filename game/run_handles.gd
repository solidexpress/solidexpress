# F7: DragRuler snaps, Press-Pull recorded edits, triad, drag-sign fillet/chamfer.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("handles")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	_check_ruler_math()
	await _run()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	finish()


func _check_ruler_math() -> void:
	print("- DragRuler zoom-scaled snap")
	check(is_equal_approx(DragRuler.step_mm(10.0), 0.1), "zoom-in 0.1 mm")
	check(is_equal_approx(DragRuler.step_mm(4.0), 0.5), "mid 0.5 mm")
	check(is_equal_approx(DragRuler.step_mm(1.0), 1.0), "zoom-out 1.0 mm")
	check(is_equal_approx(DragRuler.snap_value(23.417, 1.0), 23.0), "snap 1 mm")
	check(is_equal_approx(DragRuler.snap_value(23.417, 0.5), 23.5), "snap 0.5 mm")
	check(is_equal_approx(DragRuler.snap_value(23.417, 0.1), 23.4), "snap 0.1 mm")
	check(DragRuler.fits_step(23.0, 1.0), "integer fits 1 mm")
	check(not DragRuler.fits_step(23.417, 1.0), "messy value rejected")
	var ruler := DragRuler.new()
	ruler.begin("length", "feature.press_pull", {}, null)
	ruler.update_raw(23.417, null)
	check(DragRuler.fits_step(ruler.snapped, ruler.step), "drag snap has no extra decimals")
	var typed: Dictionary = ruler.apply_exact("23.417")
	check(bool(typed.get("ok", false)), "ExactValue parse")
	check(is_equal_approx(ruler.snapped, 23.417), "typed value kept")
	var fast := {"start_pos": Vector2(10, 10), "current_pos": Vector2(40, 10), "t_msec": 0, "frame": 1}
	var slow := {"start_pos": Vector2(10, 10), "current_pos": Vector2(40, 10), "t_msec": 800, "frame": 48}
	check(DragRuler.pointer_delta(fast) == DragRuler.pointer_delta(slow), "fast/slow FPS same delta")


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	var bus: CommandBus = ctx.main._ensure_command_bus()
	check(bus != null, "CommandBus")
	await _check_press_pull(ctx, bus)
	await _check_triad(ctx, bus)
	await _check_dressup(ctx, bus)
	ctx.main.queue_free()
	await process_frame


func _box(ctx: FilmContext, bus: CommandBus, w := 40.0, h := 30.0, d := 20.0) -> String:
	bus.run("document.new", {"kind": "part"})
	var sm: SketchMode = ctx.main.sketch_mode
	if sm != null and not sm.active:
		sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP)
	if sm != null and sm.sketch != null:
		sm.sketch.add_line(0, 0, w, 0)
		sm.sketch.add_line(w, 0, w, h)
		sm.sketch.add_line(w, h, 0, h)
		sm.sketch.add_line(0, h, 0, 0)
		sm.run_solve()
	var r: Dictionary = bus.run("feature.press_pull", {"distance": d, "op": "new"})
	check(bool(r.get("ok", false)), "region Press-Pull extrude")
	ctx.view.refresh()
	var ids: PackedStringArray = ctx.view.doc.body_ids()
	return ids[0] if ids.size() > 0 else ""


func _check_press_pull(ctx: FilmContext, bus: CommandBus) -> void:
	print("- Press-Pull sketch region + recorded move_face")
	var body := _box(ctx, bus)
	check(body != "", "body after region pull")
	var vol0: float = ctx.view.doc.body_volume(body) if ctx.view.doc.has_method("body_volume") else 0.0
	var faces: PackedStringArray = ctx.view.doc.get_face_ids(body)
	check(faces.size() > 0, "faces")
	var top := faces[0]
	for fid in faces:
		var raw: Variant = JSON.parse_string(ctx.view.doc.describe_face_json(fid)) if ctx.view.doc.has_method("describe_face_json") else {}
		if raw is Dictionary and str(raw.get("semantic_tag", "")) == "top":
			top = fid
			break
	ctx.view.selected_body = body
	ctx.view.selected_face = top
	var mv: Dictionary = bus.run("feature.move_face", {"face": top, "distance": 3.0})
	check(bool(mv.get("ok", false)), "move_face ok")
	var named := false
	var move_id := ""
	for f in ctx.view.doc.graph_features():
		var nm := str(f.get("name", ""))
		if nm.contains("Move face"):
			named = true
			move_id = str(f.get("id", ""))
	check(named, "timeline Move face 3.0 mm")
	if ctx.view.doc.has_method("body_volume") and vol0 > 0.0:
		check(ctx.view.doc.body_volume(body) > vol0 + 1.0, "volume grew")
	var und: Dictionary = bus.run("undo")
	check(bool(und.get("ok", false)), "undo move_face")
	if move_id != "":
		bus.run("redo")
		var params := "{}"
		for f in ctx.view.doc.graph_features():
			if str(f.get("id", "")) == move_id:
				params = str(f.get("params", "{}"))
				var p: Variant = JSON.parse_string(params)
				if p is Dictionary:
					p["distance"] = 5.0
					params = JSON.stringify(p)
		var ed: Dictionary = bus.run("feature.edit_params", {"feature": move_id, "params": params})
		check(bool(ed.get("ok", false)), "re-edit move_face")


func _check_triad(ctx: FilmContext, bus: CommandBus) -> void:
	print("- triad translate/rotate + Tab exact")
	var body := _box(ctx, bus, 20, 20, 10)
	ctx.view.selected_body = body
	var ix = ctx.main.interaction
	if ix != null and ix.has_method("_ensure_pointer_gesture"):
		var hs: HandleSystem = ix._ensure_pointer_gesture().handles() as HandleSystem
		check(hs.triad_handles().size() == 6, "compact triad 3+3")
		hs.begin_drag(hs.triad_handles()[0], Vector2(100, 100), {
			"start_pos": Vector2(100, 100), "current_pos": Vector2(100, 100),
		})
		var exact: Dictionary = hs.commit_exact("4")
		check(bool(exact.get("ok", false)) or hs.session == "", "Tab exact on triad")
	var tr: Dictionary = bus.run("body.translate", {"dx": 5.0, "dy": 0.0, "dz": 0.0, "body": body})
	check(bool(tr.get("ok", false)), "body.translate")
	var rot: Dictionary = bus.run("body.rotate", {"angle": deg_to_rad(15.0), "axis": [0, 0, 1], "body": body})
	check(bool(rot.get("ok", false)), "body.rotate")


func _check_dressup(ctx: FilmContext, bus: CommandBus) -> void:
	print("- drag-sign fillet vs chamfer + eyedropper")
	var body := _box(ctx, bus, 30, 30, 30)
	ctx.view.selected_body = body
	var edges: PackedStringArray = ctx.view.doc.get_edge_ids(body)
	check(edges.size() > 0, "edges")
	ctx.view.selected_edge = edges[0]
	var fil: Dictionary = bus.run("feature.fillet", {"radius": 2.0, "edges": [edges[0]]})
	check(bool(fil.get("ok", false)), "fillet + sign")
	var body2 := _box(ctx, bus, 30, 30, 30)
	ctx.view.selected_body = body2
	var edges2: PackedStringArray = ctx.view.doc.get_edge_ids(body2)
	check(edges2.size() > 0, "chamfer edges")
	ctx.view.selected_edge = edges2[0]
	var ch: Dictionary = bus.run("feature.chamfer", {"distance": 1.5, "edges": [edges2[0]]})
	check(bool(ch.get("ok", false)), "chamfer - sign")
	bus.run("document.new", {"kind": "part"})
	var cyl: Dictionary = bus.run("run_commands", {"commands": [
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.circle", "args": {"center": [0, 0], "radius": 6.0}},
		{"name": "feature.extrude", "args": {"distance": 12.0, "op": "new"}},
	]})
	check(bool(cyl.get("ok", false)), "cylinder for eyedrop")
	ctx.view.refresh()
	var cyl_ids: PackedStringArray = ctx.view.doc.body_ids()
	var cyl_body := cyl_ids[0] if cyl_ids.size() > 0 else ""
	var cyl_face := ""
	if cyl_body != "":
		for fid in ctx.view.doc.get_face_ids(cyl_body):
			if not ctx.view.doc.has_method("describe_face_json"):
				break
			var raw: Variant = JSON.parse_string(ctx.view.doc.describe_face_json(fid))
			if raw is Dictionary:
				var rr := float(raw.get("radius", raw.get("R", 0.0)))
				if rr > 0.0:
					cyl_face = fid
					break
	check(cyl_face != "", "cylindrical face")
	var eye: Dictionary = bus.run("feature.eyedropper", {"face": cyl_face})
	check(bool(eye.get("ok", false)), "eyedropper radius")
	check(float(eye.get("radius", 0.0)) > 0.0, "copied radius")
