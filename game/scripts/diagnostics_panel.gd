class_name DiagnosticsPanel
extends PanelContainer
## Plain-word failure list. PanelLayout places this; it never self-positions.

var _host
var _list: VBoxContainer
var _title: Label


func _ready() -> void:
	name = "Diagnostics"
	visible = false
	custom_minimum_size = Vector2(280, 72)
	# IGNORE so a leftover/full-rect panel cannot eat sketch wall/label clicks.
	# Buttons below use STOP so the list remains clickable when shown.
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
	_title.text = "Diagnostics"
	_title.add_theme_font_size_override("font_size", UiScale.body())
	col.add_child(_title)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_list)


func sync_from(host) -> void:
	_host = host
	for child in _list.get_children():
		child.queue_free()
	if host == null or host.items.is_empty():
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item in host.items:
		_add_row(item)


func _add_row(item: Dictionary) -> void:
	var text := str(item.get("text", ""))
	if text == "":
		return
	var row := VBoxContainer.new()
	var btn := Button.new()
	btn.text = text
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.tooltip_text = text
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.pressed.connect(func() -> void: _on_item(item))
	row.add_child(btn)
	if bool(item.get("can_remove", false)):
		var rm := Button.new()
		rm.text = "Remove constraint"
		rm.mouse_filter = Control.MOUSE_FILTER_STOP
		rm.pressed.connect(func() -> void: _on_remove(item))
		row.add_child(rm)
	_list.add_child(row)


func _on_item(item: Dictionary) -> void:
	if _host == null:
		return
	for id in item.get("ids", []):
		_host.focus_id(str(id))
		return


func _on_remove(item: Dictionary) -> void:
	if _host == null:
		return
	for id in item.get("ids", []):
		if _host.remove_constraint(str(id)):
			return
