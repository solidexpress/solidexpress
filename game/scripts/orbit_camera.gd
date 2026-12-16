class_name OrbitCamera
extends Camera3D
## Turntable orbit camera with CAD-familiar presets (SolidWorks / Fusion /
## SolidExpress).
##
## Mouse: empty / RMB / Alt / middle per nav preset; wheel zooms at cursor;
## Shift+wheel pans; Alt+wheel yaws; Ctrl/Cmd+wheel zooms harder.
## Trackpad: two-finger orbit, Shift+two-finger pan, pinch / Ctrl+two-finger zoom.
## Touch: one-finger follows mouse emulation (empty-drag orbit); two-finger
## pans + pinch-zooms via ScreenTouch/ScreenDrag.
## Keyboard: arrows pan (Shift+arrows orbit); WASD fly (in/out + strafe);
## Alt+WASD screen-pan; +/- and PageUp/Down zoom; F / Home zoom-extents;
## 1/2/3/7 views; 5 ortho. Wheel / pan over ScrollContainers are left alone.
## While sketch view is locked, plain WASD and 1/2/3/5/7 stay with sketch tools.

## Fired after yaw/pitch/distance/pivot/projection update the camera transform.
## Overlay gizmos connect so they redraw only when the view actually moves.
signal view_changed
## Part-mode Frame / F / Home / Shift+F / HUD / marking menu. Strings match the
## HUD: "Framed selection" or "Framed all". Not emitted while a live sketch fits.
signal framed(what: String)

enum NavPreset { SOLIDEXPRESS, SOLIDWORKS, FUSION }

var pivot := Vector3.ZERO
## Empty-scene start: close enough that 0.1 mm grid cells resolve on screen.
var distance := DEFAULT_DISTANCE
var yaw := deg_to_rad(-35.0)
var pitch := deg_to_rad(40.0)
## Set by main; used by frame_contents (F) to fit all bodies.
var view: DocumentView
var model_space: Node3D
## Installed by SketchMode for the open session. F / Home / Shift+F / Frame
## call this first so a sketch with no body still fits its extents.
var sketch_fit: Callable
## Mouse binding preset for middle-drag (and Shift+middle). Fusion-only in UI.
var nav_preset := NavPreset.FUSION

## ~15 mm puts ≈4 px on a 0.1 mm cell at 900p / 75° FOV.
const DEFAULT_DISTANCE := 15.0
const MIN_DISTANCE := 1.0
const MAX_DISTANCE := 20000.0
## Fraction of half-frustum height to aim above the orbit pivot so the axis
## origin sits near the bottom of the screen (0 = centered, 1 ≈ bottom edge).
## Disabled while framing content (`_look_at_content`) so zoom-extents faces
## the objects dead-center — the usual CAD “fit” expectation.
const VIEW_PIVOT_Y_BIAS := 0.72
## Padding applied when frustum-fitting an AABB (CAD zoom-extents margin).
const FRAME_PADDING := 1.2
## Sketch Frame (`F`) pad around the fit radius, matching the historical
## `enter_sketch_view` 1.35 scale (ortho height = 2.7 × radius on a full view).
const SKETCH_FIT_PAD := 1.35
## Extra pixels inside the chrome-free canvas so fitted points stay clickable
## and not flush against the left rail (sx-034 A9 / walk rule 28).
const SKETCH_FIT_MARGIN_PX := 24.0
## Zoom-out past this multiple of fit-distance starts pulling the pivot back.
const ZOOM_OUT_RECENTER_START := 1.5
## Soft cap on how far past fit-distance a wheel zoom-out may go.
const ZOOM_OUT_MAX_FIT_MULT := 10.0
## Pixels of body-AABB overflow past the chrome canvas before sketch zoom-out
## starts recentring. A framed body that clips a few pixels after a notch stays
## cursor-anchored; the blank's head (hundreds of pixels off the right edge)
## does not.
const SKETCH_REVEAL_OVERFLOW_PX := 24.0
## Extra zoom-out per notch while the body still escapes the canvas, so a
## short wheel flick reaches fit instead of growing only 6% around the cursor.
const SKETCH_REVEAL_GROW := 1.35
const ORBIT_SPEED := 0.008
## Two-finger orbit sensitivity (trackpad PanGesture). Kept modest — libinput
## already sends large per-frame deltas on a normal swipe.
const PAN_GESTURE_SCALE := 0.02
## Map pan-gesture deltas into `_pan_by` pixel units (Shift+two-finger / sketch pan).
const PAN_GESTURE_MOVE_SCALE := 2.4
## Amplify near-1.0 MagnifyGesture deltas (Wayland/libinput often sends tiny factors).
## Kept low so a pinch does not leap through the scene.
const MAGNIFY_GAIN := 2.0
## Ctrl/Cmd + two-finger drag vertical → zoom (fallback when MagnifyGesture is absent).
const PAN_ZOOM_SCALE := 0.008
## Keyboard / Shift+wheel pan step in `_pan_by` pixel units.
const KEY_PAN_PX := 28.0
const WHEEL_PAN_PX := 28.0
## Fraction of orbit distance per WASD fly step (key / echo).
const KEY_FLY_FRAC := 0.08
## Keyboard / Alt+wheel orbit step in `_orbit_by` pixel units.
const KEY_ORBIT_PX := 22.0
const WHEEL_ORBIT_PX := 24.0
## Discrete keyboard / PageUp-Down zoom factor (< 1 = in).
const KEY_ZOOM_FACTOR := 0.9
const MIN_PITCH := deg_to_rad(-89.0)
const MAX_PITCH := deg_to_rad(89.0)
## Standard Top/Bottom sit on the pole. Orbit still stops at ±89 so a drag
## can fold over the pole instead of hitting a dead look_at.
const STANDARD_PITCH_LIMIT := PI * 0.5
const VIEWS_CFG := "user://views.cfg"

## name -> {yaw, pitch, distance, pivot, projection}
var _named_views: Dictionary = {}
var _view_tween: Tween
## Pose a running view tween is heading for. Wheel / pinch snap here first.
var _tween_end_pose: Dictionary = {}
## Middle / Alt+LMB drag: start pose + screen so motion is start-vs-current,
## not a sum of relative deltas (dropped frames at low fps).
var _nav_drag_origin := Vector2.INF
var _nav_drag_start: Dictionary = {}
## When true, orientation changes (orbit / view snaps / ortho toggle) are blocked;
## pan and zoom still work. Set by sketch enter/leave.
var sketch_orientation_locked := false
## World-space camera-up while sketch-locked so plane +X/+Y map to screen right/up.
## (Default Vector3.UP is degenerate when looking along world +Y / model +Z.)
var _sketch_view_up := Vector3.UP
## In-memory pose captured before entering sketch view (not persisted).
var _sketch_pose: Dictionary = {}
## After zoom-extents / look-at, look directly at the pivot (no empty-scene
## Y bias) so framed objects stay centered on screen.
var _look_at_content := false
## Active finger index → screen position (multi-touch pan / pinch).
var _touches: Dictionary = {}
## Previous two-finger midpoint / separation for pinch+pan.
var _pinch_prev_mid := Vector2.ZERO
var _pinch_prev_dist := 0.0


func _ready() -> void:
	far = 100000.0
	_load_named_views()
	_update_transform()


func _orbit_by(dx: float, dy: float) -> void:
	if sketch_orientation_locked:
		return
	yaw -= dx * ORBIT_SPEED
	_fold_pitch(pitch + dy * ORBIT_SPEED)
	_update_transform()


func _fold_pitch(next: float) -> void:
	if next > MAX_PITCH:
		var over := next - MAX_PITCH
		yaw += PI
		pitch = clampf(MAX_PITCH - over, MIN_PITCH, MAX_PITCH)
	elif next < MIN_PITCH:
		var over := MIN_PITCH - next
		yaw += PI
		pitch = clampf(MIN_PITCH + over, MIN_PITCH, MAX_PITCH)
	else:
		pitch = next


func _pan_by(dx: float, dy: float) -> void:
	var pan_scale := distance * 0.0012
	pivot += global_transform.basis.x * (-dx * pan_scale)
	pivot += global_transform.basis.y * (dy * pan_scale)
	_update_transform()


## True when the pointer is over a control that should consume wheel / two-finger
## scroll (ScrollContainer, TextEdit, etc.) instead of the 3D camera.
static func pointer_over_scrollable_ui() -> bool:
	var vp := Engine.get_main_loop() as SceneTree
	if vp == null or vp.root == null:
		return false
	var hovered: Control = vp.root.get_viewport().gui_get_hovered_control()
	while hovered != null:
		if hovered is ScrollContainer:
			return true
		if hovered is TextEdit or hovered is CodeEdit:
			return true
		if hovered is ItemList or hovered is Tree:
			return true
		if hovered is RichTextLabel and (hovered as RichTextLabel).scroll_active:
			return true
		hovered = hovered.get_parent() as Control
	return false


## True when this event should drive the camera (middle, Alt+left, pan gesture,
## wheel, multi-touch, keyboard nav). Pass `allow_scroll_gestures=false` when the
## pointer is over a scrolling UI panel. Pinch-zoom (MagnifyGesture) is never
## gated — docks don't use pinch. Caller must still block keyboard nav while a
## text field has focus or sketch length-entry is consuming digits.
func is_nav_event(event: InputEvent, allow_scroll_gestures := true) -> bool:
	if event is InputEventMagnifyGesture:
		return true
	# Multi-touch pan/pinch only. Single-finger uses mouse emulation → empty-drag.
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			return _touches.size() >= 1 and not _touches.has(st.index)
		return _touches.size() >= 2 or (_touches.has(st.index) and _touches.size() >= 2)
	if event is InputEventScreenDrag:
		return _touches.size() >= 2 or (
				_touches.has((event as InputEventScreenDrag).index) and _touches.size() >= 2)
	if event is InputEventPanGesture:
		# Ctrl/Cmd+pan is treated as pinch-zoom and always available.
		if event.ctrl_pressed or event.meta_pressed:
			return true
		return allow_scroll_gestures
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP \
				or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			# Ctrl+wheel is pinch-zoom on many Linux trackpads — never gate it.
			# Shift/Alt wheel are camera pan/orbit — also never leave to docks.
			if mb.ctrl_pressed or mb.meta_pressed or mb.shift_pressed or mb.alt_pressed:
				return true
			return allow_scroll_gestures
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			return true
		# Consume Alt+LMB press/release so place/select don't also fire.
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.alt_pressed:
			return true
		# Two-finger click on many trackpads = middle; some emit left+ctrl/meta.
		if mb.button_index == MOUSE_BUTTON_LEFT and (mb.ctrl_pressed or mb.meta_pressed) \
				and mb.alt_pressed:
			return true
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			return true
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and mm.alt_pressed:
			return true
	if event is InputEventKey:
		return _is_nav_key(event as InputEventKey)
	return false


## Feed every screen-touch so two-finger nav can see the first finger. Returns
## true when the event was consumed as multi-touch camera nav (caller should
## mark handled). Single-finger never consumes — mouse emulation owns it.
func note_screen_touch(st: InputEventScreenTouch) -> bool:
	if st.pressed:
		_touches[st.index] = st.position
		if _touches.size() == 2:
			_pinch_reset()
		return _touches.size() >= 2
	var was_multi := _touches.size() >= 2
	_touches.erase(st.index)
	if _touches.size() < 2:
		_pinch_prev_dist = 0.0
	elif _touches.size() == 2:
		_pinch_reset()
	return was_multi


## Keys owned by the camera. Number-row views are claimed here unless the
## sketch camera is locked (digits type into the dim blank). Interaction also
## suppresses them while sketch length-entry / text fields are active.
func _is_nav_key(k: InputEventKey) -> bool:
	if not k.pressed or k.ctrl_pressed or k.meta_pressed:
		return false
	match k.keycode:
		KEY_F, KEY_HOME:
			return true
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
			return not k.alt_pressed and not sketch_orientation_locked
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			return true
		KEY_PAGEUP, KEY_PAGEDOWN:
			return true
		KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT:
			return true
		# WASD: fly when not sketch-locked; Alt+WASD always screen-pans.
		# Shift+W is display-mode (not nav). Sketch tools keep plain WASD.
		KEY_W, KEY_A, KEY_S, KEY_D:
			if k.shift_pressed:
				return false
			if k.alt_pressed:
				return true
			return not sketch_orientation_locked
	return false


func handle_input(event: InputEvent, allow_scroll_gestures := true) -> bool:
	# Pinch always zooms (never defer to dock scroll — ScrollContainers don't pinch).
	if event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		# factor > 1 = pinch out = zoom in. Gain helps tiny Wayland deltas.
		var boosted := 1.0 + (mg.factor - 1.0) * MAGNIFY_GAIN
		var factor := 1.0 / maxf(boosted, 0.01)
		factor = clampf(factor, 0.5, 2.0)
		var vp := get_viewport()
		var pos := vp.get_mouse_position() if vp != null else Vector2.ZERO
		zoom_at(pos, factor)
		return true
	if event is InputEventScreenTouch:
		return note_screen_touch(event as InputEventScreenTouch)
	if event is InputEventScreenDrag:
		return _handle_screen_drag(event as InputEventScreenDrag)
	if event is InputEventPanGesture and (event.ctrl_pressed or event.meta_pressed):
		# Ctrl+two-finger drag → zoom (Linux fallback when MagnifyGesture is missing).
		var pg_zoom := event as InputEventPanGesture
		var vp2 := get_viewport()
		var pos2 := vp2.get_mouse_position() if vp2 != null else Vector2.ZERO
		# Finger move up (negative Y delta) → zoom in (distance shrinks).
		var zfactor := exp(pg_zoom.delta.y * PAN_ZOOM_SCALE)
		zoom_at(pos2, clampf(zfactor, 0.5, 2.0))
		return true
	if not allow_scroll_gestures and (
			event is InputEventPanGesture
			or (event is InputEventMouseButton and (
				(event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP
				or (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN)
				and not (event as InputEventMouseButton).ctrl_pressed
				and not (event as InputEventMouseButton).meta_pressed
				and not (event as InputEventMouseButton).shift_pressed
				and not (event as InputEventMouseButton).alt_pressed)):
		return false
	if event is InputEventPanGesture:
		# Two-finger drag orbits. Shift+two-finger pans. A 3-finger grip
		# (middle-click on clickfinger trackpads) follows the nav preset.
		var pg := event as InputEventPanGesture
		var middle_grip := Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
		var do_pan := false
		if middle_grip:
			do_pan = _want_pan(pg.shift_pressed)
		elif pg.shift_pressed:
			do_pan = true
		if do_pan:
			_pan_by(pg.delta.x * PAN_GESTURE_MOVE_SCALE, pg.delta.y * PAN_GESTURE_MOVE_SCALE)
			return true
		if sketch_orientation_locked:
			# Locked sketch view: treat two-finger as pan instead of orbit.
			_pan_by(pg.delta.x * PAN_GESTURE_MOVE_SCALE, pg.delta.y * PAN_GESTURE_MOVE_SCALE)
			return true
		var scale := PAN_GESTURE_SCALE
		# Left-click held under the fingers → slightly snappier turn.
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			scale *= 1.15
		yaw -= pg.delta.x * scale
		_fold_pitch(pitch + pg.delta.y * scale)
		_update_transform()
		return true
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			return _handle_wheel(mb, true)
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			return _handle_wheel(mb, false)
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			# SolidWorks muscle memory: double-middle = zoom to fit.
			if mb.pressed and mb.double_click:
				frame_selection_or_all(false)
				return true
			if mb.pressed:
				_begin_nav_drag(mb.position)
			else:
				_end_nav_drag()
			return true  # claim press/release so LMB paths ignore them
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.alt_pressed:
			if mb.pressed:
				_begin_nav_drag(mb.position)
			else:
				_end_nav_drag()
			return true  # Alt+LMB orbit/pan — do not place/select
		return false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var middle := (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0
		var alt_left := (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and mm.alt_pressed
		if not middle and not alt_left:
			return false
		# Middle / 3-finger uses the nav preset. Alt stays orbit-first under SX
		# so trackpads keep a reliable orbit chord when middle is rebound to pan.
		var pan := _want_pan(mm.shift_pressed) if middle else _want_alt_pan(mm.shift_pressed)
		if _nav_drag_origin == Vector2.INF or _nav_drag_start.is_empty():
			# Press was dropped (headless tests send motion only). Pose is still
			# the pre-delta pose; origin = now − relative so this packet applies.
			_nav_drag_origin = mm.position - mm.relative
			_nav_drag_start = capture_pose()
		drag_from_start(_nav_drag_start, _nav_drag_origin, mm.position, pan)
		return true
	elif event is InputEventKey:
		return _handle_nav_key(event as InputEventKey)
	return false


## Wheel: zoom (Ctrl = stronger). Shift = vertical pan; Alt = yaw; Shift+Alt =
## horizontal pan — common CAD / DCC modifiers when the middle button is scarce.
## Honors `factor` so high-rate trackpad scroll ticks stay small.
func _handle_wheel(mb: InputEventMouseButton, wheel_up: bool) -> bool:
	var amount := maxf(mb.factor, 0.05)
	var sign := -1.0 if wheel_up else 1.0
	if mb.shift_pressed and mb.alt_pressed:
		_pan_by(sign * WHEEL_PAN_PX * amount, 0.0)
		return true
	if mb.shift_pressed:
		_pan_by(0.0, sign * WHEEL_PAN_PX * amount)
		return true
	if mb.alt_pressed:
		if sketch_orientation_locked:
			_pan_by(sign * WHEEL_PAN_PX * amount, 0.0)
		else:
			_orbit_by(sign * WHEEL_ORBIT_PX * amount, 0.0)
		return true
	# Per-notch scale (< 1 = zoom in). Milder than the old 0.9 so a trackpad
	# flurry of notches does not leap through the model.
	var unit := 0.88 if (mb.ctrl_pressed or mb.meta_pressed) else 0.94
	var step := pow(unit, amount)
	if wheel_up:
		zoom_at(mb.position, step)
	else:
		zoom_at(mb.position, 1.0 / step)
	return true


func _handle_screen_drag(sd: InputEventScreenDrag) -> bool:
	if not _touches.has(sd.index):
		_touches[sd.index] = sd.position
	else:
		_touches[sd.index] = sd.position
	if _touches.size() < 2:
		return false
	# Two-finger: midpoint motion pans; separation change pinch-zooms.
	var pts: Array = _touches.values()
	if pts.size() < 2:
		return false
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	var mid := (a + b) * 0.5
	var dist := a.distance_to(b)
	if _pinch_prev_dist > 1.0 and dist > 1.0:
		var mid_delta := mid - _pinch_prev_mid
		_pan_by(mid_delta.x, mid_delta.y)
		var zfactor := clampf(_pinch_prev_dist / dist, 0.5, 2.0)
		if absf(zfactor - 1.0) > 0.002:
			zoom_at(mid, zfactor)
	_pinch_prev_mid = mid
	_pinch_prev_dist = dist
	return true


func _pinch_reset() -> void:
	var pts: Array = _touches.values()
	if pts.size() < 2:
		_pinch_prev_dist = 0.0
		return
	_pinch_prev_mid = (pts[0] + pts[1]) * 0.5
	_pinch_prev_dist = pts[0].distance_to(pts[1])


func _handle_nav_key(k: InputEventKey) -> bool:
	if not k.pressed or k.ctrl_pressed or k.meta_pressed:
		return false
	match k.keycode:
		KEY_F, KEY_HOME:
			# F / Home → selection (or all); Shift+F / Shift+Home → always all.
			frame_selection_or_all(k.shift_pressed)
			return true
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_6, KEY_7, KEY_8:
			if sketch_orientation_locked:
				return false
			var spec := standard_view_for_key(k.keycode)
			if spec.is_empty():
				return false
			apply_standard_view_id(str(spec["id"]))
			return true
		KEY_0:
			return not sketch_orientation_locked
		KEY_5:
			if sketch_orientation_locked:
				return false
			toggle_projection()
			return true
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			return _handle_arrow_key(k)
		KEY_W, KEY_A, KEY_S, KEY_D:
			if k.shift_pressed:
				return false
			if k.alt_pressed:
				return _handle_wasd_pan(k.keycode)
			if sketch_orientation_locked:
				return false
			return _handle_wasd_fly(k.keycode)
		KEY_PAGEUP, KEY_EQUAL, KEY_KP_ADD:
			_zoom_at_view_center(KEY_ZOOM_FACTOR)
			return true
		KEY_PAGEDOWN, KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_at_view_center(1.0 / KEY_ZOOM_FACTOR)
			return true
	return false


func _handle_arrow_key(k: InputEventKey) -> bool:
	var dx := 0.0
	var dy := 0.0
	match k.keycode:
		KEY_LEFT:
			dx = -1.0
		KEY_RIGHT:
			dx = 1.0
		KEY_UP:
			dy = -1.0
		KEY_DOWN:
			dy = 1.0
	if k.shift_pressed:
		if sketch_orientation_locked:
			_pan_by(dx * KEY_PAN_PX, dy * KEY_PAN_PX)
		else:
			# Arrow-left turns the view left (same feel as dragging right).
			_orbit_by(-dx * KEY_ORBIT_PX, dy * KEY_ORBIT_PX)
		return true
	_pan_by(dx * KEY_PAN_PX, dy * KEY_PAN_PX)
	return true


func _handle_wasd_pan(keycode: int) -> bool:
	var dx := 0.0
	var dy := 0.0
	match keycode:
		KEY_A:
			dx = -1.0
		KEY_D:
			dx = 1.0
		KEY_W:
			dy = -1.0
		KEY_S:
			dy = 1.0
	_pan_by(dx * KEY_PAN_PX, dy * KEY_PAN_PX)
	return true


## Translate the orbit pivot in camera space: W/S along the look axis (in/out),
## A/D along camera-right (strafe). Distance and orientation stay put.
func _handle_wasd_fly(keycode: int) -> bool:
	var basis := global_transform.basis if is_inside_tree() else transform.basis
	var step := maxf(distance * KEY_FLY_FRAC, MIN_DISTANCE * 0.25)
	var delta := Vector3.ZERO
	match keycode:
		KEY_W:
			delta = -basis.z * step
		KEY_S:
			delta = basis.z * step
		KEY_A:
			delta = -basis.x * step
		KEY_D:
			delta = basis.x * step
		_:
			return false
	pivot += delta
	_update_transform()
	return true


func _zoom_at_view_center(factor: float) -> void:
	var vp := get_viewport()
	var center := Vector2.ZERO
	if vp != null:
		center = vp.get_visible_rect().size * 0.5
	zoom_at(center, factor)


## SX / Fusion: middle (3-finger grip on clickfinger trackpads) pans,
## Shift+middle orbits. SolidWorks: middle orbits, Shift+middle pans.
func _want_pan(shift_held: bool) -> bool:
	if nav_preset == NavPreset.FUSION or nav_preset == NavPreset.SOLIDEXPRESS:
		return not shift_held
	return shift_held


## Alt+left: Fusion mirrors middle (pan). SX/SW keep Alt as orbit so a
## touchpad always has an orbit chord even when middle/3-finger pans.
func _want_alt_pan(shift_held: bool) -> bool:
	if nav_preset == NavPreset.FUSION:
		return not shift_held
	return shift_held


## Zoom by `factor` (< 1 in, > 1 out) keeping the point under `screen_pos`
## fixed: intersect the cursor ray with the plane through the pivot
## perpendicular to the view axis, clamp distance first, then shift the pivot
## by (1 - effective_factor) of that in-plane pivot→anchor vector so a clamp
## cannot drag the anchor. Part-mode zoom-out does not pull toward content
## while any body is on screen (`_nudge_pivot_on_zoom_out` is the off-screen
## safety net). A locked sketch whose body escapes the canvas recentres on
## zoom-out so the far end can come back into view.
func zoom_at(screen_pos: Vector2, factor: float) -> void:
	# Wheel and pinch (magnify, Ctrl+pan, two-finger separation) all arrive
	# here. A view tween must be the finished pose before the anchor ray,
	# or the notch is solved against the in-between frame and the tween
	# then walks the point off the cursor.
	_finish_pose_tween()
	var old_distance := distance
	if old_distance < 1e-12:
		old_distance = MIN_DISTANCE
	var max_d := MAX_DISTANCE
	if _has_visible_body():
		var united := _visible_contents_aabb()
		if united.size.length_squared() >= 1e-12:
			var fit_d := _fit_distance_for_world_aabb(united)
			if fit_d > 1e-6:
				max_d = minf(MAX_DISTANCE, ZOOM_OUT_MAX_FIT_MULT * fit_d)
	var new_distance := clampf(old_distance * factor, MIN_DISTANCE, max_d)
	var eff := new_distance / old_distance
	var anchor := _zoom_anchor(screen_pos)
	var basis := global_transform.basis if is_inside_tree() else transform.basis
	var forward := -basis.z
	var to_anchor := anchor - pivot
	# Project onto the view plane (numerical safety; anchor should already lie on it).
	var plane_delta := to_anchor - forward * to_anchor.dot(forward)
	distance = new_distance
	pivot += (1.0 - eff) * plane_delta
	_update_transform()
	if factor > 1.0:
		# Face-sketch zoom-out: a head past the cursor stays off the window
		# edge under pure cursor-anchor. Reveal that body first; the off-screen
		# safety net still runs when the sketch path has nothing to pull.
		if not _reveal_offscreen_sketch_body(factor):
			_nudge_pivot_on_zoom_out(factor)


func _zoom_anchor(screen_pos: Vector2) -> Vector3:
	var vp := get_viewport()
	if vp == null:
		return pivot
	var vp_size := vp.get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return pivot
	var ray_origin := project_ray_origin(screen_pos)
	var ray_dir := project_ray_normal(screen_pos)
	var basis := global_transform.basis if is_inside_tree() else transform.basis
	var forward := -basis.z
	var denom := ray_dir.dot(forward)
	if absf(denom) < 1e-12:
		return pivot
	var t := (pivot - ray_origin).dot(forward) / denom
	return ray_origin + ray_dir * t


## Pixels per model millimetre at the orbit pivot (viewport height / frustum
## height). Used by the work grid LOD and the scale bar.
func pixels_per_mm_at_pivot() -> float:
	var vp := get_viewport()
	if vp == null:
		return 1.0
	var h := vp.get_visible_rect().size.y
	if h <= 0.0:
		return 1.0
	var world_h: float
	if projection == PROJECTION_ORTHOGONAL:
		world_h = size
	else:
		world_h = 2.0 * distance * tan(deg_to_rad(fov) * 0.5)
	if world_h < 1e-9:
		return 1.0
	return h / world_h


## Switch between perspective and orthographic, keeping apparent size:
## the ortho frustum height matches what the perspective fov sees at the pivot.
func toggle_projection() -> void:
	if projection == PROJECTION_PERSPECTIVE:
		projection = PROJECTION_ORTHOGONAL
	else:
		projection = PROJECTION_PERSPECTIVE
	_update_transform()


func set_view(new_yaw: float, new_pitch: float, animated := false) -> void:
	if animated:
		animate_to(new_yaw, new_pitch)
		return
	yaw = new_yaw
	pitch = clampf(new_pitch, MIN_PITCH, MAX_PITCH)
	_update_transform()


## Number-key views. Menu bar, HUD View list, and keys 1/2/3/4/6/7/8 all call
## apply_standard_view_id so the framing cannot drift.
## `ortho` is true for the six axis-aligned views (Front…Bottom).
static func standard_view_table() -> Array:
	return [
		{"id": "front", "label": "Front", "key": KEY_1, "yaw": 0.0, "pitch": 0.0, "ortho": true},
		{"id": "back", "label": "Back", "key": KEY_4, "yaw": 180.0, "pitch": 0.0, "ortho": true},
		{"id": "left", "label": "Left", "key": KEY_6, "yaw": -90.0, "pitch": 0.0, "ortho": true},
		{"id": "right", "label": "Right", "key": KEY_2, "yaw": 90.0, "pitch": 0.0, "ortho": true},
		{"id": "top", "label": "Top", "key": KEY_3, "yaw": 0.0, "pitch": 90.0, "ortho": true},
		{"id": "bottom", "label": "Bottom", "key": KEY_8, "yaw": 0.0, "pitch": -90.0, "ortho": true},
		{"id": "iso", "label": "Isometric", "key": KEY_7, "yaw": -35.0, "pitch": 40.0, "ortho": false},
	]


## ViewCube corner octants (no number key, not in the View menu).
static func iso_corner_table() -> Array:
	return [
		{"id": "iso_ftl", "label": "Iso FTL", "key": KEY_NONE, "yaw": -35.0, "pitch": 40.0, "ortho": false},
		{"id": "iso_ftr", "label": "Iso FTR", "key": KEY_NONE, "yaw": 35.0, "pitch": 40.0, "ortho": false},
		{"id": "iso_fbl", "label": "Iso FBL", "key": KEY_NONE, "yaw": -35.0, "pitch": -40.0, "ortho": false},
		{"id": "iso_fbr", "label": "Iso FBR", "key": KEY_NONE, "yaw": 35.0, "pitch": -40.0, "ortho": false},
		{"id": "iso_btl", "label": "Iso BTL", "key": KEY_NONE, "yaw": -145.0, "pitch": 40.0, "ortho": false},
		{"id": "iso_btr", "label": "Iso BTR", "key": KEY_NONE, "yaw": 145.0, "pitch": 40.0, "ortho": false},
		{"id": "iso_bbl", "label": "Iso BBL", "key": KEY_NONE, "yaw": -145.0, "pitch": -40.0, "ortho": false},
		{"id": "iso_bbr", "label": "Iso BBR", "key": KEY_NONE, "yaw": 145.0, "pitch": -40.0, "ortho": false},
	]


static func standard_view_by_id(id: String) -> Dictionary:
	for entry in standard_view_table():
		if str(entry["id"]) == id:
			return entry
	for entry in iso_corner_table():
		if str(entry["id"]) == id:
			return entry
	return {}


static func standard_view_for_key(keycode: Key) -> Dictionary:
	for entry in standard_view_table():
		if int(entry["key"]) == int(keycode):
			return entry
	return {}


## Same pose the number key, the HUD list, and View → Orientation use.
func apply_standard_view_id(id: String, animated := false) -> bool:
	var spec := standard_view_by_id(id)
	if spec.is_empty():
		return false
	apply_standard_view(
		deg_to_rad(float(spec["yaw"])),
		deg_to_rad(float(spec["pitch"])),
		animated,
		true,
		bool(spec["ortho"]))
	return true


## Standard view: exact yaw/pitch (Top/Bottom on the pole), optional ortho,
## then zoom-extents with the pivot on the part. No-op while sketch
## orientation is locked.
func apply_standard_view(
		new_yaw: float, new_pitch: float, animated := false, fit := true,
		orthogonal := false) -> void:
	if sketch_orientation_locked:
		return
	# A snap must not be overwritten by a pose tween that is still running.
	if not animated:
		_finish_pose_tween()
	var from := capture_pose()
	yaw = new_yaw
	pitch = clampf(new_pitch, -STANDARD_PITCH_LIMIT, STANDARD_PITCH_LIMIT)
	if orthogonal:
		projection = PROJECTION_ORTHOGONAL
	_look_at_content = true
	_update_transform()
	if fit:
		frame_selection_or_all(false, true)
	if animated and is_inside_tree():
		var to := capture_pose()
		apply_pose(from)
		_animate_pose(to)


## Smoothly tween yaw/pitch to the target (shortest angular path for yaw).
func animate_to(new_yaw: float, new_pitch: float, duration := 0.25) -> void:
	new_pitch = clampf(new_pitch, MIN_PITCH, MAX_PITCH)
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
		_view_tween = null
	if duration <= 0.0 or not is_inside_tree():
		yaw = new_yaw
		pitch = new_pitch
		_update_transform()
		return
	var start_yaw := yaw
	var start_pitch := pitch
	var yaw_delta := wrapf(new_yaw - start_yaw, -PI, PI)
	var target_yaw := start_yaw + yaw_delta
	_tween_end_pose = capture_pose()
	_tween_end_pose["yaw"] = new_yaw
	_tween_end_pose["pitch"] = new_pitch
	_view_tween = create_tween()
	_view_tween.tween_method(
		func(t: float) -> void:
			yaw = lerpf(start_yaw, target_yaw, t)
			pitch = lerpf(start_pitch, new_pitch, t)
			_update_transform(),
		0.0, 1.0, duration
	)


## Tween a full pose (orientation + zoom/pivot/projection). Used by named-view
## restore and animated standard views.
func _animate_pose(to: Dictionary, duration := 0.25) -> void:
	if to.is_empty():
		return
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
		_view_tween = null
	_tween_end_pose = to.duplicate(true)
	var end_yaw := float(to.get("yaw", yaw))
	var end_pitch := clampf(float(to.get("pitch", pitch)), -STANDARD_PITCH_LIMIT, STANDARD_PITCH_LIMIT)
	var end_dist := float(to.get("distance", distance))
	var end_pivot: Vector3 = to.get("pivot", pivot) as Vector3
	var end_proj := int(to.get("projection", projection)) as ProjectionType
	var end_look := bool(to.get("look_at_content", _look_at_content))
	if duration <= 0.0 or not is_inside_tree():
		yaw = end_yaw
		pitch = end_pitch
		distance = end_dist
		pivot = end_pivot
		projection = end_proj
		_look_at_content = end_look
		_update_transform()
		return
	var start_yaw := yaw
	var start_pitch := pitch
	var start_dist := distance
	var start_pivot := pivot
	var yaw_delta := wrapf(end_yaw - start_yaw, -PI, PI)
	var target_yaw := start_yaw + yaw_delta
	# Projection snaps at the end (ortho size tracks distance during the tween).
	_view_tween = create_tween()
	_view_tween.tween_method(
		func(t: float) -> void:
			yaw = lerpf(start_yaw, target_yaw, t)
			pitch = lerpf(start_pitch, end_pitch, t)
			distance = lerpf(start_dist, end_dist, t)
			pivot = start_pivot.lerp(end_pivot, t)
			_look_at_content = end_look
			_update_transform(),
		0.0, 1.0, duration
	)
	_view_tween.finished.connect(func() -> void:
		_tween_end_pose = {}
		projection = end_proj
		_look_at_content = end_look
		_update_transform(),
		CONNECT_ONE_SHOT)


## Snap a running view tween to its target so the next zoom anchor is solved
## on the pose the user asked for, not the in-between frame.
func _finish_pose_tween() -> void:
	var running := _view_tween != null and _view_tween.is_valid()
	var end := _tween_end_pose
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	_view_tween = null
	_tween_end_pose = {}
	if not running or end.is_empty():
		return
	apply_pose(end)


## True while a named-view / standard-view tween is still interpolating.
func is_pose_tweening() -> bool:
	return _view_tween != null and _view_tween.is_valid() and _view_tween.is_running()


## Kill a view tween and keep the pose that is on screen. A click or drag
## during the animation picks against this frame, not the tween's target.
func cancel_pose_tween() -> void:
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	_view_tween = null
	_tween_end_pose = {}


func _begin_nav_drag(screen: Vector2) -> void:
	cancel_pose_tween()
	_nav_drag_origin = screen
	_nav_drag_start = capture_pose()


func _end_nav_drag() -> void:
	_nav_drag_origin = Vector2.INF
	_nav_drag_start = {}


## Re-apply a drag from the press pose so dropped motion events cannot
## shrink the orbit (start-vs-current, not summed relatives).
func drag_from_start(start_pose: Dictionary, origin: Vector2, now: Vector2, pan: bool) -> void:
	if start_pose.is_empty() or origin == Vector2.INF:
		return
	apply_pose(start_pose)
	var d := now - origin
	if pan:
		_pan_by(d.x, d.y)
	else:
		_orbit_by(d.x, d.y)


## Frame selection when anything is selected; otherwise all bodies.
## Pass `force_all=true` for Shift+F / “fit whole model”.
func frame_selection_or_all(force_all := false, center_on_bounds := false) -> void:
	if _sketch_fit_should_run():
		sketch_fit.call()
		return
	_clear_stale_sketch_fit()
	if not force_all and view != null and view.selected_body != "":
		if frame_selection(center_on_bounds):
			framed.emit("Framed selection")
			return
	frame_contents(center_on_bounds)
	framed.emit("Framed all")


## Frames the current selection AABB (model → world). Returns false if empty.
func frame_selection(center_on_bounds := false) -> bool:
	if view == null:
		return false
	var bb: Dictionary = view.selection_bbox()
	if bb.is_empty():
		return false
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var corners: Array[Vector3] = [
		Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z),
		Vector3(mx.x, mx.y, mn.z), Vector3(mn.x, mx.y, mn.z),
		Vector3(mn.x, mn.y, mx.z), Vector3(mx.x, mn.y, mx.z),
		Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z),
	]
	var united := AABB()
	var first := true
	for c in corners:
		var w: Vector3 = model_space.to_global(c) if model_space != null else c
		var a := AABB(w, Vector3.ZERO)
		united = a if first else united.merge(a)
		first = false
	_frame_world_aabb(united, center_on_bounds)
	return true


## Frames all visible bodies (world-space AABB union); origin fallback when empty.
## `center_on_bounds` keeps the pivot on the AABB center (standard views).
## Frame / F still shifts the pivot into the chrome-free canvas.
func frame_contents(center_on_bounds := false) -> void:
	if _sketch_fit_should_run():
		sketch_fit.call()
		return
	_clear_stale_sketch_fit()
	if not _has_visible_body():
		# No part to centre on. Keep the empty-grid aim (origin low in the
		# window) so a New document's ground stays clickable.
		_look_at_content = false
		pivot = Vector3.ZERO
		distance = DEFAULT_DISTANCE
		_update_transform()
		return
	_frame_world_aabb(_visible_contents_aabb(), center_on_bounds)


func _has_visible_body() -> bool:
	if view == null:
		return false
	for id in view.doc.body_ids():
		if view.hidden_bodies.has(id):
			continue
		if view.body_node(id) != null:
			return true
	return false


## World-space AABB of non-hidden body meshes. Caller must ensure visible bodies exist.
func _visible_contents_aabb() -> AABB:
	var united := AABB()
	var first := true
	for id in view.doc.body_ids():
		if view.hidden_bodies.has(id):
			continue
		var node := view.body_node(id)
		if node == null:
			continue
		var aabb := node.get_aabb()
		var world_aabb: AABB = node.global_transform * aabb
		united = world_aabb if first else united.merge(world_aabb)
		first = false
	return united


## Fit so the visible AABB fills `frac` of the frustum height (no chrome pad).
## Presentation helper — Frame / F still uses `frame_contents`.
func frame_fill_frac(frac: float = 0.60) -> void:
	_look_at_content = true
	if not _has_visible_body():
		pivot = Vector3.ZERO
		distance = DEFAULT_DISTANCE
		_update_transform()
		return
	var united := _visible_contents_aabb()
	pivot = united.get_center()
	var tight := _fit_distance_for_world_aabb(united) / FRAME_PADDING
	var fill := clampf(frac, 0.35, 0.85)
	distance = clampf(tight / fill, MIN_DISTANCE, MAX_DISTANCE)
	_update_transform()


## CAD zoom-extents: pivot on the AABB center, look straight at it, and set
## distance so every corner fits the chrome-free canvas (same free rect as
## sketch fit), then pan so the AABB sits in that rect rather than under the
## left rail.
func _frame_world_aabb(united: AABB, center_on_bounds := false) -> void:
	_look_at_content = true
	pivot = united.get_center()
	distance = _fit_distance_for_world_aabb(united)
	var vp := get_viewport()
	var vp_size := Vector2.ZERO
	if vp != null:
		vp_size = vp.get_visible_rect().size
	var canvas := Rect2()
	# Headless unit tests boot a ~64px window. Chrome-pan against a 1280
	# fallback free_rect walked the pivot off the body (camera_tests).
	var chrome_pan := vp_size.x >= 400.0 and vp_size.y >= 300.0
	if chrome_pan:
		canvas = sketch_fit_canvas_rect(vp_size)
		if canvas.size.x > 1.0 and canvas.size.y > 1.0:
			if center_on_bounds:
				distance *= _centered_fit_scale(vp_size, canvas)
			else:
				distance *= minf(maxf(vp_size.x / canvas.size.x, vp_size.y / canvas.size.y), 2.0)
	distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)
	_update_transform()
	# Standard views look at the part. Frame / F shifts into the free canvas.
	if center_on_bounds:
		return
	if chrome_pan and canvas.size.x > 1.0 and canvas.size.y > 1.0:
		var dc := canvas.get_center() - vp_size * 0.5
		if dc.length_squared() >= 1e-8:
			_pan_by_pixels(dc)
		_tighten_fit_in_canvas(united, canvas)


## The corner fit above is exact for Top/Front, but at an angle (Iso, or
## the Iso pose Exit Sketch restores after a Top ortho session) it adds each
## corner's depth offset even in ortho and centres a symmetric box, so a long
## flat part filled only ~48% of the free rect (replan14_camera "F after Exit
## Sketch" 0.533). Measure what is really on screen and, only when it is
## looser than FIT_MIN_FILL on the tighter axis, zoom in and centre the
## projected box in the canvas. Views already at or above it are untouched.
const FIT_MIN_FILL := 0.75

func _projected_aabb_rect(united: AABB) -> Rect2:
	var min_s := Vector2(INF, INF)
	var max_s := Vector2(-INF, -INF)
	for i in 8:
		var c := united.position + Vector3(
			united.size.x if (i & 1) != 0 else 0.0,
			united.size.y if (i & 2) != 0 else 0.0,
			united.size.z if (i & 4) != 0 else 0.0)
		if is_position_behind(c):
			return Rect2()
		var p := unproject_position(c)
		min_s = min_s.min(p)
		max_s = max_s.max(p)
	return Rect2(min_s, max_s - min_s)


func _tighten_fit_in_canvas(united: AABB, canvas: Rect2) -> void:
	if not is_inside_tree():
		return
	for _iter in 4:
		var r := _projected_aabb_rect(united)
		if r.size.x <= 0.0 and r.size.y <= 0.0:
			return
		var fill := maxf(r.size.x / canvas.size.x, r.size.y / canvas.size.y)
		if fill <= 1e-6 or fill >= FIT_MIN_FILL - 0.005:
			if _iter > 0:
				var dc2 := canvas.get_center() - r.get_center()
				if dc2.length_squared() >= 0.25:
					_pan_by_pixels(dc2)
			return
		distance = clampf(distance * fill / FIT_MIN_FILL, MIN_DISTANCE, MAX_DISTANCE)
		_update_transform()
		var r2 := _projected_aabb_rect(united)
		if r2.size.x > 0.0 or r2.size.y > 0.0:
			var dc3 := canvas.get_center() - r2.get_center()
			if dc3.length_squared() >= 0.25:
				_pan_by_pixels(dc3)


## Zoom so a viewport-centered part still clears the left rail. The pivot
## stays on the bounds center, so the part stays in the middle of the window.
func _centered_fit_scale(vp_size: Vector2, canvas: Rect2) -> float:
	var vp_c := vp_size * 0.5
	var left_room := vp_c.x - canvas.position.x
	var right_room := canvas.end.x - vp_c.x
	var top_room := vp_c.y - canvas.position.y
	var bot_room := canvas.end.y - vp_c.y
	var half_w := maxf(minf(left_room, right_room), 32.0)
	var half_h := maxf(minf(top_room, bot_room), 32.0)
	# Cap so a top-heavy chrome stack cannot shrink a standard view to a
	# postage stamp (extrude_frame: 123 px of 1280). Frame / F still pans
	# into the free canvas without this cap.
	return minf(maxf(vp_size.x / (half_w * 2.0), vp_size.y / (half_h * 2.0)), 2.0)


func _pan_by_pixels(dc: Vector2) -> void:
	var ppm := pixels_per_mm_at_pivot()
	var mm_per_px := 1.0 / maxf(ppm, 1e-9)
	var basis := global_transform.basis if is_inside_tree() else transform.basis
	pivot -= basis.x * (dc.x * mm_per_px)
	pivot += basis.y * (dc.y * mm_per_px)
	_update_transform()


## Shift the camera so `world` projects inside `canvas` (walk sampling / Frame).
func keep_world_in_canvas(world: Vector3, canvas: Rect2, margin: float = 16.0) -> void:
	if canvas.size.x < 32.0 or canvas.size.y < 32.0 or not is_inside_tree():
		return
	_update_transform()
	var screen := unproject_position(world)
	var inner := canvas.grow(-margin)
	if inner.size.x < 8.0 or inner.size.y < 8.0:
		inner = canvas
	if inner.has_point(screen):
		return
	var goal := screen
	goal.x = clampf(goal.x, inner.position.x, inner.end.x)
	goal.y = clampf(goal.y, inner.position.y, inner.end.y)
	_pan_by_pixels(goal - screen)


## Minimum orbit distance so `united` fills the view with FRAME_PADDING margin.
func _fit_distance_for_world_aabb(united: AABB) -> float:
	var center := united.get_center()
	var cam_dir := Vector3(
		cos(pitch) * sin(yaw),
		sin(pitch),
		cos(pitch) * cos(yaw)
	).normalized()
	var up_ref := _view_up()
	var right := cam_dir.cross(up_ref)
	if right.length_squared() < 1e-10:
		right = cam_dir.cross(Vector3.RIGHT)
	if right.length_squared() < 1e-10:
		right = cam_dir.cross(Vector3.FORWARD)
	right = right.normalized()
	var view_up := right.cross(cam_dir).normalized()

	var half_v := tan(deg_to_rad(fov) * 0.5)
	var aspect := 1.0
	var vp := get_viewport()
	if vp != null:
		var r := vp.get_visible_rect().size
		if r.y > 0.0:
			aspect = r.x / r.y
	var half_h := half_v * maxf(aspect, 1e-6)

	var corners: Array[Vector3] = [
		united.position,
		united.position + Vector3(united.size.x, 0, 0),
		united.position + Vector3(0, united.size.y, 0),
		united.position + Vector3(0, 0, united.size.z),
		united.position + Vector3(united.size.x, united.size.y, 0),
		united.position + Vector3(united.size.x, 0, united.size.z),
		united.position + Vector3(0, united.size.y, united.size.z),
		united.position + united.size,
	]
	var d_needed := MIN_DISTANCE
	for c in corners:
		var p: Vector3 = c - center
		# Camera at center+cam_dir*d looking toward center: depth of p is d - p·cam_dir.
		var x := absf(p.dot(right))
		var y := absf(p.dot(view_up))
		var z_off := p.dot(cam_dir)
		d_needed = maxf(d_needed, x / half_h + z_off)
		d_needed = maxf(d_needed, y / half_v + z_off)
	# Degenerate / tiny AABB fallback (sphere).
	if d_needed <= MIN_DISTANCE + 1e-6:
		var radius: float = united.size.length() * 0.5
		d_needed = radius / maxf(half_v, 1e-6)
	return clampf(d_needed * FRAME_PADDING, MIN_DISTANCE, MAX_DISTANCE)


## True when this notch pulled an escaping sketch body toward the canvas.
## Cursor-anchored zoom-out keeps the point under the pointer, so content
## past that pointer (the Ø45 head, just off the right edge) barely moves.
## While the visible body sticks out of the chrome-free canvas, grow toward
## the fit distance and walk the pivot toward the body centre. A body that
## already sits in the canvas is left alone so wheel zoom stays anchored.
func _reveal_offscreen_sketch_body(factor: float) -> bool:
	if not sketch_orientation_locked or factor <= 1.0:
		return false
	if not _has_visible_body():
		return false
	var united := _visible_contents_aabb()
	if united.size.length_squared() < 1e-12:
		return false
	var vp := get_viewport()
	var vp_size := Vector2.ZERO
	if vp != null:
		vp_size = vp.get_visible_rect().size
	var canvas := sketch_fit_canvas_rect(vp_size)
	if canvas.size.x < 1.0 or canvas.size.y < 1.0:
		return false
	var overflow := _aabb_canvas_overflow(united, canvas)
	if overflow.length() <= SKETCH_REVEAL_OVERFLOW_PX:
		return false
	var fit_d := _fit_distance_for_world_aabb(united)
	if vp_size.y > 1.0:
		fit_d *= maxf(vp_size.x / canvas.size.x, vp_size.y / canvas.size.y)
	fit_d = clampf(fit_d, MIN_DISTANCE, MAX_DISTANCE)
	if distance < fit_d - 1e-3:
		distance = minf(maxf(distance * maxf(factor, SKETCH_REVEAL_GROW), distance), fit_d)
		_update_transform()
	var center := united.get_center()
	if is_inside_tree() and is_position_behind(center):
		var t_behind := clampf((factor - 1.0) * 6.0, 0.2, 0.5)
		pivot = pivot.lerp(center, t_behind)
		_update_transform()
		return true
	var sp := unproject_position(center) if is_inside_tree() else Vector2.ZERO
	var err := sp - canvas.get_center()
	if err.length() < 1.0:
		return true
	var t := clampf((factor - 1.0) * 10.0, 0.25, 0.6)
	var step := err * t
	var cap := 0.45 * maxf(canvas.size.x, canvas.size.y)
	if step.length() > cap:
		step = step.normalized() * cap
	var ppm := pixels_per_mm_at_pivot()
	var mm := 1.0 / maxf(ppm, 1e-9)
	var basis := global_transform.basis if is_inside_tree() else transform.basis
	# Screen +X is camera right; screen +Y is down, camera +Y is up.
	pivot += basis.x * (step.x * mm)
	pivot -= basis.y * (step.y * mm)
	_update_transform()
	return true


## How far `united` sticks out of `canvas`, in pixels (x and y summed on each
## axis). A corner behind the camera counts as a full-canvas escape.
func _aabb_canvas_overflow(united: AABB, canvas: Rect2) -> Vector2:
	if not is_inside_tree():
		return Vector2.ZERO
	var min_s := Vector2(INF, INF)
	var max_s := Vector2(-INF, -INF)
	var corners: Array[Vector3] = [
		united.position,
		united.position + Vector3(united.size.x, 0, 0),
		united.position + Vector3(0, united.size.y, 0),
		united.position + Vector3(0, 0, united.size.z),
		united.position + Vector3(united.size.x, united.size.y, 0),
		united.position + Vector3(united.size.x, 0, united.size.z),
		united.position + Vector3(0, united.size.y, united.size.z),
		united.position + united.size,
	]
	for c in corners:
		if is_position_behind(c):
			return canvas.size
		var p := unproject_position(c)
		min_s.x = minf(min_s.x, p.x)
		min_s.y = minf(min_s.y, p.y)
		max_s.x = maxf(max_s.x, p.x)
		max_s.y = maxf(max_s.y, p.y)
	return Vector2(
		maxf(0.0, canvas.position.x - min_s.x) + maxf(0.0, max_s.x - canvas.end.x),
		maxf(0.0, canvas.position.y - min_s.y) + maxf(0.0, max_s.y - canvas.end.y))


## Off-screen safety net: when every visible body is outside the viewport,
## pull the pivot toward the content so a stray zoom cannot lose the scene.
## Does not move the pivot while any body's projected AABB is on screen —
## that would break cursor-anchored zoom.
func _nudge_pivot_on_zoom_out(factor: float) -> void:
	if not _has_visible_body():
		return
	var united := _visible_contents_aabb()
	if united.size.length_squared() < 1e-12:
		return
	if _projected_aabb_intersects_view(united):
		return
	var center := united.get_center()
	var t := clampf((factor - 1.0) * 10.0, 0.0, 0.4)
	pivot = pivot.lerp(center, t)
	_update_transform()


func _projected_aabb_intersects_view(united: AABB) -> bool:
	if not is_inside_tree():
		return false
	var vp := get_viewport()
	if vp == null:
		return false
	var vr := vp.get_visible_rect()
	var min_s := Vector2(INF, INF)
	var max_s := Vector2(-INF, -INF)
	var any := false
	var corners: Array[Vector3] = [
		united.position,
		united.position + Vector3(united.size.x, 0, 0),
		united.position + Vector3(0, united.size.y, 0),
		united.position + Vector3(0, 0, united.size.z),
		united.position + Vector3(united.size.x, united.size.y, 0),
		united.position + Vector3(united.size.x, 0, united.size.z),
		united.position + Vector3(0, united.size.y, united.size.z),
		united.position + united.size,
	]
	for c in corners:
		if is_position_behind(c):
			continue
		any = true
		var p := unproject_position(c)
		min_s.x = minf(min_s.x, p.x)
		min_s.y = minf(min_s.y, p.y)
		max_s.x = maxf(max_s.x, p.x)
		max_s.y = maxf(max_s.y, p.y)
	if not any:
		return false
	return vr.intersects(Rect2(min_s, max_s - min_s))


func _sketch_fit_should_run() -> bool:
	if not sketch_fit.is_valid():
		return false
	if sketch_orientation_locked:
		return true
	var obj := sketch_fit.get_object()
	if obj == null:
		return false
	return obj.get("active") == true


func _clear_stale_sketch_fit() -> void:
	if sketch_fit.is_valid() and not _sketch_fit_should_run():
		sketch_fit = Callable()


## Orient the camera to look along -normal (face “normal to” / look-at).
func look_along_model_normal(normal: Vector3) -> void:
	var n := normal.normalized()
	if n.length_squared() < 1e-8:
		return
	# Model Z-up: yaw around Z, pitch from XY plane.
	var yaw_n := atan2(n.x, -n.y)
	var pitch_n := asin(clampf(n.z, -1.0, 1.0))
	animate_to(yaw_n, pitch_n)
	if view != null and view.selected_body != "":
		frame_selection()
	else:
		_look_at_content = true


## Capture current pose into an in-memory dict (not written to views.cfg).
func capture_pose() -> Dictionary:
	return {
		"yaw": yaw,
		"pitch": pitch,
		"distance": distance,
		"pivot": pivot,
		"projection": projection,
		"look_at_content": _look_at_content,
	}


## Apply a pose dict from capture_pose / enter_sketch_view.
func apply_pose(pose: Dictionary) -> void:
	if pose.is_empty():
		return
	yaw = float(pose.get("yaw", yaw))
	pitch = float(pose.get("pitch", pitch))
	distance = float(pose.get("distance", distance))
	pivot = pose.get("pivot", pivot) as Vector3
	projection = int(pose.get("projection", projection)) as ProjectionType
	_look_at_content = bool(pose.get("look_at_content", _look_at_content))
	_update_transform()


## Enter locked sketch view: save pose, force ortho, look along normal, frame.
## `normal` / `frame_center` / `model_up` are kernel/model (Z-up) space.
## Pass `model_up` = sketch plane +Y so screen axes match the plane (not world UP).
func enter_sketch_view(
		normal: Vector3, frame_center: Vector3, frame_radius: float,
		model_up: Vector3 = Vector3.ZERO, fit_canvas: bool = true) -> void:
	# Keep the pose from the first entry. Fit / reassert call this again while
	# locked; overwriting _sketch_pose made Extrude restore the zoomed sketch.
	if not sketch_orientation_locked:
		_sketch_pose = capture_pose()
	sketch_orientation_locked = true
	projection = PROJECTION_ORTHOGONAL
	var n := normal.normalized()
	if n.length_squared() > 1e-8:
		yaw = atan2(n.x, -n.y)
		pitch = asin(clampf(n.z, -1.0, 1.0))
	# Pivot is stored in Godot world space (same as orbit / frame_selection).
	if model_space != null:
		pivot = model_space.to_global(frame_center)
	else:
		pivot = frame_center
	if model_up.length_squared() > 1e-8:
		var up_w: Vector3 = (
			model_space.global_transform.basis * model_up if model_space != null
			else model_up)
		if up_w.length_squared() > 1e-8:
			_sketch_view_up = up_w.normalized()
		else:
			_sketch_view_up = Vector3.UP
	else:
		_sketch_view_up = Vector3.UP
	_look_at_content = true
	if fit_canvas:
		_frame_radius_in_chrome_canvas(maxf(frame_radius, 5.0))


## Frame a sketch AABB (half extents in plane X/Y, mm) into the chrome-free
## canvas. Width and height are fitted separately so a long sketch is not
## shrunk to a circle that only fills the shorter side.
func frame_sketch_rect(
		normal: Vector3, frame_center: Vector3, half_x: float, half_y: float,
		model_up: Vector3 = Vector3.ZERO) -> void:
	var span := maxf(maxf(half_x, half_y), 5.0)
	# Orient without the radius pan — _frame_rect_in_chrome_canvas pans once.
	# Doing both sent Ø20/Ø45 to y=-175 after F (replan13_frame).
	enter_sketch_view(normal, frame_center, span, model_up, false)
	_frame_rect_in_chrome_canvas(maxf(half_x, 0.5), maxf(half_y, 0.5))


func _frame_rect_in_chrome_canvas(half_x: float, half_y: float) -> void:
	var half_v := tan(deg_to_rad(fov) * 0.5)
	var vp := get_viewport()
	var vp_size := Vector2.ZERO
	if vp != null:
		vp_size = vp.get_visible_rect().size
	var need_h := 2.0 * half_y * SKETCH_FIT_PAD
	var need_w := 2.0 * half_x * SKETCH_FIT_PAD
	if vp_size.y < 1.0:
		distance = clampf(
				maxf(need_h, need_w) / (2.0 * maxf(half_v, 1e-6)),
				MIN_DISTANCE, MAX_DISTANCE)
		_update_transform()
		return
	var canvas := sketch_fit_canvas_rect(vp_size)
	var size_needed := maxf(
			need_h * vp_size.y / maxf(canvas.size.y, 1.0),
			need_w * vp_size.y / maxf(canvas.size.x, 1.0))
	distance = clampf(
			size_needed / (2.0 * maxf(half_v, 1e-6)),
			MIN_DISTANCE, MAX_DISTANCE)
	_update_transform()
	var mm_per_px := size / vp_size.y
	var dc := canvas.get_center() - vp_size * 0.5
	if dc.length_squared() < 1e-8:
		return
	pivot -= global_transform.basis.x * (dc.x * mm_per_px)
	pivot += global_transform.basis.y * (dc.y * mm_per_px)
	_update_transform()


## Fit a sketch-plane circle of `frame_radius` mm into the chrome-free canvas
## (viewport minus left rail / top / bottom insets) and pan so its centre sits
## at the canvas centre — not the full-window centre, which buries left-side
## geometry under the labeled sketch rail.
func _frame_radius_in_chrome_canvas(frame_radius: float) -> void:
	var half_v := tan(deg_to_rad(fov) * 0.5)
	var vp := get_viewport()
	var vp_size := Vector2.ZERO
	if vp != null:
		vp_size = vp.get_visible_rect().size
	if vp_size.y < 1.0:
		distance = clampf(
				frame_radius / maxf(half_v, 1e-6) * SKETCH_FIT_PAD,
				MIN_DISTANCE, MAX_DISTANCE)
		_update_transform()
		return
	var canvas := sketch_fit_canvas_rect(vp_size)
	var limit := minf(canvas.size.x, canvas.size.y)
	var size_needed := 2.0 * frame_radius * SKETCH_FIT_PAD * vp_size.y / maxf(limit, 1.0)
	distance = clampf(
			size_needed / (2.0 * maxf(half_v, 1e-6)),
			MIN_DISTANCE, MAX_DISTANCE)
	_update_transform()
	var mm_per_px := size / vp_size.y
	var dc := canvas.get_center() - vp_size * 0.5
	if dc.length_squared() < 1e-8:
		return
	# Screen +X is camera right; screen +Y is down, camera +Y is up.
	pivot -= global_transform.basis.x * (dc.x * mm_per_px)
	pivot += global_transform.basis.y * (dc.y * mm_per_px)
	_update_transform()


## Visible sketch canvas in viewport pixels: full view minus chrome + a click
## margin. Falls back to the full viewport when the remaining rect is tiny.
## Left inset is `ChromeDock.rail_right` plus the compact LeftStack column —
## never a stale/expanded `get_global_rect()` that can swallow most of the
## window (that made HUD Frame zoom out further than key F).
func sketch_fit_canvas_rect(vp_size: Vector2 = Vector2.ZERO, keep_view_hud: bool = true) -> Rect2:
	if vp_size.y < 1.0:
		var vp := get_viewport()
		if vp != null:
			vp_size = vp.get_visible_rect().size
	if vp_size.y < 1.0:
		vp_size = Vector2(1280, 800)
	var left := ChromeDock.rail_right
	var top := ChromeDock.top_inset
	var bottom := ChromeDock.bottom_inset
	var right := SKETCH_FIT_MARGIN_PX
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group("sx_main"):
			var layout = node.get("panel_layout")
			if layout != null and layout.has_method("free_rect"):
				var free: Rect2 = layout.free_rect()
				# Reject a 1280 fallback rect on a tiny/other viewport — Frame
				# then panned as if chrome lived on a different window
				# (camera_tests 64px, hexkey y=-17).
				if free.size.x >= 64.0 and free.size.y >= 64.0 \
						and free.position.x >= -1.0 and free.position.y >= -1.0 \
						and free.end.x <= vp_size.x + 1.0 \
						and free.end.y <= vp_size.y + 1.0:
					# FinishBar is not a PanelLayout panel. Returning free_rect
					# raw (3e6e521c) parked walk 6 A4 / walk 7 A4 clicks on
					# Done (film 6-A4 f010 arc, f015 Sketch+Framed all).
					var canvas := free
					var sketch_chrome: Variant = node.get("sketch_chrome")
					if sketch_chrome != null and sketch_chrome.has_method("top_chrome_bottom"):
						var bar_bottom := float(sketch_chrome.call("top_chrome_bottom"))
						if bar_bottom > canvas.position.y + 0.5:
							var drop := bar_bottom - canvas.position.y
							canvas.position.y = bar_bottom
							canvas.size.y = maxf(8.0, canvas.size.y - drop)
					if canvas.size.x >= 64.0 and canvas.size.y >= 64.0:
						return canvas
			left = maxf(left, _left_stack_frame_left(node, vp_size))
			# Live FinishBar is 3 rows (Dim / End / Revolve+Done). The static
			# 48 px inset left walk 7 A4–A10 under the bar at 1280×800
			# (film walk7-full-a18/006-A4, 012-A10).
			var chrome: Variant = node.get("sketch_chrome")
			if chrome != null and chrome.has_method("top_chrome_bottom"):
				var chrome_bottom := float(chrome.call("top_chrome_bottom"))
				if chrome_bottom > 8.0:
					top = maxf(top, chrome_bottom)
			# ViewHud (cube + Edges/Zebra/Frame) is bottom-right. At 1280×800
			# the blank's head sat under Zebra (walk 1 film 022-A8r.png Jaw
			# click 3; 029-A9.png first trim start). Keep fitted geometry
			# off that column so a real user can still click it. Dimension
			# labels still use the chrome-free canvas (keep_view_hud=false)
			# so 20°/45° callouts are not stacked into the same right edge.
			if keep_view_hud:
				right = maxf(right, _view_hud_frame_right(node, vp_size))
			break
	left += SKETCH_FIT_MARGIN_PX
	top += SKETCH_FIT_MARGIN_PX
	bottom += SKETCH_FIT_MARGIN_PX
	var w := vp_size.x - left - right
	var h := vp_size.y - top - bottom
	if w < 64.0 or h < 64.0:
		return Rect2(Vector2.ZERO, vp_size)
	return Rect2(left, top, w, h)


## Compact left-rail column in viewport X (not a full-window glitch rect).
func _left_stack_frame_left(main_node: Node, vp_size: Vector2) -> float:
	var stack: Variant = main_node.get("left_stack")
	if not (stack is Control) or not (stack as Control).is_visible_in_tree():
		return 0.0
	var sc := stack as Control
	var col_w := sc.get_combined_minimum_size().x
	# Live size is fine when it is the icon/palette column. A rect that covers
	# half the window is layout noise (EXPAND_FILL children, pre-reset_size).
	var max_col := maxf(120.0, vp_size.x * 0.40)
	if sc.size.x > 4.0 and sc.size.x <= max_col:
		col_w = maxf(col_w, sc.size.x)
	return sc.position.x + col_w


## Pixels to keep free on the right so ViewHud does not cover fitted sketch
## points. A rect that covers half the window is layout noise.
func _view_hud_frame_right(main_node: Node, vp_size: Vector2) -> float:
	var hud: Variant = main_node.get("view_hud")
	if not (hud is Control) or not (hud as Control).is_visible_in_tree():
		return SKETCH_FIT_MARGIN_PX
	var hc := hud as Control
	var r := hc.get_global_rect()
	if r.size.x < 8.0 or r.size.y < 8.0:
		return SKETCH_FIT_MARGIN_PX
	var max_col := maxf(120.0, vp_size.x * 0.35)
	var inset := vp_size.x - r.position.x
	if inset > max_col:
		inset = hc.get_combined_minimum_size().x
	if inset < 8.0 or inset > max_col:
		return SKETCH_FIT_MARGIN_PX
	return inset + SKETCH_FIT_MARGIN_PX


## Leave sketch view: unlock orientation and restore the pre-entry pose.
func leave_sketch_view() -> void:
	sketch_orientation_locked = false
	_sketch_view_up = Vector3.UP
	if not _sketch_pose.is_empty():
		apply_pose(_sketch_pose)
		_sketch_pose.clear()
	# File → New starts Top ortho (main._do_new). Restoring that pose leaves
	# the part edge-on (walk 1 A5 → N17). Straight-down/up part views become
	# isometric (key 7). Front/iso-ortho restores stay.
	if projection == PROJECTION_ORTHOGONAL and absf(pitch) > deg_to_rad(80.0):
		apply_standard_view_id("iso")
	else:
		_update_transform()


func save_named_view(view_name: String) -> void:
	_named_views[view_name] = {
		"yaw": yaw,
		"pitch": pitch,
		"distance": distance,
		"pivot": pivot,
		"projection": projection,
		"look_at_content": _look_at_content,
	}
	_save_named_views()


func restore_named_view(view_name: String, animated := false) -> bool:
	if not _named_views.has(view_name):
		return false
	if sketch_orientation_locked:
		return false
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
		_view_tween = null
	var v: Dictionary = _named_views[view_name]
	var to := {
		"yaw": float(v["yaw"]),
		"pitch": float(v["pitch"]),
		"distance": float(v["distance"]),
		"pivot": v["pivot"] as Vector3,
		"projection": int(v["projection"]) as ProjectionType,
		"look_at_content": bool(v.get("look_at_content", true)),
	}
	if animated and is_inside_tree():
		_animate_pose(to)
	else:
		yaw = float(to["yaw"])
		pitch = float(to["pitch"])
		distance = float(to["distance"])
		pivot = to["pivot"] as Vector3
		projection = int(to["projection"]) as ProjectionType
		_look_at_content = bool(to["look_at_content"])
		_update_transform()
	return true


func named_view_list() -> PackedStringArray:
	var keys := PackedStringArray()
	for k in _named_views.keys():
		keys.append(str(k))
	keys.sort()
	return keys


func remove_named_view(view_name: String) -> bool:
	if not _named_views.has(view_name):
		return false
	_named_views.erase(view_name)
	_save_named_views()
	return true


func _save_named_views() -> void:
	var cfg := ConfigFile.new()
	for view_name in _named_views:
		var v: Dictionary = _named_views[view_name]
		cfg.set_value(view_name, "yaw", v["yaw"])
		cfg.set_value(view_name, "pitch", v["pitch"])
		cfg.set_value(view_name, "distance", v["distance"])
		cfg.set_value(view_name, "pivot", v["pivot"])
		cfg.set_value(view_name, "projection", v["projection"])
		cfg.set_value(view_name, "look_at_content", v.get("look_at_content", true))
	cfg.save(VIEWS_CFG)


func _load_named_views() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(VIEWS_CFG) != OK:
		return
	_named_views.clear()
	for section in cfg.get_sections():
		_named_views[section] = {
			"yaw": cfg.get_value(section, "yaw", 0.0),
			"pitch": cfg.get_value(section, "pitch", 0.0),
			"distance": cfg.get_value(section, "distance", DEFAULT_DISTANCE),
			"pivot": cfg.get_value(section, "pivot", Vector3.ZERO),
			"projection": cfg.get_value(section, "projection", PROJECTION_PERSPECTIVE),
			"look_at_content": cfg.get_value(section, "look_at_content", true),
		}


func _view_up() -> Vector3:
	if sketch_orientation_locked and _sketch_view_up.length_squared() > 1e-8:
		return _sketch_view_up
	# At Top/Bottom, world up is the view axis and look_at collapses.
	# Screen-up is the pitch-0 look direction (the far edge of Front),
	# flipped for Bottom so the two poles don't share a dead basis.
	if absf(absf(pitch) - STANDARD_PITCH_LIMIT) < 1e-4:
		var into := Vector3(-sin(yaw), 0.0, -cos(yaw))
		if pitch < 0.0:
			into = -into
		if into.length_squared() > 1e-8:
			return into.normalized()
	return Vector3.UP


func _update_transform() -> void:
	if projection == PROJECTION_ORTHOGONAL:
		# Keep apparent size consistent with perspective: frustum height at the
		# pivot for the current fov. Wheel zoom then works in ortho too.
		size = 2.0 * distance * tan(deg_to_rad(fov) / 2.0)
	var sp := sin(pitch)
	var cp := cos(pitch)
	if absf(absf(pitch) - STANDARD_PITCH_LIMIT) < 1e-5:
		sp = signf(pitch)
		cp = 0.0
	var offset := Vector3(cp * sin(yaw), sp, cp * cos(yaw)) * distance
	var pos := pivot + offset
	var look_target := _look_target_for(pos)
	var up := _view_up()
	if is_inside_tree():
		global_position = pos
		look_at(look_target, up)
	else:
		# Headless / orphan nodes (e.g. unit tests) cannot use look_at().
		look_at_from_position(pos, look_target, up)
	view_changed.emit()


## Aim above the orbit pivot along camera-up so the pivot projects low on screen
## (empty-scene / grid aesthetic). Framing content disables this so zoom-extents
## faces the objects dead-center.
func _look_target_for(camera_pos: Vector3) -> Vector3:
	if _look_at_content or VIEW_PIVOT_Y_BIAS <= 0.0:
		return pivot
	var to_pivot := pivot - camera_pos
	if to_pivot.length_squared() < 1e-12:
		return pivot
	var forward := to_pivot.normalized()
	var up_ref := _view_up()
	var right := forward.cross(up_ref)
	if right.length_squared() < 1e-10:
		right = forward.cross(Vector3.RIGHT)
	if right.length_squared() < 1e-10:
		right = forward.cross(Vector3.FORWARD)
	right = right.normalized()
	var view_up := right.cross(forward).normalized()
	var half_height := distance * tan(deg_to_rad(fov) * 0.5)
	return pivot + view_up * (half_height * VIEW_PIVOT_Y_BIAS)
