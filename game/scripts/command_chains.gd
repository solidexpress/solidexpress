class_name CommandChains
extends RefCounted
## Finish-sketch → Extrude, repeat last, line ↔ tangent arc.

const REPEATABLE := {
	"extrude": true, "feature.extrude": true, "rail.extrude": true,
	"fillet": true, "feature.fillet": true, "chamfer": true, "feature.chamfer": true,
	"shell": true, "feature.shell": true, "hole": true, "revolve": true,
	"feature.revolve": true, "boolean": true, "sketch.tool.line": true,
	"sketch.tool.arc": true, "assembly.mate": true,
}

var last_name := ""
var last_args: Dictionary = {}
var pending := ""


func note(name: String, args: Dictionary, undo: String, ok: bool) -> void:
	if not ok or name.begins_with("command."):
		return
	if name == "sketch.exit" or name == "sketch.action":
		pending = "rail.extrude"
	elif name != "command.repeat" and name != "rail.extrude" and name != "feature.extrude":
		# Arming Fillet / Chamfer / Hole must not leave finish-sketch → Extrude
		# sitting on the next Enter.
		pending = ""
	if REPEATABLE.has(name) or undo == "part":
		last_name = name
		last_args = args.duplicate(true)
		last_args.erase("event")
		last_args.erase("item")
		last_args.erase("_command")


func next_chain(_bus: CommandBus) -> String:
	if pending != "":
		return pending
	return ""


func toggle_line_arc(sm) -> String:
	if sm == null or not sm.active:
		return ""
	var last := Vector2.INF
	if sm._tool_points.size() >= 1:
		last = sm._tool_points[sm._tool_points.size() - 1]
	elif sm.has_method("has_open_chain") and sm.has_open_chain() and sm._tool_points.size() >= 1:
		last = sm._tool_points[sm._tool_points.size() - 1]
	if sm.tool == SketchMode.Tool.LINE or sm.tool == SketchMode.Tool.CENTERLINE:
		sm.tool = SketchMode.Tool.ARC
		sm.tool_variant = "tangent"
		sm._tool_points.clear()
		if last != Vector2.INF:
			sm._tool_points.append(last)
		sm.tool_changed.emit(int(sm.tool))
		return "arc"
	if sm.tool == SketchMode.Tool.ARC:
		sm.tool = SketchMode.Tool.LINE
		sm.tool_variant = "line"
		sm._tool_points.clear()
		if last != Vector2.INF:
			sm._tool_points.append(last)
		sm.tool_changed.emit(int(sm.tool))
		return "line"
	return ""
