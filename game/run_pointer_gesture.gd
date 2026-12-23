# Fast suite: PointerGesture press / release / box / abandon / swallow,
# 10 vs 120 fps dispositions, dead first click. Lives next to game/ so the
# test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("pointer gesture")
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
	var g: PointerGesture = ix._ensure_pointer_gesture()
	check(g != null, "PointerGesture exists")
	check(g.state == PointerGesture.State.IDLE, "starts IDLE")
	await _check_press_release(ix, g)
	await _check_box_abandon(ctx, ix, g)
	_check_swallow(g)
	await _check_fps_dispositions(ctx, ix, g)
	await _check_dead_first_click(ix, g)
	ctx.main.queue_free()
	await process_frame


func _lmb(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	return ev


func _check_press_release(ix: ViewportInteraction, g: PointerGesture) -> void:
	print("- press / release on empty canvas")
	g.last_click_disposition = ""
	g.state = PointerGesture.State.IDLE
	g._on_press(Vector2(640, 400))
	check(g.state == PointerGesture.State.PRESSED, "press → PRESSED")
	check(ix._pressed, "host _pressed after press")
	g._on_release(Vector2(640, 400))
	check(g.state == PointerGesture.State.RELEASED, "release → RELEASED")
	check(not ix._pressed, "host _pressed cleared on release")
	await process_frame


func _check_box_abandon(ctx: FilmContext, ix: ViewportInteraction, g: PointerGesture) -> void:
	print("- sketch box then abandon")
	var sm: SketchMode = ctx.main.sketch_mode
	if sm.active:
		sm.cancel()
		await process_frame
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin sketch")
	await process_frame
	g.last_click_disposition = ""
	g._begin_select_gesture(Vector2(500, 320), false)
	check(g.last_click_disposition.begins_with("sketch-"),
			"select gesture notes sketch-* (got '%s')" % g.last_click_disposition)
	if g.last_click_disposition.begins_with("sketch-box"):
		ix._sketch_box_active = true
		g._on_drag(Vector2(560, 380))
		check(g.state == PointerGesture.State.BOX, "box drag → BOX (got %d)" % g.state)
	g._abandon_open_sketch_press()
	check(g.state == PointerGesture.State.ABANDONED, "abandon → ABANDONED")
	check(not ix._sketch_box_pending and not ix._sketch_box_active, "box flags cleared")
	sm.cancel()
	await process_frame


func _check_swallow(g: PointerGesture) -> void:
	print("- swallow finish-press on Extrude pixel")
	g._disarm_finish_click_shield()
	g._finish_click_shield_armed = true
	g._finish_click_rect = Rect2(100, 100, 80, 40)
	g.last_click_disposition = ""
	var ev := _lmb(Vector2(120, 115), true)
	check(g._swallow_finish_press(ev), "swallow returns true on shield rect")
	check(g.state == PointerGesture.State.SWALLOWED, "swallow → SWALLOWED")
	check(g.last_click_disposition == "drop:shield",
			"swallow disposition drop:shield (got '%s')" % g.last_click_disposition)
	var miss := _lmb(Vector2(700, 500), true)
	g._finish_click_shield_armed = true
	g._finish_click_rect = Rect2(100, 100, 80, 40)
	check(not g._swallow_finish_press(miss), "press off the shield is not swallowed")
	g._disarm_finish_click_shield()


func _replay_dispositions(ix: ViewportInteraction, g: PointerGesture, sm: SketchMode) -> PackedStringArray:
	var out := PackedStringArray()
	g.last_click_disposition = ""
	g.state = PointerGesture.State.IDLE
	g._on_press(Vector2(640, 400))
	out.append("%s/%d" % [g.last_click_disposition, g.state])
	g._on_drag(Vector2(655, 410))
	out.append("%s/%d" % [g.last_click_disposition, g.state])
	g._on_release(Vector2(655, 410))
	out.append("%s/%d" % [g.last_click_disposition, g.state])
	if sm != null and sm.active:
		g.last_click_disposition = ""
		g._begin_select_gesture(Vector2(480, 300), false)
		out.append(g.last_click_disposition)
		g._abandon_open_sketch_press()
		out.append(str(g.state))
	g._finish_click_shield_armed = true
	g._finish_click_rect = Rect2(200, 200, 60, 30)
	g.last_click_disposition = ""
	g._swallow_finish_press(_lmb(Vector2(210, 210), true))
	out.append("%s/%d" % [g.last_click_disposition, g.state])
	g._disarm_finish_click_shield()
	return out


func _check_fps_dispositions(ctx: FilmContext, ix: ViewportInteraction, g: PointerGesture) -> void:
	print("- same dispositions at 10 fps and 120 fps")
	var sm: SketchMode = ctx.main.sketch_mode
	if not sm.active:
		check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin for fps")
		await process_frame
	var prev := Engine.max_fps
	Engine.max_fps = 120
	var fast := _replay_dispositions(ix, g, sm)
	Engine.max_fps = 10
	var slow := _replay_dispositions(ix, g, sm)
	Engine.max_fps = prev
	check(str(fast) == str(slow), "dispositions 120 vs 10 (%s vs %s)" % [str(fast), str(slow)])
	check(not fast.is_empty(), "replay produced dispositions")
	sm.cancel()
	await process_frame


func _check_dead_first_click(ix: ViewportInteraction, g: PointerGesture) -> void:
	print("- dead first click does not come back")
	g._disarm_finish_click_shield()
	g._finish_click_shield_armed = true
	g._finish_click_rect = Rect2(100, 100, 80, 40)
	g.last_click_disposition = ""
	check(g._swallow_finish_press(_lmb(Vector2(120, 115), true)), "first Extrude pixel swallowed")
	check(g.last_click_disposition == "drop:shield", "first click is dead (drop:shield)")
	g._note_finish_press_outside(_lmb(Vector2(700, 500), true))
	g._on_press(Vector2(700, 500))
	g.last_click_disposition = ""
	g._note_click("model-click", Vector2(700, 500))
	g._on_release(Vector2(700, 500))
	check(g.last_click_disposition != "drop:shield",
			"second click is not drop:shield (got '%s')" % g.last_click_disposition)
	check(g.last_click_disposition != "", "second click still has a disposition")
	g._disarm_finish_click_shield()
