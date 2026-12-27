class_name FeatureLibraryPanel
extends PanelContainer
## Feature Library + macro recorder. PanelLayout places this.

var bus: CommandBus
var _status: Label
var _list: ItemList
var _search: LineEdit
var _cat: OptionButton
var _param_box: VBoxContainer
var _param_edits: Dictionary = {}
var _features: Array = []


func set_layout_collapsed(_on: bool) -> void:
	clip_contents = false


func _ready() -> void:
	visible = false
	name = "FeatureLibraryPanel"
	set_meta("sx_auto", "feature:LibraryPanel")
	custom_minimum_size = Vector2(300, 220)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.11, 0.13, 0.96)
	style.set_content_margin_all(8)
	style.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", style)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)
	var col := VBoxContainer.new()
	margin.add_child(col)
	var title := Label.new()
	title.text = "Feature Library"
	title.add_theme_font_size_override("font_size", UiScale.body())
	col.add_child(title)
	var rec := HBoxContainer.new()
	col.add_child(rec)
	var start := Button.new()
	start.name = "MacroRecord"
	start.text = "Record"
	start.tooltip_text = "Record CommandBus steps as a custom feature"
	start.pressed.connect(func() -> void: _run("macro.record_start"))
	rec.add_child(start)
	var stop := Button.new()
	stop.name = "MacroStop"
	stop.text = "Stop"
	stop.pressed.connect(func() -> void: _run("macro.record_stop"))
	rec.add_child(stop)
	var save := Button.new()
	save.name = "MacroSave"
	save.text = "Save Macro"
	save.pressed.connect(_on_save_macro)
	rec.add_child(save)
	_status = Label.new()
	_status.name = "MacroStatus"
	_status.text = "Idle"
	col.add_child(_status)
	var filt := HBoxContainer.new()
	col.add_child(filt)
	_cat = OptionButton.new()
	_cat.name = "LibraryCategory"
	_cat.add_item("all")
	for c in FeatureLibrary.categories():
		_cat.add_item(c)
	_cat.item_selected.connect(func(_i: int) -> void: refresh())
	filt.add_child(_cat)
	_search = LineEdit.new()
	_search.name = "LibrarySearch"
	_search.placeholder_text = "Search library"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t: String) -> void: refresh())
	filt.add_child(_search)
	_list = ItemList.new()
	_list.name = "LibraryList"
	_list.custom_minimum_size = Vector2(280, 120)
	_list.item_selected.connect(_on_pick)
	col.add_child(_list)
	_param_box = VBoxContainer.new()
	_param_box.name = "LibraryParams"
	col.add_child(_param_box)
	var inst := Button.new()
	inst.name = "LibraryInstantiate"
	inst.text = "Instantiate"
	inst.pressed.connect(_on_instantiate)
	col.add_child(inst)


func refresh() -> void:
	if bus == null:
		return
	var cat := _cat.get_item_text(_cat.selected) if _cat.selected >= 0 else "all"
	if cat == "all":
		cat = ""
	var listed: Dictionary = bus.run("feature_lib.list", {"category": cat, "query": _search.text})
	_features = listed.get("features", [])
	_list.clear()
	for f in _features:
		var mark := " (slot)" if bool(f.get("placeholder", false)) else ""
		_list.add_item("%s — %s%s" % [f.get("name", ""), f.get("id", ""), mark])
	var st: Dictionary = bus.run("macro.status")
	if bool(st.get("recording", false)):
		_status.text = "Recording %d steps" % int(st.get("count", 0))
	else:
		_status.text = "Idle"


func _run(name: String, args: Dictionary = {}) -> void:
	if bus != null:
		bus.run(name, args)
	refresh()


func _on_save_macro() -> void:
	_run("macro.save", {"id": "recorded_macro", "name": "Recorded macro", "category": "general"})


func _on_pick(index: int) -> void:
	_param_edits.clear()
	for c in _param_box.get_children():
		c.queue_free()
	if index < 0 or index >= _features.size():
		return
	var id := str(_features[index].get("id", ""))
	var got: Dictionary = bus.run("feature_lib.get", {"id": id})
	var feature: Dictionary = got.get("feature", {})
	for p in feature.get("params", []):
		if not (p is Dictionary):
			continue
		var row := HBoxContainer.new()
		var lab := Label.new()
		lab.text = str(p.get("name", ""))
		row.add_child(lab)
		var edit := LineEdit.new()
		edit.name = "Param_%s" % str(p.get("name", ""))
		edit.text = str(p.get("default", ""))
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.set_meta("sx_exact_kind", str(p.get("kind", "length")))
		row.add_child(edit)
		_param_box.add_child(row)
		_param_edits[str(p.get("name", ""))] = edit


func _on_instantiate() -> void:
	if not _list.is_anything_selected():
		return
	var index: int = _list.get_selected_items()[0]
	var id := str(_features[index].get("id", ""))
	var params := {}
	for n in _param_edits:
		var edit: LineEdit = _param_edits[n]
		params[n] = edit.text
	_run("feature_lib.instantiate", {"id": id, "params": JSON.stringify(params)})
