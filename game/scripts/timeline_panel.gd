class_name TimelinePanel
extends PanelContainer
## Feature timeline (parametric history). One row per feature: type icon,
## suppress checkbox, name (inline rename), failure badge, drag/button
## reorder, delete. A draggable rollback bar (SolidWorks-style) skips
## regeneration of everything below it. Selecting a row highlights its body
## and opens a universal JSON param editor (v0 — structured data by design,
## so the same editor works for every feature type and for AI round-trips).

const ChromeDock := preload("res://scripts/chrome_dock.gd")

signal status(text: String)
signal feature_selected(fid: String, ftype: String)
signal feature_clicked(fid: String, additive: bool)

## Double-click a row: focus this schema key. A sketch still opens for edit.
const _ROW_FOCUS_KEY := {
	"extrude": "distance",
	"shell": "thickness",
}
const _ROW_FOCUS_STATUS := {
	"extrude": "Extrude — Distance and End",
	"shell": "Shell — Thickness",
}

var view: DocumentView

var _list: VBoxContainer
var _rows := {}  # feature id -> row control
var _selected_fid := ""
var _selected_ids: PackedStringArray = PackedStringArray()
var _row_shift := false
## Feature Mirror (and any other collector) — clicks add to the list and
## never open the property editor or body-select a preview.
var _collecting := false
var _editor_box: VBoxContainer
var _params_edit: TextEdit
var _json_toggle: CheckButton
var _refreshing := false
var _renaming_fid := ""
var property_panel: PropertyPanel
var rollback_bar: Control
## Milliseconds of the last left press on this panel (main's clock).
var last_left_press_msec := -1


func selected_feature_id() -> String:
	return _selected_fid


func selected_feature_ids() -> PackedStringArray:
	if not _selected_ids.is_empty():
		return _selected_ids.duplicate()
	if _selected_fid != "":
		return PackedStringArray([_selected_fid])
	return PackedStringArray()


func begin_collect() -> void:
	_collecting = true
	if property_panel != null:
		property_panel.visible = false


func end_collect() -> void:
	_collecting = false


func collecting() -> bool:
	return _collecting


## Left presses on a row (and the panel chrome) stamp the relayout guard
## before Button.pressed selects the feature and asks main to move us.
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos := mb.global_position
	if pos == Vector2.ZERO:
		pos = mb.position
	if not get_global_rect().has_point(pos):
		return
	var host := _relayout_host()
	if mb.pressed:
		var at := Time.get_ticks_msec()
		if host != null:
			at = host._now_msec()
		last_left_press_msec = at
		if host != null:
			host.pin_timeline_top(get_global_rect().position.y)
			host.note_relayout_press(at)
	elif host != null:
		host.note_relayout_release()


func _relayout_host() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method("note_relayout_press") and n.has_method("_now_msec"):
			return n
		n = n.get_parent()
	return null

## Feature type -> UIIcons glyph. Primitives resolve their kind from params.
const TYPE_ICONS := {
	"sketch": "sketch", "extrude": "extrude", "revolve": "revolve",
	"fillet": "fillet", "chamfer": "chamfer", "hole": "hole",
	"mirror": "mirror", "linear_pattern": "linear_pattern",
	"circular_pattern": "circular_pattern", "shell": "shell",
	"offset": "offset", "sweep": "arc", "loft": "area",
	"helix_sweep": "revolve", "thread": "cylinder", "import_step": "box",
	"import_stl": "box",
	"datum": "sketch",
	"if_block": "if_block", "for_block": "for_block",
	"transform": "transform", "hull": "hull", "polyhedron": "polyhedron",
	"region_boolean": "region_boolean",
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.17, 0.20, 1.0)
	style.set_content_margin_all(6)
	style.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(260, 0)
	clip_contents = true
	grow_horizontal = Control.GROW_DIRECTION_END
	# Grow downward. BEGIN slides the top up when the Distance editor opens,
	# which pulls the row out from under a double-click.
	grow_vertical = Control.GROW_DIRECTION_END
	var outer := VBoxContainer.new()
	outer.name = "TimelineOuter"
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(outer)
	var title := Label.new()
	title.name = "TimelineTitle"
	title.text = "Timeline"
	title.tooltip_text = "Drag to move — position remembered across resizes"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	outer.add_child(title)
	ChromeDock.enable_drag(self, title, "timeline")
	_scroll = ScrollContainer.new()
	_scroll.name = "TimelineScroll"
	# SHOW_NEVER so row chrome can be wider than the panel without expanding it.
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(240, 120)
	outer.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "TimelineRows"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)

	# Structured property editor (typed fields, live preview). The raw JSON
	# editor below stays available behind an "advanced" toggle.
	property_panel = PropertyPanel.new()
	property_panel.view = view
	property_panel.status.connect(func(t: String) -> void: status.emit(t))
	property_panel.closed.connect(_on_property_panel_closed)
	outer.add_child(property_panel)

	_editor_box = VBoxContainer.new()
	_editor_box.visible = false
	outer.add_child(_editor_box)
	_json_toggle = CheckButton.new()
	_json_toggle.text = "Params (JSON, advanced)"
	_json_toggle.add_theme_font_size_override("font_size", UiScale.body())
	_json_toggle.toggled.connect(func(on: bool) -> void:
		_params_edit.visible = on
		_params_edit.get_parent().get_node("ApplyJson").visible = on)
	_editor_box.add_child(_json_toggle)
	_params_edit = TextEdit.new()
	_params_edit.custom_minimum_size = Vector2(220, 70)
	_params_edit.add_theme_font_size_override("font_size", UiScale.body())
	_params_edit.visible = false
	_editor_box.add_child(_params_edit)
	var apply_btn := UIIcons.button("ok", "Apply", "Apply the edited JSON parameters")
	apply_btn.name = "ApplyJson"
	apply_btn.visible = false
	apply_btn.pressed.connect(_apply_params)
	_editor_box.add_child(apply_btn)

	view.document_changed.connect(refresh)
	if get_viewport() != null:
		get_viewport().size_changed.connect(_clamp_height)
	refresh()
	_clamp_height()


var _scroll: ScrollContainer

const PANEL_WIDTH := 260.0


## Cap reported minimum so row icon chrome cannot stretch the dock.
func _get_minimum_size() -> Vector2:
	var h := custom_minimum_size.y
	if h <= 0.0:
		h = 160.0
	var w := custom_minimum_size.x
	if w <= 0.0:
		w = PANEL_WIDTH
	return Vector2(minf(PANEL_WIDTH, w), h)


func set_layout_collapsed(on: bool) -> void:
	clip_contents = true
	# Keep an open property editor; collapsing hid W/Distance (property_tests).
	if on and property_panel != null and property_panel.visible:
		on = false
	if on:
		custom_minimum_size.y = 28.0
		if property_panel != null:
			property_panel.visible = false
	elif custom_minimum_size.y < 120.0:
		custom_minimum_size.y = 120.0

func _clamp_height() -> void:
	await get_tree().process_frame
	if not is_instance_valid(self):
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vp_size := vp.get_visible_rect().size
	if vp_size.y < 300.0:
		vp_size = Vector2(1280, 720)
	var budget := vp_size.y - ChromeDock.top_inset - ChromeDock.bottom_inset
	var want := 160.0
	if _list != null:
		want = maxf(want, _list.get_combined_minimum_size().y + 56.0)
	if property_panel != null and property_panel.visible:
		want = maxf(want, property_panel.get_combined_minimum_size().y + 120.0)
	var h := minf(want, maxf(120.0, budget * 0.5))
	h = minf(h, budget)
	var left := offset_left
	if left < 1.0 and position.x > 1.0:
		left = position.x
	var top := offset_top
	if top < 1.0 and position.y > 1.0:
		top = position.y
	# Stay under the part chip row. Shrink instead of sliding up through it.
	var min_top := maxf(ChromeDock.top_inset, ChromeDock.timeline_min_top)
	if top < min_top:
		top = min_top
	var max_bottom := vp_size.y - ChromeDock.bottom_inset
	if top + h > max_bottom:
		h = maxf(120.0, max_bottom - top)
	var host := _relayout_host()
	if host != null and host.has_method("_relayout_guarded") and host._relayout_guarded():
		# The press that opened Distance must not move the row. Height may
		# change; the top stays where the click landed.
		top = get_global_rect().position.y
		if host.has_method("pinned_timeline_top"):
			var pinned: float = host.pinned_timeline_top()
			if pinned >= 0.0:
				top = pinned
	if host != null and host.get("panel_layout") != null:
		custom_minimum_size.y = h
		size.y = h
		host.panel_layout.reflow(host)
		return
	custom_minimum_size = Vector2(PANEL_WIDTH, h)
	size = Vector2(PANEL_WIDTH, h)
	position = Vector2(left, top)
	offset_left = left
	offset_top = top
	offset_right = left + PANEL_WIDTH
	offset_bottom = top + h


func refresh() -> void:
	if _refreshing:
		return
	_refreshing = true
	_renaming_fid = ""
	for child in _list.get_children():
		child.queue_free()
	_rows.clear()
	rollback_bar = null
	var feats: Array = view.doc.graph_features()
	var n := feats.size()
	var rollback: int = view.doc.graph_rollback()
	for i in n:
		if rollback >= 0 and i == rollback:
			_add_rollback_bar()
		var row := _make_row(feats[i], i, n)
		if rollback >= 0 and i >= rollback:
			row.modulate = Color(1, 1, 1, 0.4)
		var wrapped := _wrap_control_block(feats[i], row)
		_list.add_child(wrapped)
	# Bar sits at the end when rolled to end (or past the last feature).
	if rollback_bar == null and n > 0:
		_add_rollback_bar()
	if _selected_fid != "" and not _has_feature(feats, _selected_fid):
		_selected_fid = ""
		_editor_box.visible = false
	var kept := PackedStringArray()
	for id in _selected_ids:
		if _has_feature(feats, id):
			kept.append(id)
	_selected_ids = kept
	if _selected_fid == "" and not _selected_ids.is_empty():
		_selected_fid = _selected_ids[_selected_ids.size() - 1]
	_refreshing = false


## Draggable rollback bar. Drop it onto a row to roll back before that
## feature; double-click rolls to the end of the timeline.
func _add_rollback_bar() -> void:
	rollback_bar = Button.new()
	rollback_bar.text = "═══ rollback ═══"
	rollback_bar.flat = true
	rollback_bar.add_theme_font_size_override("font_size", UiScale.caption())
	rollback_bar.modulate = Color(0.55, 0.75, 1.0)
	rollback_bar.tooltip_text = "Rollback bar — drag onto a feature to roll back; double-click to roll to end"
	rollback_bar.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	var bar := rollback_bar
	var get_data := func(_pos: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = "═══ rollback ═══"
		bar.set_drag_preview(preview)
		return {"rollback_bar": true}
	var no_drop := func(_pos: Vector2, _data: Variant) -> bool:
		return false
	var drop_noop := func(_pos: Vector2, _data: Variant) -> void:
		pass
	rollback_bar.set_drag_forwarding(get_data, no_drop, drop_noop)
	rollback_bar.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.double_click \
				and ev.button_index == MOUSE_BUTTON_LEFT:
			set_rollback(-1)
	)
	_list.add_child(rollback_bar)


func set_rollback(index: int) -> void:
	if view.doc.graph_set_rollback(index):
		view.graph_changed()
		status.emit("Rolled to end" if index < 0 else "Rolled back before feature %d" % (index + 1))
	else:
		status.emit("Rollback failed")


func _has_feature(feats: Array, fid: String) -> bool:
	for f in feats:
		if f["id"] == fid:
			return true
	return false


## UIIcons glyph for a feature row (primitives use their kind's shape glyph,
## booleans their op glyph).
static func _row_icon(f: Dictionary) -> String:
	var type := str(f["type"])
	var params_raw = JSON.parse_string(str(f.get("params", "{}")))
	var params: Dictionary = params_raw if params_raw is Dictionary else {}
	if type == "primitive":
		var kind := str(params.get("kind", "box"))
		return kind if UIIcons.GLYPHS.has(kind) else "box"
	if type == "boolean":
		var op := str(params.get("op", "fuse"))
		return op if UIIcons.GLYPHS.has(op) else "fuse"
	return TYPE_ICONS.get(type, "box")


func _nested_step_names(f: Dictionary) -> PackedStringArray:
	var raw = JSON.parse_string(str(f.get("params", "{}")))
	var params: Dictionary = raw if raw is Dictionary else {}
	var names := PackedStringArray()
	var type := str(f.get("type", ""))
	var keys: Array = ["steps"]
	if type == "if_block":
		keys = ["then_steps", "else_steps"]
	for k in keys:
		var arr: Variant = params.get(k, [])
		if not (arr is Array):
			continue
		for step in arr:
			if step is Dictionary:
				var nm := str(step.get("name", step.get("type", "step")))
				if type == "if_block":
					nm = ("%s: %s" % [k.replace("_steps", ""), nm])
				names.append(nm)
	return names


func _wrap_control_block(f: Dictionary, row: Control) -> Control:
	var type := str(f.get("type", ""))
	if type != "if_block" and type != "for_block":
		return row
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	var twist := Button.new()
	twist.text = "▾"
	twist.flat = true
	twist.focus_mode = Control.FOCUS_NONE
	twist.tooltip_text = "Collapse nested steps"
	head.add_child(twist)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(row)
	box.add_child(head)
	var kids := VBoxContainer.new()
	kids.add_theme_constant_override("separation", 0)
	var extra := ""
	if type == "if_block":
		extra = str(f.get("evaluated_branch", ""))
		if extra != "":
			extra = " → " + extra
	elif type == "for_block":
		extra = " ×%d" % int(f.get("iteration_count", 0))
	for nm in _nested_step_names(f):
		var lab := Label.new()
		lab.text = "    · " + nm + extra
		lab.modulate = Color(0.75, 0.82, 0.9, 0.9)
		lab.add_theme_font_size_override("font_size", UiScale.caption())
		kids.add_child(lab)
		extra = ""
	box.add_child(kids)
	twist.pressed.connect(func() -> void:
		kids.visible = not kids.visible
		twist.text = "▾" if kids.visible else "▸"
	)
	return box


func _make_row(f: Dictionary, index: int, count: int) -> Control:
	var fid: String = f["id"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.clip_contents = true
	_rows[fid] = row

	var suppress := CheckBox.new()
	suppress.button_pressed = not f["suppressed"]
	suppress.tooltip_text = "Suppress/unsuppress"
	suppress.toggled.connect(func(on: bool) -> void: _set_suppressed(fid, not on))
	row.add_child(suppress)

	focus_mode = Control.FOCUS_CLICK
	var name_btn := Button.new()
	name_btn.text = f["name"]
	name_btn.icon = UIIcons.get_icon(_row_icon(f), 14)
	var is_sketch := str(f["type"]) == "sketch"
	name_btn.tooltip_text = "Select feature (click again to rename) · drag to reorder"
	if is_sketch:
		name_btn.tooltip_text = "Select feature (double-click a sketch to edit it, click again to rename) · drag to reorder"
	name_btn.flat = true
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if f["suppressed"]:
		name_btn.modulate = Color(1, 1, 1, 0.45)
	name_btn.set_meta("sx_auto", "timeline:row:%s" % str(f.get("name", fid)))
	name_btn.pressed.connect(func() -> void:
		var additive := _row_shift or Input.is_key_pressed(KEY_SHIFT)
		_row_shift = false
		_select_feature(fid, additive)
	)
	if _selected_ids.has(fid) or fid == _selected_fid:
		name_btn.self_modulate = Color(0.7, 0.88, 1.0)
	# A left press focuses this button before gui_input runs, and the
	# double-click release focuses it again. While Distance is open that
	# steals the keys (1/4 become Front/Back). Hand them back.
	name_btn.focus_entered.connect(_on_row_focus_entered.bind(fid))
	name_btn.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed \
				and ev.button_index == MOUSE_BUTTON_LEFT:
			_row_shift = ev.shift_pressed
		if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F2:
			var focused := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
			if focused is LineEdit or focused is TextEdit:
				return
			_begin_rename(fid, row, name_btn)
			name_btn.accept_event()
			return
		if ev is InputEventMouseButton and ev.pressed \
				and ev.button_index == MOUSE_BUTTON_RIGHT:
			_popup_rename_menu(fid, row, name_btn)
			name_btn.accept_event()
			return
		if ev is InputEventMouseButton and ev.pressed and ev.double_click \
				and ev.button_index == MOUSE_BUTTON_LEFT:
			var ftype := str(f["type"])
			if ftype == "sketch":
				_edit_sketch_feature(fid)
			elif _ROW_FOCUS_KEY.has(ftype):
				_select_feature(fid)
				_focus_row_field(fid)
				var note := str(_ROW_FOCUS_STATUS.get(ftype, ""))
				if note != "":
					status.emit(note)
			else:
				_begin_rename(fid, row, name_btn)
	)
	row.add_child(name_btn)

	# Failure badge: regenerate stopped at this feature (tooltip = why).
	if f.get("failed", false):
		var badge := Label.new()
		badge.name = "FailBadge"
		badge.text = "!"
		badge.tooltip_text = str(f.get("error", "Regeneration failed"))
		badge.mouse_filter = Control.MOUSE_FILTER_STOP
		badge.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
		badge.add_theme_font_size_override("font_size", UiScale.font(16))
		badge.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_show_whats_wrong(fid)
		)
		row.add_child(badge)
		name_btn.modulate = Color(1.0, 0.55, 0.5)

	if str(f.get("warning", "")) != "" and not f.get("failed", false):
		var warn := Label.new()
		warn.name = "WarnBadge"
		warn.text = "⚠"
		warn.tooltip_text = str(f["warning"])
		warn.mouse_filter = Control.MOUSE_FILTER_STOP
		warn.add_theme_color_override("font_color", Color(0.95, 0.75, 0.2))
		warn.add_theme_font_size_override("font_size", UiScale.font(16))
		row.add_child(warn)

	if f.get("context_stale", false):
		var upd := Button.new()
		upd.name = "UpdateContext"
		upd.text = "Update Context"
		upd.tooltip_text = "Neighbor changed — click to recapture and regenerate this feature"
		upd.pressed.connect(func() -> void:
			view.doc.update_context(str(f.get("context_id", "")))
			view.graph_changed()
			status.emit("Context updated")
		)
		row.add_child(upd)

	# Drag reorder: rows are both drag sources (feature) and drop targets
	# (feature reorder, or the rollback bar landing before this feature).
	var get_data := func(_pos: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = str(f["name"])
		name_btn.set_drag_preview(preview)
		return {"timeline_fid": fid}
	var can_drop := func(_pos: Vector2, data: Variant) -> bool:
		return data is Dictionary and (data.has("timeline_fid") or data.has("rollback_bar"))
	var drop := func(_pos: Vector2, data: Variant) -> void:
		if data.has("rollback_bar"):
			set_rollback(index)
		elif str(data["timeline_fid"]) != fid:
			_move_feature(str(data["timeline_fid"]), index)
	name_btn.set_drag_forwarding(get_data, can_drop, drop)

	# Pencil stays the `rename` glyph (already used on every timeline row; no
	# separate `edit` icon exists). On a sketch it means Edit sketch.
	var edit_btn := UIIcons.button("rename", "", "Edit sketch" if is_sketch else "Rename feature")
	edit_btn.name = "RowEdit"
	edit_btn.set_meta("sx_auto", "timeline:pencil:%s" % str(f.get("name", fid)))
	if is_sketch:
		edit_btn.pressed.connect(func() -> void: _edit_sketch_feature(fid))
	else:
		edit_btn.pressed.connect(func() -> void: _begin_rename(fid, row, name_btn))
	row.add_child(edit_btn)

	if PropertyPanel.has_schema(str(f["type"])):
		var params_btn := UIIcons.button("dimension", "", "Edit this feature's parameters")
		params_btn.name = "RowParams"
		params_btn.pressed.connect(func() -> void: _select_feature(fid))
		row.add_child(params_btn)

	var up := UIIcons.button("up", "", "Move up the timeline")
	up.disabled = index <= 0
	up.pressed.connect(func() -> void: _move_feature(fid, index - 1))
	row.add_child(up)

	var down := UIIcons.button("down", "", "Move down the timeline")
	down.disabled = index >= count - 1
	down.pressed.connect(func() -> void: _move_feature(fid, index + 1))
	row.add_child(down)

	var del := UIIcons.button("delete", "", "Delete feature")
	del.pressed.connect(_delete_feature.bind(fid))
	row.add_child(del)
	return row


func _find_sketch_mode() -> SketchMode:
	var n: Node = self
	while n != null:
		var sm = n.get("sketch_mode")
		if sm is SketchMode:
			return sm
		n = n.get_parent()
	return null


func _popup_rename_menu(fid: String, row: HBoxContainer, name_btn: Button) -> void:
	var existing := get_node_or_null("RowRenameMenu")
	if existing != null:
		existing.queue_free()
	var menu := PopupMenu.new()
	menu.name = "RowRenameMenu"
	menu.add_item("Rename", 0)
	menu.id_pressed.connect(func(id: int) -> void:
		if id == 0:
			_begin_rename(fid, row, name_btn)
		menu.hide()
		menu.queue_free()
	)
	menu.popup_hide.connect(func() -> void:
		if is_instance_valid(menu):
			menu.queue_free()
	)
	add_child(menu)
	var gp := name_btn.get_global_rect()
	menu.position = Vector2i(gp.position + Vector2(0.0, gp.size.y))
	menu.popup()


func _row_name_button(fid: String) -> Button:
	var row: Control = _rows.get(fid)
	if row == null:
		return null
	for c in row.get_children():
		if c is Button and not (c is CheckBox):
			return c as Button
	return null


func _is_row_name_button(n: Node) -> bool:
	if n == null or not (n is Button) or n is CheckBox:
		return false
	for fid in _rows:
		if _row_name_button(str(fid)) == n:
			return true
	return false


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not is_visible_in_tree():
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_F2:
		return
	var focused := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if focused is LineEdit or focused is TextEdit or focused is SpinBox:
		return
	if focused != self and not _is_row_name_button(focused):
		return
	if _selected_fid == "":
		return
	var row: HBoxContainer = _rows.get(_selected_fid) as HBoxContainer
	var name_btn := _row_name_button(_selected_fid)
	if row == null or name_btn == null:
		return
	_begin_rename(_selected_fid, row, name_btn)
	if get_viewport() != null:
		get_viewport().set_input_as_handled()


## Double-click a sketch row: reopen it in the sketch editor.
func _edit_sketch_feature(fid: String) -> void:
	var sm := _find_sketch_mode()
	if sm == null:
		status.emit("Sketch editor unavailable")
		return
	if sm.begin_edit(fid):
		if view != null and view.has_method("refresh_sketch_pads"):
			view.refresh_sketch_pads(sm.editing_fid)
		status.emit("Editing sketch")
	else:
		status.emit("Could not edit sketch")


func _feature_type(fid: String) -> String:
	if view == null or fid == "":
		return ""
	for f in view.doc.graph_features():
		if str(f.get("id", "")) == fid:
			return str(f.get("type", ""))
	return ""


func _focus_row_field(fid: String) -> void:
	var key := str(_ROW_FOCUS_KEY.get(_feature_type(fid), ""))
	if key == "" or property_panel == null or not property_panel.visible:
		return
	property_panel.focus_schema_key(key)


func _on_row_focus_entered(fid: String) -> void:
	if property_panel == null or not property_panel.visible:
		return
	if property_panel.editing_feature_id() != fid:
		return
	_focus_row_field(fid)


## The JSON toggle lives outside the property panel. Closing Distance (Esc
## or an empty-viewport click) must hide it too, or it stays drawn under
## the feature list.
func _on_property_panel_closed() -> void:
	if _editor_box != null:
		_editor_box.visible = false
	_clamp_height()


func _begin_rename(fid: String, row: HBoxContainer, name_btn: Button) -> void:
	if _renaming_fid != "":
		return
	_renaming_fid = fid
	var edit := LineEdit.new()
	edit.text = name_btn.text
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var idx := name_btn.get_index()
	name_btn.visible = false
	row.add_child(edit)
	row.move_child(edit, idx)
	edit.grab_focus()
	edit.select_all()
	var finish := func(commit: bool) -> void:
		if _renaming_fid != fid:
			return
		var new_name := edit.text.strip_edges()
		_renaming_fid = ""
		if edit.get_parent() == row:
			row.remove_child(edit)
			edit.queue_free()
		name_btn.visible = true
		if commit and new_name != "" and new_name != name_btn.text:
			if view.doc.graph_rename(fid, new_name):
				view.graph_changed()
				status.emit("Feature renamed")
			else:
				status.emit("Rename failed")
	edit.text_submitted.connect(func(_t: String) -> void: finish.call(true))
	edit.focus_exited.connect(func() -> void: finish.call(true))
	edit.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			finish.call(false)
			edit.accept_event()
	)


func _move_feature(fid: String, new_index: int) -> void:
	if view.doc.graph_move(fid, new_index):
		view.graph_changed()
		status.emit("Feature moved")
	else:
		status.emit("Cannot move: would break feature dependencies")
		_flash_row(fid)


## Brief red flash on a row (dependency-blocked drop feedback).
func _flash_row(fid: String) -> void:
	var row: Control = _rows.get(fid)
	if row == null or not is_instance_valid(row):
		return
	row.modulate = Color(1.0, 0.4, 0.35)
	var tw := row.create_tween()
	tw.tween_property(row, "modulate", Color.WHITE, 0.6)


func _select_feature(fid: String, additive: bool = false) -> void:
	var feat: Dictionary = {}
	for f in view.doc.graph_features():
		if f["id"] == fid:
			feat = f
			break
	if feat.is_empty():
		return
	if _collecting:
		if not _selected_ids.has(fid):
			_selected_ids.append(fid)
		_selected_fid = fid
		_sync_selection_paint()
		feature_clicked.emit(fid, true)
		return
	if additive:
		if not _selected_ids.has(fid):
			_selected_ids.append(fid)
		_selected_fid = fid
		_sync_selection_paint()
		feature_clicked.emit(fid, true)
		return
	_selected_ids = PackedStringArray([fid])
	_selected_fid = fid
	feature_clicked.emit(fid, false)
	feature_selected.emit(fid, str(feat.get("type", "")))
	_params_edit.text = _pretty_json(feat["params"])
	_editor_box.visible = true
	# Typed property editor when the feature type has a schema; the JSON
	# editor stays available behind the advanced toggle either way.
	if PropertyPanel.has_schema(feat["type"]):
		set_layout_collapsed(false)
		property_panel.open(fid)
		_clamp_height()
	else:
		property_panel.visible = false
	var body: String = feat["output_body"]
	if body != "":
		view.select_entity(body, "")
	_sync_selection_paint()


func _sync_selection_paint() -> void:
	for fid in _rows:
		var btn := _row_name_button(str(fid))
		if btn == null:
			continue
		if _selected_ids.has(fid) or str(fid) == _selected_fid:
			btn.self_modulate = Color(0.7, 0.88, 1.0)
		else:
			btn.self_modulate = Color.WHITE


func _pretty_json(raw: String) -> String:
	var parsed = JSON.parse_string(raw)
	return JSON.stringify(parsed, "  ") if parsed != null else raw


func _apply_params() -> void:
	if _selected_fid == "":
		return
	if JSON.parse_string(_params_edit.text) == null:
		status.emit("Invalid JSON in params")
		return
	if view.doc.graph_set_params(_selected_fid, _params_edit.text):
		view.graph_changed()
		status.emit("Feature updated")
	else:
		status.emit("Regenerate FAILED — params reverted? check values")


func _set_suppressed(fid: String, suppressed: bool) -> void:
	if view.doc.graph_set_suppressed(fid, suppressed):
		view.graph_changed()


func _delete_feature(fid: String) -> void:
	if view.doc.graph_remove(fid):
		view.graph_changed()
		status.emit("Feature deleted")
	else:
		status.emit("Cannot delete: later features depend on it")


func _show_whats_wrong(fid: String) -> void:
	var diag: Dictionary = view.doc.diagnose_feature(fid)
	var pop := PopupPanel.new()
	pop.name = "WhatsWrong"
	var col := VBoxContainer.new()
	pop.add_child(col)
	var title := Label.new()
	title.text = "What's wrong — " + str(diag.get("name", fid))
	col.add_child(title)
	var err := Label.new()
	err.text = str(diag.get("error", ""))
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(err)
	for r in diag.get("repairs", []):
		var chip := Button.new()
		chip.text = str(r)
		chip.pressed.connect(func() -> void:
			status.emit(str(r))
			pop.hide()
			pop.queue_free()
		)
		col.add_child(chip)
	add_child(pop)
	pop.popup_centered(Vector2(320, 160))
