class_name InterferencePanel
extends PanelContainer
## Clash / fit / clear pairs with gap in mm. PanelLayout places this.

signal fit_requested(pair: Dictionary)

var _list: VBoxContainer
var _title: Label
var _gap: Label
var _report: Dictionary = {}


func _ready() -> void:
	name = "Interference"
	visible = false
	custom_minimum_size = Vector2(260, 80)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)
	var col := VBoxContainer.new()
	margin.add_child(col)
	_title = Label.new()
	_title.text = "Interference"
	_title.add_theme_font_size_override("font_size", UiScale.body())
	col.add_child(_title)
	_gap = Label.new()
	_gap.name = "FitGap"
	_gap.visible = false
	col.add_child(_gap)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(240, 72)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


func show_report(report: Dictionary) -> void:
	_report = report
	for child in _list.get_children():
		child.queue_free()
	var pairs: Array = report.get("pairs", [])
	if pairs.is_empty():
		visible = false
		return
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p in pairs:
		if not (p is Dictionary):
			continue
		var row := Button.new()
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var cls := str(p.get("class", "clear"))
		var gap := float(p.get("distance_mm", 0.0))
		row.text = "%s  %.3f mm" % [cls, gap]
		row.tooltip_text = "Instance pair gap / penetration"
		row.pressed.connect(func() -> void: fit_requested.emit(p))
		_list.add_child(row)


func show_fit(fit: Dictionary) -> void:
	visible = true
	_gap.visible = true
	_gap.text = "Gap %.3f mm" % float(fit.get("gap_mm", 0.0))
	var pair: Variant = fit.get("pair", {})
	if pair is Dictionary:
		show_report({"pairs": [pair]})
		_gap.visible = true
		_gap.text = "Gap %.3f mm" % float(fit.get("gap_mm", 0.0))
