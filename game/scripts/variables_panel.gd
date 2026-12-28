class_name VariablesPanel
extends PanelContainer
## Fusion/Onshape-style Parameter Sheet: user parameters, auto-surfaced model
## parameters (promote), and configuration variants.

const ChromeDock := preload("res://scripts/chrome_dock.gd")

signal status(text: String)

var view: DocumentView
var customize_mode := false

var _list: VBoxContainer
var _model_list: VBoxContainer
var _model_wrap: VBoxContainer
var _rows := {}  # name -> row control
var _name_edit: LineEdit
var _expr_edit: LineEdit
var _config_option: OptionButton
var _config_name: LineEdit
var _banner: Label
var _title: Label
var _export_btn: Button
var _refreshing := false
var _model_open := false


func _ready() -> void:
	custom_minimum_size = Vector2(260, 0)
	clip_contents = true
	var vbox := VBoxContainer.new()
	add_child(vbox)
	_title = Label.new()
	_title.name = "VariablesTitle"
	_title.text = "Parameters"
	_title.tooltip_text = "Drag to move — position remembered across resizes"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_STOP
	vbox.add_child(_title)
	ChromeDock.enable_drag(self, _title, "variables")
	_banner = Label.new()
	_banner.name = "SolverBanner"
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.visible = false
	vbox.add_child(_banner)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(250, 120)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	var user_lbl := Label.new()
	user_lbl.text = "User Parameters"
	user_lbl.add_theme_font_size_override("font_size", UiScale.body())
	inner.add_child(user_lbl)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(_list)
	_model_wrap = VBoxContainer.new()
	inner.add_child(_model_wrap)
	var model_btn := Button.new()
	model_btn.name = "ModelParamsToggle"
	model_btn.text = "Model Parameters ▸"
	model_btn.flat = true
	model_btn.pressed.connect(func() -> void:
		_model_open = not _model_open
		_model_list.visible = _model_open
		model_btn.text = "Model Parameters ▾" if _model_open else "Model Parameters ▸"
		if _model_open:
			_refresh_model())
	_model_wrap.add_child(model_btn)
	_model_list = VBoxContainer.new()
	_model_list.visible = false
	_model_wrap.add_child(_model_list)
	_export_btn = Button.new()
	_export_btn.text = "Export 3MF / STL / STEP"
	_export_btn.visible = false
	_export_btn.pressed.connect(_on_customize_export)
	vbox.add_child(_export_btn)

	var add_row := HBoxContainer.new()
	vbox.add_child(add_row)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "name"
	_name_edit.custom_minimum_size = Vector2(70, 0)
	add_row.add_child(_name_edit)
	_expr_edit = LineEdit.new()
	_expr_edit.placeholder_text = "expression"
	_expr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_expr_edit.text_submitted.connect(func(_t: String) -> void: _on_add())
	add_row.add_child(_expr_edit)
	var add_btn := UIIcons.button("add", "", "Add the variable")
	add_btn.pressed.connect(_on_add)
	add_row.add_child(add_btn)

	# Configurations: named snapshots of this table. Selecting one activates
	# it (regenerating the model); Save captures the current values.
	vbox.add_child(HSeparator.new())
	var cfg_row := HBoxContainer.new()
	vbox.add_child(cfg_row)
	var cfg_lbl := Label.new()
	cfg_lbl.text = "Config"
	cfg_lbl.add_theme_font_size_override("font_size", UiScale.body())
	cfg_row.add_child(cfg_lbl)
	_config_option = OptionButton.new()
	_config_option.tooltip_text = "Switch configuration (regenerates the model)"
	_config_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_config_option.item_selected.connect(_on_config_selected)
	cfg_row.add_child(_config_option)
	var cfg_del := UIIcons.button("delete", "", "Delete the selected configuration")
	cfg_del.pressed.connect(_on_config_delete)
	cfg_row.add_child(cfg_del)
	var save_row := HBoxContainer.new()
	vbox.add_child(save_row)
	_config_name = LineEdit.new()
	_config_name.placeholder_text = "config name — Enter to save"
	_config_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_config_name.tooltip_text = "Type a name and press Enter to snapshot variables"
	_config_name.text_submitted.connect(func(_t: String) -> void: _on_config_save())
	save_row.add_child(_config_name)

	# Wave 6.2: Quick configs for jaw_af 10 / 12 / 14.
	var quick_row := HBoxContainer.new()
	quick_row.name = "JawAfQuick"
	vbox.add_child(quick_row)
	var qlbl := Label.new()
	qlbl.text = "Jaw AF"
	qlbl.add_theme_font_size_override("font_size", UiScale.body())
	quick_row.add_child(qlbl)
	for size in [10, 12, 14]:
		var btn := Button.new()
		btn.text = str(size)
		btn.custom_minimum_size = Vector2(36, 0)
		btn.tooltip_text = "Set jaw_af and activate config " + str(size)
		btn.pressed.connect(func() -> void: _on_quick_jaw(size))
		quick_row.add_child(btn)

	view.document_changed.connect(refresh)
	refresh()


func _refresh_configs() -> void:
	_config_option.clear()
	var active: String = view.doc.active_configuration()
	var configs: Array = view.doc.configuration_list()
	for i in range(configs.size()):
		var config_name: String = configs[i]["name"]
		_config_option.add_item(config_name, i)
		if config_name == active:
			_config_option.select(i)
	if active == "" and configs.size() > 0:
		_config_option.select(-1)


func _on_config_save() -> void:
	var config_name := _config_name.text.strip_edges()
	if config_name == "":
		config_name = str(view.doc.active_configuration())
	if config_name == "":
		status.emit("Enter a configuration name")
		return
	if view.doc.save_configuration(config_name):
		_config_name.text = ""
		refresh()
		status.emit("Configuration saved: " + config_name)


func _on_config_selected(index: int) -> void:
	if _refreshing or index < 0:
		return
	var config_name := _config_option.get_item_text(index)
	if view.doc.activate_configuration(config_name):
		# Binding already regenerated; rebuild meshes and notify panels.
		view.refresh()
		view.document_changed.emit()
		status.emit("Configuration: " + config_name)
	else:
		status.emit("Failed to activate " + config_name)


func _on_quick_jaw(size: int) -> void:
	# Set jaw_af, snapshot/activate a config named by the size.
	if view == null or view.doc == null:
		status.emit("Failed to set jaw_af")
		return
	if not view.doc.set_variable("jaw_af", str(size)):
		status.emit("Failed to set jaw_af")
		return
	if not _reclamp_jaw_hex():
		var why := ""
		if view.doc.has_method("last_graph_error"):
			why = str(view.doc.last_graph_error())
		view.refresh()
		view.document_changed.emit()
		status.emit("jaw_af = %d — hex does not fit%s" % [size, (" — " + why) if why != "" else ""])
		return
	var regen_err := ""
	if view.doc.has_method("last_graph_error"):
		regen_err = str(view.doc.last_graph_error())
	if not view.doc.save_configuration(str(size)):
		status.emit("jaw_af = %d — failed to save configuration" % size)
		view.refresh()
		view.document_changed.emit()
		return
	if not view.doc.activate_configuration(str(size)):
		status.emit("jaw_af = %d — failed to activate configuration" % size)
		view.refresh()
		view.document_changed.emit()
		return
	view.refresh()
	view.document_changed.emit()
	if regen_err != "":
		status.emit("jaw_af = %d (config %d) — regenerate: %s" % [size, size, regen_err])
	else:
		status.emit("jaw_af = %d (config %d)" % [size, size])


func _on_config_delete() -> void:
	var index := _config_option.selected
	if index < 0:
		status.emit("No configuration selected")
		return
	var config_name := _config_option.get_item_text(index)
	if view.doc.remove_configuration(config_name):
		refresh()
		status.emit("Configuration deleted: " + config_name)


func refresh() -> void:
	if _refreshing:
		return
	_refreshing = true
	for child in _list.get_children():
		child.queue_free()
	_rows.clear()
	var entries: Array = view.doc.list_variables()
	var jaw := find_child("JawAfQuick", true, false)
	if customize_mode:
		_title.text = "Customizer"
		_export_btn.visible = true
		_model_wrap.visible = false
		if jaw != null:
			jaw.visible = false
		for entry in entries:
			if bool(entry.get("exposed", true)) and not bool(entry.get("read_only", false)):
				_list.add_child(_make_row(entry, true))
	else:
		_title.text = "Parameters"
		_export_btn.visible = false
		_model_wrap.visible = true
		if jaw != null:
			jaw.visible = true
		for entry in entries:
			_list.add_child(_make_row(entry, false))
		if _model_open:
			_refresh_model()
	_refresh_configs()
	_update_banner()
	_refreshing = false


func _refresh_model() -> void:
	for child in _model_list.get_children():
		child.queue_free()
	if view == null or view.doc == null or not view.doc.has_method("list_all_parameters"):
		return
	for p in view.doc.list_all_parameters():
		if str(p.get("kind", "")) == "user":
			continue
		_model_list.add_child(_make_model_row(p))


func _update_banner() -> void:
	if _banner == null or view == null or view.doc == null:
		return
	var err := ""
	if view.doc.has_method("last_graph_error"):
		err = str(view.doc.last_graph_error())
	var state := ""
	if view.doc.has_method("graph_last_result"):
		var r: Dictionary = view.doc.graph_last_result()
		state = str(r.get("state", r.get("message", "")))
	if err != "":
		_banner.visible = true
		_banner.modulate = Color(1, 0.45, 0.4)
		_banner.text = err
	elif state != "" and state != "Okay":
		_banner.visible = true
		_banner.modulate = Color(1, 0.75, 0.35)
		_banner.text = state
	else:
		_banner.visible = false
		_banner.text = ""


func _on_customize_export() -> void:
	if view == null or view.doc == null:
		return
	var path := OS.get_user_data_dir().path_join("customizer_export.3mf")
	path = ProjectSettings.globalize_path(path) if path.begins_with("user://") else path
	if view.doc.has_method("export_3mf") and view.doc.export_3mf(path):
		status.emit("Exported " + path)
	else:
		status.emit("Export failed")


func _make_model_row(entry: Dictionary) -> Control:
	var key: String = str(entry.get("key", entry.get("name", "")))
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = key
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", UiScale.body())
	row.add_child(lbl)
	var expr := LineEdit.new()
	expr.text = str(entry.get("expr", ""))
	expr.custom_minimum_size = Vector2(64, 0)
	expr.text_submitted.connect(func(t: String) -> void: _edit_model_param(key, t))
	row.add_child(expr)
	var promo := Button.new()
	promo.text = "Promote"
	promo.tooltip_text = "Promote " + key + " to a user parameter"
	promo.pressed.connect(func() -> void: _promote(key))
	row.add_child(promo)
	return row


func _edit_model_param(key: String, expr: String) -> void:
	if view == null or view.doc == null or not view.doc.has_method("set_model_parameter"):
		status.emit("Promote " + key + " to edit from the sheet")
		return
	if view.doc.set_model_parameter(key, expr):
		view.graph_changed()
		view.document_changed.emit()
		status.emit("Set " + key)
	else:
		status.emit("Failed to set " + key)


func _promote(key: String) -> void:
	var base := key.get_file() if key.contains("/") else key
	if base.contains("."):
		base = base.get_slice(".", 1)
	base = base.replace(".", "_")
	if base == "":
		base = "p"
	var r: Dictionary = {}
	if view.doc.has_method("promote_variable"):
		r = view.doc.promote_variable(key, base)
	if bool(r.get("ok", false)):
		view.graph_changed()
		view.document_changed.emit()
		status.emit("Promoted %s → %s" % [key, base])
	else:
		status.emit("Promote failed: " + str(r.get("error", key)))


func add_variable(name: String, expr: String) -> bool:
	if name.strip_edges() == "" or expr.strip_edges() == "":
		return false
	if view.doc.set_variable(name.strip_edges(), expr.strip_edges()):
		if name.strip_edges() == "jaw_af" and not _reclamp_jaw_hex():
			status.emit("jaw_af rejected — hex does not fit on the face")
			view.graph_changed()
			return false
		view.graph_changed()
		status.emit("Variable %s = %s" % [name.strip_edges(), expr.strip_edges()])
		return true
	status.emit("Failed to set variable %s" % name)
	return false


func edit_variable(name: String, expr: String) -> bool:
	if view.doc.set_variable(name, expr):
		if name == "jaw_af" and not _reclamp_jaw_hex():
			status.emit("jaw_af rejected — hex does not fit on the face")
			view.graph_changed()
			return false
		view.graph_changed()
		status.emit("Updated %s" % name)
		return true
	status.emit("Failed to update %s" % name)
	return false


func _reclamp_jaw_hex() -> bool:
	var n: Node = self
	while n != null:
		var ops = n.get("ops_panel")
		if ops != null and ops.has_method("reclamp_hex_openings"):
			return bool(ops.reclamp_hex_openings())
		n = n.get_parent()
	return true


func delete_variable(name: String) -> bool:
	if view.doc.remove_variable(name):
		view.graph_changed()
		status.emit("Removed %s" % name)
		return true
	status.emit("Cannot remove %s" % name)
	return false


func _on_add() -> void:
	if add_variable(_name_edit.text, _expr_edit.text):
		_name_edit.text = ""
		_expr_edit.text = ""


func _make_row(entry: Dictionary, compact: bool = false) -> Control:
	var name: String = entry["name"]
	var row := VBoxContainer.new()
	_rows[name] = row
	var top := HBoxContainer.new()
	row.add_child(top)

	var name_lbl := Label.new()
	var shown: String = str(entry.get("label", ""))
	if shown == "":
		shown = name
	name_lbl.text = shown
	name_lbl.custom_minimum_size = Vector2(70, 0)
	name_lbl.tooltip_text = str(entry.get("description", name))
	name_lbl.add_theme_font_size_override("font_size", UiScale.body())
	top.add_child(name_lbl)

	var expr_edit := LineEdit.new()
	expr_edit.text = str(entry["expr"])
	expr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expr_edit.editable = not bool(entry.get("read_only", false))
	expr_edit.add_theme_font_size_override("font_size", UiScale.body())
	expr_edit.text_submitted.connect(func(t: String) -> void: edit_variable(name, t))
	top.add_child(expr_edit)

	var val_lbl := Label.new()
	var err: String = entry.get("error", "")
	var val = entry.get("value", null)
	if err != "" or val == null or (val is float and is_nan(val)):
		val_lbl.text = "?"
		val_lbl.modulate = Color(1, 0.45, 0.4)
		if err != "":
			val_lbl.tooltip_text = err
	else:
		var unit := str(entry.get("unit", ""))
		val_lbl.text = _fmt_value(float(val)) + ((" " + unit) if unit != "" else "")
	val_lbl.custom_minimum_size = Vector2(48, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", UiScale.body())
	top.add_child(val_lbl)

	if not compact:
		var del := UIIcons.button("delete", "", "Delete variable " + name)
		del.pressed.connect(func() -> void: delete_variable(name))
		top.add_child(del)

	if entry.has("choices") and entry["choices"] is Array and not bool(entry.get("read_only", false)):
		var opt := OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var choices: Array = entry["choices"]
		var cur := str(entry.get("expr", val))
		for i in range(choices.size()):
			var c = choices[i]
			opt.add_item(str(c), i)
			if str(c) == cur or str(c) == str(val):
				opt.select(i)
		opt.item_selected.connect(func(i: int) -> void:
			if _refreshing:
				return
			edit_variable(name, str(choices[i])))
		row.add_child(opt)
	elif entry.has("min") and entry.has("max") and val is float and not bool(entry.get("read_only", false)):
		var sl := HSlider.new()
		sl.min_value = float(entry["min"])
		sl.max_value = float(entry["max"])
		sl.step = float(entry.get("step", 0.1))
		sl.value = float(val)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.value_changed.connect(func(v: float) -> void:
			if _refreshing:
				return
			edit_variable(name, str(v)))
		row.add_child(sl)
	return row


func _fmt_value(v: float) -> String:
	if is_nan(v) or is_inf(v):
		return ""
	if absf(v - roundf(v)) < 1e-9:
		return str(int(roundf(v)))
	# GDScript's % operator has no 'g' conversion — trim trailing zeros instead.
	var s := String.num(v, 4)
	if s.contains("."):
		while s.ends_with("0"):
			s = s.substr(0, s.length() - 1)
		if s.ends_with("."):
			s = s.substr(0, s.length() - 1)
	return s
