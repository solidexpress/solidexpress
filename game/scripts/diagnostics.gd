class_name Diagnostics
extends RefCounted
## F3: plain-word failure copy, red overlay ids, and sketch status labels.
## Overlay is applied through ClickTargets; the panel is owned by PanelLayout.

const FAILING_RED := Color(0.95, 0.3, 0.25)
const CONSTRAINED_DARK := Color(0.92, 0.94, 0.96)
const CONSTRAINED_LIGHT := Color(0.08, 0.08, 0.10)
const UNDERDEFINED_BLUE := Color(0.25, 0.55, 1.0)

static var current

var main: Node
var overlay_ids: Array = []
var items: Array = []
var named_state := ""


static func of(node: Node):
	if current != null and current.main == node:
		return current
	var d = new()
	d.bind(node)
	return d


func bind(node: Node) -> void:
	main = node
	current = self
	SessionState.bind_skip_esc("diagnostics", func() -> void: clear())


func clear() -> void:
	overlay_ids = []
	items = []
	named_state = ""
	_paint([])
	_panel_sync()


func ingest(entry: Dictionary) -> void:
	var ids: Array = _ids_of(entry.get("ids", []))
	named_state = str(entry.get("state", ""))
	overlay_ids = ids
	items = [_item(entry, ids)]
	_paint(ids)
	_panel_sync()


func ingest_bus(bus) -> void:
	if bus == null or bus.failure_log.is_empty():
		clear()
		return
	ingest(bus.failure_log[bus.failure_log.size() - 1])


func ingest_solve(sm) -> void:
	if sm == null:
		return
	var conflicted: Array = []
	for cid in sm.last_conflicting:
		conflicted.append(str(cid))
	var failed := str(sm.last_solve_status) == "failed"
	if conflicted.is_empty() and not failed:
		if named_state != "" and overlay_ids.size() > 0 and not _is_sketch_state(named_state):
			return
		clear()
		return
	var state := named_solve_state(sm)
	var ids: Array = conflicted.duplicate()
	for eid in sm._conflict_entities:
		if not ids.has(str(eid)):
			ids.append(str(eid))
	named_state = state
	overlay_ids = ids
	items = [_solve_item(sm, state, conflicted)]
	# Keep the floating panel closed while a sketch is live. Showing it
	# (PanelLayout reflow or a TR toast) stole topic_labels wall-press
	# hits. Named state stays on the HUD tooltip; entities stay red.
	# Fillet/boolean/shell still open the panel via ingest() / ingest_bus.


static func named_solve_state(sm) -> String:
	if sm == null or sm.last_dofs < 0:
		return ""
	if sm.last_conflicting.size() > 0:
		return "Inconsistent"
	var st := str(sm.last_solve_status)
	if st == "failed":
		return "Didn't converge"
	if sm.last_redundant.size() > 0 and sm.last_dofs != 0:
		return "Redundant"
	if sm.last_dofs == 0:
		return "Fully defined"
	return "Under-defined"


static func sketch_chip(sm) -> String:
	if sm == null or sm.last_dofs < 0:
		return "—"
	var state := named_solve_state(sm)
	if state == "Fully defined":
		return "Fully defined"
	if state == "Under-defined":
		return "Under-defined"
	return state if state != "" else "—"


static func constrained_color(light_canvas: bool) -> Color:
	return CONSTRAINED_LIGHT if light_canvas else CONSTRAINED_DARK


static func is_light_canvas(bg: Color) -> bool:
	return bg.r + bg.g + bg.b > 1.8


static func plain_words(entry: Dictionary, sm = null, radius: float = -1.0) -> String:
	var command := str(entry.get("command", ""))
	var state := str(entry.get("state", ""))
	var message := _scrub(str(entry.get("message", "")))
	var ids: Array = _ids_of(entry.get("ids", []))
	if command == "fillet" or message.to_lower().contains("fillet"):
		return _fillet_words(ids, message, radius)
	if command == "shell" or message.to_lower().contains("shell"):
		return _op_words("Shell", state, ids, message)
	if command == "boolean" or message.to_lower().contains("boolean"):
		return _op_words("Boolean", state, ids, message)
	if command == "sketch.solve" or _is_sketch_state(state):
		return _sketch_words(sm, state, ids, message)
	if message != "":
		return _with_ids(_human_state(state), ids, message)
	return _human_state(state)


func focus_id(id: String) -> void:
	if id == "" or main == null:
		return
	var sm = main.get("sketch_mode")
	if sm != null and sm.active and sm.sketch != null:
		var cids: PackedStringArray = sm.sketch.constraint_ids()
		if cids.has(id):
			sm.select_constraint(id)
			return
		var eids: PackedStringArray = sm.sketch.entity_ids()
		if eids.has(id):
			sm._ensure_click_targets()._set_selected([id] as Array[String])
			return
	var view = main.get("view")
	if view == null or view.doc == null:
		return
	for body in view.doc.body_ids():
		var faces: PackedStringArray = view.doc.get_face_ids(body)
		if faces.has(id):
			view.select_entity(str(body), id)
			_frame()
			return
		var edges: PackedStringArray = view.doc.get_edge_ids(body)
		if edges.has(id):
			view.select_edge(str(body), id)
			_frame()
			return
		if str(body) == id:
			view.select_entity(id, "")
			_frame()
			return


func remove_constraint(id: String) -> bool:
	if main == null or id == "":
		return false
	var bus = main.get("command_bus")
	if bus == null:
		return false
	var r: Dictionary = bus.run("sketch.remove_constraint", {"id": id})
	return bool(r.get("ok", false))


func _frame() -> void:
	var cam = main.get("camera")
	if cam != null and cam.has_method("frame_selection"):
		cam.frame_selection()


func _paint(ids: Array) -> void:
	if main == null:
		return
	# Overlay through DocumentView / the model ClickTargets only. Creating
	# SketchMode's ClickTargets from here stole wall-press hits (topic_labels).
	var vi = main.get("interaction")
	if vi != null and vi.has_method("_ensure_click_targets"):
		vi._ensure_click_targets().set_failing_ids(ids)
	var view = main.get("view")
	if view != null and view.has_method("set_failing_ids"):
		view.set_failing_ids(ids)


func _refresh_sketch_conflicts(sm) -> void:
	if sm == null:
		return
	sm._conflict_entities.clear()
	for cid in sm.last_conflicting:
		_mark_constraint_entities(sm, str(cid))
	for id in overlay_ids:
		if sm.sketch != null:
			var info: Dictionary = sm.sketch.entity_info(str(id))
			if not info.is_empty():
				sm._conflict_entities[str(id)] = true
			else:
				_mark_constraint_entities(sm, str(id))
	# Caller redraws after solve. An extra redraw here stole wall-press
	# hits (topic_labels) and renamed Undo: Dimension to Undo: Edit.


func _mark_constraint_entities(sm, cid: String) -> void:
	if sm.sketch == null or cid == "":
		return
	var cinfo: Dictionary = sm.sketch.constraint_info(cid)
	for ref in cinfo.get("refs", []):
		sm._conflict_entities[str(ref.get("entity", ""))] = true


func _panel_sync() -> void:
	if main == null:
		return
	var panel: Node = main.find_child("Diagnostics", true, false)
	if panel != null and panel.has_method("sync_from"):
		panel.sync_from(self)
	if panel is Control and (panel as Control).visible:
		_dock_panel(panel as Control)


func _dock_panel(panel: Control) -> void:
	# Place TR without PanelLayout.reflow — reflowing Variables/Timeline
	# onto the sketch stole topic_labels wall-press hits.
	var vp := Vector2(1280, 800)
	if main.get_viewport() != null:
		vp = main.get_viewport().get_visible_rect().size
	var sz: Vector2 = panel.get_combined_minimum_size()
	sz.x = maxf(sz.x, 280.0)
	sz.y = maxf(sz.y, 72.0)
	var r := Rect2(Vector2(vp.x - sz.x - 8.0, 40.0), sz)
	if main.get("panel_layout") != null:
		PanelLayout.apply_rect(panel, r)
	else:
		panel.position = r.position
		panel.size = r.size


func _item(entry: Dictionary, ids: Array) -> Dictionary:
	var sm = main.get("sketch_mode") if main != null else null
	return {
		"text": plain_words(entry, sm, float(entry.get("radius", -1.0))),
		"ids": ids,
		"state": str(entry.get("state", "")),
		"command": str(entry.get("command", "")),
		"can_remove": _can_remove(sm, ids),
	}


func _solve_item(sm, state: String, ids: Array) -> Dictionary:
	return {
		"text": _sketch_words(sm, state, ids, ""),
		"ids": ids,
		"state": state,
		"command": "sketch.solve",
		"can_remove": _can_remove(sm, ids),
	}


func _can_remove(sm, ids: Array) -> bool:
	if sm == null or sm.sketch == null:
		return false
	var cids: PackedStringArray = sm.sketch.constraint_ids()
	for id in ids:
		if cids.has(str(id)):
			return true
	return false


static func _sketch_words(sm, state: String, ids: Array, message: String) -> String:
	var names := _constraint_names(sm, ids)
	var entity_labels := _entity_labels(sm, ids)
	if state == "Redundant":
		if names.size() >= 1:
			return "Relation is extra: %s is already implied; remove one" % _join(names)
		return "Relation is extra: remove the unused constraint"
	if state == "Inconsistent" or state == "Didn't converge":
		if names.size() >= 2:
			return "Relation did not stick: %s conflicts with %s; remove one" % [names[0], names[1]]
		if names.size() == 1 and entity_labels.size() >= 1:
			return "Relation did not stick: %s on %s conflicts; remove one" % [names[0], entity_labels[0]]
		if names.size() == 1:
			return "Relation did not stick: %s conflicts with another relation; remove one" % names[0]
		if message != "":
			return "Sketch did not solve: %s" % message
		return "Sketch relations conflict; remove one"
	if state == "Too many unknowns":
		return "Sketch has too many unknowns: add dimensions or relations"
	if state == "Under-defined":
		return "Sketch is under-defined: add dimensions or relations"
	if state == "Fully defined" or state == "Okay":
		return "Sketch is fully defined"
	if message != "":
		return message
	return _human_state(state)


static func _fillet_words(ids: Array, message: String, radius: float) -> String:
	var edge := _short_id(ids, "E")
	var rtxt := ""
	if radius > 0.0:
		rtxt = "radius %.1f mm" % radius
	var limit := _number_after(message, "limit ")
	if edge != "" and limit != "" and rtxt != "":
		return "Fillet failed on edge %s: %s exceeds adjacent face width (%s mm)" % [edge, rtxt, limit]
	if edge != "" and rtxt != "":
		return "Fillet failed on edge %s: %s exceeds adjacent face width" % [edge, rtxt]
	if edge != "":
		return "Fillet failed on edge %s: %s" % [edge, _scrub(message) if message != "" else "radius too large"]
	if message != "":
		return "Fillet failed: %s" % _scrub(message)
	return "Fillet failed: radius too large for the selected edge"


static func _op_words(op: String, state: String, ids: Array, message: String) -> String:
	var who := _short_id(ids, "")
	var why := _scrub(message)
	if why == "":
		why = _human_state(state)
	if who != "":
		return "%s failed on %s: %s" % [op, who, why]
	return "%s failed: %s" % [op, why]


static func _with_ids(state: String, ids: Array, message: String) -> String:
	var why := _scrub(message)
	if why == "":
		why = state
	var who := _short_id(ids, "")
	if who != "":
		return "%s (%s)" % [why, who]
	return why


static func _human_state(state: String) -> String:
	match state:
		"Okay":
			return "Okay"
		"Inconsistent":
			return "Relations conflict"
		"Didn't converge":
			return "Did not settle"
		"Redundant":
			return "Relation is extra"
		"Too many unknowns":
			return "Too many unknowns"
		_:
			return state if state != "" else "Did not complete"


static func _is_sketch_state(state: String) -> bool:
	return state in [
		"Okay", "Inconsistent", "Didn't converge", "Redundant",
		"Too many unknowns", "Under-defined", "Fully defined",
	]


static func _scrub(message: String) -> String:
	var t := message.strip_edges()
	t = t.replace("StdFail_NotDone", "the solid kernel could not finish")
	t = t.replace("BRep_API", "")
	t = t.replace("OCCT", "")
	while t.contains("  "):
		t = t.replace("  ", " ")
	return t.strip_edges()


static func _constraint_names(sm, ids: Array) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	if sm == null or sm.sketch == null:
		return names
	var seen := {}
	for id in ids:
		var info: Dictionary = sm.sketch.constraint_info(str(id))
		var t := str(info.get("type", ""))
		if t == "":
			continue
		var n := t.replace("_", " ").capitalize()
		if t == "angle":
			var v := float(info.get("value", 0.0))
			if v != 0.0:
				n = "Angle %.0f°" % rad_to_deg(v)
		if not seen.has(n):
			seen[n] = true
			names.append(n)
	return names


static func _entity_labels(sm, ids: Array) -> PackedStringArray:
	var labels: PackedStringArray = PackedStringArray()
	if sm == null or sm.sketch == null:
		return labels
	var n := 1
	for eid in sm.sketch.entity_ids():
		if ids.has(str(eid)):
			var t := str(sm.sketch.entity_info(str(eid)).get("type", "entity"))
			var prefix := "L" if t == "line" else "C" if t == "circle" else "A" if t == "arc" else "P"
			labels.append("%s%d" % [prefix, n])
		if str(sm.sketch.entity_info(str(eid)).get("type", "")) == "line":
			n += 1
	return labels


static func _short_id(ids: Array, prefix: String) -> String:
	if ids.is_empty():
		return ""
	var raw := str(ids[0])
	if raw == "":
		return ""
	if prefix == "":
		return raw.substr(0, mini(8, raw.length()))
	return "%s%s" % [prefix, raw.substr(0, mini(4, raw.length()))]


static func _number_after(text: String, key: String) -> String:
	var i := text.find(key)
	if i < 0:
		return ""
	var rest := text.substr(i + key.length())
	var out := ""
	for ch in rest:
		if ch.is_valid_int() or ch == "." or ch == "-":
			out += ch
		elif out != "":
			break
	return out


static func _join(names: PackedStringArray) -> String:
	if names.is_empty():
		return ""
	if names.size() == 1:
		return names[0]
	if names.size() == 2:
		return "%s and %s" % [names[0], names[1]]
	return "%s, and %s" % [", ".join(names.slice(0, names.size() - 1)), names[names.size() - 1]]


static func _ids_of(raw: Variant) -> Array:
	var ids: Array = []
	if raw is PackedStringArray:
		for x in raw:
			ids.append(str(x))
	elif raw is Array:
		for x in raw:
			ids.append(str(x))
	elif str(raw) != "":
		ids.append(str(raw))
	return ids
