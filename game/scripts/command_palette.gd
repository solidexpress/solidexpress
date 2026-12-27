class_name CommandPalette
extends PanelContainer
## Floating command search. PanelLayout places it; never overlaps dialogs.

signal command_chosen(name: String)

var bus: CommandBus
var _query: LineEdit
var _list: ItemList
var _hint: Label
var _rows: Array = []
var _kind := ""


func _ready() -> void:
	name = "CommandPalette"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(420, 320)
	z_index = 80
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.11, 0.13, 0.96)
	style.set_content_margin_all(10)
	style.set_corner_radius_all(6)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.35, 0.38, 0.42)
	add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	_hint = Label.new()
	_hint.text = "Suggested for this selection"
	_hint.add_theme_font_size_override("font_size", 12)
	col.add_child(_hint)
	_query = LineEdit.new()
	_query.name = "PaletteQuery"
	_query.placeholder_text = "Search commands  ·  / to open  ·  Esc to close"
	_query.focus_mode = Control.FOCUS_ALL
	_query.text_changed.connect(_on_text)
	_query.gui_input.connect(_on_query_gui)
	col.add_child(_query)
	_list = ItemList.new()
	_list.name = "PaletteList"
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.custom_minimum_size = Vector2(400, 240)
	_list.item_activated.connect(func(i: int) -> void: _run_index(i))
	col.add_child(_list)


func bind(owner: CommandBus) -> void:
	bus = owner


func is_open() -> bool:
	return visible


func open_palette() -> void:
	if bus == null:
		return
	_kind = CommandSearch.selection_kind(bus)
	visible = true
	_query.text = ""
	_refresh("")
	_place()
	_query.grab_focus()
	_query.select_all()


func close_palette() -> void:
	visible = false
	_query.release_focus()


func handle_key(event: InputEventKey) -> bool:
	if not visible or event == null or not event.pressed or event.echo:
		return false
	match event.keycode:
		KEY_ESCAPE:
			close_palette()
			return true
		KEY_UP:
			_move(-1)
			return true
		KEY_DOWN:
			_move(1)
			return true
		KEY_ENTER, KEY_KP_ENTER:
			_run_index(_list.get_selected_items()[0] if _list.is_anything_selected() else 0)
			return true
	return false


func _on_query_gui(event: InputEvent) -> void:
	if event is InputEventKey:
		if handle_key(event as InputEventKey):
			accept_event()


func _on_text(t: String) -> void:
	_refresh(t)


func _refresh(query: String) -> void:
	_rows = CommandSearch.rank(bus, query, _kind)
	_list.clear()
	var shown := 0
	var first_rest := false
	var has_sug := false
	for row in _rows:
		if bool(row.get("suggested", false)):
			has_sug = true
			break
	_hint.text = "Suggested for this selection" if _kind != "" else "All commands"
	for row in _rows:
		if shown >= 24:
			break
		var sug := bool(row.get("suggested", false))
		if query.strip_edges() == "" and not sug and has_sug and not first_rest:
			_list.add_item("— rest —")
			_list.set_item_disabled(_list.item_count - 1, true)
			first_rest = true
		var keys := str(row.get("keys", ""))
		var line := str(row.get("name", ""))
		if str(row.get("desc", "")) != "":
			line += "  ·  " + str(row.get("desc", ""))
		if keys != "":
			line += "   " + keys
		if sug and query.strip_edges() == "":
			line = "★ " + line
		_list.add_item(line)
		_list.set_item_metadata(_list.item_count - 1, str(row.get("name", "")))
		shown += 1
	if _list.item_count > 0:
		var i := 0
		while i < _list.item_count and _list.is_item_disabled(i):
			i += 1
		if i < _list.item_count:
			_list.select(i)


func _move(delta: int) -> void:
	if _list.item_count == 0:
		return
	var cur := 0
	if _list.is_anything_selected():
		cur = int(_list.get_selected_items()[0])
	var n := _list.item_count
	var i := posmod(cur + delta, n)
	var guard := 0
	while _list.is_item_disabled(i) and guard < n:
		i = posmod(i + delta, n)
		guard += 1
	_list.select(i)
	_list.ensure_current_is_visible()


func _run_index(i: int) -> void:
	if i < 0 or i >= _list.item_count or _list.is_item_disabled(i):
		return
	var name := str(_list.get_item_metadata(i))
	close_palette()
	if name != "" and bus != null:
		command_chosen.emit(name)
		if name.begins_with("lib:"):
			bus.run("feature_lib.instantiate", {"id": name.substr(4)})
		else:
			bus.run(name, {})


func _place() -> void:
	var main: Node = bus.main if bus != null else null
	if main == null:
		return
	var layout = main.get("panel_layout")
	var vp := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280, 800)
	var free := Rect2(Vector2.ZERO, vp)
	if layout != null and layout.has_method("free_rect"):
		if main.has_method("_apply_chrome_docks") or layout.has_method("reflow"):
			layout.reflow(main)
		free = layout.free_rect()
	var sz := Vector2(maxf(custom_minimum_size.x, 420), maxf(custom_minimum_size.y, 320))
	var pos := free.position + (free.size - sz) * 0.5
	pos.x = clampf(pos.x, 8.0, maxf(8.0, vp.x - sz.x - 8.0))
	pos.y = clampf(pos.y, 8.0, maxf(8.0, vp.y - sz.y - 8.0))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = pos
	size = sz
