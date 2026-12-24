class_name OpsPanel
extends PanelContainer
## Context operations for the current selection. Body selected: fillet/chamfer
## (all edges), mirror, linear/circular pattern, offset, boolean (arm, then
## click the tool body), measure (arm, then click the other entity). Face
## selected: shell (removes that face) plus face measurements. Armed
## precision picks (hole place, pattern direction, mirror plane) listen to
## DocumentView.picked so a re-click on the same face still lands a point.

signal status(text: String)
## Fired when fillet/chamfer edge-pick arms or clears (strip Radius chip).
signal dressup_armed_changed(armed: bool, is_fillet: bool)
## Panel Radius is the model; the selection-strip R field mirrors this.
signal dressup_radius_changed(value: float)
signal sketch_requested

const _MirrorFeatures := preload("res://scripts/mirror_features.gd")
const _Diagnostics := preload("res://scripts/diagnostics.gd")

enum Pending { NONE, BOOLEAN, MEASURE, HOLE, HOLE_WIZARD, HEX_PLACE, HOLE_MOVE,
		LINEAR, CIRCULAR, MIRROR, FILLET_EDGES, CHAMFER_EDGES }

var view: DocumentView
var timeline_panel: TimelinePanel
## Optional: ViewportInteraction for hole markers / fillet arm feedback.
var interaction: ViewportInteraction
## Feature Mirror collector (plane + timeline list). Empty keeps body-mode.
var _mirror_features

var _body_ops: VBoxContainer
var _face_ops: VBoxContainer
var _name_edit: LineEdit
var _color_picker: ColorPickerButton
var _radius_spin: SpinBox
## HBox that holds the Radius / Distance label and spin. Hidden unless
## fillet or chamfer edge-pick is armed, so a disarmed Modify panel has no
## orphan size field.
var _radius_row: Control
## Locked Modify width (armed and idle). 0 until the first layout measures it.
var _modify_width := 0.0
## True while Tab/Enter is applying the Radius LineEdit so a partial digit
## cannot emit `dressup_radius_changed` (typing 10 must not latch 0).
var _radius_committing := false
var _pattern_count: SpinBox
var _pattern_spacing: SpinBox
var _inst_ox: SpinBox
var _inst_oy: SpinBox
var _inst_oz: SpinBox
var _offset_spin: SpinBox
var _thickness_spin: SpinBox
var _draft_angle_spin: SpinBox
var _hole_type: OptionButton
var _material_option: OptionButton
var _hole_size: OptionButton
var _hole_diameter: SpinBox
var _hole_depth: SpinBox
var _hole_inset: SpinBox
var _size_w: SpinBox
var _size_h: SpinBox
var _size_d: SpinBox
var _size_row: VBoxContainer
var _size_syncing := false
var _apply_holes_btn: Button
## True after the user edits Inset; auto-inferred defaults stop overwriting.
var _hole_inset_manual := false
var _hole_inset_syncing := false
var _boolean_op := "fuse"
var _pending: Pending = Pending.NONE
var _pending_first := ""  # armed source entity (body for boolean, any for measure)
## Body/face captured when arming hole / pattern / mirror (selection may change).
var _pending_body := ""
var _pending_face := ""
var _pending_fid := ""
var _dressup_from_face := false
## Accumulated drill points for Hole Wizard (one Hole feature on Apply).
var _hole_wizard_positions: PackedVector3Array = PackedVector3Array()
var _hole_wizard_direction := Vector3.ZERO
## Feature id being dragged for HOLE_MOVE (empty when not moving).
var _hole_move_fid := ""
var _hole_move_start := Vector3.ZERO
## Hole/hex feature currently shown in the face tools (select, not auto-move).
var _selected_hole_fid := ""
## Entry face id stamped at place time (move projects onto this plane).
var _hole_place_face := ""
## Optional expression editor for hex Diameter (=jaw_af+clearance).
var _hole_diam_expr: LineEdit
## Typed X/Y on the hole's entry face. Z stays on that face.
var _hole_pos_x: SpinBox
var _hole_pos_y: SpinBox
var _syncing_hole_fields := false
## World-space magnet hold for Place hole… (mm). Farther clicks stay free.
const HOLE_SNAP_MM := 8.0
const HOLE_CORNER_TOL_MM := 0.45


var _scroll: ScrollContainer
var _content: VBoxContainer
## Cap so left-docked Modify + selection card stay above the timeline.
const MAX_HEIGHT := 200.0


func _ready() -> void:
	custom_minimum_size = Vector2(230, 0)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(vbox)
	_content = vbox
	var title := Label.new()
	title.text = "Modify"
	title.visible = false
	vbox.add_child(title)

	_body_ops = VBoxContainer.new()
	vbox.add_child(_body_ops)
	_build_body_ops()
	SxUi.release_focus_on_commit(_radius_spin)

	_face_ops = VBoxContainer.new()
	vbox.add_child(_face_ops)
	_build_face_ops()

	view.selection_changed.connect(_on_selection_changed)
	view.picked.connect(_on_picked)
	if view.has_signal("hole_feature_picked"):
		view.hole_feature_picked.connect(_on_hole_feature_picked)
	clip_contents = true
	_lock_modify_width()
	call_deferred("_remeasure_modify_width")
	call_deferred("_ensure_mirror_ui")
	_on_selection_changed(view.selected_body, view.selected_face)


func _labeled_spin(parent: Container, text: String, min_v: float, max_v: float,
		step: float, value: float) -> SpinBox:
	return SxUi.labeled_spin(parent, text, min_v, max_v, step, value, step >= 1.0 and is_equal_approx(step, roundf(step)))


func _op_button(parent: Container, text: String, handler: Callable,
		icon_name := "", tooltip := "") -> Button:
	var tip := tooltip if tooltip != "" else text
	var b: Button
	if icon_name != "":
		b = UIIcons.button(icon_name, "", tip)
	else:
		b = Button.new()
		b.text = text
		b.tooltip_text = tip
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _build_body_ops() -> void:
	var name_row := HBoxContainer.new()
	_body_ops.add_child(name_row)
	var name_lbl := Label.new()
	name_lbl.name = "NameLabel"
	name_lbl.text = "Name"
	name_lbl.clip_text = true
	name_lbl.custom_minimum_size = Vector2(76, 0)
	name_lbl.add_theme_font_size_override("font_size", UiScale.body())
	name_row.add_child(name_lbl)
	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_submitted.connect(_on_name_submitted)
	name_row.add_child(_name_edit)

	var color_row := HBoxContainer.new()
	_body_ops.add_child(color_row)
	var color_lbl := Label.new()
	color_lbl.text = "Color"
	color_lbl.clip_text = true
	color_lbl.custom_minimum_size = Vector2(76, 0)
	color_lbl.add_theme_font_size_override("font_size", UiScale.body())
	color_row.add_child(color_lbl)
	_color_picker = ColorPickerButton.new()
	_color_picker.tooltip_text = "Change this body's display color"
	_color_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_color_picker.edit_alpha = false
	_color_picker.color_changed.connect(_on_color_changed)
	color_row.add_child(_color_picker)

	var mat_row := HBoxContainer.new()
	_body_ops.add_child(mat_row)
	var mat_lbl := Label.new()
	mat_lbl.text = "Material"
	mat_lbl.clip_text = true
	mat_lbl.custom_minimum_size = Vector2(76, 0)
	mat_lbl.add_theme_font_size_override("font_size", UiScale.body())
	mat_row.add_child(mat_lbl)
	_material_option = OptionButton.new()
	_material_option.tooltip_text = "Material (density in g/cm³) — drives mass"
	_material_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_material_option.fit_to_longest_item = false
	for m in view.doc.material_list():
		_material_option.add_item("%s (%.2f)" % [m["name"], m["density_g_cm3"]])
		_material_option.set_item_metadata(_material_option.item_count - 1, m["name"])
	_material_option.item_selected.connect(_on_material_selected)
	mat_row.add_child(_material_option)

	_size_row = VBoxContainer.new()
	_size_row.name = "PrimitiveSizeRow"
	_body_ops.add_child(_size_row)
	_size_w = _labeled_spin(_size_row, "W", 0.1, 10000.0, 0.1, 5.0)
	_size_h = _labeled_spin(_size_row, "H", 0.1, 10000.0, 0.1, 5.0)
	_size_d = _labeled_spin(_size_row, "D", 0.1, 10000.0, 0.1, 5.0)
	_size_w.value_changed.connect(_on_primitive_size_changed)
	_size_h.value_changed.connect(_on_primitive_size_changed)
	_size_d.value_changed.connect(_on_primitive_size_changed)

	_body_ops.add_child(HSeparator.new())
	var sketch_row := HBoxContainer.new()
	_body_ops.add_child(sketch_row)
	_op_button(sketch_row, "Sketch", func() -> void:
			sketch_requested.emit(),
		"sketch", "Sketch on a face or the ground plane")
	_body_ops.add_child(HSeparator.new())
	var hole_body_row := HBoxContainer.new()
	_body_ops.add_child(hole_body_row)
	_op_button(hole_body_row, "Hole…", _prompt_hole, "hole",
		"Size / depth / through-all hole on this body")
	_op_button(hole_body_row, "Hole Wizard…", _arm_hole_wizard, "hole",
		"Multi-place holes: click points, then Apply holes / Enter")
	_op_button(hole_body_row, "Hex opening", _apply_hex_opening, "polygon",
		"Through hex cut sized to jaw_af + clearance")
	# Keep Apply holes reachable on the body card while the wizard is armed
	# (face tools are hidden until a face is selected).
	_apply_holes_btn = _op_button(_body_ops, "Apply holes", _apply_hole_wizard, "hole",
		"Commit accumulated Hole Wizard points as one feature (Enter)")
	_apply_holes_btn.name = "ApplyHoles"
	_apply_holes_btn.disabled = true

	_body_ops.add_child(HSeparator.new())
	_radius_spin = _labeled_spin(_body_ops, "Radius", 0.05, 100.0, 0.5, 2.0)
	_radius_row = _radius_spin.get_parent() as Control
	_radius_row.name = "DressupRadiusRow"
	_radius_row.visible = false
	var radius_lbl := _radius_row.get_child(0) as Label
	if radius_lbl != null:
		radius_lbl.name = "DressupRadiusLabel"
		radius_lbl.clip_text = true
		# "Distance" must fit; a short box draws over the Name row when the
		# panel scrolls the dress-up field up.
		radius_lbl.custom_minimum_size = Vector2(76, 0)
	_radius_spin.suffix = "mm"
	# true so a trailing "." survives. Keys go through compose_typed_char.
	# pin_fmt_mm still writes "N mm" once the line is not focused.
	_radius_spin.update_on_text_changed = true
	SxUi.pin_fmt_mm(_radius_spin)
	SxUi.reveal_committed_spin(_radius_spin, _radius_spin.value)
	var radius_le := _radius_spin.get_line_edit()
	if radius_le != null:
		# Fixed floor so "10 mm" / "1.5 mm" cannot change the Modify width.
		radius_le.custom_minimum_size.x = maxf(radius_le.custom_minimum_size.x, 96.0)
	SxUi.use_armed_replace_select(radius_le)
	_radius_spin.value_changed.connect(func(v: float) -> void:
		# A focused LineEdit can emit 0 while the user is typing 10 (soft-GL
		# drops a digit, or SpinBox parses a partial). Skip only incomplete
		# text — an assignment `.value = 10` must still push the strip.
		if not _radius_committing:
			if radius_le != null and radius_le.has_focus():
				var parsed := _parse_dressup_radius_text(radius_le.text)
				if is_nan(parsed) or parsed < 0.05 - 1e-9:
					return
			_notify_dressup_radius(v)
		# After Godot's deferred line reformat, show the same "N mm" as the strip.
		SxUi.defer_reveal_committed_spin(_radius_spin, v))
	radius_le.focus_entered.connect(func() -> void:
		SxUi.arm_replace_on_focus(radius_le))
	# Tab (focus-exit) commits the number without applying the fillet.
	radius_le.focus_exited.connect(func() -> void:
		SxUi.disarm_replace(radius_le)
		_commit_panel_radius()
		SxUi.defer_reveal_committed_spin(_radius_spin))
	# Enter stores the radius and returns the keys. Viewport Enter applies.
	radius_le.text_submitted.connect(func(_t: String) -> void:
		_commit_panel_radius()
		commit_radius_field_enter()
		_return_viewport_keys())
	radius_le.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				SxUi.claim_keyboard_focus(radius_le)
			return
		if SxUi.swallow_rejected_echo(event):
			radius_le.accept_event()
			return
		if not SxUi.press_accepted(event):
			return
		var key := event as InputEventKey
		if key.keycode == KEY_TAB:
			_commit_panel_radius()
			_return_viewport_keys()
			radius_le.accept_event()
			return
		if (key.ctrl_pressed or key.meta_pressed) and not key.alt_pressed \
				and key.keycode == KEY_A:
			SxUi.claim_keyboard_focus(radius_le)
			radius_le.select_all()
			radius_le.accept_event()
			return
		var ch := SxUi.numeric_key_char(key)
		if ch == "":
			return
		if not radius_le.has_focus() or not radius_le.is_editing():
			SxUi.claim_keyboard_focus(radius_le)
		SxUi.write_typed_text(radius_le, SxUi.compose_typed_char(radius_le, ch))
		radius_le.accept_event())
	var round_row := HBoxContainer.new()
	_body_ops.add_child(round_row)
	_op_button(round_row, "Fillet", _fillet_all, "fillet",
		"Round the selected edges (or all edges) with the radius above")
	_op_button(round_row, "Chamfer", _chamfer_all, "chamfer",
		"Bevel the selected edges (or all edges) by the distance above")

	_body_ops.add_child(HSeparator.new())
	# Default ~body width of the 10 mm palette primitives (was 60 — flung copies away).
	_pattern_spacing = _labeled_spin(_body_ops, "Spacing", 0.1, 1000.0, 0.5, 12.0)
	_pattern_count = _labeled_spin(_body_ops, "Count", 2, 36, 1, 3)
	var pat_row := HBoxContainer.new()
	_body_ops.add_child(pat_row)
	_op_button(pat_row, "Linear", _linear_pattern, "linear_pattern",
		"Repeat along +X (default). Use Linear… to pick an edge for direction.")
	_op_button(pat_row, "Circular", _circular_pattern, "circular_pattern",
		"Repeat around +Z (default). Use Circular… to pick an edge/face for the axis.")
	_op_button(pat_row, "Mirror", _mirror, "mirror",
		"Mirror across the body's +X face (default). Use Mirror… to pick a plane.")
	var pat_pick_row := HBoxContainer.new()
	_body_ops.add_child(pat_pick_row)
	_op_button(pat_pick_row, "Linear…", _arm_linear, "linear_pattern",
		"Arm: click an edge to set the pattern direction")
	_op_button(pat_pick_row, "Circular…", _arm_circular, "circular_pattern",
		"Arm: click an edge or face to set the pattern axis")
	_op_button(pat_pick_row, "Mirror…", _arm_mirror, "mirror",
		"Arm: click a planar face to set the mirror plane")
	var feat_btn := _op_button(pat_pick_row, "Features", _arm_mirror_features, "mirror",
		"Feature Mirror: pick a plane and Shift+click timeline features")
	feat_btn.name = "MirrorFeaturesBtn"
	feat_btn.set_meta("sx_auto", str(_MirrorFeatures.SPEC["arm_id"]))

	# Instance placement (direct doc mutation — not undoable in v1).
	_body_ops.add_child(HSeparator.new())
	var inst_lbl := Label.new()
	inst_lbl.text = "Instance"
	inst_lbl.add_theme_font_size_override("font_size", UiScale.body())
	_body_ops.add_child(inst_lbl)
	_inst_ox = _labeled_spin(_body_ops, "Offset X", -10000.0, 10000.0, 1.0, 30.0)
	_inst_oy = _labeled_spin(_body_ops, "Offset Y", -10000.0, 10000.0, 1.0, 0.0)
	_inst_oz = _labeled_spin(_body_ops, "Offset Z", -10000.0, 10000.0, 1.0, 0.0)
	_op_button(_body_ops, "Place", _place_instance, "instance",
		"Place a linked instance of this body at the offset above")

	_body_ops.add_child(HSeparator.new())
	_offset_spin = _labeled_spin(_body_ops, "Offset", -50.0, 50.0, 0.5, 2.0)
	_op_button(_body_ops, "Offset body", _offset, "offset",
		"Grow or shrink the body by the offset above")

	_body_ops.add_child(HSeparator.new())
	var bool_row := HBoxContainer.new()
	_body_ops.add_child(bool_row)
	for entry in [["fuse", "Fuse: combine this body with the next one clicked"],
			["cut", "Cut: subtract the next body clicked from this one"],
			["common", "Common: keep only the overlap with the next body clicked"]]:
		var op: String = entry[0]
		var b := UIIcons.button(op, "", entry[1])
		b.pressed.connect(_arm_boolean.bind(op))
		bool_row.add_child(b)
	_op_button(_body_ops, "Measure to...", _arm_measure, "measure",
		"Measure distance: click the other body or face")
	_op_button(_body_ops, "Mass properties", func() -> void:
		var mp: Dictionary = view.doc.measure_mass(view.selected_body)
		if mp.is_empty():
			status.emit("No body selected")
		else:
			status.emit("%s: %.1f g · %.0f mm^3 · CoM %s" % [mp.get("material", "?"),
				mp.get("mass_g", 0.0), mp.get("volume", 0.0), str(mp.get("center_of_mass"))]),
		"mass", "Show mass, volume, and center of mass for this body")
	_op_button(_body_ops, "Thread…", _apply_thread, "hole",
		"Cut an external thread on this body (axis +Z through body center)")


func _build_face_ops() -> void:
	_thickness_spin = _labeled_spin(_face_ops, "Thickness", 0.1, 50.0, 0.5, 2.0)
	_op_button(_face_ops, "Shell (open here)", _shell, "shell",
		"Hollow the body, removing the selected face(s) as the opening")
	_face_ops.add_child(HSeparator.new())
	_draft_angle_spin = _labeled_spin(_face_ops, "Draft °", 0.1, 45.0, 0.5, 3.0)
	_op_button(_face_ops, "Apply draft", _draft, "draft",
		"Taper this face by the angle above (pull direction +Z)")
	_face_ops.add_child(HSeparator.new())
	var hole_type_row := HBoxContainer.new()
	_face_ops.add_child(hole_type_row)
	var hole_type_lbl := Label.new()
	hole_type_lbl.text = "Hole type"
	hole_type_lbl.custom_minimum_size = Vector2(64, 0)
	hole_type_lbl.add_theme_font_size_override("font_size", UiScale.body())
	hole_type_row.add_child(hole_type_lbl)
	_hole_type = OptionButton.new()
	_hole_type.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hole_type.add_item("Simple", 0)
	_hole_type.add_item("Counterbore", 1)
	_hole_type.add_item("Countersink", 2)
	_hole_type.add_item("Hex", 3)
	hole_type_row.add_child(_hole_type)
	var size_row := HBoxContainer.new()
	_face_ops.add_child(size_row)
	var size_lbl := Label.new()
	size_lbl.text = "Size"
	size_lbl.custom_minimum_size = Vector2(64, 0)
	size_lbl.add_theme_font_size_override("font_size", 11)
	size_row.add_child(size_lbl)
	_hole_size = OptionButton.new()
	_hole_size.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hole_size.tooltip_text = "Nominal fastener size; Ø = nominal + hole_compensation"
	for spec in [["M3", 3.0], ["M4", 4.0], ["M5", 5.0], ["M6", 6.0],
			["M8", 8.0], ["M10", 10.0], ["Custom", 0.0]]:
		_hole_size.add_item(str(spec[0]))
		_hole_size.set_item_metadata(_hole_size.item_count - 1, spec[1])
	_hole_size.selected = 3
	_hole_size.item_selected.connect(_on_hole_size_selected)
	size_row.add_child(_hole_size)
	_hole_diameter = _labeled_spin(_face_ops, "Hole Ø", 0.1, 200.0, 0.1, 6.0)
	_hole_depth = _labeled_spin(_face_ops, "Depth (0=thru)", 0.0, 1000.0, 1.0, 0.0)
	_hole_depth.tooltip_text = "Blind depth in mm; 0 = through-all"
	var expr_row := HBoxContainer.new()
	_face_ops.add_child(expr_row)
	var expr_lbl := Label.new()
	expr_lbl.text = "Diameter"
	expr_lbl.custom_minimum_size = Vector2(64, 0)
	expr_lbl.add_theme_font_size_override("font_size", UiScale.body())
	expr_row.add_child(expr_lbl)
	_hole_diam_expr = LineEdit.new()
	_hole_diam_expr.name = "HoleDiameterExpr"
	_hole_diam_expr.placeholder_text = "=jaw_af+clearance"
	_hole_diam_expr.tooltip_text = "Expression for hex / hole Ø (Enter to apply)"
	_hole_diam_expr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hole_diam_expr.text_submitted.connect(_on_hole_diam_expr_submitted)
	expr_row.add_child(_hole_diam_expr)
	var xy_row := HBoxContainer.new()
	_face_ops.add_child(xy_row)
	_hole_pos_x = _labeled_spin(xy_row, "X", -10000.0, 10000.0, 0.1, 0.0)
	_hole_pos_x.name = "HolePosX"
	_hole_pos_y = _labeled_spin(xy_row, "Y", -10000.0, 10000.0, 0.1, 0.0)
	_hole_pos_y.name = "HolePosY"
	_hole_pos_x.value_changed.connect(_on_hole_xy_edited)
	_hole_pos_y.value_changed.connect(_on_hole_xy_edited)
	_hole_inset = _labeled_spin(_face_ops, "Inset", 0.5, 500.0, 0.5, 8.0)
	_hole_inset.tooltip_text = "Corner edge distance (auto from Ø, thickness, material softness)"
	_hole_diameter.value_changed.connect(_on_hole_diameter_changed)
	_hole_inset.value_changed.connect(_on_hole_inset_changed)
	var hole_row := HBoxContainer.new()
	_face_ops.add_child(hole_row)
	_op_button(hole_row, "Apply hole", _apply_hole, "hole",
		"Drill at the center of this face")
	# Name the primary Apply-hole control for tests / FilmUI (icon-only otherwise).
	if hole_row.get_child_count() > 0:
		var ah := hole_row.get_child(0) as Button
		if ah != null:
			ah.name = "ApplyHole"
	_op_button(hole_row, "Place hole…", _arm_hole, "hole",
		"Arm: click a point on a face (near corner → inset; near mid → snap; else free)")
	var hole_move := _op_button(hole_row, "Move", _arm_selected_hole_move, "offset",
		"Move the selected hole/hex — click a new point on the placement face")
	# No "move" glyph exists; offset is the translated-shape icon. Keep the label.
	hole_move.text = "Move"
	hole_move.name = "Move"
	var wizard_row := HBoxContainer.new()
	_face_ops.add_child(wizard_row)
	_op_button(wizard_row, "Hole Wizard…", _arm_hole_wizard, "hole",
		"Multi-place: click several face points, then Apply holes / Enter (one Hole feature)")
	var face_apply := _op_button(wizard_row, "Apply holes", _apply_hole_wizard, "hole",
		"Commit accumulated Hole Wizard points as one feature (Enter)")
	face_apply.disabled = true
	# Keep body-card Apply holes as the canonical control; mirror disable state.
	if _apply_holes_btn != null:
		_apply_holes_btn.disabled = true
	_op_button(_face_ops, "Hex opening", _apply_hex_opening, "polygon",
		"Through hex cut on this face, AF = jaw_af + clearance")
	_op_button(_face_ops, "Face area", func() -> void:
		status.emit("Area: %.2f mm^2" % view.doc.measure_face_area(view.selected_face)),
		"area", "Show the area of this face")


func _on_hole_feature_picked(fid: String) -> void:
	show_hole_feature(fid)


## Sync hole Type / Diameter / Depth from a timeline hole feature.
## Does NOT auto-arm move — click Move or click again on the face to relocate.
func show_hole_feature(fid: String) -> void:
	if fid == "" or view == null:
		return
	var raw := ""
	var fname := ""
	for f in view.doc.graph_features():
		if str(f.get("id")) == fid:
			raw = str(f.get("params", "{}"))
			fname = str(f.get("name", ""))
			break
	var p = JSON.parse_string(raw)
	if typeof(p) != TYPE_DICTIONARY:
		return
	_selected_hole_fid = fid
	_hole_place_face = str(p.get("face", ""))
	visible = true
	_body_ops.visible = true
	_face_ops.visible = true
	var htype := str(p.get("type", "simple"))
	if _hole_type != null:
		var idx: int = 0
		if htype == "counterbore":
			idx = 1
		elif htype == "countersink":
			idx = 2
		elif htype == "hex":
			idx = 3
		_hole_type.selected = idx
	var diam = p.get("diameter", _hole_diameter.value)
	if typeof(diam) == TYPE_STRING:
		_hole_diameter.value = _hex_af() if htype == "hex" else _hole_diameter.value
		if _hole_diam_expr != null:
			_hole_diam_expr.text = str(diam)
		status.emit("%s — Type %s · Diameter %s · Depth %.1f — Move or click face to relocate" % [
			fname if fname != "" else "Hole", htype, diam, float(p.get("depth", 0.0))])
	elif typeof(diam) == TYPE_FLOAT or typeof(diam) == TYPE_INT:
		_hole_diameter.value = float(diam)
		if _hole_diam_expr != null:
			_hole_diam_expr.text = str(diam)
		status.emit("%s — Type %s · Ø%.2f · Depth %.1f — Move or click face to relocate" % [
			fname if fname != "" else "Hole", htype, float(diam), float(p.get("depth", 0.0))])
	_hole_depth.value = float(p.get("depth", 0.0))
	if p.has("position") and _hole_pos_x != null and _hole_pos_y != null:
		var arr_xy = p["position"]
		if typeof(arr_xy) == TYPE_ARRAY and arr_xy.size() >= 2:
			_syncing_hole_fields = true
			_hole_pos_x.value = float(arr_xy[0])
			_hole_pos_y.value = float(arr_xy[1])
			_syncing_hole_fields = false
	# Prefer feature display name on the Name field while hex/hole is selected.
	if fname != "" and _name_edit != null:
		_name_edit.text = fname
	if p.has("position"):
		var arr = p["position"]
		if typeof(arr) == TYPE_ARRAY and arr.size() >= 3:
			_hole_move_start = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
			if interaction != null:
				interaction.set_hole_markers(PackedVector3Array([_hole_move_start]),
						_hole_diameter.value)
	if _scroll != null and _face_ops != null:
		_scroll.ensure_control_visible(_face_ops)


func _on_hole_diam_expr_submitted(text: String) -> void:
	if _selected_hole_fid == "":
		return
	var expr := text.strip_edges()
	if expr == "":
		return
	if not expr.begins_with("=") and _looks_like_hole_expr(expr):
		expr = "=" + expr
	var raw := ""
	for f in view.doc.graph_features():
		if str(f.get("id")) == _selected_hole_fid:
			raw = str(f.get("params", "{}"))
			break
	var p = JSON.parse_string(raw)
	if typeof(p) != TYPE_DICTIONARY:
		return
	p["diameter"] = expr
	if view.doc.graph_set_params(_selected_hole_fid, JSON.stringify(p)):
		view.graph_changed()
		status.emit("Diameter %s" % expr)
	else:
		var err := ""
		if view.doc.has_method("last_graph_error"):
			err = str(view.doc.last_graph_error())
		status.emit("Diameter rejected%s" % ((" — " + err) if err != "" else ""))


func _looks_like_hole_expr(s: String) -> bool:
	return s.contains("+") or s.contains("-") or s.contains("*") or s.contains("/") \
			or s.contains("jaw_af") or s.contains("clearance")


func _arm_selected_hole_move() -> void:
	if _selected_hole_fid == "":
		status.emit("Select a hole/hex first (click the pocket)")
		return
	_hole_move_fid = _selected_hole_fid
	_pending = Pending.HOLE_MOVE
	status.emit("Move: click a new point on the placement face (Esc cancel)")


func _on_hole_xy_edited(_v: float) -> void:
	if _syncing_hole_fields or _selected_hole_fid == "" or view == null:
		return
	if _hole_pos_x == null or _hole_pos_y == null:
		return
	var pos := _hole_move_start
	pos.x = _hole_pos_x.value
	pos.y = _hole_pos_y.value
	_set_hole_position(_selected_hole_fid, pos)
	show_hole_feature(_selected_hole_fid)


func _on_selection_changed(body: String, face: String) -> void:
	# Boolean / measure still resolve on selection change (different entity).
	# Hole / pattern / mirror resolve via picked so same-face re-clicks work.
	if _pending == Pending.BOOLEAN or _pending == Pending.MEASURE:
		_resolve_pending(body, face, view.last_pick_point)
		return
	if body == "":
		# Regen and resize clear the body selection. Keep the hole id so a
		# later face click can move again. A user deselect still drops it.
		var refreshing := view != null and bool(view.get("refreshing_graph"))
		if refreshing and _selected_hole_fid != "":
			visible = true
			_body_ops.visible = true
			_face_ops.visible = true
			_clamp_height()
			return
		_selected_hole_fid = ""
		_hole_move_fid = ""
	# Keep hole/hex editor visible while a hole feature is selected, even if
	# the strip primary selection is the owning body.
	if _selected_hole_fid != "" and body != "":
		visible = true
		_body_ops.visible = true
		_face_ops.visible = true
		_clamp_height()
		return
	visible = body != ""
	_body_ops.visible = body != "" and face == ""
	_face_ops.visible = face != ""
	if body != "" and face == "":
		# Prefer feature display name (Box) over raw body id label.
		var feat_name := ""
		var ffid := view.feature_of_body(body)
		if ffid != "":
			for f in view.doc.graph_features():
				if str(f.get("id")) == ffid:
					feat_name = str(f.get("name", ""))
					break
		_name_edit.text = feat_name if feat_name != "" else view.doc.body_name(body)
		_color_picker.color = view.doc.get_body_color(body)
		_sync_material_option(body)
		_sync_primitive_size(body)
	if face != "":
		# New face: re-infer inset unless the user typed one this session.
		_hole_inset_manual = false
		_sync_hole_inset_default()
	_clamp_height()
	# Face tools live below body tools in the scroll — jump to them when a face
	# is selected so Apply hole / Shell are clickable without hunting.
	if face != "" and _scroll != null and _face_ops != null:
		await get_tree().process_frame
		if is_instance_valid(_scroll) and is_instance_valid(_face_ops):
			_scroll.ensure_control_visible(_face_ops)


func _on_picked(body: String, face: String, point: Vector3) -> void:
	if _pending == Pending.HOLE_WIZARD:
		_accumulate_hole_wizard_pick(body, face, point)
		return
	if _pending == Pending.HEX_PLACE:
		_resolve_hex_place(body, face, point)
		return
	if _pending == Pending.HOLE_MOVE:
		_finish_hole_move(body, face, point)
		return
	# Selected hole/hex: a click on the pocket re-opens the editor. A click
	# elsewhere on the face relocates, and stays available after regen.
	if _selected_hole_fid != "" and _pending == Pending.NONE and body != "":
		var near := view.hole_feature_near_point(body, point) if view != null else ""
		if near != "":
			show_hole_feature(near)
			return
		_hole_move_fid = _selected_hole_fid
		_finish_hole_move(body, face, point)
		return
	if _pending == Pending.FILLET_EDGES or _pending == Pending.CHAMFER_EDGES:
		var shift := Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL)
		_accumulate_dressup_edge(body, point, face, shift)
		return
	if _pending == Pending.HOLE or _pending == Pending.LINEAR \
			or _pending == Pending.CIRCULAR or _pending == Pending.MIRROR:
		_resolve_pending(body, face, point)


func _sync_material_option(body: String) -> void:
	var current: String = view.doc.body_material(body)
	for i in range(_material_option.item_count):
		if str(_material_option.get_item_metadata(i)) == current:
			_material_option.select(i)
			return
	_material_option.select(0)


func _on_material_selected(index: int) -> void:
	if view.selected_body == "":
		return
	var mat := str(_material_option.get_item_metadata(index))
	if view.doc.set_body_material(view.selected_body, mat):
		var mp: Dictionary = view.doc.measure_mass(view.selected_body)
		status.emit("%s: %.1f g" % [mat, mp.get("mass_g", 0.0)])
		# Softer / denser stock changes the inferred corner inset.
		if not _hole_inset_manual:
			_sync_hole_inset_default()


func _sync_primitive_size(body: String) -> void:
	if _size_row == null or view == null:
		return
	var prim := view.is_primitive_body(body)
	_size_row.visible = prim
	if not prim:
		return
	var bb: Dictionary = view.doc.measure_bbox(body)
	if bb.is_empty():
		return
	var sz: Vector3 = bb["max"] - bb["min"]
	_size_syncing = true
	_size_w.value = sz.x
	_size_h.value = sz.y
	_size_d.value = sz.z
	_size_syncing = false


func _on_primitive_size_changed(_v: float) -> void:
	if _size_syncing or view == null or view.selected_body == "":
		return
	if not view.is_primitive_body(view.selected_body):
		return
	var bb: Dictionary = view.selection_bbox()
	if bb.is_empty():
		return
	var size := Vector3(_size_w.value, _size_h.value, _size_d.value)
	var center: Vector3 = bb["center"]
	var half := size * 0.5
	if view.resize_primitive_aabb(view.selected_body, center - half, center + half):
		status.emit("Size → %.3f × %.3f × %.3f (holes remapped)" % [size.x, size.y, size.z])


func _on_hole_size_selected(index: int) -> void:
	if _hole_size == null or _hole_diameter == null:
		return
	var nom := float(_hole_size.get_item_metadata(index))
	if nom > 0.0:
		_hole_diameter.value = nom
	if not _hole_inset_manual:
		_sync_hole_inset_default()


func _on_hole_diameter_changed(_v: float) -> void:
	if not _hole_inset_manual:
		_sync_hole_inset_default()


func _on_hole_inset_changed(_v: float) -> void:
	if not _hole_inset_syncing:
		_hole_inset_manual = true


func _sync_hole_inset_default() -> void:
	if _hole_inset == null or view == null:
		return
	var body := view.selected_body
	var face := view.selected_face
	if body == "" or face == "":
		return
	var suggested := suggested_hole_inset(
			_hole_diameter.value, _face_thickness_mm(body, face), view.doc.body_material(body))
	_hole_inset_syncing = true
	_hole_inset.value = suggested
	_hole_inset_syncing = false


## Softness 0 (hard metal) … ~1 (elastomer). Drives default corner inset.
static func material_softness(material_name: String) -> float:
	match material_name:
		"TPU":
			return 0.95
		"Nylon", "PLA", "PC", "PPA":
			return 0.55
		"Aluminum", "Titanium":
			return 0.25
		"Copper", "Stainless Steel", "Tool Steel", "Inconel", "Cobalt Chrome":
			return 0.1
		_:
			return 0.4  # Unspecified / unknown — middle of the road


## Default center-to-edge distance for corner snaps (mm).
## Bigger Ø and softer + thicker stock push the hole farther in.
static func suggested_hole_inset(diameter: float, thickness: float, material_name: String) -> float:
	var d := maxf(diameter, 0.5)
	var t := maxf(thickness, 0.5)
	var soft := material_softness(material_name)
	# ~1×Ø on hard thin stock; grows with softness and thickness (tear-out).
	var inset := d * (1.0 + 0.55 * soft) + t * soft * 0.35
	var lo := d * 0.75
	var hi := maxf(d * 3.0, t * 2.5)
	return clampf(snapped(inset, 0.5), lo, hi)


func _clamp_height() -> void:
	# Shrink-to-fit up to MAX_HEIGHT, then scroll. Width stays at the locked
	# column so arming Fillet cannot widen Modify or shove the chip row.
	await get_tree().process_frame
	if _scroll == null or _content == null:
		return
	_lock_modify_width()
	var want := _content.get_combined_minimum_size().y
	var inner_w := maxf(200.0, _modify_width - _panel_chrome_x())
	_content.custom_minimum_size.x = inner_w
	_scroll.custom_minimum_size = Vector2(inner_w, minf(want, MAX_HEIGHT))
	custom_minimum_size.x = _modify_width
	size.x = _modify_width
	reset_size()


func _panel_chrome_x() -> float:
	var sb := get_theme_stylebox("panel")
	if sb == null:
		return 16.0
	return sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)


## Measure the dress-up row once (it is hidden while idle) and keep that
## width for every later arm / disarm.
func _lock_modify_width() -> void:
	if _modify_width > 1.0 or _content == null:
		return
	var was := false
	if _radius_row != null:
		was = _radius_row.visible
		_radius_row.visible = true
	var inner := maxf(220.0, _content.get_combined_minimum_size().x)
	if _radius_row != null:
		_radius_row.visible = was
	_modify_width = maxf(240.0, inner + _panel_chrome_x())
	_content.custom_minimum_size.x = inner
	custom_minimum_size.x = _modify_width


## Theme margins are not ready on the first _ready pass. Measure again once
## the control is in the tree, then keep that width forever.
func _remeasure_modify_width() -> void:
	if not is_inside_tree() or _content == null:
		return
	_modify_width = 0.0
	_lock_modify_width()
	var inner_w := maxf(200.0, _modify_width - _panel_chrome_x())
	_content.custom_minimum_size.x = inner_w
	custom_minimum_size.x = _modify_width
	size.x = _modify_width


func _on_name_submitted(text: String) -> void:
	if view.selected_body == "":
		return
	if view.doc.rename_body(view.selected_body, text):
		view.refresh()
		status.emit("Renamed to %s" % text)


func _on_color_changed(color: Color) -> void:
	if view.selected_body == "":
		return
	if view.doc.set_body_color(view.selected_body, color):
		view.refresh()
		view._apply_selection_materials()


# --- body ops ---

# Fillet/chamfer target: all multi-selected edges when present, else the
# single selected edge, else all edges of the body.
func _round_targets() -> PackedStringArray:
	if not view.selected_edges.is_empty():
		return PackedStringArray(view.selected_edges)
	if view.selected_edge != "":
		return PackedStringArray([view.selected_edge])
	return view.doc.get_edge_ids(view.selected_body)


func _fillet_all() -> void:
	# Card Fillet = all edges (or current edge selection). Strip uses arm_or_apply.
	_apply_dressup(true)


func _chamfer_all() -> void:
	_apply_dressup(false)


## Strip / marking-menu: arm edge picking; second press commits when edges exist.
func arm_or_apply_fillet() -> void:
	if _pending == Pending.FILLET_EDGES:
		try_commit_pending()
		return
	_arm_dressup(true)


func arm_or_apply_chamfer() -> void:
	if _pending == Pending.CHAMFER_EDGES:
		try_commit_pending()
		return
	_arm_dressup(false)


## Arm fillet/chamfer edge picking and surface the Radius control.
func _arm_dressup(fillet: bool) -> void:
	if view == null or view.selected_body == "":
		status.emit(("Fillet" if fillet else "Chamfer") + ": select a body")
		return
	_pending = Pending.FILLET_EDGES if fillet else Pending.CHAMFER_EDGES
	_pending_body = view.selected_body
	_pending_fid = view.feature_of_body(view.selected_body)
	dressup_armed_changed.emit(true, fillet)
	_sync_dressup_row()
	_reveal_radius(fillet)
	_emit_armed_dressup_status()


## Show Radius while fillet is armed and Distance while chamfer is armed.
## Hidden otherwise — Esc and a successful apply must not leave the field up.
func _sync_dressup_row() -> void:
	var fillet := _pending == Pending.FILLET_EDGES
	var chamfer := _pending == Pending.CHAMFER_EDGES
	var on := fillet or chamfer
	if _radius_row != null:
		_radius_row.visible = on
	if _radius_row != null and _radius_row.get_child_count() > 0:
		var lbl := _radius_row.get_child(0) as Label
		if lbl != null:
			lbl.text = "Distance" if chamfer else "Radius"
	if _radius_spin != null:
		_radius_spin.tooltip_text = ("Fillet radius (mm)" if fillet else "Chamfer distance (mm)") \
				+ " — edit, then Enter to apply" if on else ""
	if not on:
		if _radius_spin != null:
			var le := _radius_spin.get_line_edit()
			if le != null and le.has_focus():
				le.release_focus()
		if _scroll != null:
			_scroll.scroll_vertical = 0


## Scroll/focus the Radius spin and keep body ops visible while armed.
func _reveal_radius(fillet: bool) -> void:
	visible = true
	_body_ops.visible = true
	_sync_dressup_row()
	if _radius_spin == null:
		return
	# Arrow step stays coarse; the stored step is fine so a typed 1.5 or 10 sticks.
	# Same range as the strip R field (0.05 is the floor, not a hidden 0.1).
	_radius_spin.min_value = 0.05
	_radius_spin.max_value = 100.0
	_radius_spin.custom_arrow_step = 0.5
	_radius_spin.step = 0.001
	_radius_spin.name = "DressupRadius"
	_radius_spin.tooltip_text = ("Fillet radius (mm)" if fillet else "Chamfer distance (mm)") \
			+ " — edit, then Enter to apply"
	if _scroll != null:
		await get_tree().process_frame
		if is_instance_valid(_scroll) and is_instance_valid(_radius_spin):
			_scroll.ensure_control_visible(_radius_spin)
	SxUi.reveal_committed_spin(_radius_spin, _radius_spin.value)
	# Do not grab_focus — that stole 3/4/6/8 after arming (sx-035 N2). The
	# strip R and this field stay in sync; the walker clicks to type.


## Current fillet/chamfer size (shared with the strip Radius chip).
func dressup_radius() -> float:
	return _radius_spin.value if _radius_spin != null else 2.0


func set_dressup_radius(v: float) -> void:
	if _radius_spin == null:
		return
	_radius_spin.min_value = 0.05
	_radius_spin.max_value = 100.0
	var clamped := clampf(v, _radius_spin.min_value, _radius_spin.max_value)
	_radius_committing = true
	var le := _radius_spin.get_line_edit()
	if le != null and le.has_focus():
		# focus_exited would otherwise apply the stale LineEdit ("10") over v.
		le.release_focus()
	_radius_spin.value = clamped
	SxUi.reveal_committed_spin(_radius_spin, clamped)
	_radius_committing = false
	_notify_dressup_radius(clamped)


func _parse_dressup_radius_text(text: String) -> float:
	var t := text.strip_edges().replace("mm", "").replace("MM", "").strip_edges()
	if t.is_empty() or t == "." or t == "-" or not t.is_valid_float():
		return NAN
	return float(t)


## Apply the Radius LineEdit (Tab / focus-exit / Enter) and push strip + status.
func _commit_panel_radius() -> void:
	if _radius_spin == null or _radius_committing:
		return
	_radius_committing = true
	var le := _radius_spin.get_line_edit()
	if le != null:
		var parsed := _parse_dressup_radius_text(le.text)
		if not is_nan(parsed):
			var v := clampf(parsed, 0.05, 100.0)
			_radius_spin.set_value_no_signal(v)
		else:
			_radius_spin.apply()
	SxUi.reveal_committed_spin(_radius_spin, _radius_spin.value)
	_notify_dressup_radius(_radius_spin.value)
	_radius_committing = false


func _return_viewport_keys() -> void:
	if interaction != null and interaction.has_method("return_viewport_keys"):
		interaction.return_viewport_keys()
	elif _radius_spin != null:
		var le := _radius_spin.get_line_edit()
		if le != null and le.has_focus():
			le.release_focus()


func _notify_dressup_radius(v: float) -> void:
	dressup_radius_changed.emit(v)
	_emit_armed_dressup_status()
	if interaction != null and interaction.has_method("_sync_strip_dressup_radius"):
		interaction.call_deferred("_sync_strip_dressup_radius")


func _emit_armed_dressup_status() -> void:
	if _pending != Pending.FILLET_EDGES and _pending != Pending.CHAMFER_EDGES:
		return
	if _radius_spin == null:
		return
	var kind := "Fillet" if _pending == Pending.FILLET_EDGES else "Chamfer"
	var n := 0
	if view != null:
		n = view.selected_edges.size()
		if n == 0 and view.selected_edge != "":
			n = 1
	if n > 0:
		status.emit("%s r=%.2f — %d edge(s) selected. Edit Radius, Enter to apply" % [
			kind, _radius_spin.value, n])
	else:
		status.emit("%s r=%.2f — edit Radius, click edges, Enter" % [kind, _radius_spin.value])

func _commit_armed_dressup() -> bool:
	var fillet := _pending == Pending.FILLET_EDGES
	if view.selected_edges.is_empty() and view.selected_edge == "":
		if view.selected_face != "":
			_add_dressup_face(view.selected_body, view.selected_face)
		if view.selected_edges.is_empty() and view.selected_edge == "":
			_pending = Pending.NONE
			_sync_dressup_row()
			dressup_armed_changed.emit(false, fillet)
			if view.selected_face == "":
				status.emit("No edges selected — cancelled")
			return false
	_apply_dressup(fillet)
	return _pending == Pending.NONE


func _apply_dressup(fillet: bool) -> void:
	if view.selected_body == "":
		return
	var name := "Fillet" if fillet else "Chamfer"
	var targets := _round_targets()
	if targets.is_empty():
		status.emit("%s: no edges to apply" % name)
		return
	var scope := "all edges"
	if view.selected_edges.size() > 1:
		scope = "%d edges" % view.selected_edges.size()
	elif view.selected_edge != "":
		scope = "edge"
	if interaction != null and interaction.has_method("_commit_strip_radius"):
		interaction._commit_strip_radius()
	var value: float = _radius_spin.value
	var fid := view.feature_of_body(view.selected_body)
	var ok: bool
	var new_fid := ""
	if fid != "":
		if fillet:
			new_fid = view.doc.graph_add_fillet(fid, targets, value)
		else:
			new_fid = view.doc.graph_add_chamfer(fid, targets, value)
		ok = new_fid != ""
		# Fall back to direct dress-up only for UUID/stale-edge refusal — not when
		# OCCT rejected the radius (that would leave orphan non-graph geometry).
		if not ok and value <= 10.0 and not _dressup_radius_refused():
			ok = view.doc.fillet_edges(targets, value) if fillet \
					else view.doc.chamfer_edges(targets, value)
	elif fillet:
		ok = view.doc.fillet_edges(targets, value)
	else:
		ok = view.doc.chamfer_edges(targets, value)
	if ok:
		_note_op_ok()
		_dressup_from_face = false
		view.graph_changed()
		# Committed. Do not open the feature editor — the next Esc must not
		# look like it can undo this fillet. Re-edit from View ▸ Timeline.
		# "no longer armed" is the A11d cue: Enter applied the feature and
		# closed the tool. The sentence up to "parameters" stays stable.
		var applied := "%s %s %.2f applied — View ▸ Timeline to edit parameters — %s no longer armed" % [name, scope, value, name]
		status.emit(applied)
		_pending = Pending.NONE
		_sync_dressup_row()
		dressup_armed_changed.emit(false, fillet)
	else:
		if fillet:
			status.emit(_fillet_refusal_status(value, targets.size()))
			_note_op_fail("fillet", Array(targets), value)
		else:
			status.emit("%s r=%.2f too large for selected edge(s) — reduce Radius, Enter again" % [name, value])
			_note_op_fail("chamfer", Array(targets), value)
		_pending = Pending.FILLET_EDGES if fillet else Pending.CHAMFER_EDGES
		_pending_body = view.selected_body
		_pending_fid = view.feature_of_body(view.selected_body)
		dressup_armed_changed.emit(true, fillet)
		_sync_dressup_row()
		_reveal_radius(fillet)


func _fillet_refusal_status(radius: float, n: int) -> String:
	var why := ""
	if view.doc.has_method("last_graph_error"):
		why = str(view.doc.last_graph_error())
	if why.contains("limit "):
		var num := _first_number_after(why, "limit ")
		var edge := _first_mm_kind(why)
		var by := "the %s edge" % edge if edge != "" else "an edge in the selection"
		return "Fillet r=%.2f exceeds the %s mm limit set by %s — click it again to remove it, or reduce Radius" % [radius, num, by]
	var fault := _fault_phrase(why)
	var mid := " (%s)" % fault if fault != "" else ""
	# The neck sentence is the sharp-corner offer (the head arc dies in OCCT
	# until the two vertical neck edges are filleted). Once those edges are
	# gone it is the wrong hint — a slot-floor radius limit is a different
	# refusal and must not send the user back to the neck.
	if _neck_is_unfilleted():
		return "Fillet could not be built on %d edge(s)%s — fillet the R10 neck first, or pick fewer edges" % [n, mid]
	return "Fillet could not be built on %d edge(s)%s — pick fewer edges" % [n, mid]


# The wrench neck is the pair of full-thickness vertical edges on the shaft
# sides (y = ±10). An R10 fillet removes them. Other parts have no such pair,
# so the neck hint stays off.
func _neck_is_unfilleted() -> bool:
	if view == null or view.doc == null or str(view.selected_body) == "":
		return false
	if not view.doc.has_method("measure_bbox") or not view.doc.has_method("get_edge_lines"):
		return false
	var body := str(view.selected_body)
	var bb: Dictionary = view.doc.measure_bbox(body)
	if not bb.has("min") or not bb.has("max"):
		return false
	var ext: Vector3 = bb["max"] - bb["min"]
	var thick := ext.z
	if thick < 4.0:
		return false
	var lines: Dictionary = view.doc.get_edge_lines(body)
	var hits := 0
	for eid in lines.keys():
		var pts: PackedVector3Array = lines[eid]
		if pts.size() < 2:
			continue
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[pts.size() - 1]
		var d := b - a
		var len := d.length()
		if absf(len - thick) > 0.6:
			continue
		if absf(d.z) < len * 0.95:
			continue
		var mid_y := (a.y + b.y) * 0.5
		if absf(absf(mid_y) - 10.0) > 0.8:
			continue
		hits += 1
	return hits >= 2


func _first_number_after(why: String, marker: String) -> String:
	var i := why.find(marker)
	if i < 0:
		return ""
	var rest := why.substr(i + marker.length())
	var num := ""
	for ch in rest:
		if (ch >= "0" and ch <= "9") or ch == ".":
			num += ch
		else:
			break
	return num


func _first_mm_kind(why: String) -> String:
	var re := RegEx.new()
	re.compile("(\\d+\\.\\d+ mm [a-z]+)")
	var m := re.search(why)
	return "" if m == null else m.get_string(1)


func _fault_phrase(why: String) -> String:
	var re := RegEx.new()
	re.compile("\\((\\d+\\.\\d+ mm [a-z]+ at \\([^)]*\\))\\)")
	var m := re.search(why)
	return "" if m == null else m.get_string(1)


func _open_last_feature(ftype: String, lead: String = "") -> void:
	var main := _find_main()
	if main == null or not main.has_method("open_feature_params"):
		return
	var fid := ""
	for f in view.doc.graph_features():
		if str(f.get("type", "")) == ftype:
			fid = str(f.get("id", ""))
	if fid != "":
		main.open_feature_params(fid, lead)


func _find_main() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method("open_feature_params"):
			return n
		n = n.get_parent()
	return null


func _mirror() -> void:
	if _mirror_features != null and _mirror_features.collecting():
		_mirror_features.ok()
		return
	var body := view.selected_body
	if body == "":
		return
	var bb: Dictionary = view.doc.measure_bbox(body)
	if bb.is_empty():
		return
	# Feature mode: mid-X of bbox. Body mode: +X extent (keeps body tests green).
	var plane_x: float = bb["max"].x
	if _mirror_source_ids(body).size() > 0:
		plane_x = (bb["min"].x + bb["max"].x) * 0.5
	_do_mirror(body, Vector3(plane_x, 0, 0), Vector3(1, 0, 0))


func _linear_pattern() -> void:
	var body := view.selected_body
	if body == "":
		return
	_do_linear(body, Vector3(1, 0, 0))


func _circular_pattern() -> void:
	var body := view.selected_body
	if body == "":
		return
	_do_circular(body, Vector3.ZERO, Vector3(0, 0, 1))


func _mirror_source_ids(body: String) -> PackedStringArray:
	var out := PackedStringArray()
	if timeline_panel == null:
		return out
	var selected: PackedStringArray = timeline_panel.selected_feature_ids()
	if selected.is_empty():
		var one := timeline_panel.selected_feature_id()
		if one != "":
			selected.append(one)
	var target_fid := view.feature_of_body(body)
	if target_fid == "":
		return out
	const MODIFYING := {
		"extrude": true, "revolve": true, "fillet": true, "chamfer": true,
		"hole": true, "shell": true, "draft": true, "push_pull": true,
	}
	for fid in selected:
		for f in view.doc.graph_features():
			if str(f.get("id", "")) != fid:
				continue
			var ftype := str(f.get("type", ""))
			if not MODIFYING.has(ftype):
				break
			var params := {}
			var raw = f.get("params", {})
			if raw is Dictionary:
				params = raw
			elif typeof(raw) == TYPE_STRING:
				var parsed = JSON.parse_string(str(raw))
				if parsed is Dictionary:
					params = parsed
			var tgt := str(params.get("target", ""))
			if tgt == target_fid or tgt == body or str(f.get("output_body", "")) == body:
				out.append(fid)
			break
	return out


func _do_mirror(body: String, plane_point: Vector3, plane_normal: Vector3,
		sources_override: PackedStringArray = PackedStringArray()) -> void:
	var fid := view.feature_of_body(body)
	var created := ""
	var feature_mode := false
	var sources := sources_override
	if sources.is_empty() and (_mirror_features == null or not _mirror_features.collecting()):
		sources = _mirror_source_ids(body)
	if sources.size() > 0 and fid != "":
		created = view.doc.graph_add_mirror(fid, plane_point, plane_normal, sources)
		feature_mode = true
	elif fid != "":
		created = view.doc.graph_add_mirror(fid, plane_point, plane_normal)
	else:
		created = view.doc.mirror_body(body, plane_point, plane_normal, true)
	view.graph_changed()
	if created == "":
		status.emit("Mirror failed")
	elif feature_mode:
		status.emit(_MirrorFeatures.APPLIED)
	else:
		status.emit("Mirrored body")


func _do_linear(body: String, direction: Vector3) -> void:
	if direction.length_squared() < 1e-12:
		status.emit("Pattern failed (zero direction)")
		return
	var fid := view.feature_of_body(body)
	var made: PackedStringArray = PackedStringArray()
	if fid != "":
		var pfid: String = view.doc.graph_add_linear_pattern(
			fid, direction.normalized(), _pattern_spacing.value, int(_pattern_count.value))
		if pfid != "":
			made = PackedStringArray([pfid])
	else:
		made = view.doc.linear_pattern(
			body, direction.normalized(), _pattern_spacing.value, int(_pattern_count.value))
	view.graph_changed()
	status.emit("%d copies created" % made.size() if made.size() > 0 else "Pattern failed")


func _do_circular(body: String, axis_point: Vector3, axis_dir: Vector3) -> void:
	if axis_dir.length_squared() < 1e-12:
		status.emit("Pattern failed (zero axis)")
		return
	var fid := view.feature_of_body(body)
	var made: PackedStringArray = PackedStringArray()
	if fid != "":
		var pfid: String = view.doc.graph_add_circular_pattern(
			fid, axis_point, axis_dir.normalized(), int(_pattern_count.value), TAU)
		if pfid != "":
			made = PackedStringArray([pfid])
	else:
		made = view.doc.circular_pattern(
			body, axis_point, axis_dir.normalized(), int(_pattern_count.value), TAU)
	view.graph_changed()
	status.emit("%d copies created" % made.size() if made.size() > 0 else "Pattern failed")


func _apply_thread() -> void:
	# Prefer a selected cylindrical face; otherwise open dialog on any body so a
	# bore in a plate can still be threaded (user sets Major r).
	if view == null:
		status.emit("Thread: select a body")
		return
	if view.selected_body == "" and view.selected_face != "":
		var ob: String = view._owner_body_of(view.selected_face)
		if ob != "":
			view.select_entity(ob, view.selected_face)
	if view.selected_body == "":
		status.emit("Thread: select a body or cylindrical face")
		return
	var fid := view.feature_of_body(view.selected_body)
	if fid == "":
		status.emit("Thread needs a timeline body")
		return
	var bb: Dictionary = view.doc.measure_bbox(view.selected_body)
	if bb.is_empty():
		status.emit("Thread failed (no bbox)")
		return
	_show_thread_dialog()


func _show_thread_dialog() -> void:
	if view == null or view.selected_body == "":
		status.emit("Thread: select a body")
		return
	var bb: Dictionary = view.doc.measure_bbox(view.selected_body)
	if bb.is_empty():
		status.emit("Thread failed (no bbox)")
		return
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var size := mx - mn
	var xy_a := minf(size.x, size.y)
	# Default major radius: round-ish bodies use half min XY; plates use 3 mm
	# (typical M6 bore) so Thread still opens after a hole on a box.
	var major_r: float = 0.5 * xy_a
	var xy_b := maxf(size.x, size.y)
	if xy_b > xy_a * 1.35:
		major_r = 3.0
	var height: float = maxf(size.z, maxf(size.x, size.y))
	var dlg := Window.new()
	dlg.title = "Thread"
	dlg.size = Vector2i(380, 220)
	dlg.min_size = Vector2i(320, 200)
	dlg.transient = true
	dlg.exclusive = true
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	dlg.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)
	var hint := Label.new()
	hint.text = "Modeled triangular thread along +Z through the body."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)
	var rspin := _labeled_spin(col, "Major r", 0.2, 200.0, 0.1, maxf(major_r, 0.5))
	var pspin := _labeled_spin(col, "Pitch", 0.2, 20.0, 0.05, clampf(major_r * 0.2, 0.4, 2.0))
	var cosmetic := CheckBox.new()
	cosmetic.text = "Cosmetic only (no cut)"
	col.add_child(cosmetic)
	col.add_child(HSeparator.new())
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 8)
	col.add_child(btns)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(func() -> void: dlg.queue_free())
	btns.add_child(cancel)
	var apply := Button.new()
	apply.name = "ThreadApply"
	apply.text = "Apply"
	apply.pressed.connect(func() -> void:
		_commit_thread(rspin.value, pspin.value, height, mn, mx, cosmetic.button_pressed)
		dlg.queue_free())
	btns.add_child(apply)
	add_child(dlg)
	dlg.close_requested.connect(func() -> void: dlg.queue_free())
	dlg.popup_centered()
	apply.grab_focus()


func _commit_thread(major_r: float, pitch: float, height: float, mn: Vector3, mx: Vector3,
		cosmetic: bool) -> void:
	var body := view.selected_body
	var fid := view.feature_of_body(body)
	if fid == "":
		status.emit("Thread needs a timeline body")
		return
	if cosmetic:
		status.emit("Cosmetic thread Ø%.1f (not modeled)" % (2.0 * major_r))
		return
	if major_r < 0.2 or height < 0.5:
		status.emit("Thread failed (body too small)")
		return
	var turns: float = maxf(1.0, height / maxf(pitch, 0.2) - 0.5)
	var depth: float = pitch * 0.5
	var axis_point := Vector3((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z)
	var tid: String = view.doc.graph_add_thread(
		fid, major_r, pitch, turns, depth, 60.0, axis_point, Vector3(0, 0, 1))
	if tid != "":
		view.graph_changed()
		status.emit("Thread Ø%.1f pitch %.2f (%d turns)" % [2.0 * major_r, pitch, int(turns)])
	else:
		status.emit("Thread failed")


# Direct document mutation — not undoable in v1.
func _place_instance() -> void:
	var body := view.selected_body
	if body == "":
		return
	var offset := Vector3(_inst_ox.value, _inst_oy.value, _inst_oz.value)
	var iname: String = view.doc.body_name(body) + " (inst)"
	var iid: String = view.doc.add_instance(body, offset, Vector3(0, 0, 1), 0.0, iname)
	if iid != "":
		view.refresh()
		view._apply_selection_materials()
		status.emit("Placed instance at (%.0f, %.0f, %.0f)" % [offset.x, offset.y, offset.z])
	else:
		status.emit("Instance failed")


func _offset() -> void:
	var body := view.selected_body
	if body == "":
		return
	var fid := view.feature_of_body(body)
	var ok: bool
	if fid != "":
		ok = view.doc.graph_add_offset(fid, _offset_spin.value) != ""
	else:
		ok = view.doc.offset_body(body, _offset_spin.value)
	if ok:
		view.graph_changed()
		status.emit("Offset %.1f mm applied" % _offset_spin.value)
	else:
		status.emit("Offset failed")


func _shell() -> void:
	var before := ""
	if view != null and view.doc != null and view.doc.has_method("last_graph_error"):
		before = str(view.doc.last_graph_error())
	interaction.apply_shell_thickness(_thickness_spin.value)
	var after := ""
	if view != null and view.doc != null and view.doc.has_method("last_graph_error"):
		after = str(view.doc.last_graph_error())
	if after != "" and after != before:
		_note_op_fail("shell", [view.selected_face, view.selected_body])
	elif after == "":
		_note_op_ok()


func _draft() -> bool:
	var face := view.selected_face
	var body := view.selected_body
	if face == "" or body == "":
		return false
	var bb: Dictionary = view.doc.measure_bbox(body)
	if bb.is_empty():
		status.emit("Draft failed (no bbox)")
		return false
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	# Neutral plane at the body's bounding-box bottom; pull along +Z.
	var neutral_point := Vector3((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z)
	var angle: float = _draft_angle_spin.value
	var fid := view.feature_of_body(body)
	var ok: bool
	# Use body-mode draft to ensure consistent behavior across app versions.
	ok = view.doc.draft_faces(PackedStringArray([face]), angle, Vector3(0, 0, 1),
			neutral_point, Vector3(0, 0, 1))
	if ok:
		view.graph_changed()
		status.emit("Draft %.1f° applied" % angle)
		return true
	status.emit("Draft failed")
	return false


func _apply_hole() -> bool:
	var body := view.selected_body if view.selected_body != "" else _pending_body
	if body == "":
		status.emit("Hole: select a body")
		return false
	var face := view.selected_face if view.selected_face != "" else _pending_face
	if _hole_diameter_too_large(body, _hole_diameter.value):
		status.emit("Hole Ø%.1f is larger than the face (%.1f mm in-plane)" % [
			_hole_diameter.value, _hole_inplane_limit(body)])
		return false
	# Face selected → place at face center (one click). No face → body-center
	# fallback (legacy hotkeys / tests) OR arm place for Hex.
	return _commit_hole(body, face, _default_hole_position(body, face))


## Arm click-to-place for Hole or Hex on the current face (or next face click).
func _arm_hole_place(hex_mode: bool) -> void:
	if view == null:
		return
	var body := view.selected_body
	var face := view.selected_face
	if body == "" and face != "":
		body = view._owner_body_of(face)
	if hex_mode and _hole_type != null:
		_hole_type.selected = 3
		_hole_diameter.value = _hex_af()
		_hole_depth.value = 0.0
	_pending = Pending.HEX_PLACE if hex_mode else Pending.HOLE
	_pending_body = body
	_pending_face = face
	_pending_fid = view.feature_of_body(body) if body != "" else ""
	var kind := "Hex" if hex_mode else "Hole"
	if face != "":
		status.emit("%s: click a point on the face (snap on) · Esc cancel" % kind)
	elif body != "":
		status.emit("%s: click a face, then a point · Esc cancel" % kind)
	else:
		status.emit("%s: click a face, then a point · Esc cancel" % kind)


func _apply_hex_opening() -> bool:
	if view == null:
		status.emit("Hex opening: select a body or face")
		return false
	if view.selected_body == "" and view.selected_face != "":
		var ob: String = view._owner_body_of(view.selected_face)
		if ob != "":
			view.select_entity(ob, view.selected_face)
	if _hole_type != null:
		_hole_type.selected = 3
	_hole_diameter.value = _hex_af()
	_hole_depth.value = 0.0
	_arm_hole_place(true)
	return true


func _hole_inplane_limit(body: String) -> float:
	# Mid extent after sorting — thickness is the smallest; in-plane span is mid/max.
	# Through-holes in thin plates are valid when Ø < that in-plane span.
	if view == null or body == "":
		return 0.0
	var bb: Dictionary = view.doc.measure_bbox(body)
	if bb.is_empty():
		return 0.0
	var sz: Vector3 = bb["max"] - bb["min"]
	var e := [sz.x, sz.y, sz.z]
	e.sort()
	return float(e[1])


func _hole_diameter_too_large(body: String, diameter: float) -> bool:
	if _hole_type != null and _hole_type.selected == 3:
		return false  # hex AF can be large relative to thickness
	var lim := _hole_inplane_limit(body)
	return lim > 0.0 and diameter >= lim - 0.05


func _prompt_hole() -> void:
	_show_hole_dialog(false)


func _show_hole_dialog(hex_mode: bool) -> void:
	# Explicit Window + Apply button — ConfirmationDialog's OK row was invisible
	# in the published builds (empty grey lower panel, Enter did nothing).
	var win := Window.new()
	win.title = "Hex opening" if hex_mode else "Hole"
	win.size = Vector2i(380, 200)
	win.min_size = Vector2i(320, 180)
	win.transient = true
	win.exclusive = true
	win.unresizable = false
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	win.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)
	var hint := Label.new()
	hint.text = "AF = jaw_af + clearance · Depth 0 = through-all" if hex_mode \
			else "Ø = nominal + hole_compensation · Depth 0 = through-all"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)
	var dspin := _labeled_spin(col, "AF" if hex_mode else "Ø", 0.1, 200.0, 0.1,
			_hex_af() if hex_mode else _hole_diameter.value)
	var zspin := _labeled_spin(col, "Depth (0=thru)", 0.0, 1000.0, 1.0, _hole_depth.value)
	col.add_child(HSeparator.new())
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 8)
	col.add_child(btns)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(func() -> void: win.queue_free())
	btns.add_child(cancel)
	var apply := Button.new()
	apply.name = "HoleApply"
	apply.text = "Apply"
	apply.pressed.connect(func() -> void:
		_hole_diameter.value = dspin.value
		_hole_depth.value = zspin.value
		if hex_mode:
			_apply_hex_opening()
		else:
			var body := view.selected_body if view != null else ""
			var face := view.selected_face if view != null else ""
			if body != "" and face != "" and not _hole_diameter_too_large(body, _hole_diameter.value):
				_commit_hole(body, face, _default_hole_position(body, face))
			else:
				_arm_hole_place(false)
		win.queue_free())
	btns.add_child(apply)
	add_child(win)
	win.close_requested.connect(func() -> void: win.queue_free())
	win.popup_centered()
	apply.grab_focus()


func _default_hole_position(body: String, face: String) -> Vector3:
	if face != "" and view != null:
		var mid: Variant = view.doc.face_midpoint(face)
		if mid is Vector3:
			return mid
		var face_bb: Dictionary = view.doc.measure_bbox(face)
		if not face_bb.is_empty():
			return (face_bb["min"] + face_bb["max"]) * 0.5
	if body != "" and view != null:
		var bb: Dictionary = view.doc.measure_bbox(body)
		if not bb.is_empty():
			var mn: Vector3 = bb["min"]
			var mx: Vector3 = bb["max"]
			return Vector3((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mx.z)
	return Vector3.ZERO


func _hex_af() -> float:
	return view._default_jaw_af() + _variable_number("clearance", 0.3) if view != null \
			else 10.3


func _variable_number(name: String, fallback: float) -> float:
	if view == null:
		return fallback
	for v in view.doc.list_variables():
		if str(v.get("name", "")).strip_edges() == name:
			var val = v.get("value", NAN)
			if typeof(val) == TYPE_FLOAT and not is_nan(val):
				return float(val)
			var parsed := str(v.get("expr", "")).to_float()
			if parsed != 0.0 or str(v.get("expr", "")).begins_with("0"):
				return parsed
	return fallback


func _arm_hole() -> void:
	var body := view.selected_body
	if body == "":
		status.emit("Hole: select a body")
		return
	var fid := view.feature_of_body(body)
	if fid == "":
		status.emit("Hole needs a timeline body")
		return
	_clear_hole_wizard()
	_pending = Pending.HOLE
	_pending_body = body
	_pending_face = view.selected_face
	_pending_fid = fid
	_pending_first = _pending_face
	status.emit("Hole: click a face (near corner → inset %.1f mm)" % _hole_inset.value)


func _arm_hole_wizard() -> void:
	var body := view.selected_body
	# Face-only selection still arms — first face click binds the body.
	if body == "" and view.selected_face != "":
		body = view._owner_body_of(view.selected_face) if view.has_method("_owner_body_of") else ""
	if body == "":
		_pending = Pending.HOLE_WIZARD
		_pending_body = ""
		_pending_face = ""
		_pending_fid = ""
		_hole_wizard_positions = PackedVector3Array()
		_hole_wizard_direction = Vector3.ZERO
		_sync_apply_holes_btn()
		status.emit("Hole Wizard: click a face (body is taken from the face)")
		return
	var fid := view.feature_of_body(body)
	if fid == "":
		status.emit("Hole Wizard needs a timeline body")
		return
	_pending = Pending.HOLE_WIZARD
	_pending_body = body
	_pending_face = view.selected_face
	_pending_fid = fid
	_pending_first = _pending_face
	_hole_wizard_positions = PackedVector3Array()
	_hole_wizard_direction = Vector3.ZERO
	if _hole_type != null and _hole_type.selected == 3:
		_hole_type.selected = 0
	if _hole_diameter != null and _hole_diameter.value <= 0.0:
		_hole_diameter.value = 6.0
	_sync_apply_holes_btn()
	_sync_hole_markers()
	visible = true
	_body_ops.visible = true
	if _apply_holes_btn != null:
		_apply_holes_btn.visible = true
		_scroll.ensure_control_visible(_apply_holes_btn)
	status.emit("Hole Wizard: click points on a face, then Apply holes / Enter")


func _clear_hole_wizard() -> void:
	_hole_wizard_positions = PackedVector3Array()
	_hole_wizard_direction = Vector3.ZERO
	_sync_apply_holes_btn()
	_sync_hole_markers()


func _sync_hole_markers() -> void:
	if interaction == null:
		return
	if _hole_wizard_positions.is_empty() and _pending != Pending.HOLE_WIZARD \
			and _pending != Pending.HOLE:
		interaction.clear_hole_markers()
		return
	interaction.set_hole_markers(_hole_wizard_positions, _hole_diameter.value)


func _sync_apply_holes_btn() -> void:
	if _apply_holes_btn != null:
		_apply_holes_btn.disabled = _hole_wizard_positions.is_empty()


func is_hole_wizard_armed() -> bool:
	return _pending == Pending.HOLE_WIZARD


func hole_wizard_point_count() -> int:
	return _hole_wizard_positions.size()


## True when a viewport click should be consumed for an armed geometry pick
## (Hole Wizard / Place hole / Fillet edges / …) instead of normal select_ray
## face-refine — which would clear accumulated edges.
func consumes_viewport_pick() -> bool:
	return _pending == Pending.HOLE_WIZARD or _pending == Pending.HOLE \
			or _pending == Pending.HEX_PLACE or _pending == Pending.HOLE_MOVE \
			or _pending == Pending.FILLET_EDGES or _pending == Pending.CHAMFER_EDGES \
			or _pending == Pending.LINEAR or _pending == Pending.CIRCULAR \
			or _pending == Pending.MIRROR \
			or _mirror_waiting_plane()


## Handle a consumed viewport pick. Returns true if the click was used.
## `shift` is Shift/Ctrl additive from the pointer (FilletPick.POLICY).
func handle_viewport_pick(body: String, face: String, point: Vector3,
		shift: bool = false) -> bool:
	if _pending == Pending.HOLE_WIZARD:
		_accumulate_hole_wizard_pick(body, face, point)
		return true
	if _pending == Pending.HEX_PLACE:
		_resolve_hex_place(body, face, point)
		return true
	if _pending == Pending.HOLE_MOVE:
		_finish_hole_move(body, face, point)
		return true
	if _pending == Pending.FILLET_EDGES or _pending == Pending.CHAMFER_EDGES:
		_accumulate_dressup_edge(body, point, face, shift)
		return true
	if _pending == Pending.HOLE or _pending == Pending.LINEAR \
			or _pending == Pending.CIRCULAR or _pending == Pending.MIRROR:
		_resolve_pending(body, face, point)
		return true
	return false


func _resolve_hex_place(body: String, face: String, point: Vector3) -> void:
	if body == "" and face == "":
		status.emit("Missed the solid — click a face")
		return
	if _pending_body == "" and body != "":
		_pending_body = body
		_pending_fid = view.feature_of_body(body)
	if face != "":
		_pending_face = face
		if body != "":
			_pending_body = body
			_pending_fid = view.feature_of_body(body)
	var target_body := _pending_body if _pending_body != "" else body
	var target_face := _pending_face if _pending_face != "" else face
	if target_face == "":
		status.emit("Hex: click a face, then a point")
		return
	if target_body == "":
		status.emit("Hex: need a body")
		return
	if _hole_type != null:
		_hole_type.selected = 3
	var position := _hole_place_position(target_body, target_face, point)
	_pending = Pending.NONE
	if _commit_hole(target_body, target_face, position):
		_hole_place_face = target_face
		status.emit("Hex opening AF = jaw_af+clearance — click pocket to edit, then face to move")
		# Do not auto-arm HOLE_MOVE — that stole the next pocket click and
		# dropped the axis to mid-thickness (blind 1.5 mm pocket).

func _hole_move_position(hole_fid: String, body: String, point: Vector3) -> Vector3:
	var raw := ""
	for f in view.doc.graph_features():
		if str(f.get("id")) == hole_fid:
			raw = str(f.get("params", "{}"))
			break
	var p = JSON.parse_string(raw)
	if typeof(p) != TYPE_DICTIONARY:
		return point
	var pos := point
	if p.has("position"):
		var arr = p["position"]
		if typeof(arr) == TYPE_ARRAY and arr.size() >= 3:
			pos = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	var dir := Vector3(0, 0, -1)
	if p.has("direction"):
		var darr = p["direction"]
		if typeof(darr) == TYPE_ARRAY and darr.size() >= 3:
			dir = Vector3(float(darr[0]), float(darr[1]), float(darr[2]))
	if dir.length_squared() < 1e-12:
		dir = Vector3(0, 0, -1)
	dir = dir.normalized()
	# Entry plane normal is opposite the drill direction (outward).
	var n := -dir
	var face := str(p.get("face", ""))
	if face == "" and _hole_place_face != "":
		face = _hole_place_face
	# Prefer stamped face midpoint as plane origin; else current hole position.
	var plane_origin := pos
	if face != "" and view != null:
		var fm: Variant = view.doc.face_midpoint(face)
		if fm is Vector3:
			plane_origin = fm as Vector3
		var fn: Vector3 = view.face_normal(body, face)
		if fn.length_squared() > 1e-12:
			n = fn.normalized()
	# Project click onto entry plane.
	var rel := point - plane_origin
	var on_plane: Vector3 = point - n * rel.dot(n)
	var htype := str(p.get("type", "simple"))
	var af: float = _hole_diameter.value
	var diam_v = p.get("diameter", af)
	if typeof(diam_v) == TYPE_FLOAT or typeof(diam_v) == TYPE_INT:
		af = float(diam_v)
	elif htype == "hex":
		af = _hex_af()
	var margin := 0.5
	if htype == "hex":
		margin = af / sqrt(3.0) + 0.5
	else:
		margin = af * 0.5 + 0.5
	if face != "":
		return _clamp_point_on_face(body, face, on_plane, margin)
	# No face id — clamp in body AABB on the entry plane (axis coord from plane_origin).
	var bb: Dictionary = view.doc.measure_bbox(body)
	if bb.is_empty():
		return on_plane
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var mid: Vector3 = (mn + mx) * 0.5
	var ref := Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var u := n.cross(ref).normalized()
	var v := n.cross(u).normalized()
	var u_min := INF
	var u_max := -INF
	var v_min := INF
	var v_max := -INF
	for x in [mn.x, mx.x]:
		for y in [mn.y, mx.y]:
			for z in [mn.z, mx.z]:
				var c := Vector3(x, y, z) - mid
				c -= n * c.dot(n)
				u_min = minf(u_min, c.dot(u))
				u_max = maxf(u_max, c.dot(u))
				v_min = minf(v_min, c.dot(v))
				v_max = maxf(v_max, c.dot(v))
	var r := on_plane - mid
	r -= n * r.dot(n)
	var pu := clampf(r.dot(u), u_min + margin, u_max - margin)
	var pv := clampf(r.dot(v), v_min + margin, v_max - margin)
	# Lock axis coordinate to the entry plane (not body mid).
	var axis_d := (plane_origin - mid).dot(n)
	return mid + u * pu + v * pv + n * axis_d


func _finish_hole_move(body: String, face: String, point: Vector3) -> void:
	if _hole_move_fid == "":
		_pending = Pending.NONE
		return
	var target_body := body if body != "" else _pending_body
	if target_body == "":
		# Infer body from hole target feature.
		for f in view.doc.graph_features():
			if str(f.get("id")) == _hole_move_fid:
				var hp = JSON.parse_string(str(f.get("params", "{}")))
				if hp is Dictionary:
					var tf := str(hp.get("target", ""))
					target_body = view.body_of_feature(tf)
				break
	if target_body == "":
		status.emit("Hole move cancelled")
		_pending = Pending.NONE
		_hole_move_fid = ""
		return
	var position := _hole_move_position(_hole_move_fid, target_body, point)
	var moved_fid := _hole_move_fid
	_set_hole_position(moved_fid, position)
	_pending = Pending.NONE
	_hole_move_fid = ""
	status.emit("Hole moved to (%.1f, %.1f, %.1f)" % [position.x, position.y, position.z])
	# Keep the hex/hole editor up; allow another relocate click.
	show_hole_feature(moved_fid)


func _set_hole_position(hole_fid: String, position: Vector3) -> bool:
	var raw := ""
	for f in view.doc.graph_features():
		if str(f.get("id")) == hole_fid:
			raw = str(f.get("params", "{}"))
			break
	var p = JSON.parse_string(raw)
	if typeof(p) != TYPE_DICTIONARY:
		return false
	p["position"] = [position.x, position.y, position.z]
	if view.doc.graph_set_params(hole_fid, JSON.stringify(p)):
		view.graph_changed()
		if interaction != null:
			interaction.set_hole_markers(PackedVector3Array([position]), _hole_diameter.value)
		return true
	return false


func pending_kind() -> int:
	return int(_pending)


func is_pending() -> bool:
	return _pending != Pending.NONE


## File → New / Open: drop fillet / hole / pattern picks so the next document
## does not inherit an armed Modify tool or a leftover Radius spin.
func reset_document_session() -> void:
	if not SessionState.is_running():
		SessionState.reset(SessionState.effective_reason(SessionState.Reason.NEW)); return
	cancel_pending_pick()
	_pending = Pending.NONE
	_pending_first = ""
	_pending_body = ""
	_pending_face = ""
	_pending_fid = ""
	_dressup_from_face = false
	_hole_move_fid = ""
	_selected_hole_fid = ""
	_clear_hole_wizard()
	if _radius_spin != null:
		_radius_spin.set_meta("_sx_arrow_press", false)
	_sync_dressup_row()
	dressup_armed_changed.emit(false, true)


## Cancel Hole Wizard (or any armed pending pick). Returns true if something was armed.
func cancel_pending_pick() -> bool:
	# An open hole editor is not its own Esc layer — one Esc clears the
	# selection (and the editor with it). Only an armed pick consumes Esc.
	if _mirror_features != null and _mirror_features.collecting():
		_mirror_features.cancel()
		_pending = Pending.NONE
		return true
	if _pending == Pending.NONE:
		return false
	var was_wizard := _pending == Pending.HOLE_WIZARD
	var was_fillet := _pending == Pending.FILLET_EDGES
	var was_dress := was_fillet or _pending == Pending.CHAMFER_EDGES
	var was_place := _pending == Pending.HEX_PLACE or _pending == Pending.HOLE \
			or _pending == Pending.HOLE_MOVE
	var had_hole := _selected_hole_fid != ""
	_pending = Pending.NONE
	_hole_move_fid = ""
	_selected_hole_fid = ""
	_clear_hole_wizard()
	if was_dress:
		if view.selected_body != "" and (view.selected_edges.size() > 0 or view.selected_edge != ""):
			view.select_entity(view.selected_body, "")
		_dressup_from_face = false
		if _radius_spin != null:
			_radius_spin.set_meta("_sx_arrow_press", false)
		_sync_dressup_row()
		dressup_armed_changed.emit(false, was_fillet)
	if was_wizard:
		status.emit("Hole Wizard cancelled")
	elif was_dress:
		status.emit("Edge pick cancelled")
	elif was_place:
		status.emit("Place cancelled")
	elif had_hole:
		status.emit("Hole edit cleared")
	else:
		status.emit("Cancelled")
	return true


func _accumulate_hole_wizard_pick(body: String, face: String, point: Vector3) -> void:
	# First face click may bind the body when Wizard was armed with empty selection.
	if _pending_body == "" and body != "":
		_pending_body = body
		_pending_fid = view.feature_of_body(body)
		if view.selected_body == "":
			view.select_entity(body, face)
	var target_body := _pending_body
	var target_face := face if face != "" else _pending_face
	if target_body == "":
		status.emit("Hole Wizard: click a face on a body")
		return
	if body != "" and body != target_body:
		status.emit("Hole Wizard: pick the same body (or Apply holes / Esc)")
		return
	if target_face == "":
		status.emit("Hole Wizard: need a face")
		return
	var position := _hole_place_position(target_body, target_face, point)
	_pending_face = target_face
	if _hole_wizard_direction.length_squared() < 1e-12:
		var outward: Vector3 = view.face_normal(target_body, target_face)
		if outward.length_squared() > 1e-12:
			_hole_wizard_direction = -outward.normalized()
		else:
			_hole_wizard_direction = Vector3(0, 0, -1)
	_hole_wizard_positions.append(position)
	_sync_apply_holes_btn()
	_sync_hole_markers()
	status.emit("Hole Wizard: %d point(s) — click more, Apply holes / Enter, Esc cancel" %
			_hole_wizard_positions.size())


func _apply_hole_wizard() -> bool:
	if _pending != Pending.HOLE_WIZARD and _hole_wizard_positions.is_empty():
		status.emit("Hole Wizard: arm first (Hole Wizard…), then click points")
		return false
	if _hole_wizard_positions.is_empty():
		status.emit("Hole Wizard: click at least one point")
		return false
	# Re-resolve body/fid after dress-ups — stale pending_fid breaks commit.
	var body := _pending_body if _pending_body != "" else view.selected_body
	if body == "" and view != null:
		body = view.selected_body
	var face := _pending_face if _pending_face != "" else view.selected_face
	_pending_body = body
	_pending_face = face
	_pending_fid = view.feature_of_body(body) if view != null else ""
	var ok := _commit_holes(body, face, _hole_wizard_positions, _hole_wizard_direction)
	if ok:
		_pending = Pending.NONE
		_clear_hole_wizard()
	else:
		# Keep points + armed state so Enter can retry after fixing Ø / type.
		_pending = Pending.HOLE_WIZARD
		_sync_apply_holes_btn()
	return ok


## Viewport Enter must apply this op, not repeat last / finish-sketch Extrude.
func waiting_enter() -> bool:
	return _pending == Pending.FILLET_EDGES \
			or _pending == Pending.CHAMFER_EDGES \
			or _pending == Pending.HOLE_WIZARD


## Enter commits Hole Wizard when armed; returns true if handled.
func try_commit_pending() -> bool:
	if _pending == Pending.HOLE_WIZARD:
		return _apply_hole_wizard()
	if _pending == Pending.FILLET_EDGES or _pending == Pending.CHAMFER_EDGES:
		return _commit_armed_dressup()
	return false


## Enter inside the strip / panel Radius field. Commits the number the caller
## already pushed and leaves the pick armed, edges included. Applying is Enter
## with the viewport focused (`try_commit_pending`), not this field.
func commit_radius_field_enter() -> bool:
	if _pending != Pending.FILLET_EDGES and _pending != Pending.CHAMFER_EDGES:
		return false
	_emit_armed_dressup_status()
	return true


func _commit_holes(body: String, face: String, positions: PackedVector3Array,
		direction: Vector3) -> bool:
	if view == null or body == "":
		status.emit("Hole Wizard needs a timeline body and points")
		return false
	var target_fid := view.feature_of_body(body)
	if target_fid == "" or positions.is_empty():
		status.emit("Hole Wizard needs a timeline body and points")
		return false
	var dir := direction
	if dir.length_squared() < 1e-12:
		var outward: Vector3 = view.face_normal(body, face) if face != "" else Vector3.ZERO
		if outward.length_squared() > 1e-12:
			dir = -outward.normalized()
		else:
			dir = Vector3(0, 0, -1)
	var d: float = _hole_diameter.value if _hole_diameter != null else 6.0
	if d <= 0.0:
		d = 6.0
	var depth: float = _hole_depth.value if _hole_depth != null else 0.0
	var type_names := ["simple", "counterbore", "countersink", "hex"]
	var idx: int = _hole_type.selected if _hole_type != null else 0
	# Bolt-circle wizard defaults to simple round holes unless the user picked Hex.
	var htype: String = type_names[clampi(idx, 0, type_names.size() - 1)]
	var hole_fid: String = view.doc.graph_add_holes(
		target_fid, htype, positions, dir, d, depth,
		1.6 * d, 0.5 * d, 2.0 * d, 90.0)
	if hole_fid != "":
		_stamp_hole_expressions(hole_fid, htype, d, _pending_face)
		view.graph_changed()
		status.emit("Hole Wizard: %d × Ø%.1f" % [positions.size(), d])
		_open_last_feature("hole")
		return true
	var why := ""
	if view.doc.has_method("last_graph_error"):
		why = str(view.doc.last_graph_error())
	if why == "":
		why = "cut rejected (Ø too large or bad points?)"
	status.emit("Hole Wizard failed — %s" % why)
	return false


func _commit_hole(body: String, face: String, position: Vector3) -> bool:
	var target_fid := view.feature_of_body(body)
	if target_fid == "":
		status.emit("Hole needs a timeline body")
		return false
	var outward: Vector3 = view.face_normal(body, face)
	var direction: Vector3
	if outward.length_squared() > 1e-12:
		direction = -outward.normalized()
	else:
		var body_bb: Dictionary = view.doc.measure_bbox(body)
		if body_bb.is_empty():
			status.emit("Hole failed (no body bbox)")
			return false
		var bmn: Vector3 = body_bb["min"]
		var bmx: Vector3 = body_bb["max"]
		var body_center := (bmn + bmx) * 0.5
		direction = (body_center - position).normalized()
	var d: float = _hole_diameter.value
	var depth: float = _hole_depth.value
	var type_names := ["simple", "counterbore", "countersink", "hex"]
	var idx: int = _hole_type.selected if _hole_type != null else 0
	var htype: String = type_names[clampi(idx, 0, type_names.size() - 1)]
	var hole_fid: String = view.doc.graph_add_hole(
		target_fid, htype, position, direction, d, depth,
		1.6 * d, 0.5 * d, 2.0 * d, 90.0)
	if hole_fid != "":
		_hole_place_face = face
		_stamp_hole_expressions(hole_fid, htype, d, face)
		view.graph_changed()
		status.emit("Hole Ø%.1f at (%.1f, %.1f, %.1f)" % [d, position.x, position.y, position.z])
		_open_last_feature("hole")
		return true
	status.emit("Hole failed")
	return false


func _stamp_hole_expressions(hole_fid: String, htype: String, nominal: float,
		face: String = "") -> void:
	var raw: String = ""
	for f in view.doc.graph_features():
		if f["id"] == hole_fid:
			raw = f["params"]
			break
	var params = JSON.parse_string(raw) if raw != "" else null
	if typeof(params) != TYPE_DICTIONARY:
		return
	if face != "":
		params["face"] = face
	elif _hole_place_face != "":
		params["face"] = _hole_place_face
	if htype == "hex":
		params["diameter"] = "=jaw_af+clearance"
	else:
		# Wave 6.2: circular holes track nominal + hole_compensation on regen.
		params["nominal"] = nominal
	# Prefer no-regen so this stamp does not create a second undo step on top
	# of graph_add_hole (one Undo must remove the hole entirely).
	if view.doc.has_method("graph_set_params_no_regen"):
		view.doc.graph_set_params_no_regen(hole_fid, JSON.stringify(params))
	else:
		view.doc.graph_set_params(hole_fid, JSON.stringify(params))
	if htype == "hex" and view.doc.has_method("graph_rename_no_undo"):
		# Timeline should say hex N, not hole N — same undo as the hole add.
		var n := 0
		for f in view.doc.graph_features():
			if str(f.get("type", "")) == "hole":
				n += 1
		view.doc.graph_rename_no_undo(hole_fid, "hex %d" % maxi(n, 1))
	elif htype == "hex" and view.doc.has_method("graph_rename"):
		var n2 := 0
		for f in view.doc.graph_features():
			if str(f.get("type", "")) == "hole":
				n2 += 1
		view.doc.graph_rename(hole_fid, "hex %d" % maxi(n2, 1))


# --- two-target / precision-pick ops: arm, then click ---


func _dressup_radius_refused() -> bool:
	if view == null or view.doc == null or not view.doc.has_method("last_graph_error"):
		return false
	var why := str(view.doc.last_graph_error())
	return why.contains("limit ") or why.contains("fillet failed") or why.contains("chamfer failed")


func _consume_offered_edge(body: String) -> bool:
	if view == null or not view.has_method("take_offered_edge"):
		return false
	var edge := str(view.take_offered_edge())
	if edge == "":
		return false
	if body == "":
		body = _pending_body if _pending_body != "" else view.selected_body
	if body == "":
		return false
	_toggle_dressup_edge(body, edge)
	return true


func _accumulate_dressup_edge(body: String, point: Vector3, face: String = "",
		shift: bool = false) -> void:
	if body == "" or view == null:
		return
	if _pending != Pending.FILLET_EDGES and _pending != Pending.CHAMFER_EDGES:
		return
	if _consume_offered_edge(body):
		return
	if _pending_body != "" and body != _pending_body:
		status.emit("Fillet/Chamfer: pick edges on the same body")
		return
	# Resolve an edge hit with the same bands as before. Face vs edge when the
	# pointer is ambiguous is FilletPick.POLICY (Shift+face adds the loop).
	var cam := _dressup_camera()
	var first_pick := not _dressup_has_edges()
	var edge := ""
	if first_pick:
		var screen_edge := ""
		if cam != null:
			screen_edge = view.edge_near_screen(body, cam, view.model_to_screen(cam, point), _dressup_first_pick_band_px(cam))
		if screen_edge != "":
			var near3 := view.edge_near_point(body, point, 2.5, cam)
			edge = near3 if near3 != "" else screen_edge
	else:
		edge = view.edge_near_point(body, point, 2.5, cam)
		if edge == "" and face != "" and cam != null:
			edge = view.edge_near_screen(body, cam, view.model_to_screen(cam, point), DRESSUP_SNAP_PX)
	if edge == "" and face == "":
		edge = view.edge_near_point(body, point, 12.0, cam)
	var circular := edge != "" and FilletSets.circular(view.doc, body, str(edge))
	var kind := FilletPick.hit_kind(str(edge), face, circular, shift)
	# Press+release is two picks. After take_face, a linear seam on the
	# cylinder wall must not join the annulus loop (A22 10 mm vertical).
	if _dressup_from_face and not shift:
		return
	if kind == "edge":
		edge = _prefer_selected_dressup_edge(body, str(edge), point)
		_toggle_dressup_edge(body, edge)
		return
	if kind != "face":
		status.emit("No edge near click — zoom in or click closer to an edge")
		return
	var action := FilletPick.decide(first_pick, shift, "face")
	match action:
		"take_face":
			_add_dressup_face(body, face)
		"add_face":
			_merge_dressup_face(body, face)
		"refuse_face":
			status.emit(FilletPick.REFUSE_FACE)
		_:
			status.emit(FilletPick.REFUSE_FACE)


const DRESSUP_SNAP_PX := 14.0
const DRESSUP_FIRST_PICK_EDGE_PX := 12.0
## World width of the first-pick edge band. A 5 mm slot floor framed at
## 1280×800 is only about 12 px from its rim, so a fixed 12 px band selects
## the rim instead of the face loop. Cap the band at 2 mm (and at 12 px).
const DRESSUP_FIRST_PICK_EDGE_MM := 2.0
const DRESSUP_SILHOUETTE_PX := 10.0
## Re-click of a picked edge: the face-hit can sit a few mm inward, and a
## same-length twin can be slightly closer. Stay on the picked edge when it
## is still nearby and within slack of the nearest resolved id.
const DRESSUP_TOGGLE_MAX_MM := 6.0
const DRESSUP_TOGGLE_SLACK_MM := 1.5


func _dressup_camera() -> Camera3D:
	if view == null or not view.is_inside_tree():
		return null
	return view.get_viewport().get_camera_3d()


## First click: an edge wins only inside this band. High zoom stays at 12 px
## so a corner still arms the vertical. Zoom-extents on a small window shrinks
## the band to 2 mm so the middle of a narrow floor stays a face loop.
func _dressup_first_pick_band_px(cam: Camera3D) -> float:
	var band := DRESSUP_FIRST_PICK_EDGE_PX
	if cam != null and cam.has_method("pixels_per_mm_at_pivot"):
		var ppm := float(cam.pixels_per_mm_at_pivot())
		if ppm > 0.05:
			band = minf(band, maxf(3.0, DRESSUP_FIRST_PICK_EDGE_MM * ppm))
	return band


func _dressup_has_edges() -> bool:
	return not view.selected_edges.is_empty() or view.selected_edge != ""


## A press that missed the solid while a pick is armed. Never clears the set:
## an edge seen edge-on within DRESSUP_SILHOUETTE_PX of the press is toggled,
## anything else is a named miss.
func handle_viewport_miss(screen: Vector2, camera: Camera3D) -> void:
	if _mirror_waiting_plane() and camera != null and view != null:
		var origin: Vector3 = camera.project_ray_origin(screen)
		var dir: Vector3 = camera.project_ray_normal(screen)
		var datum := OriginPlanes.ray_hit(view, origin, dir)
		if datum != "" and try_mirror_datum(datum):
			return
	var body := _pending_body if _pending_body != "" else view.selected_body
	if (_pending == Pending.FILLET_EDGES or _pending == Pending.CHAMFER_EDGES) \
			and _consume_offered_edge(body):
		return
	if (_pending == Pending.FILLET_EDGES or _pending == Pending.CHAMFER_EDGES) \
			and body != "" and camera != null:
		var edge := view.edge_near_screen(body, camera, screen, DRESSUP_SILHOUETTE_PX)
		if edge != "":
			edge = _prefer_selected_dressup_edge_screen(body, str(edge), camera, screen)
			_toggle_dressup_edge(body, edge)
			return
	status.emit("Missed the solid — click a face or edge")


## When `resolved` is a same-length twin of a picked edge (or the click is
## still on a picked edge), return that picked id so toggle-off wins.
func _prefer_selected_dressup_edge(body: String, resolved: String, point: Vector3) -> String:
	var want := str(resolved)
	var picked := _selected_dressup_ids()
	if picked.is_empty():
		return want
	for id in picked:
		if id == want or view.edges_share_geometry(body, id, want):
			return id
	if want == "" or not view.has_method("edge_distance_to_point"):
		return want
	var d_new := view.edge_distance_to_point(body, want, point)
	var best_id := ""
	var best_d := INF
	for id in picked:
		var d: float = view.edge_distance_to_point(body, id, point)
		if d < best_d:
			best_d = d
			best_id = id
	if best_id != "" and best_d <= DRESSUP_TOGGLE_MAX_MM \
			and best_d <= d_new + DRESSUP_TOGGLE_SLACK_MM:
		return best_id
	return want


func _prefer_selected_dressup_edge_screen(body: String, resolved: String,
		camera: Camera3D, screen: Vector2) -> String:
	var want := str(resolved)
	var picked := _selected_dressup_ids()
	if picked.is_empty() or camera == null or not view.has_method("edge_screen_distance"):
		return want
	for id in picked:
		if id == want or view.edges_share_geometry(body, id, want):
			return id
	var d_new: float = view.edge_screen_distance(body, want, camera, screen)
	var best_id := ""
	var best_d := INF
	for id in picked:
		var d: float = view.edge_screen_distance(body, id, camera, screen)
		if d < best_d:
			best_d = d
			best_id = id
	if best_id != "" and best_d <= DRESSUP_SILHOUETTE_PX \
			and best_d <= d_new + 8.0:
		# Same pixel, but the picked edge is the hidden twin. Keep the visible one.
		if view.has_method("edge_camera_distance") \
				and view.edge_camera_distance(body, best_id, camera) \
				> view.edge_camera_distance(body, want, camera) + 1.0:
			return want
		return best_id
	return want


func _selected_dressup_ids() -> Array[String]:
	var ids: Array[String] = []
	for e in view.selected_edges:
		var s := str(e)
		if s != "" and not ids.has(s):
			ids.append(s)
	var primary := str(view.selected_edge)
	if primary != "" and not ids.has(primary):
		ids.append(primary)
	return ids


## Add `edge` to the armed set, or remove it when it is already there. Does not
## go through select_ray (face refine would clear the edge set).
func _toggle_dressup_edge(body: String, edge: String) -> void:
	var want := str(edge)
	var existing := ""
	for id in _selected_dressup_ids():
		if id == want or view.edges_share_geometry(body, id, want):
			existing = id
			break
	if existing != "":
		var gone := _edge_length_kind(body, existing)
		var kept: Array[String] = []
		for e in view.selected_edges:
			var s := str(e)
			if s != existing and not view.edges_share_geometry(body, s, existing):
				kept.append(s)
		view.selected_edges = kept
		if str(view.selected_edge) == existing or str(view.selected_edge) == want:
			view.selected_edge = kept[0] if not kept.is_empty() else ""
		if kept.is_empty():
			view.selected_edge = ""
		view._highlight_edge()
		view.selection_changed.emit(view.selected_body, view.selected_face)
		_dressup_from_face = false
		status.emit(_dressup_pick_status() + " — removed " + gone)
		return
	elif view.selected_edges.is_empty() and view.selected_edge == "":
		view.select_edge(body, want)
	else:
		if not _selected_dressup_ids().has(want):
			view.selected_edges.append(want)
		view.selected_edge = want
		view.selected_body = body
		view.selected_face = ""
		view._highlight_edge()
		view.selection_changed.emit(view.selected_body, view.selected_face)
	_dressup_from_face = false
	status.emit(_dressup_pick_status())


func _edge_length_kind(body: String, edge_id: String) -> String:
	var length := float(view.doc.measure_edge_length(edge_id))
	var dir := view.edge_direction(body, edge_id)
	var kind := "line"
	if absf(dir.z) >= 0.95 and absf(dir.x) < 0.2 and absf(dir.y) < 0.2:
		kind = "vertical"
	else:
		# A closed circle has no first→last direction. That is an arc, not a line.
		var pts: PackedVector3Array = view.doc.get_edge_lines(body).get(edge_id, PackedVector3Array())
		var chord := length
		if pts.size() >= 2:
			chord = pts[0].distance_to(pts[pts.size() - 1])
		if length > 0.5 and chord < length * 0.95:
			kind = "arc"
	return "%.1f mm %s" % [length, kind]


func _dressup_pick_status() -> String:
	var kind := "Fillet" if _pending == Pending.FILLET_EDGES else "Chamfer"
	var ids: Array = []
	for e in view.selected_edges:
		ids.append(str(e))
	if ids.is_empty() and view.selected_edge != "":
		ids.append(view.selected_edge)
	var parts: PackedStringArray = PackedStringArray()
	for id in ids:
		parts.append(_edge_length_kind(view.selected_body, str(id)))
	var listed := ", ".join(parts)
	if listed == "":
		listed = "none"
	return "%s: %d edge(s) — %s — click more, Enter to apply, Esc cancel" % [kind, ids.size(), listed]


func _add_dressup_face(body: String, face: String) -> void:
	var edges := FilletSets.edges_of_face(view.doc, body, face)
	if edges.is_empty():
		status.emit("Fillet: that face has no edges")
		return
	var arr: Array[String] = []
	for e in edges:
		arr.append(str(e))
	view.selected_edges = arr
	view.selected_edge = arr[0]
	view.selected_body = body
	view.selected_face = ""
	view._highlight_edge()
	view.selection_changed.emit(view.selected_body, view.selected_face)
	_dressup_from_face = true
	status.emit(_dressup_pick_status())


## Shift+face while edges are already armed: union the face loop into the set.
func _merge_dressup_face(body: String, face: String) -> void:
	var edges := FilletSets.edges_of_face(view.doc, body, face)
	if edges.is_empty():
		status.emit("Fillet: that face has no edges")
		return
	var have := {}
	for id in _selected_dressup_ids():
		have[str(id)] = true
	var arr: Array[String] = []
	for id in _selected_dressup_ids():
		arr.append(str(id))
	for e in edges:
		var s := str(e)
		if have.has(s):
			continue
		var twin := false
		for id in arr:
			if view.edges_share_geometry(body, id, s):
				twin = true
				break
		if twin:
			continue
		arr.append(s)
		have[s] = true
	view.selected_edges = arr
	view.selected_edge = arr[0] if not arr.is_empty() else ""
	view.selected_body = body
	view.selected_face = ""
	view._highlight_edge()
	view.selection_changed.emit(view.selected_body, view.selected_face)
	_dressup_from_face = false
	status.emit(_dressup_pick_status())


func _arm_boolean(op: String) -> void:
	if view.selected_body == "":
		return
	_boolean_op = op
	_pending = Pending.BOOLEAN
	_pending_first = view.selected_body
	status.emit("%s: click the tool body" % op.capitalize())


func _arm_measure() -> void:
	var first := view.selected_face if view.selected_face != "" else view.selected_body
	if first == "":
		return
	_pending = Pending.MEASURE
	_pending_first = first
	status.emit("Measure: click the other body/face")


func _arm_linear() -> void:
	var body := view.selected_body
	if body == "":
		return
	_pending = Pending.LINEAR
	_pending_body = body
	_pending_fid = view.feature_of_body(body)
	_pending_first = body
	status.emit("Linear pattern: click an edge for direction")


func _arm_circular() -> void:
	var body := view.selected_body
	if body == "":
		return
	_pending = Pending.CIRCULAR
	_pending_body = body
	_pending_fid = view.feature_of_body(body)
	_pending_first = body
	status.emit("Circular pattern: click an edge or face for the axis")


func _arm_mirror() -> void:
	var body := view.selected_body
	if body == "":
		return
	if _mirror_features != null and _mirror_features.collecting():
		_pending = Pending.MIRROR
		_pending_body = _mirror_features.body_id if _mirror_features.body_id != "" else body
		status.emit(str(_MirrorFeatures.HINTS["arm"]))
		return
	_pending = Pending.MIRROR
	_pending_body = body
	_pending_fid = view.feature_of_body(body)
	_pending_first = body
	status.emit("Mirror: click a planar face for the mirror plane")


func _arm_mirror_features() -> void:
	var body := _mirror_target_body()
	if body == "":
		status.emit(str(_MirrorFeatures.REFUSALS["body"]))
		return
	_ensure_mirror_ui()
	_bind_mirror_timeline()
	_mirror_features.arm(body)
	_pending = Pending.MIRROR
	_pending_body = body
	_pending_fid = view.feature_of_body(body)
	_pending_first = body


func _mirror_target_body() -> String:
	if view.selected_body != "":
		return view.selected_body
	if view.doc == null or not view.doc.has_method("body_ids"):
		return ""
	var ids: PackedStringArray = view.doc.body_ids()
	return str(ids[0]) if ids.size() == 1 else ""


func _ensure_mirror_ui() -> void:
	if _mirror_features == null:
		_mirror_features = _MirrorFeatures.new()
		_mirror_features.status = func(t: String) -> void: status.emit(t)
		_mirror_features.apply = _apply_feature_mirror
		_mirror_features.add_current = _add_timeline_to_mirror
		_mirror_features.on_plane_arm = func() -> void:
			_pending = Pending.MIRROR
		_mirror_features.on_live = func(live: bool) -> void:
			if timeline_panel == null:
				return
			if live:
				timeline_panel.begin_collect()
			else:
				timeline_panel.end_collect()
	if _mirror_features.panel != null:
		return
	_mirror_features.build(_mirror_chrome_host())


func _mirror_chrome_host() -> Node:
	var ui := _ui_layer()
	if ui == null:
		return self
	var host := ui.get_node_or_null("MirrorChromeHost") as Control
	if host != null:
		return host
	host = Control.new()
	host.name = "MirrorChromeHost"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(host)
	return host


func _ui_layer() -> Node:
	var n: Node = self
	while n != null:
		if n.name == "UI":
			return n
		n = n.get_parent()
	return null


func _bind_mirror_timeline() -> void:
	if timeline_panel == null:
		return
	if not timeline_panel.feature_clicked.is_connected(_on_timeline_feature_clicked):
		timeline_panel.feature_clicked.connect(_on_timeline_feature_clicked)


func _on_timeline_feature_clicked(fid: String, _additive: bool) -> void:
	if _mirror_features != null and _mirror_features.collecting():
		_mirror_features.add(fid)


func _add_timeline_to_mirror() -> void:
	if _mirror_features == null or timeline_panel == null:
		return
	for fid in timeline_panel.selected_feature_ids():
		_mirror_features.add(str(fid))


func _apply_feature_mirror(body: String, plane_point: Vector3, plane_normal: Vector3,
		sources: PackedStringArray) -> void:
	_pending = Pending.NONE
	_do_mirror(body, plane_point, plane_normal, sources)


func _resolve_pending(body: String, face: String, point: Vector3) -> void:
	var mode := _pending
	_pending = Pending.NONE
	match mode:
		Pending.BOOLEAN:
			if body == "" or body == _pending_first:
				status.emit("Boolean cancelled")
				return
			if view.boolean_bodies(_pending_first, body, _boolean_op):
				view.select_entity(_pending_first, "")
				status.emit("Boolean %s applied" % _boolean_op)
				_note_op_ok()
			else:
				status.emit("Boolean %s failed" % _boolean_op)
				_note_op_fail("boolean", [_pending_first, body])
		Pending.MEASURE:
			var second := face if face != "" else body
			if second == "" or second == _pending_first:
				status.emit("Cancelled")
				return
			var r: Dictionary = view.doc.measure_distance(_pending_first, second)
			if r.is_empty():
				status.emit("Measure failed")
			else:
				status.emit("Distance: %.2f mm" % r["distance"])
		Pending.HOLE:
			_resolve_hole_pick(body, face, point)
		Pending.LINEAR:
			_resolve_linear_pick(body, face)
		Pending.CIRCULAR:
			_resolve_circular_pick(body, face)
		Pending.MIRROR:
			_resolve_mirror_pick(body, face)


func _resolve_hole_pick(body: String, face: String, point: Vector3) -> void:
	var target_body := _pending_body
	var target_face := face if face != "" else _pending_face
	if body != "" and body != target_body and target_body != "":
		# Allow drilling into another face of the same body only.
		status.emit("Hole cancelled (pick the same body)")
		return
	if target_body == "" and body != "":
		target_body = body
	if target_face == "":
		status.emit("Hole cancelled (need a face)")
		return
	var position := _hole_place_position(target_body, target_face, point)
	if _commit_hole(target_body, target_face, position):
		_hole_place_face = target_face
		# No auto-arm move — click pocket to edit / relocate deliberately.


## Resolve click → drill point. Hex clamps so the opening stays fully on-face.
func _hole_place_position(body: String, face: String, point: Vector3) -> Vector3:
	var raw_on_face: Dictionary = view.doc.closest_point_on(face, point)
	var raw: Vector3 = raw_on_face["point_b"] if not raw_on_face.is_empty() else point
	var hex_mode := _pending == Pending.HEX_PLACE \
			or (_hole_type != null and _hole_type.selected == 3)
	# Hex: prefer the clicked point; only soft-snap when well inside the face.
	# Aggressive edge/corner magnets were pulling AF-sized hexes into notches.
	if hex_mode:
		var af: float = _hole_diameter.value
		var R: float = af / sqrt(3.0)
		var margin: float = R + 0.5
		return _clamp_point_on_face(body, face, raw, margin)
	var snap: Vector3 = view.closest_measure_snap(body, point)
	var snap_tol := maxf(HOLE_SNAP_MM, maxf(_hole_diameter.value * 0.75, _hole_inset.value * 0.5))
	if point.distance_to(snap) > snap_tol:
		return raw
	if _is_corner_snap(body, snap):
		var inset_pt := _inset_from_corner(body, face, snap, _hole_inset.value)
		var on_face: Dictionary = view.doc.closest_point_on(face, inset_pt)
		return on_face["point_b"] if not on_face.is_empty() else inset_pt
	var mid_on_face: Dictionary = view.doc.closest_point_on(face, snap)
	return mid_on_face["point_b"] if not mid_on_face.is_empty() else snap


## After jaw_af changes, pull every hex back onto its face with the same
## margin as place (AF/√3 + 0.5). Returns false when a face cannot hold the
## hex: the variable write is undone and last_graph_error is set so the
## notch is not kept.
func reclamp_hex_openings() -> bool:
	if view == null or view.doc == null:
		return true
	var holes: Array = []
	for f in view.doc.graph_features():
		if str(f.get("type", "")) != "hole":
			continue
		var hp = JSON.parse_string(str(f.get("params", "{}")))
		if typeof(hp) != TYPE_DICTIONARY or str(hp.get("type", "")) != "hex":
			continue
		holes.append({"fid": str(f.get("id", "")), "params": hp})
	if holes.is_empty():
		return true
	for h in holes:
		if not _hex_opening_fits(h["params"]):
			_reject_hex_that_does_not_fit(str(h["fid"]))
			return false
	for h in holes:
		var hp: Dictionary = h["params"]
		var fid := str(h["fid"])
		if not hp.has("position"):
			continue
		var arr = hp["position"]
		if typeof(arr) != TYPE_ARRAY or arr.size() < 3:
			continue
		var pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		var af := view.evaluated_param_number(hp.get("diameter", 10.0), 10.0)
		var margin := af / sqrt(3.0) + 0.5
		var body := view.body_of_feature(str(hp.get("target", "")))
		var face := str(hp.get("face", _hole_place_face))
		var clamped := _clamp_point_on_face(body, face, pos, margin)
		if clamped.distance_to(pos) <= 0.05:
			continue
		hp["position"] = [clamped.x, clamped.y, clamped.z]
		if not view.doc.graph_set_params(fid, JSON.stringify(hp)):
			var err := str(view.doc.last_graph_error()) if view.doc.has_method("last_graph_error") else ""
			status.emit("Hex reclamp failed%s" % ((" — " + err) if err != "" else ""))
			return false
		view.graph_changed()
	return true


func _hex_opening_fits(hp: Dictionary) -> bool:
	var af := view.evaluated_param_number(hp.get("diameter", 10.0), 10.0)
	var need := 2.0 * af / sqrt(3.0)
	var body := view.body_of_feature(str(hp.get("target", "")))
	var face := str(hp.get("face", ""))
	var n := view.face_normal(body, face) if face != "" else Vector3.ZERO
	if n.length_squared() < 1e-12 and hp.has("direction"):
		var darr = hp["direction"]
		if typeof(darr) == TYPE_ARRAY and darr.size() >= 3:
			n = Vector3(float(darr[0]), float(darr[1]), float(darr[2]))
	if n.length_squared() < 1e-12:
		return true
	n = n.normalized()
	# Body AABB, not the trimmed face: a notch must not shrink the fit test.
	var bb: Dictionary = view.doc.measure_bbox(body)
	if bb.is_empty():
		return true
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var span := _uv_spans(n, mn, mx)
	return span.x + 0.05 >= need and span.y + 0.05 >= need


func _uv_spans(n: Vector3, mn: Vector3, mx: Vector3) -> Vector2:
	var ref := Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var u := n.cross(ref).normalized()
	var v := n.cross(u).normalized()
	var mid: Vector3 = (mn + mx) * 0.5
	var u_min := INF
	var u_max := -INF
	var v_min := INF
	var v_max := -INF
	for x in [mn.x, mx.x]:
		for y in [mn.y, mx.y]:
			for z in [mn.z, mx.z]:
				var c := Vector3(x, y, z) - mid
				c -= n * c.dot(n)
				u_min = minf(u_min, c.dot(u))
				u_max = maxf(u_max, c.dot(u))
				v_min = minf(v_min, c.dot(v))
				v_max = maxf(v_max, c.dot(v))
	return Vector2(u_max - u_min, v_max - v_min)


func _reject_hex_that_does_not_fit(fid: String) -> void:
	if view.doc.can_undo():
		view.undo()
	var raw := ""
	for f in view.doc.graph_features():
		if str(f.get("id")) == fid:
			raw = str(f.get("params", "{}"))
			break
	var p = JSON.parse_string(raw) if raw != "" else null
	if typeof(p) != TYPE_DICTIONARY:
		status.emit("Hex does not fit on the face")
		return
	# Regen fails before cutting, then the edit rolls back. last_graph_error stays.
	p["diameter"] = "=__hex_does_not_fit__"
	view.doc.graph_set_params(fid, JSON.stringify(p))
	var err := str(view.doc.last_graph_error()) if view.doc.has_method("last_graph_error") else ""
	status.emit("Hex does not fit on the face%s" % ((" — " + err) if err != "" else ""))


## Keep `point` on `face` and at least `margin` mm from the face AABB rim
## (in the face plane). Prevents hex/hole tools from straddling a plate edge.
func _clamp_point_on_face(body: String, face: String, point: Vector3, margin: float) -> Vector3:
	var on: Dictionary = view.doc.closest_point_on(face, point)
	var p: Vector3 = on["point_b"] if not on.is_empty() else point
	var n: Vector3 = view.face_normal(body, face)
	if n.length_squared() < 1e-12:
		return p
	n = n.normalized()
	var bb: Dictionary = view.doc.measure_bbox(face) if face != "" else {}
	if bb.is_empty():
		bb = view.doc.measure_bbox(body)
	if bb.is_empty():
		return p
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	# Build an in-plane orthonormal frame; clamp u/v into inset AABB.
	var ref := Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var u := n.cross(ref).normalized()
	var v := n.cross(u).normalized()
	var mid: Vector3 = (mn + mx) * 0.5
	# Project AABB corners into uv to get face-plane bounds.
	var u_min := INF
	var u_max := -INF
	var v_min := INF
	var v_max := -INF
	for x in [mn.x, mx.x]:
		for y in [mn.y, mx.y]:
			for z in [mn.z, mx.z]:
				var c := Vector3(x, y, z) - mid
				c -= n * c.dot(n)
				var uu := c.dot(u)
				var vv := c.dot(v)
				u_min = minf(u_min, uu)
				u_max = maxf(u_max, uu)
				v_min = minf(v_min, vv)
				v_max = maxf(v_max, vv)
	var rel := p - mid
	rel -= n * rel.dot(n)
	var pu := clampf(rel.dot(u), u_min + margin, u_max - margin)
	var pv := clampf(rel.dot(v), v_min + margin, v_max - margin)
	# If the face is too small for the margin, fall back to face center.
	if u_max - u_min < 2.0 * margin or v_max - v_min < 2.0 * margin:
		var fm: Variant = view.doc.face_midpoint(face) if face != "" else null
		return fm if fm is Vector3 else mid
	var out := mid + u * pu + v * pv
	var back: Dictionary = view.doc.closest_point_on(face, out)
	return back["point_b"] if not back.is_empty() else out


## Body extent along the face normal (plate thickness for a top face).
func _face_thickness_mm(body: String, face: String) -> float:
	var n: Vector3 = view.face_normal(body, face)
	if n.length_squared() < 1e-12:
		return 1.0
	n = n.normalized()
	var bb: Dictionary = view.doc.measure_bbox(body)
	if bb.is_empty():
		return 1.0
	var size: Vector3 = bb["max"] - bb["min"]
	return maxf(absf(n.x) * size.x + absf(n.y) * size.y + absf(n.z) * size.z, 0.5)


func _is_corner_snap(body: String, snap: Vector3) -> bool:
	for c in _corner_candidates(body):
		if snap.distance_to(c) <= HOLE_CORNER_TOL_MM:
			return true
	return false


func _corner_candidates(body: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var bb: Dictionary = view.doc.measure_bbox(body)
	if not bb.is_empty():
		var mn: Vector3 = bb["min"]
		var mx: Vector3 = bb["max"]
		for x in [mn.x, mx.x]:
			for y in [mn.y, mx.y]:
				for z in [mn.z, mx.z]:
					out.append(Vector3(x, y, z))
	var lines: Dictionary = view.doc.get_edge_lines(body)
	for edge_id in lines:
		var pts: PackedVector3Array = lines[edge_id]
		if pts.is_empty():
			continue
		out.append(pts[0])
		if pts.size() > 1:
			out.append(pts[pts.size() - 1])
	return out


func _inset_from_corner(body: String, face: String, corner: Vector3, inset: float) -> Vector3:
	var mid: Vector3 = view.doc.face_midpoint(face)
	var n: Vector3 = view.face_normal(body, face)
	if n.length_squared() < 1e-12:
		return corner
	n = n.normalized()
	var to_mid := mid - corner
	to_mid -= n * to_mid.dot(n)
	var dirs := _corner_inward_edge_dirs(body, face, corner, n, to_mid)
	if dirs.size() >= 2:
		return corner + dirs[0] * inset + dirs[1] * inset
	if dirs.size() == 1:
		var along: Vector3 = dirs[0]
		var perp := n.cross(along).normalized()
		if perp.dot(to_mid) < 0.0:
			perp = -perp
		return corner + along * inset + perp * inset
	if to_mid.length_squared() < 1e-12:
		return corner
	return corner + to_mid.normalized() * (inset * sqrt(2.0))


func _corner_inward_edge_dirs(
		body: String, face: String, corner: Vector3, normal: Vector3, to_mid: Vector3
) -> Array[Vector3]:
	var face_plane_pt: Vector3 = view.doc.face_midpoint(face)
	var dirs: Array[Vector3] = []
	var lines: Dictionary = view.doc.get_edge_lines(body)
	for edge_id in lines:
		var pts: PackedVector3Array = lines[edge_id]
		if pts.size() < 2:
			continue
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[pts.size() - 1]
		var near_a := a.distance_to(corner) <= HOLE_CORNER_TOL_MM
		var near_b := b.distance_to(corner) <= HOLE_CORNER_TOL_MM
		if not near_a and not near_b:
			continue
		var da := absf((a - face_plane_pt).dot(normal))
		var db := absf((b - face_plane_pt).dot(normal))
		if da > 0.75 or db > 0.75:
			continue
		var along := (b - a).normalized()
		if near_b:
			along = -along
		if absf(along.dot(normal)) > 0.35:
			continue
		if along.dot(to_mid) <= 1e-6:
			continue
		var dup := false
		for existing in dirs:
			if absf(existing.dot(along)) > 0.92:
				dup = true
				break
		if not dup:
			dirs.append(along)
		if dirs.size() >= 2:
			break
	return dirs


func _resolve_linear_pick(body: String, _face: String) -> void:
	var src := _pending_body
	var edge_body := body if body != "" else src
	var edge := _nearest_edge(edge_body, view.last_pick_point)
	var dir := view.edge_direction(edge_body, edge)
	if dir.length_squared() < 1e-12:
		status.emit("Linear cancelled (pick an edge)")
		return
	_do_linear(src, dir)
	view.select_entity(src, "")


func _resolve_circular_pick(body: String, face: String) -> void:
	var src := _pending_body
	var axis_point := Vector3.ZERO
	var axis_dir := Vector3.ZERO
	var pick_body := body if body != "" else src
	# Prefer an edge near the click (axis along the edge); else use face normal.
	var edge := _nearest_edge(pick_body, view.last_pick_point)
	var edge_dir := view.edge_direction(pick_body, edge)
	if edge != "" and edge_dir.length_squared() > 1e-12 \
			and view.last_pick_point.distance_to(view.edge_midpoint(pick_body, edge)) < 8.0:
		axis_dir = edge_dir
		axis_point = view.edge_midpoint(pick_body, edge)
	elif face != "":
		axis_dir = view.face_normal(pick_body, face)
		axis_point = view.doc.face_midpoint(face)
	if axis_dir.length_squared() < 1e-12:
		status.emit("Circular cancelled (pick an edge or face)")
		return
	_do_circular(src, axis_point, axis_dir)
	view.select_entity(src, "")


func _mirror_waiting_plane() -> bool:
	return _mirror_features != null and _mirror_features.collecting() and not _mirror_features.has_plane


## Origin Front / Top / Right while Feature Mirror is collecting a plane.
func try_mirror_datum(name: String) -> bool:
	if not _mirror_waiting_plane():
		return false
	if not _mirror_features.set_origin_plane(name):
		return false
	_pending = Pending.NONE
	return true


func _resolve_mirror_pick(body: String, face: String) -> void:
	var src := _pending_body
	if face == "":
		status.emit(str(_MirrorFeatures.REFUSALS["plane"]))
		if _mirror_features != null and _mirror_features.collecting():
			_pending = Pending.MIRROR
		return
	var face_body := body if body != "" else src
	var n := view.face_normal(face_body, face)
	if n.length_squared() < 1e-12:
		status.emit(str(_MirrorFeatures.REFUSALS["plane"]))
		if _mirror_features != null and _mirror_features.collecting():
			_pending = Pending.MIRROR
		return
	var pt := view.doc.face_midpoint(face)
	if _mirror_features != null and _mirror_features.collecting():
		_mirror_features.set_plane(pt, n.normalized())
		view.select_entity(face_body, face)
		return
	_do_mirror(src, pt, n.normalized())
	view.select_entity(src, "")


func _nearest_edge(body_id: String, point: Vector3) -> String:
	if body_id == "":
		return ""
	var lines: Dictionary = view.doc.get_edge_lines(body_id)
	var best_d := 1e30
	var best_e := ""
	for eid in lines:
		var pts: PackedVector3Array = lines[eid]
		if pts.size() < 2:
			continue
		var mid: Vector3 = view.edge_midpoint(body_id, eid)
		var d: float = mid.distance_squared_to(point)
		d = minf(d, pts[0].distance_squared_to(point))
		d = minf(d, pts[pts.size() - 1].distance_squared_to(point))
		if d < best_d:
			best_d = d
			best_e = eid
	return best_e


func _note_op_ok() -> void:
	var bus := _diag_bus()
	if bus != null and bus.main != null:
		_Diagnostics.of(bus.main).clear()


func _note_op_fail(command: String, extra_ids: Array = [], radius: float = -1.0) -> void:
	var kernel := {}
	if view != null and view.doc != null:
		if view.doc.has_method("graph_last_result"):
			kernel = view.doc.graph_last_result()
		if str(kernel.get("message", "")) == "" and view.doc.has_method("last_graph_error"):
			kernel["message"] = str(view.doc.last_graph_error())
	var have: Array = []
	if kernel.has("ids"):
		if kernel["ids"] is PackedStringArray:
			for x in kernel["ids"]:
				have.append(str(x))
		elif kernel["ids"] is Array:
			have = kernel["ids"]
	if have.is_empty() and extra_ids.size() > 0:
		kernel["ids"] = extra_ids
	if radius > 0.0:
		kernel["radius"] = radius
	var bus := _diag_bus()
	if bus == null:
		return
	bus.note_kernel(command, kernel)
	if bus.main != null:
		_Diagnostics.of(bus.main).ingest_bus(bus)


func _diag_bus() -> CommandBus:
	if interaction != null:
		return interaction._ensure_command_bus()
	return null
