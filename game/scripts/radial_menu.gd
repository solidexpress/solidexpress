class_name RadialMenu
extends Control
## S-key / right-flick pie. Overlay only — InputQueue owns events.

const SLOTS := {
	"part": ["fillet", "chamfer", "hole", "feature.shell", "sketch.start", "rail.extrude", "ctx.hide", "view.fit"],
	"sketch": ["sketch.tool.line", "sketch.tool.arc", "sketch.tool.circle", "sketch.tool.rect", "sketch.tool.trim", "sketch.tool.smart_dim", "rail.extrude", "sketch.tool.select"],
	"assembly": ["assembly.mate", "assembly.insert", "ctx.triball", "ctx.hide", "ctx.isolate", "edit.component", "view.fit", "ctx.look_at"],
}

const LABELS := {
	"fillet": "Fillet", "chamfer": "Chamfer", "hole": "Hole",
	"feature.shell": "Shell", "sketch.start": "Sketch", "rail.extrude": "Extrude",
	"ctx.hide": "Hide", "view.fit": "Frame", "sketch.tool.line": "Line",
	"sketch.tool.arc": "Arc", "sketch.tool.circle": "Circle",
	"sketch.tool.rect": "Rect", "sketch.tool.trim": "Trim",
	"sketch.tool.smart_dim": "Dim", "sketch.tool.select": "Select",
	"assembly.mate": "Mate", "assembly.insert": "Insert", "ctx.triball": "TriBall",
	"ctx.isolate": "Isolate", "edit.component": "Edit", "ctx.look_at": "Look at",
}

var origin := Vector2.ZERO
var env := "part"
var hover := -1
var recents: PackedStringArray = PackedStringArray()
var memory: Dictionary = {}
var radius := 92.0


func _ready() -> void:
	name = "RadialMenu"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 90
	set_anchors_preset(Control.PRESET_FULL_RECT)


func environment_of(bus: CommandBus) -> String:
	var sm = bus._sm() if bus != null else null
	if sm != null and sm.active:
		return "sketch"
	var view = bus._view() if bus != null else null
	if view != null and str(view.get("selected_instance")) != "":
		return "assembly"
	if view != null and view.doc != null and view.doc.has_method("instance_ids"):
		if view.doc.instance_ids().size() > 0:
			return "assembly"
	return "part"


func slots_for(e: String) -> PackedStringArray:
	var src: Array = SLOTS.get(e, SLOTS["part"])
	var out := PackedStringArray()
	for n in src:
		out.append(str(n))
	return out


func open_at(pos: Vector2, e: String) -> void:
	origin = pos
	env = e
	hover = -1
	visible = true
	queue_redraw()


func close_menu() -> void:
	visible = false
	hover = -1
	queue_redraw()


func update_hover(pos: Vector2) -> int:
	hover = slot_at(pos)
	queue_redraw()
	return hover


func slot_at(pos: Vector2) -> int:
	var d := pos - origin
	if d.length() < 18.0:
		return -1
	var slots := slots_for(env)
	var n := slots.size()
	if n == 0:
		return -1
	var ang := atan2(d.y, d.x)
	if ang < 0.0:
		ang += TAU
	var idx := int(floor(ang / TAU * float(n) + 0.5)) % n
	return idx


func command_at(idx: int) -> String:
	var slots := slots_for(env)
	if idx < 0 or idx >= slots.size():
		return ""
	return slots[idx]


func remember(idx: int) -> void:
	if idx >= 0:
		memory[env] = idx


func remembered() -> int:
	return int(memory.get(env, -1))


func note_recent(name: String) -> void:
	if name == "" or name.begins_with("command."):
		return
	var next := PackedStringArray()
	next.append(name)
	for r in recents:
		if r != name and next.size() < 4:
			next.append(r)
	recents = next


func _draw() -> void:
	if not visible:
		return
	var slots := slots_for(env)
	var n := slots.size()
	if n == 0:
		return
	draw_circle(origin, 16.0, Color(0.12, 0.13, 0.16, 0.92))
	for i in n:
		var a0 := TAU * (float(i) - 0.5) / float(n)
		var a1 := TAU * (float(i) + 0.5) / float(n)
		var mid := (a0 + a1) * 0.5
		var col := Color(0.22, 0.24, 0.28, 0.88)
		if i == hover:
			col = Color(0.35, 0.55, 0.85, 0.95)
		var p := origin + Vector2.from_angle(mid) * radius
		draw_circle(p, 22.0, col)
		var name := slots[i]
		var lab := str(LABELS.get(name, name))
		draw_string(ThemeDB.fallback_font, p + Vector2(-20, 4), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	if recents.size() > 0:
		var rlab := str(LABELS.get(recents[0], recents[0]))
		draw_string(ThemeDB.fallback_font, origin + Vector2(-18, 4), rlab, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.9, 0.9, 0.7))
