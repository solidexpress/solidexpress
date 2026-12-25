class_name InputQueue
extends RefCounted
## Single ordered entry for viewport and main keyboard / mouse / touch.
## Drain never calls handlers directly: every dispatch is actions[name].call(item).
## Step 9 rebinds table entries to CommandBus without editing this file.

const PHASE_INPUT := "input"
const PHASE_GUI := "gui"
const PHASE_UNHANDLED := "unhandled"

const TEXT_FIELD := "TEXT_FIELD"
const DIM_EDIT := "DIM_EDIT"
const SKETCH := "SKETCH"
const PLACE := "PLACE"
const VIEW := "VIEW"
const APP := "APP"

## Live _process_input order (camera before place/sketch). Brief listed
## SKETCH/PLACE before VIEW; that would change who wins. Finding in
## docs/loop/stage1-lib-progress.md.
const PRI_APP_SIDE := 5
const PRI_PREAMBLE := 10
const PRI_TEXT_FIELD := 20
const PRI_VIEW_EARLY := 25
const PRI_DIM_EDIT := 30
const PRI_VIEW := 40
const PRI_PLACE := 50
const PRI_SKETCH := 60
const PRI_APP := 70

var host: Node
var camera: Node
## action_name → Callable(item) -> bool (true = consumed)
var actions: Dictionary = {}
var _contexts: Array = []
var _q: Array = []
var draining := false
var view_snap: Dictionary = {}
var last_item: Dictionary = {}
## Survives drain so tests can read the pose captured for the last event.
var last_pose: Dictionary = {}
var _drag_start := Vector2.INF
## Keys for events currently in `_q` or the item being dispatched. Cleared
## when that item finishes so a later `_input` of the same object (tests
## tap X twice) is a new enqueue. Main does not push PHASE_INPUT.
var _seen: Dictionary = {}


func busy() -> bool:
	return draining or not _q.is_empty()


static func pointer_cancels_camera(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP \
				or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			return false
		return mb.pressed
	if event is InputEventMouseMotion:
		return (event as InputEventMouseMotion).button_mask != 0
	if event is InputEventScreenDrag:
		return true
	return false


func bind_action(name: String, fn: Callable) -> void:
	actions[name] = fn


func has_action(name: String) -> bool:
	var fn: Callable = actions.get(name, Callable())
	return fn.is_valid()


func action_id(context: String, keys: String) -> String:
	return ("%s:%s" % [context, keys]).strip_edges()


func bind_context(
		ctx: String,
		action: String,
		phase: String = PHASE_INPUT,
		priority: int = PRI_APP,
		guard: Callable = Callable()) -> void:
	_contexts.append({
		"ctx": ctx,
		"action": action,
		"phase": phase,
		"priority": priority,
		"guard": guard,
	})
	_contexts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["priority"]) != int(b["priority"]):
			return int(a["priority"]) < int(b["priority"])
		return str(a["action"]) < str(b["action"]))


func contexts_for(phase: String) -> Array:
	var out: Array = []
	for c in _contexts:
		if str(c["phase"]) == phase:
			out.append(c)
	return out


## Capture {event, camera_pose, t_msec, frame, start_pos, current_pos}.
## Re-entrant pushes append. Same (event, phase) from _input/_gui_input/main
## is not queued twice.
func push(event: InputEvent, phase: String = PHASE_INPUT) -> void:
	if event == null:
		return
	var eid := event.get_instance_id()
	var seen_key := "%s:%d" % [phase, eid]
	if _seen.has(seen_key):
		return
	var pose := {}
	if camera != null and camera.has_method("capture_pose"):
		pose = camera.capture_pose()
	if pointer_cancels_camera(event) and camera != null \
			and camera.has_method("cancel_pose_tween"):
		camera.cancel_pose_tween()
	var pos := _event_pos(event)
	if _is_press(event) and pos != Vector2.INF:
		_drag_start = pos
	var item := {
		"event": event,
		"camera_pose": pose,
		"pose": pose,
		"t_msec": Time.get_ticks_msec(),
		"frame": Engine.get_process_frames(),
		"phase": phase,
		"start_pos": _drag_start,
		"current_pos": pos,
	}
	_q.append(item)
	_seen[seen_key] = true
	if draining:
		return
	draining = true
	while not _q.is_empty():
		var it: Dictionary = _q.pop_front()
		view_snap = it.get("camera_pose", {})
		last_item = it
		last_pose = view_snap
		if host != null:
			host.set("_input_view_snap", view_snap)
		_dispatch(it)
		var ev: InputEvent = it.get("event") as InputEvent
		if ev != null:
			_seen.erase("%s:%d" % [str(it.get("phase", PHASE_INPUT)), ev.get_instance_id()])
	draining = false
	view_snap = {}
	last_item = {}
	if host != null:
		host.set("_input_view_snap", {})


func _dispatch(item: Dictionary) -> void:
	var phase := str(item.get("phase", PHASE_INPUT))
	for ctx in contexts_for(phase):
		var guard: Callable = ctx.get("guard", Callable())
		if guard.is_valid() and not bool(guard.call(item)):
			continue
		var name := str(ctx["action"])
		if bool(_call_action(name, item)):
			return


func _call_action(name: String, item: Dictionary) -> bool:
	var fn: Callable = actions.get(name, Callable())
	if not fn.is_valid():
		return false
	var result: Variant = fn.call(item)
	return bool(result)


## Bind CommandRegistry.TABLE plus view / Esc / numeric keys so every bound
## key has an action_name → callable. Live drain uses context actions;
## step 9 rebinds these names to CommandBus.
func bind_named_table() -> void:
	for entry in CommandRegistry.TABLE:
		var name := action_id(str(entry.get("context", "")), str(entry.get("keys", "")))
		if not has_action(name):
			bind_action(name, Callable(self, "_named_table_stub"))
	for key_name in [
		"view.key_1", "view.key_2", "view.key_3", "view.key_7",
		"app.esc", "text.digit", "text.enter", "text.backspace",
		"command.palette", "command.repeat", "radial.flick",
	]:
		if not has_action(key_name):
			bind_action(key_name, Callable(self, "_named_table_stub"))


func _named_table_stub(_item: Dictionary = {}) -> bool:
	return false


func bind_host(vi: Node) -> void:
	host = vi
	camera = vi.get("camera") as Node
	bind_named_table()
	_bind_once("input.preamble", Callable(vi, "_iq_handle_preamble"), TEXT_FIELD, PHASE_INPUT, PRI_PREAMBLE)
	_bind_once("input.view_early", Callable(vi, "_iq_handle_view_early"), VIEW, PHASE_INPUT, PRI_VIEW_EARLY)
	_bind_once("input.length_keys", Callable(vi, "_iq_handle_length"), DIM_EDIT, PHASE_INPUT, PRI_DIM_EDIT)
	_bind_once("input.view_nav", Callable(vi, "_iq_handle_view_nav"), VIEW, PHASE_INPUT, PRI_VIEW)
	_bind_once("input.place", Callable(vi, "_iq_handle_place"), PLACE, PHASE_INPUT, PRI_PLACE)
	_bind_once("input.sketch", Callable(vi, "_iq_handle_sketch"), SKETCH, PHASE_INPUT, PRI_SKETCH)
	_bind_once("input.app", Callable(vi, "_iq_handle_app"), APP, PHASE_INPUT, PRI_APP)
	_bind_once("gui.fallback", Callable(vi, "_iq_handle_gui"), SKETCH, PHASE_GUI, PRI_SKETCH)
	_bind_once("unhandled.viewport", Callable(vi, "_iq_handle_unhandled"), VIEW, PHASE_UNHANDLED, PRI_VIEW)


func _bind_once(action: String, fn: Callable, ctx: String, phase: String, priority: int) -> void:
	if not has_action(action):
		bind_action(action, fn)
	for c in _contexts:
		if str(c["action"]) == action and str(c["phase"]) == phase:
			return
	bind_context(ctx, action, phase, priority)


func bind_app_host(main: Node) -> void:
	# Named table / step 9. Live Godot still delivers these on Main, not via
	# the viewport drain (double-dispatch would re-run Esc / relayout).
	if not has_action("app.relayout"):
		bind_action("app.relayout", Callable(main, "_iq_handle_relayout"))
	if not has_action("app.unhandled"):
		bind_action("app.unhandled", Callable(main, "_iq_handle_app_unhandled"))


## Start-vs-current in the last (or given) queued item. Independent of FPS.
func drag_delta(item: Dictionary = {}) -> Vector2:
	var it: Dictionary = item if not item.is_empty() else last_item
	return DragRuler.pointer_delta(it)


static func _event_pos(event: InputEvent) -> Vector2:
	if event is InputEventMouse:
		return (event as InputEventMouse).position
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).position
	if event is InputEventScreenDrag:
		return (event as InputEventScreenDrag).position
	return Vector2.INF


static func _is_press(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).pressed
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	return false
