class_name PrintChecklistPanel
extends PanelContainer
## "Make it printable" six-step checklist (Workflow 1).

var view: DocumentView
var _list: VBoxContainer
var _title: Label


func _ready() -> void:
	visible = false
	name = "PrintChecklistPanel"
	set_meta("sx_auto", "print:ChecklistPanel")
	custom_minimum_size = Vector2(280, 160)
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
	_title.name = "ChecklistTitle"
	_title.text = "Make it printable"
	_title.add_theme_font_size_override("font_size", UiScale.body())
	col.add_child(_title)
	_list = VBoxContainer.new()
	_list.name = "ChecklistSteps"
	col.add_child(_list)


func refresh() -> void:
	if view == null or view.doc == null or not view.doc.has_method("make_printable_checklist"):
		return
	_fill(view.doc.make_printable_checklist())


func apply(data: Dictionary) -> void:
	_fill(data)


func _fill(data: Dictionary) -> void:
	for c in _list.get_children():
		c.queue_free()
	var steps: Array = data.get("steps", [])
	for s in steps:
		if not (s is Dictionary):
			continue
		var row := Label.new()
		var st := str(s.get("status", ""))
		var mark := "✓" if st == "ok" else ("!" if st == "warn" else "×")
		row.text = "%s %s — %s" % [mark, str(s.get("id", "")), str(s.get("detail", ""))]
		row.name = "step_%s" % str(s.get("id", ""))
		_list.add_child(row)
	if _title:
		_title.text = "Make it printable" if bool(data.get("ok", false)) else "Make it printable — issues"
