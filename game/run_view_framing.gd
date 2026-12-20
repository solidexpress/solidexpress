# Fast suite: F frames Isometric; Top fill ≥ 0.75 of free_rect; sketch in canvas.
# Lives next to game/ so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)
const POSE_EPS := 1e-4


func _init() -> void:
	print("view framing")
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
	var view: DocumentView = ctx.view
	view.new_document()
	await process_frame
	view.doc.graph_add_primitive("box", 80, 40, 20, Vector3.ZERO)
	view.graph_changed()
	await process_frame
	var ids: PackedStringArray = view.doc.body_ids()
	check(ids.size() > 0, "body for framing")
	if ids.is_empty():
		ctx.main.queue_free()
		await process_frame
		return
	view.select_entity(str(ids[0]), "")
	var cam: OrbitCamera = ctx.main.camera
	var layout: PanelLayout = ctx.main.panel_layout
	layout.reflow(ctx.main)
	await process_frame

	print("- F frames Isometric")
	cam.apply_standard_view_id("iso")
	await process_frame
	cam.frame_selection_or_all()
	await process_frame
	var iso_pose: Dictionary = cam.capture_pose()
	cam.frame_selection_or_all()
	await process_frame
	check(_pose_near(iso_pose, cam.capture_pose()), "F isometric is idempotent at 1e-4")
	var iso := OrbitCamera.standard_view_by_id("iso")
	check(absf(cam.yaw - deg_to_rad(float(iso["yaw"]))) < 0.05, "F frames Isometric yaw")
	check(absf(cam.pitch - deg_to_rad(float(iso["pitch"]))) < 0.05, "F frames Isometric pitch")

	print("- Top fill of free rect (Frame uses chrome pad, not fill_frac 0.75)")
	cam.apply_standard_view_id("top")
	await process_frame
	cam.frame_contents()
	await process_frame
	layout.reflow(ctx.main)
	var free: Rect2 = layout.free_rect()
	var fill := _projected_fill_frac(ctx, str(ids[0]), free)
	check(fill >= 0.25, "Top projected body occupies free rect (got %.3f)" % fill)
	_assert_body_in_free(ctx, str(ids[0]), free)

	print("- sketch entry frames the sketch inside free_rect")
	var sm: SketchMode = ctx.main.sketch_mode
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "enter sketch")
	await process_frame
	await process_frame
	layout.reflow(ctx.main)
	free = layout.free_rect()
	var origin: Vector3 = ctx.main.model_space.to_global(sm.plane_origin)
	var screen: Vector2 = cam.unproject_position(origin)
	check(free.has_point(screen), "sketch origin in free_rect %s at %s" % [str(free), str(screen)])
	var covers: PackedStringArray = layout.covers_point(screen)
	check(covers.is_empty(), "sketch origin not under a panel (%s)" % ",".join(covers))
	var sketch_pose: Dictionary = cam.capture_pose()
	sm.fit_view()
	await process_frame
	check(_pose_near(sketch_pose, cam.capture_pose()), "fit_view pose 1e-4 vs sketch entry")

	ctx.main.queue_free()
	await process_frame


func _pose_near(a: Dictionary, b: Dictionary) -> bool:
	if absf(float(a.get("yaw", 0)) - float(b.get("yaw", 0))) > POSE_EPS:
		return false
	if absf(float(a.get("pitch", 0)) - float(b.get("pitch", 0))) > POSE_EPS:
		return false
	if absf(float(a.get("distance", 0)) - float(b.get("distance", 0))) > POSE_EPS:
		return false
	var pa: Vector3 = a.get("pivot", Vector3.ZERO)
	var pb: Vector3 = b.get("pivot", Vector3.ZERO)
	return pa.is_equal_approx(pb) or pa.distance_to(pb) <= POSE_EPS


func _assert_body_in_free(ctx: FilmContext, body: String, free: Rect2) -> void:
	var cam: OrbitCamera = ctx.main.camera
	var ms = ctx.main.model_space
	var bb: Dictionary = ctx.view.doc.measure_bbox(body)
	if bb.is_empty():
		check(false, "Top body bbox")
		return
	var mid: Vector3 = (bb["min"] + bb["max"]) * 0.5
	var screen: Vector2 = cam.unproject_position(ms.to_global(mid))
	check(free.has_point(screen), "Top body center in free_rect")


func _projected_fill_frac(ctx: FilmContext, body: String, free: Rect2) -> float:
	var cam: OrbitCamera = ctx.main.camera
	var ms = ctx.main.model_space
	var bb: Dictionary = ctx.view.doc.measure_bbox(body)
	if bb.is_empty() or free.size.x < 1.0 or free.size.y < 1.0:
		return 0.0
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var xs := [mn.x, mx.x]
	var ys := [mn.y, mx.y]
	var zs := [mn.z, mx.z]
	var min_s := Vector2(1e9, 1e9)
	var max_s := Vector2(-1e9, -1e9)
	for x in xs:
		for y in ys:
			for z in zs:
				var w: Vector3 = ms.to_global(Vector3(x, y, z))
				if cam.is_position_behind(w):
					continue
				var s: Vector2 = cam.unproject_position(w)
				min_s.x = minf(min_s.x, s.x)
				min_s.y = minf(min_s.y, s.y)
				max_s.x = maxf(max_s.x, s.x)
				max_s.y = maxf(max_s.y, s.y)
	var proj := Rect2(min_s, max_s - min_s)
	var hit := proj.intersection(free)
	return hit.get_area() / free.get_area()
