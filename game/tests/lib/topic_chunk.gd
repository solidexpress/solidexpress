extends RefCounted
## Host-bound replan chunk. The topic runner is the SceneTree (sx_suite);
## each former run_rung01_replan*.gd becomes one of these so helper names
## do not collide across files.

var host: SceneTree


func check(cond: bool, what: String) -> void:
	host.check(cond, what)


func listen_status(main) -> void:
	host.listen_status(main)


func _attach_status(node) -> void:
	host._attach_status(node)


func _on_status(text: String) -> void:
	host._on_status(text)


var status_log: PackedStringArray:
	get:
		return host.status_log
	set(v):
		host.status_log = v

var status_echo: bool:
	get:
		return host.status_echo
	set(v):
		host.status_echo = v

var checks: int:
	get:
		return host.checks
	set(v):
		host.checks = v

var failures: int:
	get:
		return host.failures
	set(v):
		host.failures = v

var root:
	get:
		return host.root


func create_timer(time_sec: float, process_always: bool = true, ignore_time_scale: bool = false, ignore_pause: bool = false) -> SceneTreeTimer:
	return host.create_timer(time_sec, process_always, ignore_time_scale, ignore_pause)


func _push_key(vp: Viewport, keycode: Key, unicode: int) -> void:
	await host._push_key(vp, keycode, unicode)


func _push_mouse(vp: Viewport, pos: Vector2, pressed: bool) -> void:
	await host._push_mouse(vp, pos, pressed)


func _x11_click_screen(vp: Viewport, pos: Vector2, double_click: bool = false) -> void:
	await host._x11_click_screen(vp, pos, double_click)


func _x11_click(ctrl: Control) -> void:
	await host._x11_click(ctrl)


func _type_text(vp: Viewport, text: String) -> void:
	await host._type_text(vp, text)


func _keycode_for_char(ch: String) -> Key:
	return host._keycode_for_char(ch)


func _click_uv(ctx: FilmContext, vp: Viewport, uv: Vector2) -> void:
	await host._click_uv(ctx, vp, uv)


func _hover_uv(ctx: FilmContext, uv: Vector2) -> void:
	await host._hover_uv(ctx, uv)


func _zoom(ctx: FilmContext, model_pivot: Vector3, size_mm: float) -> void:
	await host._zoom(ctx, model_pivot, size_mm)


func get_root():
	return host.root


var process_frame:
	get:
		return host.process_frame
