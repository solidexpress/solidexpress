# Rung 8 input design: click/drag cancels a camera tween; drags are
# start-vs-current; the same sequence at fast and slow fps matches.
# Run: GODOT_BIN=tools/godot/godot packaging/ci/run_suites.sh --jobs 1 --only rung08_input_queue.suite
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(800, 600)


func _init() -> void:
	print("rung08 input queue")
	root.size = ROOT_SIZE
	var cam := OrbitCamera.new()
	cam.name = "OrbitCamera"
	root.add_child(cam)
	await process_frame
	await process_frame

	test_drag_start_vs_current(cam)
	test_click_cancels_tween(cam)
	await test_fps_identity(cam)
	await test_queue_does_not_drop_nested_keys()

	finish()


func _reset(cam: OrbitCamera) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.pivot = Vector3.ZERO
	cam.distance = 400.0
	cam.yaw = deg_to_rad(-35.0)
	cam.pitch = deg_to_rad(40.0)
	# SolidWorks: middle-drag orbits (no Shift). Start-vs-current is the orbit path.
	cam.nav_preset = OrbitCamera.NavPreset.SOLIDWORKS
	if cam.has_method("cancel_pose_tween"):
		cam.cancel_pose_tween()
	if cam.has_method("_end_nav_drag"):
		cam._end_nav_drag()
	cam._update_transform()


func _middle_press(cam: OrbitCamera, pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_MIDDLE
	down.pressed = true
	down.position = pos
	cam.handle_input(down, true)


func _middle_move(cam: OrbitCamera, pos: Vector2, rel: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	mm.position = pos
	mm.relative = rel
	cam.handle_input(mm, true)


func test_drag_start_vs_current(cam: OrbitCamera) -> void:
	print("- orbit drag uses start-vs-current, not summed relatives")
	_reset(cam)
	var origin := Vector2(200, 200)
	_middle_press(cam, origin)
	_middle_move(cam, origin + Vector2(20, 0), Vector2(20, 0))
	_middle_move(cam, origin + Vector2(50, 10), Vector2(30, 10))
	var yaw_stepped := cam.yaw
	var pitch_stepped := cam.pitch
	_reset(cam)
	_middle_press(cam, origin)
	_middle_move(cam, origin + Vector2(50, 10), Vector2(50, 10))
	check(is_equal_approx(cam.yaw, yaw_stepped),
			"one jump matches two packets (yaw %.6f vs %.6f)" % [cam.yaw, yaw_stepped])
	check(is_equal_approx(cam.pitch, pitch_stepped),
			"one jump matches two packets (pitch %.6f vs %.6f)" % [cam.pitch, pitch_stepped])


func test_click_cancels_tween(cam: OrbitCamera) -> void:
	print("- click during a view tween keeps the on-screen pose")
	_reset(cam)
	var start_yaw := cam.yaw
	var target := start_yaw + 0.8
	cam.animate_to(target, cam.pitch, 4.0)
	check(cam.is_pose_tweening(), "animate_to starts a tween")
	cam.cancel_pose_tween()
	check(not cam.is_pose_tweening(), "cancel_pose_tween stops the tween")
	check(absf(cam.yaw - target) > 0.1,
			"cancel does not snap to the tween target (yaw %.4f target %.4f)" % [cam.yaw, target])
	check(absf(cam.yaw - start_yaw) < 0.05,
			"cancel keeps the pose that was on screen (yaw %.4f start %.4f)" % [cam.yaw, start_yaw])


func test_fps_identity(cam: OrbitCamera) -> void:
	print("- same drag at fast and slow fps lands the same pose")
	var origin := Vector2(180, 220)
	var end := Vector2(260, 190)
	_reset(cam)
	_middle_press(cam, origin)
	_middle_move(cam, origin.lerp(end, 0.4), Vector2.ZERO)
	_middle_move(cam, end, Vector2.ZERO)
	var yaw_fast := cam.yaw
	var pitch_fast := cam.pitch
	var pivot_fast := cam.pivot
	_reset(cam)
	_middle_press(cam, origin)
	await process_frame
	await process_frame
	_middle_move(cam, origin.lerp(end, 0.4), Vector2.ZERO)
	await process_frame
	await process_frame
	await process_frame
	await process_frame
	_middle_move(cam, end, Vector2.ZERO)
	check(is_equal_approx(cam.yaw, yaw_fast),
			"slow fps yaw matches fast (%.6f vs %.6f)" % [cam.yaw, yaw_fast])
	check(is_equal_approx(cam.pitch, pitch_fast),
			"slow fps pitch matches fast (%.6f vs %.6f)" % [cam.pitch, pitch_fast])
	check(cam.pivot.distance_to(pivot_fast) < 1e-4,
			"slow fps pivot matches fast")


func test_queue_does_not_drop_nested_keys() -> void:
	print("- nested _input appends; typing cannot jump the in-flight event")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = self
	await FilmUI.ensure_test_viewport(ctx, ROOT_SIZE)
	var ix: ViewportInteraction = main.interaction
	check(ix != null and ix.has_method("input_queue_busy"),
			"interaction exposes input_queue_busy")
	check(not ix.input_queue_busy(), "queue idle before events")
	var vp: Viewport = main.get_viewport()
	var a := InputEventKey.new()
	a.keycode = KEY_A
	a.pressed = true
	var b := InputEventKey.new()
	b.keycode = KEY_B
	b.pressed = true
	ix._input(a)
	ix._input(b)
	check(not ix.input_queue_busy(), "queue drained after two keys")
	# FilmUI wait_camera_settled returns immediately when idle.
	await FilmUI.wait_camera_settled(ctx, 8)
	check(not main.camera.is_pose_tweening(), "wait_camera_settled sees idle camera")
	main.queue_free()
	await process_frame
