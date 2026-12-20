class_name SketchSession
extends RefCounted
## Per-sketch scratch. Owned by the open document / sketch, not by the
## long-lived SketchMode node. Replacing this object is the reset: stale
## selection and tool scratch cannot survive because the holder is gone.
## Field names match SketchMode so accessors can forward 1:1.


## SketchMode.Tool as int (NONE=0). Avoids a class_name cycle.
var tool: int = 0
var active := false
var sketch: SxSketch
var editing_fid := ""
var _edit_baseline := ""

## True while the open-end rect tool is armed.
var _jaw_armed := false
var _arming_jaw := false
## Construction +X used only as an angle datum.
var _angle_datum_lines: Dictionary = {}
var _jaw_floor_id := ""
var _jaw_arc_id := ""
var _jaw_wall_ids: Array[String] = []

## Ring-pad hold. Session-owned: recaptured from live geometry on activate.
var _c_head_armed := false
var _c_pad_golden := {}
var _c_pad_fid := ""

var _trim_drag_ids: Array[String] = []
var _trim_dragging := false
var _trim_jaw_done_in_drag := false
var _trim_hover_id := ""

var _smart_dim_first: Variant = null  # Vector2 | null
var _mirror_axis_id := ""
var _tool_numeric: Dictionary = {}
var _smart_dim_pending: Dictionary = {}

var intersection_points: Array[Vector2] = []
var selected: Array[String] = []
var selected_roles: Array[String] = []
var selected_constraint := ""
var _contour_included: Array = []
var _contour_cache: Array = []
var _tool_points: Array[Vector2] = []
var _length_override: float = -1.0
var _snap_marker: Variant = null  # Vector2 | null
var _drag: Dictionary = {}

var last_dofs := -1
var last_solve_status := ""
var last_conflicting: Array = []
var last_redundant: Array = []


func scratch() -> Dictionary:
	return {
		"active": active,
		"c_head_armed": _c_head_armed,
		"c_pad": _c_pad_golden.size(),
		"c_pad_fid": _c_pad_fid,
		"selected": selected.size(),
		"selected_constraint": selected_constraint,
		"tool_points": _tool_points.size(),
		"trim_dragging": _trim_dragging,
		"trim_hover": _trim_hover_id,
		"smart_dim_pending": _smart_dim_pending.size(),
		"has_sketch": sketch != null,
		"editing_fid": editing_fid,
		"jaw_armed": _jaw_armed,
		"angle_datum_n": _angle_datum_lines.size(),
		"tool": int(tool),
		"last_dofs": last_dofs,
		"last_solve_status": last_solve_status,
		"intersection_n": intersection_points.size(),
	}
