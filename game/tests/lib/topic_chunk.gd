extends RefCounted
## Host-bound replan chunk. The topic runner is the SceneTree (sx_suite);
## each former run_rung01_replan*.gd becomes one of these so helper names
## do not collide across files.

var suite: SceneTree

func check(cond: bool, what: String) -> void:
	suite.check(cond, what)

func eventually(predicate: Callable, max_frames: int = 120) -> bool:
	return await Eventually.until(suite, predicate, max_frames)

func listen_status(main) -> void:
	suite.listen_status(main)

func _attach_status(node) -> void:
	suite._attach_status(node)

func _on_status(text: String) -> void:
	suite._on_status(text)

var status_log: PackedStringArray:
	get:
		return suite.status_log
	set(v):
		suite.status_log = v

var status_echo: bool:
	get:
		return suite.status_echo
	set(v):
		suite.status_echo = v

var checks: int:
	get:
		return suite.checks
	set(v):
		suite.checks = v

var failures: int:
	get:
		return suite.failures
	set(v):
		suite.failures = v

var root:
	get:
		return suite.root

var process_frame:
	get:
		return suite.process_frame

func create_timer(time_sec: float, process_always: bool = true, ignore_time_scale: bool = false, ignore_pause: bool = false) -> SceneTreeTimer:
	return suite.create_timer(time_sec, process_always, ignore_time_scale, ignore_pause)

func _push_key(vp: Viewport, keycode: Key, unicode: int) -> void:
	await suite._push_key(vp, keycode, unicode)

func _push_mouse(vp: Viewport, pos: Vector2, pressed: bool) -> void:
	await suite._push_mouse(vp, pos, pressed)

func _x11_click_screen(vp: Viewport, pos: Vector2, double_click: bool = false) -> void:
	await suite._x11_click_screen(vp, pos, double_click)

func _x11_click(ctrl: Control) -> void:
	await suite._x11_click(ctrl)

func _type_text(vp: Viewport, text: String) -> void:
	await suite._type_text(vp, text)

func _keycode_for_char(ch: String) -> Key:
	return suite._keycode_for_char(ch)

func _click_uv(ctx: FilmContext, vp: Viewport, uv: Vector2) -> void:
	await suite._click_uv(ctx, vp, uv)

func _hover_uv(ctx: FilmContext, uv: Vector2) -> void:
	await suite._hover_uv(ctx, uv)

func _zoom(ctx: FilmContext, model_pivot: Vector3, size_mm: float) -> void:
	await suite._zoom(ctx, model_pivot, size_mm)

func get_root() -> Window:
	return suite.root as Window
