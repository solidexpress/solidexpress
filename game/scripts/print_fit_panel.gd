class_name PrintFitPanel
extends PanelContainer
## Printer fit profile + material. Fits are labelled millimetres per side.
## Gauge generator and "0.25 freed" calibration live here (Form mode only).

var view: DocumentView
var _title: Label
var _fits: VBoxContainer
var _materials: OptionButton
var _phrase: LineEdit
var _status: Label
var _coupon: CheckBox
var _gap_checks: Dictionary = {}
var _syncing := false


func set_layout_collapsed(_on: bool) -> void:
	clip_contents = false


func _ready() -> void:
	visible = false
	name = "PrintFitPanel"
	set_meta("sx_auto", "print:FitPanel")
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
	var gauge_row := HBoxContainer.new()
	col.add_child(gauge_row)
	var gen := Button.new()
	gen.name = "PrintGenerateGauge"
	gen.text = "Generate gauge"
	gen.tooltip_text = "Printable 5-gap clearance gauge (0.50–0.15 mm per side)"
	gen.pressed.connect(_on_generate)
	gauge_row.add_child(gen)
	_coupon = CheckBox.new()
	_coupon.name = "IncludeFitCoupon"
	_coupon.text = "fit coupon"
	_coupon.button_pressed = true
	_coupon.tooltip_text = "Named-fit hole that regenerates when the profile updates"
	gauge_row.add_child(_coupon)
	var freed_lab := Label.new()
	freed_lab.text = "These gaps freed"
	col.add_child(freed_lab)
	var checks := HBoxContainer.new()
	checks.name = "FreedGaps"
	col.add_child(checks)
	for g in [0.50, 0.40, 0.30, 0.20, 0.15]:
		var cb := CheckBox.new()
		cb.name = "Freed_%.2f" % g
		cb.text = "%.2f" % g
		cb.toggled.connect(func(_on: bool) -> void: _sync_phrase_from_checks())
		checks.add_child(cb)
		_gap_checks[g] = cb
	var cal_row := HBoxContainer.new()
	col.add_child(cal_row)
	_phrase = LineEdit.new()
	_phrase.name = "PrintCalibratePhrase"
	_phrase.placeholder_text = "0.25 freed"
	_phrase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_phrase.text_submitted.connect(func(t: String) -> void: _on_calibrate(t))
	cal_row.add_child(_phrase)
	var apply := Button.new()
	apply.name = "PrintCalibrateApply"
	apply.text = "Apply"
	apply.tooltip_text = "Update per-side press/snug/slide/free from the smallest freed gap"
	apply.pressed.connect(func() -> void: _on_calibrate(_phrase.text))
	cal_row.add_child(apply)
	_status = Label.new()
	_status.name = "CalibrateStatus"
	_status.text = ""
	col.add_child(_status)
	var gaps := Label.new()
	gaps.name = "GaugeGaps"
	gaps.set_meta("sx_auto", "print:GaugeGaps")
	gaps.text = "gaps —"
	col.add_child(gaps)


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
	spin.name = "Fit_%s" % key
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


func _on_generate() -> void:
	if view == null or view.doc == null:
		return
	var bus: CommandBus = _bus()
	var args := {"include_coupon": _coupon.button_pressed if _coupon else true}
	var r: Dictionary
	if bus != null:
		r = bus.run("print.generate_clearance_gauge", args)
	else:
		r = view.doc.generate_clearance_gauge(args)
		if view.has_method("refresh"):
			view.refresh()
	if _status:
		_status.text = "gauge ready" if bool(r.get("ok", false)) else str(r.get("message", "gauge failed"))
	var gaps_lab = find_child("GaugeGaps", true, false)
	if gaps_lab is Label:
		var stations: Array = r.get("stations", [])
		var bits: PackedStringArray = PackedStringArray()
		for s in stations:
			if s is Dictionary:
				bits.append("%.2f" % float(s.get("gap_mm", 0.0)))
		(gaps_lab as Label).text = "gaps " + " / ".join(bits) + " mm" if bits.size() else "gaps —"


func _sync_phrase_from_checks() -> void:
	if _syncing or _phrase == null:
		return
	var bits: PackedStringArray = PackedStringArray()
	var keys: Array = _gap_checks.keys()
	keys.sort()
	keys.reverse()
	for g in keys:
		var cb: CheckBox = _gap_checks[g]
		if cb != null and cb.button_pressed:
			bits.append("%.2f" % float(g))
	if bits.is_empty():
		return
	_phrase.text = "%s freed" % " ".join(bits)


func _on_calibrate(text: String) -> void:
	if view == null or view.doc == null:
		return
	var phrase := text.strip_edges()
	if phrase == "":
		phrase = "0.25 freed"
		if _phrase:
			_phrase.text = phrase
	var bus: CommandBus = _bus()
	var r: Dictionary
	if bus != null:
		r = bus.run("print.calibrate_fit_profile", {"phrase": phrase})
	else:
		r = view.doc.calibrate_fit_profile({"phrase": phrase})
		if view.has_method("refresh"):
			view.refresh()
	if bool(r.get("ok", false)):
		sync_from_doc()
		if _status:
			var cal: Dictionary = r.get("calibration", {})
			_status.text = "applied %.2f mm per side → slide %.2f" % [
				float(cal.get("freed_gap_mm", 0.0)), float(r.get("slide_mm", 0.0))]
	elif _status:
		_status.text = str(r.get("message", "calibration failed"))


func _bus() -> CommandBus:
	var n: Node = self
	while n != null:
		if n.has_method("_ensure_command_bus"):
			return n._ensure_command_bus()
		n = n.get_parent()
	return null
