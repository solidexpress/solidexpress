class_name PrintChecksPanel
extends PanelContainer
## Form-mode print checks. PanelLayout places this; hidden until opened.
## Gap / wall / bed / overhang rows live in a clipped ScrollContainer so
## 7-body gauges cannot grow the panel into TopChrome at 1280×800.

signal bed_face_picked(face_id: String)

const PANEL_MAX_H := 480.0
const LIST_VIEW_H := 240.0
const _MAX_ROWS := 8

var _support: Label
var _slider: HSlider
var _slider_val: Label
var _walls: VBoxContainer
var _hangs: VBoxContainer
var _beds: VBoxContainer
var _clear: VBoxContainer
var _fine: VBoxContainer
var _scroll: ScrollContainer
var view: DocumentView


func set_layout_collapsed(_on: bool) -> void:
	clip_contents = true
	_cap_height()


func _on_visibility() -> void:
	if visible:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_cap_height()
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2.ZERO


func _ready() -> void:
	visible = false
	name = "PrintChecksPanel"
	set_meta("sx_auto", "print:ChecksPanel")
	clip_contents = true
	custom_minimum_size = Vector2(280, 200)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visibility_changed.connect(_on_visibility)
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
	var host := Control.new()
	host.name = "ChecksListHost"
	host.clip_contents = true
	host.custom_minimum_size = Vector2(248, LIST_VIEW_H)
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(host)
	_scroll = ScrollContainer.new()
	_scroll.name = "ChecksScroll"
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	host.add_child(_scroll)
	UiScroll.soften(_scroll)
	var lists := VBoxContainer.new()
	lists.name = "ChecksLists"
	lists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(lists)
	_walls = _section(lists, "Min wall")
	_hangs = _section(lists, "Overhang faces")
	_beds = _section(lists, "Bed faces")
	_clear = _section(lists, "Print-together")
	_fine = _section(lists, "Fine detail")
	_cap_height()
	_on_visibility()


func _section(parent: Control, title: String) -> VBoxContainer:
	var lab := Label.new()
	lab.text = title
	parent.add_child(lab)
	var box := VBoxContainer.new()
	parent.add_child(box)
	return box


func _cap_height() -> void:
	custom_minimum_size = Vector2(280, minf(PANEL_MAX_H, 200.0 + LIST_VIEW_H))
	if size.y > PANEL_MAX_H:
		size.y = PANEL_MAX_H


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
	_fill_fine()
	_cap_height()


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
	_fill_capped(_hangs, hits, _MAX_ROWS, func(h: Dictionary) -> String:
		var ex := str(h.get("exemption", ""))
		var tag := "  [%s]" % ex if ex != "" else ""
		return "%.1f mm²  %s%s" % [float(h.get("area_mm2", 0.0)), str(h.get("face", "")).left(8), tag]
	)


func _fill_walls(r: Dictionary) -> void:
	_clear_box(_walls)
	var viol: Array = r.get("wall_violations", [])
	if viol.is_empty():
		var ok := Label.new()
		ok.text = "no thin walls"
		_walls.add_child(ok)
		return
	_fill_capped(_walls, viol, _MAX_ROWS, func(v: Dictionary) -> String:
		return "%.2f mm  %s" % [float(v.get("thickness_mm", 0.0)), str(v.get("body", ""))]
	)


func _fill_beds(faces: Array) -> void:
	_clear_box(_beds)
	if faces.is_empty():
		var none := Label.new()
		none.text = "no planar bed candidates"
		_beds.add_child(none)
		return
	var shown := 0
	for f in faces:
		if not (f is Dictionary):
			continue
		if shown >= _MAX_ROWS:
			var more := Label.new()
			more.text = "+%d more" % (faces.size() - shown)
			_beds.add_child(more)
			break
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "bed  %.0f mm²" % float(f.get("area_mm2", 0.0))
		var fid := str(f.get("face", ""))
		btn.pressed.connect(func() -> void: bed_face_picked.emit(fid))
		_beds.add_child(btn)
		shown += 1


func _fill_fine() -> void:
	if _fine == null:
		return
	_clear_box(_fine)
	if view == null or view.doc == null or not view.doc.has_method("pliers_fine_detail"):
		var none := Label.new()
		none.text = "—"
		_fine.add_child(none)
		return
	var r: Dictionary = view.doc.pliers_fine_detail(0.4)
	var lab := Label.new()
	lab.name = "FineDetailReadout"
	var pitch := float(r.get("pitch_mm", 0.0))
	var ok_detail := bool(r.get("pass", false))
	lab.text = "%.3f mm pitch  %s  %s  %g° wedge" % [
		pitch, str(r.get("rule", "fine detail >= 2 beads")),
		"pass" if ok_detail else "fail", float(r.get("wedge_overhang_deg", 45.0))]
	_fine.add_child(lab)


func _fill_clear(pairs: Array) -> void:
	_clear_box(_clear)
	if pairs.is_empty():
		var none := Label.new()
		none.text = "single body"
		_clear.add_child(none)
		return
	_fill_capped(_clear, pairs, _MAX_ROWS, func(p: Dictionary) -> String:
		return "gap %.3f mm  %s" % [float(p.get("distance_mm", 0.0)), str(p.get("class", "ok"))]
	, "GapReadout")


func _fill_capped(box: VBoxContainer, items: Array, cap: int, fmt: Callable, row_name: String = "") -> void:
	var shown := 0
	for it in items:
		if not (it is Dictionary):
			continue
		if shown >= cap:
			var more := Label.new()
			more.text = "+%d more" % (items.size() - shown)
			box.add_child(more)
			return
		var lab := Label.new()
		if row_name != "":
			lab.name = row_name
		lab.text = str(fmt.call(it))
		box.add_child(lab)
		shown += 1
