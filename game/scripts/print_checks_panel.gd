class_name PrintChecksPanel
extends PanelContainer
## Form-mode print checks. PanelLayout places this; hidden until opened.

signal bed_face_picked(face_id: String)

var _support: Label
var _slider: HSlider
var _slider_val: Label
var _walls: VBoxContainer
var _hangs: VBoxContainer
var _beds: VBoxContainer
var _clear: VBoxContainer
var view: DocumentView


func set_layout_collapsed(_on: bool) -> void:
	clip_contents = false


func _ready() -> void:
	visible = false
	name = "PrintChecksPanel"
	set_meta("sx_auto", "print:ChecksPanel")
	custom_minimum_size = Vector2(280, 120)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)
	var col := VBoxContainer.new()
	margin.add_child(col)
	var title := Label.new()
	title.text = "Print Checks"
	title.add_theme_font_size_override("font_size", UiScale.body())
	col.add_child(title)
	_support = Label.new()
	_support.name = "SupportPct"
	_support.text = "Support area —"
	col.add_child(_support)
	var row := HBoxContainer.new()
	col.add_child(row)
	var hang := Label.new()
	hang.text = "Overhang"
	row.add_child(hang)
	_slider = HSlider.new()
	_slider.name = "OverhangSlider"
	_slider.min_value = 30.0
	_slider.max_value = 70.0
	_slider.step = 1.0
	_slider.value = 45.0
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.custom_minimum_size = Vector2(120, 0)
	_slider.value_changed.connect(_on_slider)
	row.add_child(_slider)
	_slider_val = Label.new()
	_slider_val.name = "OverhangDeg"
	_slider_val.text = "45°"
	row.add_child(_slider_val)
	_walls = _section(col, "Min wall")
	_hangs = _section(col, "Overhang faces")
	_beds = _section(col, "Bed faces")
	_clear = _section(col, "Print-together")


func _section(parent: Control, title: String) -> VBoxContainer:
	var lab := Label.new()
	lab.text = title
	parent.add_child(lab)
	var box := VBoxContainer.new()
	parent.add_child(box)
	return box


func _on_slider(v: float) -> void:
	_slider_val.text = "%d°" % int(v)
	refresh()


func overhang_deg() -> float:
	return _slider.value if _slider else 45.0


func refresh() -> void:
	if view == null or view.doc == null:
		return
	_fill_clear(view.doc.print_check_clearance())
	_fill_beds(view.doc.print_detect_bed_faces())
	var r: Dictionary = view.doc.print_check_overhangs(overhang_deg())
	_support.text = "Support area %.1f%%  ·  %d faces" % [
		float(r.get("support_area_pct", 0.0)), int(r.get("overhang_face_count", 0))]
	_fill_hangs(r)
	_fill_walls(view.doc.print_check_min_wall(-1.0))


func _clear_box(box: VBoxContainer) -> void:
	for c in box.get_children():
		c.queue_free()


func _fill_hangs(r: Dictionary) -> void:
	if _hangs == null:
		return
	_clear_box(_hangs)
	var hits: Array = r.get("overhang_hits", [])
	if hits.is_empty():
		var none := Label.new()
		none.text = "no steep down-faces"
		_hangs.add_child(none)
		return
	for h in hits:
		if not (h is Dictionary):
			continue
		var lab := Label.new()
		var ex := str(h.get("exemption", ""))
		var tag := "  [%s]" % ex if ex != "" else ""
		lab.text = "%.1f mm²  %s%s" % [float(h.get("area_mm2", 0.0)), str(h.get("face", "")).left(8), tag]
		_hangs.add_child(lab)


func _fill_walls(r: Dictionary) -> void:
	_clear_box(_walls)
	var viol: Array = r.get("wall_violations", [])
	if viol.is_empty():
		var ok := Label.new()
		ok.text = "no thin walls"
		_walls.add_child(ok)
		return
	for v in viol:
		if not (v is Dictionary):
			continue
		var lab := Label.new()
		lab.text = "%.2f mm  %s" % [float(v.get("thickness_mm", 0.0)), str(v.get("body", ""))]
		_walls.add_child(lab)


func _fill_beds(faces: Array) -> void:
	_clear_box(_beds)
	if faces.is_empty():
		var none := Label.new()
		none.text = "no planar bed candidates"
		_beds.add_child(none)
		return
	for f in faces:
		if not (f is Dictionary):
			continue
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "bed  %.0f mm²" % float(f.get("area_mm2", 0.0))
		var fid := str(f.get("face", ""))
		btn.pressed.connect(func() -> void: bed_face_picked.emit(fid))
		_beds.add_child(btn)


func _fill_clear(pairs: Array) -> void:
	_clear_box(_clear)
	if pairs.is_empty():
		var none := Label.new()
		none.text = "single body"
		_clear.add_child(none)
		return
	for p in pairs:
		if not (p is Dictionary):
			continue
		var lab := Label.new()
		lab.name = "GapReadout"
		lab.text = "gap %.3f mm  %s" % [float(p.get("distance_mm", 0.0)), str(p.get("class", "ok"))]
		_clear.add_child(lab)
