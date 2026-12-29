class_name PrintStrip
extends PanelContainer
## Form-mode print-prep chips (Analyze / Orient) plus nozzle / overhang / bed
## settings. Not a dock — stays on the top chrome strip.

signal analyze_requested
signal orient_requested
signal create_requested
signal checks_requested
signal fit_requested
signal checklist_requested

var _digest: Label
var _analyze: Button
var _orient: Button
var _thickness_toggle: CheckBox
var _overhang_toggle: CheckBox
var _bed_toggle: CheckBox
var _nozzle: SpinBox
var _overhang_deg: SpinBox
var _bed_x: SpinBox
var _bed_y: SpinBox
var _mesh: SpinBox
var _mesh_angular := 0.1
var _syncing := false

# Wired in by main.gd
var view: DocumentView
var bed_ghost: Node3D
var fit_panel: Control
var checks_panel: Control


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	var create_btn := UIIcons.button("box", "Create", "Back to Model — place / sketch without leaving print prep")
	create_btn.name = "PrintCreate"
	create_btn.pressed.connect(func() -> void: create_requested.emit())
	row.add_child(create_btn)
	_analyze = UIIcons.button("measure", "Analyze", "Print check — min wall, overhang, bed fit")
	_analyze.name = "PrintAnalyze"
	_analyze.pressed.connect(func() -> void: analyze_requested.emit())
	row.add_child(_analyze)
	_orient = UIIcons.button("revolve", "Orient", "Lay the part on the bed — least overhang, then height")
	_orient.name = "PrintOrient"
	_orient.pressed.connect(func() -> void: orient_requested.emit())
	row.add_child(_orient)
	var checks := UIIcons.button("area", "Checks", "Overhang paint, min wall, bed faces")
	checks.name = "PrintChecks"
	checks.pressed.connect(func() -> void: checks_requested.emit())
	row.add_child(checks)
	var fit := UIIcons.button("nozzle", "Fit", "Printer fit profile — millimetres per side")
	fit.name = "PrintFit"
	fit.pressed.connect(func() -> void: fit_requested.emit())
	row.add_child(fit)
	var make := UIIcons.button("measure", "Make printable", "Orient, chamfer, overhang, clearance, walls, bed fit")
	make.name = "PrintMakePrintable"
	make.set_meta("sx_auto", "print:MakePrintable")
	make.pressed.connect(func() -> void: checklist_requested.emit())
	row.add_child(make)
	_thickness_toggle = CheckBox.new()
	_thickness_toggle.name = "ThicknessPaint"
	_thickness_toggle.text = "Thickness"
	_thickness_toggle.tooltip_text = "Color thin faces below min wall"
	_thickness_toggle.toggled.connect(_on_thickness_toggled)
	row.add_child(_thickness_toggle)
	_overhang_toggle = CheckBox.new()
	_overhang_toggle.name = "OverhangPaint"
	_overhang_toggle.text = "Overhang"
	_overhang_toggle.tooltip_text = "Color faces steeper than overhang angle"
	_overhang_toggle.toggled.connect(_on_overhang_toggled)
	row.add_child(_overhang_toggle)
	_bed_toggle = CheckBox.new()
	_bed_toggle.name = "BedGhost"
	_bed_toggle.text = "Bed"
	_bed_toggle.tooltip_text = "Show the 3D printer bed"
	_bed_toggle.toggled.connect(_on_bed_toggled)
	row.add_child(_bed_toggle)
	_digest = Label.new()
	_digest.name = "PrintDigest"
	_digest.text = "Form — print prep"
	_digest.add_theme_font_size_override("font_size", UiScale.body())
	row.add_child(_digest)

	var params := HBoxContainer.new()
	params.name = "PrintParams"
	params.add_theme_constant_override("separation", 6)
	col.add_child(params)
	_nozzle = _mini_spin(params, "Nozzle", 0.1, 2.0, 0.05, 0.4, "mm")
	_nozzle.value_changed.connect(func(_v: float) -> void: _push_setup())
	_overhang_deg = _mini_spin(params, "Hang°", 1.0, 89.0, 1.0, 45.0, "°")
	_overhang_deg.value_changed.connect(func(_v: float) -> void: _push_setup())
	_bed_x = _mini_spin(params, "Bed X", 50.0, 1000.0, 10.0, 220.0, "mm")
	_bed_x.value_changed.connect(func(_v: float) -> void: _push_setup())
	_bed_y = _mini_spin(params, "Bed Y", 50.0, 1000.0, 10.0, 220.0, "mm")
	_bed_y.value_changed.connect(func(_v: float) -> void: _push_setup())
	_mesh = _mini_spin(params, "Mesh", 0.001, 1.0, 0.01, 0.01, "mm")
	_mesh.value_changed.connect(func(_v: float) -> void: _push_setup())


func _mini_spin(parent: Container, label: String, lo: float, hi: float, step: float,
		value: float, suffix: String) -> SpinBox:
	var box := HBoxContainer.new()
	parent.add_child(box)
	var lbl := Label.new()
	lbl.text = label
	lbl.add_theme_font_size_override("font_size", UiScale.body())
	box.add_child(lbl)
	var spin := SpinBox.new()
	SxUi.configure_spin(spin, lo, hi, step, value)
	spin.suffix = suffix
	spin.set_meta("sx_exact_kind", "angle" if suffix == "°" else "length")
	spin.custom_minimum_size = Vector2(72, 0)
	var edit := spin.get_line_edit()
	if edit != null:
		edit.text_submitted.connect(func(_t: String) -> void:
			ExactField.commit(spin, ExactField.active_env(), str(spin.get_meta("sx_exact_kind"))))
	box.add_child(spin)
	return spin


func set_digest(text: String) -> void:
	if _digest:
		_digest.text = text if text != "" else "Form — print prep"


func sync_from_doc() -> void:
	if view == null or view.doc == null:
		return
	_syncing = true
	var s: Dictionary = view.doc.print_setup()
	if _nozzle:
		_nozzle.value = float(s.get("nozzle_mm", 0.4))
	if _overhang_deg:
		_overhang_deg.value = float(s.get("overhang_deg", 45.0))
	if _bed_x:
		_bed_x.value = float(s.get("bed_x", 220.0))
	if _bed_y:
		_bed_y.value = float(s.get("bed_y", 220.0))
	if _mesh:
		_mesh.value = float(s.get("mesh_linear", 0.01))
	_mesh_angular = float(s.get("mesh_angular", 0.1))
	_syncing = false
	_apply_bed_size()


func _push_setup() -> void:
	if _syncing or view == null or view.doc == null:
		return
	if not view.doc.has_method("set_print_setup"):
		return
	var d := {
		"nozzle_mm": _nozzle.value,
		"overhang_deg": _overhang_deg.value,
		"bed_x": _bed_x.value,
		"bed_y": _bed_y.value,
		"mesh_linear": _mesh.value,
		"mesh_angular": _mesh_angular,
	}
	view.doc.set_print_setup(d)
	_apply_bed_size()


func _apply_bed_size() -> void:
	if bed_ghost != null and bed_ghost.has_method("set_bed_size"):
		bed_ghost.call("set_bed_size", _bed_x.value, _bed_y.value)


func _on_thickness_toggled(on: bool) -> void:
	if view != null:
		if on and view.has_method("seed_print_paint"):
			view.call("seed_print_paint")
		if view.has_method("set_thickness_paint"):
			view.call("set_thickness_paint", on)


func _on_overhang_toggled(on: bool) -> void:
	if view != null:
		if on and view.has_method("seed_print_paint"):
			view.call("seed_print_paint")
		if view.has_method("set_overhang_paint"):
			view.call("set_overhang_paint", on)


func _on_bed_toggled(on: bool) -> void:
	if bed_ghost != null:
		bed_ghost.visible = on
		_apply_bed_size()


func toggle_checks() -> void:
	show_checks(true)


func toggle_fit() -> void:
	show_fit(true)


func show_fit(on: bool = true) -> void:
	_set_panel("PrintFitPanel", "sync_from_doc", on)


func show_checks(on: bool = true) -> void:
	_set_panel("PrintChecksPanel", "refresh", on)


func show_checklist(on: bool = true) -> void:
	_set_panel("PrintChecklistPanel", "refresh", on)


func run_checklist() -> void:
	var host := _host_main()
	var bus = host._ensure_command_bus() if host != null and host.has_method("_ensure_command_bus") else null
	if bus != null:
		var r: Dictionary = bus.run("print.make_printable_checklist", {})
		var panel := _resolve_panel("PrintChecklistPanel")
		if panel != null and panel.has_method("apply"):
			panel.view = view
			panel.visible = true
			panel.apply(r)
			if host != null and host.get("panel_layout") != null:
				host.panel_layout.reflow()
			return
	show_checklist(true)


func _toggle_panel(panel_name: String, method: String) -> void:
	var panel := _resolve_panel(panel_name)
	if panel == null:
		return
	_set_panel(panel_name, method, not panel.visible)


func _set_panel(panel_name: String, method: String, on: bool) -> void:
	var host := _host_main()
	var panel := _resolve_panel(panel_name)
	if panel == null:
		return
	panel.visible = on
	if on and view != null:
		panel.view = view
	if host != null and host.get("panel_layout") != null:
		host.panel_layout.reflow()
	if on and panel.has_method(method):
		if method == "refresh":
			panel.call_deferred(method)
		else:
			panel.call(method)


func _host_main() -> Node:
	var host: Node = self
	while host != null and not host.has_method("_on_mode_menu"):
		host = host.get_parent()
	return host


func _resolve_panel(panel_name: String) -> Control:
	var host := _host_main()
	if panel_name == "PrintFitPanel" and fit_panel is Control:
		return fit_panel
	if panel_name == "PrintChecksPanel" and checks_panel is Control:
		return checks_panel
	if host != null:
		var found = host.find_child(panel_name, true, false)
		if found is Control:
			return found as Control
	var tree := get_tree()
	if tree != null:
		var n = tree.root.find_child(panel_name, true, false)
		if n is Control:
			return n as Control
	return null
