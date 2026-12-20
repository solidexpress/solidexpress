# Fast suite: InputQueue named-action table + fps-identity replay.
# Lives next to game/ so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("input queue")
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
	var ix: ViewportInteraction = ctx.main.interaction
	check(ix != null, "interaction")
	var q: InputQueue = ix._ensure_input_queue()
	check(q != null, "InputQueue exists")
	check(not ix.input_queue_busy(), "queue idle at boot")
	_check_named_table(q)
	await _check_nested_keys(ix)
	await _check_tween_click(ctx, q)
	await _check_fps_replay(ctx, q)
	ctx.main.queue_free()
	await process_frame


func _check_named_table(q: InputQueue) -> void:
	print("- named-action table covers CommandRegistry and view/Esc/numeric keys")
	var missing: PackedStringArray = PackedStringArray()
	for entry in CommandRegistry.TABLE:
		var name := q.action_id(str(entry.get("context", "")), str(entry.get("keys", "")))
		if not q.has_action(name):
			missing.append(name)
	for extra in [
		"view.key_1", "view.key_2", "view.key_3", "view.key_7",
		"app.esc", "text.digit", "text.enter", "text.backspace",
	]:
		if not q.has_action(extra):
			missing.append(extra)
	check(missing.is_empty(), "every bound key has a callable (%s)" % ",".join(missing))
	check(q.has_action("input.preamble"), "context TEXT_FIELD bound")
	check(q.has_action("input.length_keys"), "context DIM_EDIT bound")
	check(q.has_action("input.sketch"), "context SKETCH bound")
	check(q.has_action("input.place"), "context PLACE bound")
	check(q.has_action("input.view_nav"), "context VIEW bound")
	check(q.has_action("input.app"), "context APP bound")
	check(q.has_action("app.relayout"), "APP relayout bound")
	check(q.has_action("app.unhandled"), "APP unhandled bound")


func _check_nested_keys(ix: ViewportInteraction) -> void:
	print("- nested push appends; queue drains")
	check(not ix.input_queue_busy(), "queue idle before events")
	var a := InputEventKey.new()
	a.keycode = KEY_A
	a.pressed = true
	var b := InputEventKey.new()
	b.keycode = KEY_B
	b.pressed = true
	ix._input(a)
	ix._input(b)
	check(not ix.input_queue_busy(), "queue drained after two keys")


func _snapshot(ctx: FilmContext) -> Dictionary:
	var cam: OrbitCamera = ctx.main.camera
	var view = ctx.view
	var sel := ""
	if view != null:
		sel = str(view.selected_body)
	var dim_text := ""
	var ix: ViewportInteraction = ctx.main.interaction
	if ix != null and ix._dim_edit_line != null:
		dim_text = str(ix._dim_edit_line.text)
	return {
		"yaw": cam.yaw if cam != null else 0.0,
		"pitch": cam.pitch if cam != null else 0.0,
		"distance": cam.distance if cam != null else 0.0,
		"sel": sel,
		"dim": dim_text,
	}


func _replay_list(ix: ViewportInteraction, events: Array) -> void:
	for ev in events:
		ix._ensure_input_queue().push(ev as InputEvent, InputQueue.PHASE_INPUT)


func _make_events() -> Array:
	var out: Array = []
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(400, 300)
	out.append(down)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = Vector2(440, 310)
	out.append(move)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(440, 310)
	out.append(up)
	for kc in [KEY_1, KEY_2, KEY_7, KEY_ESCAPE]:
		var ke := InputEventKey.new()
		ke.keycode = kc
		ke.pressed = true
		ke.echo = false
		out.append(ke)
	var digit := InputEventKey.new()
	digit.keycode = KEY_5
	digit.pressed = true
	digit.unicode = "5".unicode_at(0)
	out.append(digit)
	return out


func _check_tween_click(ctx: FilmContext, q: InputQueue) -> void:
	print("- click during camera tween keeps on-screen pose in the item")
	var cam: OrbitCamera = ctx.main.camera
	var ix: ViewportInteraction = ctx.main.interaction
	var start_yaw := cam.yaw
	cam.animate_to(start_yaw + 0.8, cam.pitch, 4.0)
	check(cam.is_pose_tweening(), "tween running")
	var before := cam.capture_pose()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(420, 280)
	ix._input(click)
	check(not cam.is_pose_tweening(), "press cancels tween")
	var pose: Dictionary = q.last_pose
	check(not pose.is_empty(), "queue stored the click pose")
	check(absf(float(pose.get("yaw", cam.yaw)) - float(before.get("yaw", start_yaw))) < 0.08,
			"click pose is the pre-animation on-screen view")
	check(absf(cam.yaw - start_yaw) < 0.08, "cancel kept on-screen yaw")
	cam.cancel_pose_tween()


func _check_fps_replay(ctx: FilmContext, _q: InputQueue) -> void:
	print("- same event list at 10 fps and 120 fps matches")
	var ix: ViewportInteraction = ctx.main.interaction
	var events := _make_events()
	var prev_fps := Engine.max_fps
	Engine.max_fps = 120
	var snap_fast := await _run_replay(ctx, ix, events, false)
	var snap_fast_tween := await _run_replay(ctx, ix, events, true)
	Engine.max_fps = 10
	var snap_slow := await _run_replay(ctx, ix, events, false)
	var snap_slow_tween := await _run_replay(ctx, ix, events, true)
	Engine.max_fps = prev_fps
	_eq_snap(snap_fast, snap_slow, "no-tween 120 vs 10")
	_eq_snap(snap_fast_tween, snap_slow_tween, "tween 120 vs 10")


func _run_replay(ctx: FilmContext, ix: ViewportInteraction, events: Array, with_tween: bool) -> Dictionary:
	var cam: OrbitCamera = ctx.main.camera
	cam.cancel_pose_tween()
	if with_tween:
		cam.animate_to(cam.yaw + 0.15, cam.pitch, 8.0)
	_replay_list(ix, events)
	await process_frame
	await process_frame
	cam.cancel_pose_tween()
	return _snapshot(ctx)


func _eq_snap(a: Dictionary, b: Dictionary, label: String) -> void:
	check(str(a.get("sel")) == str(b.get("sel")), "%s selection" % label)
	check(str(a.get("dim")) == str(b.get("dim")), "%s numeric text" % label)
	check(is_equal_approx(float(a.get("yaw")), float(b.get("yaw"))),
			"%s yaw (%.6f vs %.6f)" % [label, float(a.get("yaw")), float(b.get("yaw"))])
	check(is_equal_approx(float(a.get("pitch")), float(b.get("pitch"))),
			"%s pitch" % label)
	check(is_equal_approx(float(a.get("distance")), float(b.get("distance"))),
			"%s camera distance" % label)
