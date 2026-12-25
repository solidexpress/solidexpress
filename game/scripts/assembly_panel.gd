class_name AssemblyPanel
extends PanelContainer
## Assembly browser: component instances and mates with place / remove / solve.
## Hidden when the document has nothing assembly-related and no mate pick is armed.

signal status(text: String)
signal instance_selected(id: String)

## Joint types share the mate type list: one question ("how do these two faces
## relate?"), one two-click flow. Joints leave one degree of freedom to drag.
const JOINT_TYPES := ["revolute", "slider", "cylindrical", "planar", "ball", "pin_slot"]

var view: DocumentView

var _instances_list: VBoxContainer
var _mates_list: VBoxContainer
var _type_option: OptionButton
var _offset_spin: SpinBox
var _refreshing := false

## Armed two-click mate flow: each pick is (instance_id, face_id). Ground
## uses a blank instance id. Two instances of one source are named by the
## viewport instance pick, not by unique-source lookup.
var _mate_armed := false
var _mate_face_a := ""
var _mate_instance_a := ""
## Sticky error from the last mate add / solve ("" when healthy). Shown as a
## red badge above the mates list instead of only a transient status line.
var _mate_error := ""


func _ready() -> void:
	custom_minimum_size = Vector2(230, 0)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(230, 120)
	add_child(_scroll)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(vbox)
	_content = vbox

	var title := Label.new()
	title.text = "Assembly"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var inst_hdr := Label.new()
	inst_hdr.text = "Instances"
	inst_hdr.add_theme_font_size_override("font_size", UiScale.body())
	vbox.add_child(inst_hdr)
	_instances_list = VBoxContainer.new()
	vbox.add_child(_instances_list)
	_op_button(vbox, "Place instance of selection", _place_instance, "instance",
		"Place a linked copy of the selected body offset to the side")
	_op_button(vbox, "Insert Components…", _insert_components, "instance",
		"Insert bodies from another .sxp as component instances (multi-doc)")
	_pattern_count = SxUi.labeled_spin(vbox, "Copies", 2, 64, 1, 8, true)
	_pattern_count.tooltip_text = "How many instances around the joint axis (including the seed)"
	_op_button(vbox, "Pattern around joint", _pattern_instance, "circular_pattern",
		"Copy the selected component around its joint axis; every copy inherits the joint")

	vbox.add_child(HSeparator.new())

	var mate_hdr := Label.new()
	mate_hdr.text = "Mates"
	mate_hdr.add_theme_font_size_override("font_size", UiScale.body())
	vbox.add_child(mate_hdr)
	_mates_list = VBoxContainer.new()
	vbox.add_child(_mates_list)

	_type_option = OptionButton.new()
	_type_option.name = "MateType"
	_type_option.tooltip_text = "How the two faces relate: a mate locks degrees of freedom, a joint leaves one free to drag"
	_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in ["fastened", "plane_coincident", "plane_parallel", "concentric", "tangent",
			"edge_coincident", "distance", "angle", "fixed"]:
		_type_option.add_item(t)
	for t in JOINT_TYPES:
		_type_option.add_item(t)
	vbox.add_child(_type_option)

	_offset_spin = _labeled_spin(vbox, "Offset", -1000.0, 1000.0, 0.5, 0.0)
	_op_button(vbox, "Add mate", _arm_mate, "mate",
		"Add a mate or joint: click two faces (instance or ground)")
	var solve_btn := _op_button(vbox, "Solve mates", _solve_mates, "solve",
		"Re-apply every mate and pose every joint, moving instances into position")
	solve_btn.set_meta("sx_auto", "mate:Solve")

	view.selection_changed.connect(_on_selection_changed)
	view.document_changed.connect(refresh_lists)
	if get_viewport() != null:
		get_viewport().size_changed.connect(_clamp_height)
	refresh_lists()
	_clamp_height()


var _scroll: ScrollContainer
var _content: VBoxContainer
var _pattern_count: SpinBox


func _clamp_height() -> void:
	await get_tree().process_frame
	if not is_instance_valid(self) or _scroll == null or _content == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var budget := vp.get_visible_rect().size.y - 42.0 - 12.0
	var want := _content.get_combined_minimum_size().y
	_scroll.custom_minimum_size = Vector2(240, minf(want, maxf(140.0, budget * 0.5)))
	var main := get_tree().get_first_node_in_group("sx_main") if get_tree() != null else null
	if main != null and main.get("panel_layout") != null:
		main.panel_layout.reflow(main)
		return
	# Bottom-right dock: grow upward, stay above the status bar.
	offset_bottom = -42.0
	offset_top = -(_scroll.custom_minimum_size.y + 24.0)
	reset_size()


func set_layout_collapsed(on: bool) -> void:
	clip_contents = true
	if on:
		custom_minimum_size.y = 28.0
	elif custom_minimum_size.y < 80.0:
		custom_minimum_size.y = 120.0


func _labeled_spin(parent: Container, text: String, min_v: float, max_v: float,
		step: float, value: float) -> SpinBox:
	return SxUi.labeled_spin(parent, text, min_v, max_v, step, value, step >= 1.0 and is_equal_approx(step, roundf(step)))


func _op_button(parent: Container, text: String, handler: Callable,
		icon_name := "", tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	if icon_name != "":
		b.icon = UIIcons.get_icon(icon_name)
	b.tooltip_text = tooltip if tooltip != "" else text
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _truncate(s: String, n: int = 18) -> String:
	if s.length() <= n:
		return s
	return s.substr(0, n)


func refresh_lists() -> void:
	if _refreshing:
		return
	_refreshing = true
	for child in _instances_list.get_children():
		child.queue_free()
	for child in _mates_list.get_children():
		child.queue_free()

	var instances: Array = view.doc.instance_list()
	for inst in instances:
		_instances_list.add_child(_make_instance_row(inst))

	if _mate_error != "":
		var badge := Label.new()
		badge.name = "MateError"
		badge.text = "! " + _mate_error
		badge.tooltip_text = _mate_error
		badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		badge.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
		badge.add_theme_font_size_override("font_size", UiScale.body())
		_mates_list.add_child(badge)

	var mates: Array = view.doc.mate_list()
	for mate in mates:
		_mates_list.add_child(_make_mate_row(mate))

	var joints: Array = view.doc.joint_list()
	for joint in joints:
		_mates_list.add_child(_make_joint_row(joint))

	var connectors: Array = view.doc.connector_list() if view.doc.has_method("connector_list") else []
	if not connectors.is_empty():
		var ch := Label.new()
		ch.text = "Connectors"
		ch.add_theme_font_size_override("font_size", UiScale.body())
		_mates_list.add_child(ch)
		for c in connectors:
			var cl := Label.new()
			cl.text = str(c.get("name", "connector"))
			cl.tooltip_text = "Implicit/explicit mate connector"
			cl.add_theme_font_size_override("font_size", UiScale.body())
			_mates_list.add_child(cl)

	# Instances / mates / joints only — NOT connectors (those exist on every
	# body and used to force this panel open atop the plate).
	visible = not instances.is_empty() or not mates.is_empty() or _mate_armed \
			or not joints.is_empty()
	_refreshing = false
	# Ask main to pin us to the right edge whenever we become visible.
	var main := get_tree().get_first_node_in_group("sx_main") if get_tree() != null else null
	if main == null:
		main = get_parent()
		while main != null and not main.has_method("_dock_assembly_right"):
			main = main.get_parent()
	if visible and main != null and main.has_method("_dock_assembly_right"):
		main._dock_assembly_right()


func _make_instance_row(inst: Dictionary) -> Control:
	var id: String = inst["id"]
	var is_fixed: bool = bool(inst.get("fixed", false))
	var row := HBoxContainer.new()
	row.set_meta("instance_id", id)
	var name_lbl := Label.new()
	var prefix := "(f) " if is_fixed else ""
	name_lbl.text = prefix + _truncate(str(inst.get("name", id)))
	name_lbl.tooltip_text = str(inst.get("source_path", ""))
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", UiScale.body())
	row.add_child(name_lbl)
	var sel := UIIcons.button("select", "", "Highlight this instance in the viewport")
	sel.pressed.connect(func() -> void: instance_selected.emit(id))
	row.add_child(sel)
	var fix_icon := "unlock" if is_fixed else "lock"
	var fix_tip := "Float this component (allow drag)" if is_fixed else "Fix this component (lock in place)"
	var fix_btn := UIIcons.button(fix_icon, "", fix_tip)
	fix_btn.name = "FixFloat"
	fix_btn.set_meta("sx_auto", ("instance:float:" if is_fixed else "instance:fix:") + id)
	fix_btn.pressed.connect(_toggle_fixed.bind(id, not is_fixed))
	row.add_child(fix_btn)
	var rm := UIIcons.button("delete", "", "Remove this instance (and its mates)")
	rm.pressed.connect(_remove_instance.bind(id))
	row.add_child(rm)
	return row


func _make_mate_row(mate: Dictionary) -> Control:
	var id: String = mate["id"]
	var row := HBoxContainer.new()
	var name_lbl := Label.new()
	var mname: String = str(mate.get("name", ""))
	name_lbl.text = ("%s %s" % [mate["type"], mname]).strip_edges()
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", UiScale.body())
	row.add_child(name_lbl)
	var rm := UIIcons.button("delete", "", "Delete this mate")
	rm.set_meta("sx_auto", "mate:Remove:" + id)
	rm.pressed.connect(_remove_mate.bind(id))
	row.add_child(rm)
	return row


## Joints read out their one free value; the value itself is driven by dragging
## the part in the viewport, not by a spinbox in here.
func _make_joint_row(joint: Dictionary) -> Control:
	var id: String = str(joint.get("id", ""))
	var row := HBoxContainer.new()
	row.name = "JointRow"
	row.set_meta("joint_id", id)
	var lbl := Label.new()
	var unit: String = str(joint.get("unit", "mm"))
	var value: float = float(joint.get("value", 0.0))
	var shown: float = rad_to_deg(value) if unit == "deg" else value
	lbl.text = "%s  %.1f %s" % [str(joint.get("type", "joint")), shown, unit]
	lbl.tooltip_text = "Drag the part in the viewport to drive this joint"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", UiScale.body())
	row.add_child(lbl)
	var rm := UIIcons.button("delete", "", "Delete this joint")
	rm.pressed.connect(_remove_joint.bind(id))
	row.add_child(rm)
	return row


func _place_instance() -> void:
	var body := view.selected_body
	if body == "":
		status.emit("Select a body to instance")
		return
	var offset := Vector3(30, 0, 0)
	var iname: String = view.doc.body_name(body) + " (inst)"
	var iid: String = view.doc.add_instance(body, offset, Vector3(0, 0, 1), 0.0, iname)
	if iid != "":
		view.refresh()
		refresh_lists()
		status.emit("Placed instance at (%.0f, %.0f, %.0f)" % [offset.x, offset.y, offset.z])
	else:
		status.emit("Instance failed")


## One joint definition, many bolts: the copies ride the seed's axis.
func _pattern_instance() -> void:
	var seed := view.selected_instance
	if seed == "":
		var insts: Array = view.doc.instance_list()
		if insts.size() == 1:
			seed = str(insts[0].get("id", ""))
	if seed == "":
		status.emit("Select a component instance to pattern")
		return
	var count := int(_pattern_count.value) if _pattern_count != null else 8
	if count < 2:
		count = 8
	var made: PackedStringArray = view.doc.pattern_instance(seed, count, TAU)
	if made.is_empty():
		status.emit("Pattern failed — needs an instance and count of two or more")
		return
	view.refresh()
	refresh_lists()
	status.emit("Patterned %d more around the joint axis" % made.size())


func _insert_components() -> void:
	# Prefer the main composition root's file dialog (Insert > Components…).
	var main := _find_main()
	if main != null and main.has_method("_on_insert_menu"):
		main._on_insert_menu(10)
		return
	status.emit("Insert Components unavailable")


func _find_main() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method("insert_components_from"):
			return n
		n = n.get_parent()
	return null


func _toggle_fixed(id: String, make_fixed: bool) -> void:
	if view.doc.set_instance_fixed(id, make_fixed):
		view.refresh()
		refresh_lists()
		status.emit(("Fixed " if make_fixed else "Floated ") + id.substr(0, 8))
	else:
		status.emit("Fix/Float failed")


func _remove_instance(id: String) -> void:
	if view.doc.remove_instance(id):
		view.refresh()
		refresh_lists()
		status.emit("Instance removed")
	else:
		status.emit("Remove instance failed")


func mate_armed() -> bool:
	return _mate_armed


func _arm_mate() -> void:
	_mate_armed = true
	_mate_face_a = ""
	_mate_instance_a = ""
	view.mate_anchor_face = ""
	refresh_lists()
	status.emit("Mate: click two edges" if _is_edge_mate() else "Mate: click two faces")


func _on_selection_changed(_body: String, face: String) -> void:
	if not _mate_armed:
		refresh_lists()  # selection decides whether "Place instance" is reachable
		return
	if face == "":
		return
	var inst := _instance_for_source(view.selected_body)
	if inst == "" and _source_instance_count(view.selected_body) > 1:
		status.emit("Mate: click the instance face")
		return
	offer_instance_face(inst, face)


## Viewport (and tests) deliver an instance face. `instance_id` is "" for ground.
func _is_edge_mate() -> bool:
	if _type_option == null:
		return false
	return _type_option.get_item_text(_type_option.selected) == "edge_coincident"


func _geom_id_for_pick(instance_id: String, face_id: String, point: Vector3) -> String:
	if not _is_edge_mate():
		return face_id
	var body := ""
	if instance_id == "":
		body = view.selected_body
	else:
		for inst in view.doc.instance_list():
			if str(inst.get("id", "")) == instance_id:
				body = str(inst.get("source_body", ""))
				break
	if body == "":
		return ""
	var local := point
	if instance_id != "":
		var node: MeshInstance3D = view.instance_node(instance_id)
		if node != null:
			local = node.transform.affine_inverse() * point
	return _nearest_linear_edge(body, local)


func _nearest_linear_edge(body_id: String, point: Vector3) -> String:
	if body_id == "" or view == null or view.doc == null:
		return ""
	var lines: Dictionary = view.doc.get_edge_lines(body_id)
	var best_d := 1e30
	var best_e := ""
	for eid in lines:
		var pts: PackedVector3Array = lines[eid]
		if pts.size() < 2:
			continue
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[pts.size() - 1]
		if a.distance_to(b) < 1e-6:
			continue
		var mid: Vector3 = view.edge_midpoint(body_id, str(eid))
		var d: float = mid.distance_squared_to(point)
		d = minf(d, a.distance_squared_to(point))
		d = minf(d, b.distance_squared_to(point))
		if d < best_d:
			best_d = d
			best_e = str(eid)
	return best_e


func offer_instance_face(instance_id: String, face_id: String) -> void:
	offer_instance_pick(instance_id, face_id, view.last_pick_point)


func offer_instance_pick(instance_id: String, face_id: String, point: Vector3) -> void:
	if not _mate_armed:
		return
	var geom := _geom_id_for_pick(instance_id, face_id, point)
	if geom == "":
		status.emit("Mate: click two edges" if _is_edge_mate() else "Mate: click two faces")
		return
	if _mate_face_a == "":
		_mate_instance_a = instance_id
		_mate_face_a = geom
		view.mate_anchor_face = geom
		status.emit("Mate: click second edge" if _is_edge_mate() else "Mate: click second face")
		return
	if instance_id == _mate_instance_a and geom == _mate_face_a:
		return
	_finish_mate(_mate_instance_a, _mate_face_a, instance_id, geom)


func _resolve_mate_b(body: String, face_b: String) -> void:
	var inst_b := _instance_for_source(body)
	if inst_b == "":
		status.emit("Pick a face on an instanced body")
		return
	_finish_mate(_mate_instance_a, _mate_face_a, inst_b, face_b)


func _finish_mate(instance_a: String, face_a: String, instance_b: String, face_b: String) -> void:
	if face_a == "" or face_b == "":
		var msg := "Mate: click two edges" if _is_edge_mate() else "Mate: click two faces"
		status.emit(msg)
		var main := get_tree().root.find_child("Main", true, false) if get_tree() != null else null
		if main != null and main.has_method("_ensure_command_bus"):
			main._ensure_command_bus().refuse("assembly.mate", msg, {"code": "mate.incomplete"})
		return
	# Kernel moves instance_b. A ground second pick with an instance first pick
	# swaps so the instance is the moving side.
	if instance_b == "" and instance_a != "":
		instance_b = instance_a
		var swapped := face_a
		face_a = face_b
		face_b = swapped
		instance_a = ""
	if instance_b == "":
		status.emit("Pick a face on an instanced body")
		return
	var mtype: String = _type_option.get_item_text(_type_option.selected)
	var is_joint: bool = mtype in JOINT_TYPES
	var mid: String
	if is_joint:
		mid = view.doc.add_joint(mtype, instance_a, face_a, instance_b, face_b, "")
	else:
		mid = view.doc.add_mate(
			mtype, instance_a, face_a, instance_b, face_b, _offset_spin.value, false, "")
	_mate_armed = false
	_mate_face_a = ""
	_mate_instance_a = ""
	view.mate_anchor_face = ""
	if mid == "":
		_mate_error = "%s rejected — %s needs matching %s" % [
			"Joint" if is_joint else "Mate", mtype,
			"edges" if mtype == "edge_coincident" else "face types"]
		refresh_lists()
		status.emit("Mate failed")
		return
	var solved: bool = view.doc.solve_mates()
	_mate_error = "" if solved else "Solve failed — check mate faces/offsets"
	view.refresh()
	refresh_lists()
	if is_joint:
		status.emit("%s joint added — drag the part to drive it" % mtype)
	else:
		status.emit("Mate added" if solved else "Mate added — solve FAILED")


func _source_instance_count(body: String) -> int:
	if body == "":
		return 0
	var n := 0
	for inst in view.doc.instance_list():
		if inst["source_body"] == body:
			n += 1
	return n


func _instance_for_source(body: String) -> String:
	if body == "":
		return ""
	var matches: Array[String] = []
	for inst in view.doc.instance_list():
		if inst["source_body"] == body:
			matches.append(inst["id"])
	if matches.size() == 1:
		return matches[0]
	return ""


func _remove_mate(id: String) -> void:
	if view.doc.remove_mate(id):
		view.refresh()
		refresh_lists()
		status.emit("Mate removed")
	else:
		status.emit("Remove mate failed")


func _solve_mates() -> void:
	var ok: bool = view.doc.solve_mates()
	var posed: int = view.doc.solve_joints()
	_mate_error = "" if ok else "Solve failed — check mate faces/offsets"
	view.refresh()
	refresh_lists()
	if not ok:
		status.emit("Solve mates failed")
	elif posed > 0:
		status.emit("Mates solved, %d joint(s) posed" % posed)
	else:
		status.emit("Mates solved")


func _remove_joint(id: String) -> void:
	if view.doc.remove_joint(id):
		view.refresh()
		refresh_lists()
		status.emit("Joint removed")
	else:
		status.emit("Remove joint failed")
