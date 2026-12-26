class_name PrintFitPanel
extends PanelContainer
## Printer fit profile + material. Fits are labelled millimetres per side.

var view: DocumentView
var _title: Label
var _fits: VBoxContainer
var _materials: OptionButton
var _syncing := false


func _ready() -> void:
	visible = false
	name = "PrintFitPanel"
	custom_minimum_size = Vector2(280, 100)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)
	var col := VBoxContainer.new()
	margin.add_child(col)
	_title = Label.new()
	_title.name = "FitTitle"
	_title.text = "Fit profile (mm per side)"
	_title.add_theme_font_size_override("font_size", UiScale.body())
	col.add_child(_title)
	_fits = VBoxContainer.new()
	_fits.name = "FitRows"
	col.add_child(_fits)
	var mat_row := HBoxContainer.new()
	col.add_child(mat_row)
	var ml := Label.new()
	ml.text = "Material"
	mat_row.add_child(ml)
	_materials = OptionButton.new()
	_materials.name = "MaterialPick"
	_materials.tooltip_text = "Assign a registry material to the selected body"
	_materials.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_materials.item_selected.connect(_on_material)
	mat_row.add_child(_materials)


func sync_from_doc() -> void:
	if view == null or view.doc == null:
		return
	_syncing = true
	var p: Dictionary = view.doc.get_fit_profile("")
	_title.text = "%s  —  mm per side" % str(p.get("label", "Fit profile"))
	for c in _fits.get_children():
		c.queue_free()
	var fits: Dictionary = p.get("fits_per_side_mm", {})
	_fit_row("press", "press (0.00–0.05 mm per side)", float(fits.get("press", 0.025)))
	_fit_row("snug", "snug (mm per side)", float(fits.get("snug", 0.10)))
	_fit_row("slide", "slide (mm per side)", float(fits.get("slide", 0.20)))
	_fit_row("free", "free (mm per side)", float(fits.get("free", 0.30)))
	_fit_row("hole_compensation_mm", "hole compensation (mm per side)", float(p.get("hole_compensation_mm", 0.10)))
	_materials.clear()
	var mats: Array = view.doc.material_list()
	var current := ""
	if view.selected_body != "":
		current = view.doc.body_material(view.selected_body)
	var idx := 0
	var sel := 0
	for m in mats:
		if not (m is Dictionary):
			continue
		var name := str(m.get("name", ""))
		_materials.add_item(name)
		_materials.set_item_metadata(idx, name)
		if name == current:
			sel = idx
		idx += 1
	if _materials.item_count > 0:
		_materials.select(sel)
	_syncing = false


func _fit_row(key: String, label: String, value: float) -> void:
	var row := HBoxContainer.new()
	var lab := Label.new()
	lab.text = label
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lab)
	var spin := SpinBox.new()
	SxUi.configure_spin(spin, 0.0, 2.0, 0.005, value)
	spin.step = 0.005
	spin.suffix = "mm / side"
	spin.custom_minimum_size = Vector2(128, 0)
	spin.set_meta("fit_key", key)
	spin.value_changed.connect(func(v: float) -> void: _push_fit(key, v))
	row.add_child(spin)
	SxUi.reveal_committed_spin(spin, value)
	_fits.add_child(row)


func _push_fit(key: String, v: float) -> void:
	if _syncing or view == null or view.doc == null:
		return
	var d := {}
	d[key] = v
	view.doc.set_fit_profile(d)
	if view.has_method("refresh"):
		view.refresh()


func _on_material(index: int) -> void:
	if _syncing or view == null or view.doc == null:
		return
	var name := str(_materials.get_item_metadata(index))
	var body := view.selected_body
	if body == "":
		return
	view.doc.set_body_material(body, name)
