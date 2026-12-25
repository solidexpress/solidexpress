class_name DragRuler
extends RefCounted
## Shared snap engine + readout for every 3D drag handle.
## Distances snap to 1.0 / 0.5 / 0.1 mm from camera zoom. Angles snap to
## 15 / 5 / 1 deg. Start-vs-current comes from InputQueue items so FPS
## cannot change the committed number.

const STEP_COARSE := 1.0
const STEP_MID := 0.5
const STEP_FINE := 0.1
const ANG_COARSE := 15.0
const ANG_MID := 5.0
const ANG_FINE := 1.0

var active := false
var kind := "length"
var unit := "mm"
var raw := 0.0
var snapped := 0.0
var step := STEP_COARSE
var typed := false
var typed_text := ""
var start_pos := Vector2.ZERO
var current_pos := Vector2.ZERO
var pill_rect := Rect2()
var readout := ""
var command := ""
var args: Dictionary = {}


static func step_mm(pixels_per_mm: float) -> float:
	if pixels_per_mm >= 8.0:
		return STEP_FINE
	if pixels_per_mm >= 3.0:
		return STEP_MID
	return STEP_COARSE


static func step_deg(pixels_per_mm: float) -> float:
	if pixels_per_mm >= 8.0:
		return ANG_FINE
	if pixels_per_mm >= 3.0:
		return ANG_MID
	return ANG_COARSE


static func step_from_camera(camera: Node, angles: bool = false) -> float:
	var ppm := 1.0
	if camera != null and camera.has_method("pixels_per_mm_at_pivot"):
		ppm = float(camera.pixels_per_mm_at_pivot())
	elif camera != null:
		ppm = 400.0 / maxf(float(camera.get("distance")), 1.0)
	return step_deg(ppm) if angles else step_mm(ppm)


static func snap_value(value: float, grid: float) -> float:
	if grid <= 1e-12:
		return value
	return round(value / grid) * grid


static func decimal_places(grid: float) -> int:
	if grid >= 1.0 - 1e-9:
		return 0
	if grid >= 0.5 - 1e-9:
		return 1
	return 1


static func fits_step(value: float, grid: float) -> bool:
	return absf(value - snap_value(value, grid)) < 1e-6


static func format_mm(value: float, grid: float) -> String:
	var places := decimal_places(grid)
	return ("%.*f mm" % [places, value])


static func format_deg(value: float, grid: float) -> String:
	var places := 0 if grid >= 1.0 - 1e-9 else 1
	return ("%.*f°" % [places, value])


static func pointer_delta(item: Dictionary) -> Vector2:
	if item.is_empty():
		return Vector2.ZERO
	var a: Variant = item.get("start_pos", Vector2.ZERO)
	var b: Variant = item.get("current_pos", Vector2.ZERO)
	if a is Vector2 and b is Vector2:
		return (b as Vector2) - (a as Vector2)
	return Vector2.ZERO


func begin(session_kind: String, cmd: String, session_args: Dictionary, camera: Node) -> void:
	kind = session_kind
	command = cmd
	args = session_args.duplicate()
	typed = false
	typed_text = ""
	raw = 0.0
	snapped = 0.0
	step = step_from_camera(camera, kind == "angle")
	unit = "deg" if kind == "angle" else "mm"
	active = true
	_refresh_readout()


func update_raw(value: float, camera: Node = null) -> float:
	if not typed and camera != null:
		step = step_from_camera(camera, kind == "angle")
	raw = value
	if typed:
		snapped = raw
	else:
		snapped = snap_value(raw, step)
	_refresh_readout()
	return snapped


func apply_exact(text: String, vars: Dictionary = {}) -> Dictionary:
	var r: Dictionary = ExactField.parse(text, vars, kind)
	if not bool(r.get("ok", false)):
		return r
	var v := float(r.get("value", 0.0))
	if kind == "angle":
		var named := str(r.get("unit", "deg"))
		if named == "rad":
			v = rad_to_deg(v)
	typed = true
	typed_text = str(r.get("text", text))
	raw = v
	snapped = v
	_refresh_readout()
	return r


func capture_item(item: Dictionary) -> void:
	if item.is_empty():
		return
	var a: Variant = item.get("start_pos", start_pos)
	var b: Variant = item.get("current_pos", current_pos)
	if a is Vector2:
		start_pos = a
	if b is Vector2:
		current_pos = b


func end() -> void:
	active = false
	typed = false


func _refresh_readout() -> void:
	if kind == "angle":
		readout = format_deg(snapped, step if not typed else ANG_FINE)
	else:
		readout = format_mm(snapped, step if not typed else STEP_FINE)


func draw_on(canvas: CanvasItem, origin: Vector2, tip: Vector2, color: Color) -> void:
	if canvas == null:
		return
	canvas.draw_line(origin, tip, color, 2.5)
	canvas.draw_circle(tip, 5.0, color)
	var font := ThemeDB.fallback_font
	var px := 13
	var sz := font.get_string_size(readout, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var pos := tip + Vector2(10, -18)
	pill_rect = Rect2(pos - Vector2(4, 2), Vector2(maxf(sz.x + 10.0, 56.0), 18.0))
	canvas.draw_rect(pill_rect, Color(0.12, 0.14, 0.18, 0.88), true)
	canvas.draw_string(font, pos + Vector2(2, 12), readout, HORIZONTAL_ALIGNMENT_LEFT, -1, px,
			Color(1, 0.9, 0.6))
