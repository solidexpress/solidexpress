class_name SelectionStrip
extends Control
## Selection-aware chip strip and in-viewport dimension editor. ViewportInteraction keeps the public wrappers and re-emits selection_strip_laid_out / sketch_requested / status.

var host: Node

var _dim_edit_index := -1
var _dim_edit_seed_seen := 0
var _dressup_radius_connected := false
var _last_strip_bottom := -1.0
var _last_strip_rect := Rect2()
var _layout_strip_busy := false
var _panel_changed_while_strip_focused := false
var _strip_chamfer: Button
var _strip_clash: Button
var _strip_common: Button
var _strip_cut: Button
var _strip_delete: Button
var _strip_fillet: Button
var _strip_focus_text := ""
var _strip_fuse: Button
var _strip_group: Button
var _strip_hide: Button
var _strip_hole: Button
var _strip_hole_wizard: Button
var _strip_jaw_box: HBoxContainer
var _strip_layout_again := false
var _strip_look: Button
var _strip_plane: Button
var _strip_radius_box: HBoxContainer
var _strip_radius_editing := false
var _strip_radius_syncing := false
var _strip_similar: Button
var _strip_sketch: Button
var _strip_triball: Button
var _strip_x_floor := 0.0

func bind(node: Node) -> void:
	host = node


## Re-evaluate the selection strip (call after entering sketch mode, which
## has no start signal of its own).
func refresh_selection_chrome() -> void:
	var vi = host
	_refresh_selection_strip()
	vi._refresh_transform_hud()

func _build() -> void:
	var vi = host
	vi._selection_strip = PanelContainer.new()
	vi._selection_strip.name = "SelectionStrip"
	vi._selection_strip.visible = false
	vi._selection_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vi._selection_strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	vi.add_child(vi._selection_strip)
	var row = HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	vi._selection_strip.add_child(row)
	_strip_fuse = UIIcons.button("fuse", "Join", "Fuse selected bodies (primary receives the result)")
	_strip_fuse.pressed.connect(func() -> void: vi._ctx_boolean("fuse"))
	row.add_child(_strip_fuse)
	_strip_cut = UIIcons.button("cut", "Subtract", "Cut tool bodies from the primary selection")
	_strip_cut.pressed.connect(func() -> void: vi._ctx_boolean("cut"))
	row.add_child(_strip_cut)
	_strip_common = UIIcons.button("common", "Intersect", "Keep only the common volume of the selection")
	_strip_common.pressed.connect(func() -> void: vi._ctx_boolean("common"))
	row.add_child(_strip_common)
	_strip_group = Button.new()
	_strip_group.name = "StripGroup"
	_strip_group.text = "Group"
	_strip_group.tooltip_text = "Isolate the selection (hide everything else)"
	_strip_group.pressed.connect(vi._ctx_group)
	row.add_child(_strip_group)
	_strip_similar = Button.new()
	_strip_similar.name = "StripSimilar"
	_strip_similar.text = "Similar"
	_strip_similar.tooltip_text = "Add bodies with the same feature kind to the selection"
	_strip_similar.pressed.connect(vi._ctx_similar)
	row.add_child(_strip_similar)
	_strip_hole = Button.new()
	_strip_hole.name = "StripHole"
	_strip_hole.text = "Hole"
	_strip_hole.tooltip_text = "Hole… size / depth / through-all on the selected body"
	_strip_hole.pressed.connect(vi._ctx_hole)
	row.add_child(_strip_hole)
	_strip_hole_wizard = Button.new()
	_strip_hole_wizard.name = "StripHoleWizard"
	_strip_hole_wizard.text = "Hole Wizard…"
	_strip_hole_wizard.tooltip_text = "Arm Hole Wizard to multi-place holes on a face"
	_strip_hole_wizard.pressed.connect(func() -> void:
		if vi.ops_panel != null:
			vi.ops_panel._arm_hole_wizard())
	row.add_child(_strip_hole_wizard)
	_strip_clash = Button.new()
	_strip_clash.name = "StripClash"
	_strip_clash.text = "Clash"
	_strip_clash.tooltip_text = "Interference volume of two selected bodies"
	_strip_clash.pressed.connect(vi._ctx_clash)
	row.add_child(_strip_clash)
	_strip_triball = Button.new()
	_strip_triball.name = "StripTriBall"
	_strip_triball.text = "TriBall"
	_strip_triball.tooltip_text = "Rotate-copy about a ring (primary handle)"
	_strip_triball.pressed.connect(vi._ctx_triball)
	row.add_child(_strip_triball)
	_strip_fillet = Button.new()
	_strip_fillet.name = "StripFillet"
	_strip_fillet.text = "Fillet"
	_strip_fillet.tooltip_text = Keymap.tooltip("Round edges — click edges, then Enter", "fillet", "Model")
	_strip_fillet.pressed.connect(func() -> void: vi._ctx_fillet())
	row.add_child(_strip_fillet)
	_strip_chamfer = Button.new()
	_strip_chamfer.name = "StripChamfer"
	_strip_chamfer.text = "Chamfer"
	_strip_chamfer.tooltip_text = Keymap.tooltip(
			"Break edges — click edges, then Enter (Radius box sets the distance)", "chamfer", "Model")
	_strip_chamfer.pressed.connect(func() -> void: vi._ctx_chamfer())
	row.add_child(_strip_chamfer)
	vi._shell_chrome = ShellChrome.new()
	vi._shell_chrome.name = "ShellChrome"
	vi.add_child(vi._shell_chrome)
	vi._shell_chrome.build(row, vi)
	vi._shell_chrome.bind(
		func() -> DocumentView: return vi.view,
		func() -> bool: return vi.sketch_mode != null and vi.sketch_mode.active)
	vi._shell_chrome.status.connect(func(t: String) -> void: vi.status.emit(t))
	# Configurable fillet/chamfer size — visible while edge pick is armed.
	_strip_radius_box = HBoxContainer.new()
	_strip_radius_box.name = "StripDressupRadius"
	_strip_radius_box.visible = false
	_strip_radius_box.add_theme_constant_override("separation", 4)
	row.add_child(_strip_radius_box)
	var r_lbl = Label.new()
	r_lbl.text = "R"
	r_lbl.add_theme_font_size_override("font_size", UiScale.body())
	_strip_radius_box.add_child(r_lbl)
	vi._strip_radius = SpinBox.new()
	vi._strip_radius.name = "StripRadius"
	SxUi.configure_spin(vi._strip_radius, 0.05, 100.0, 0.5, 0.5)
	vi._strip_radius.suffix = "mm"
	# true so a trailing "." is kept (Godot only preserves it in that mode).
	# Keys are applied by compose_typed_char so the caret is not parked at 0.
	vi._strip_radius.update_on_text_changed = true
	# 88 px clipped "10.0 mm" to a tail that read "0.0 mm" (sx-035 L3).
	# Floor matches the finish-bar LineEdit so "10 mm" / "100 mm" stay whole.
	vi._strip_radius.custom_minimum_size = Vector2(UiScale.px(140), 0)
	vi._strip_radius.tooltip_text = "Fillet radius / Chamfer distance — edit, then Tab or Enter"
	var strip_le_fit = vi._strip_radius.get_line_edit()
	if strip_le_fit != null:
		strip_le_fit.custom_minimum_size = Vector2(UiScale.px(110), 0)
	vi._strip_radius.value_changed.connect(func(v: float) -> void:
		if _strip_radius_syncing:
			return
		# Arrow clicks focus the line before the value moves. A partial typed
		# string must not be overwritten; an arrow step must reach the panel
		# or focus-exit writes the old panel value back over the step.
		# A partial or finished type owns the characters. Push the parsed line,
		# not the spin's snapped value, and do not rewrite the line.
		if _strip_radius_editing and _strip_user_typed():
			var typing = vi._strip_radius.get_line_edit()
			if typing != null and SxUi.mid_entry(typing):
				_push_parsed_strip_radius()
				return
		if vi.ops_panel != null and vi.ops_panel.has_method("set_dressup_radius"):
			vi.ops_panel.set_dressup_radius(v)
		# Godot's deferred editing toggle reformats the line after reveal.
		SxUi.defer_reveal_committed_spin(vi._strip_radius, v))
	var strip_le = vi._strip_radius.get_line_edit()
	SxUi.use_armed_replace_select(strip_le)
	strip_le.focus_entered.connect(func() -> void:
		if _strip_radius_syncing:
			return
		_strip_radius_editing = true
		_panel_changed_while_strip_focused = false
		# Tab onto a latched partial ("0.0" from typing 10 in the panel) must
		# not become the model. The panel value is source of truth until the
		# user types here.
		# A same-frame burst already changed the type counter. Do not put the
		# model number back over those characters.
		if not SxUi.typed_since_intent(strip_le) \
				and vi.ops_panel != null and vi.ops_panel.has_method("dressup_radius"):
			var model: float = vi.ops_panel.dressup_radius()
			var parsed = _parse_strip_radius_text(strip_le.text)
			if is_nan(parsed) or not is_equal_approx(parsed, model):
				_write_strip_radius(model, true)
		if SxUi.typed_since_intent(strip_le):
			_strip_focus_text = ""
		else:
			_strip_focus_text = strip_le.text
		SxUi.arm_replace_on_focus(strip_le))
	strip_le.focus_exited.connect(func() -> void:
		SxUi.disarm_replace(strip_le)
		if _strip_radius_syncing:
			return
		_strip_radius_editing = false
		if _panel_changed_while_strip_focused:
			_sync_strip_dressup_radius()
		else:
			_commit_strip_radius()
			_sync_strip_dressup_radius()
		_panel_changed_while_strip_focused = false
		# Tab defaulted onto AF 10 / other strip chips before the gui_input
		# handler ran; pull the keys back so 3/4/6/8 still orbit.
		if _strip_focus_landed_on_chip():
			vi.return_viewport_keys.call_deferred()
		var shown = vi._strip_radius.value
		SxUi.defer_reveal_committed_spin(vi._strip_radius, shown))
	strip_le.text_submitted.connect(func(_t: String) -> void:
		_commit_strip_radius()
		_sync_strip_dressup_radius()
		if vi.ops_panel != null:
			vi.ops_panel.commit_radius_field_enter()
		vi.return_viewport_keys()
		var shown = vi._strip_radius.value
		SxUi.defer_reveal_committed_spin(vi._strip_radius, shown))
	# Tab commits the number and keeps the keys on the viewport. Default
	# focus-next lands on the AF 10 chip, which eats Enter (sets jaw_af) and
	# looks like a stray digit when the walker types again.
	strip_le.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				SxUi.claim_keyboard_focus(strip_le)
			return
		if SxUi.swallow_rejected_echo(event):
			strip_le.accept_event()
			return
		if not SxUi.press_accepted(event):
			return
		var key = event as InputEventKey
		if key.keycode == KEY_TAB:
			_commit_strip_radius()
			_sync_strip_dressup_radius()
			vi.return_viewport_keys()
			strip_le.accept_event()
			return
		if (key.ctrl_pressed or key.meta_pressed) and not key.alt_pressed \
				and key.keycode == KEY_A:
			SxUi.claim_keyboard_focus(strip_le)
			strip_le.select_all()
			strip_le.accept_event()
			return
		var ch = SxUi.numeric_key_char(key)
		if ch == "":
			return
		if not strip_le.has_focus() or not strip_le.is_editing():
			SxUi.claim_keyboard_focus(strip_le)
		# Walk failure-shots send isometric "7" while StripR still holds "10"
		# from the previous row (N5 type_into, no Tab). "10"+"7" clamps to
		# 100 and A9 applies r=100. A complete committed number plus a digit
		# that would exceed max is a view key, not a radius edit (1+"7"=17
		# still types).
		if _strip_digit_is_view_overflow(strip_le, ch):
			vi.return_viewport_keys()
			strip_le.accept_event()
			if vi.camera != null:
				vi.camera.handle_input(event, true)
			vi._emit_view_key_status(event)
			return
		SxUi.write_typed_text(strip_le, SxUi.compose_typed_char(strip_le, ch))
		strip_le.accept_event())
	_strip_radius_box.add_child(vi._strip_radius)
	SxUi.pin_fmt_mm(vi._strip_radius)
	SxUi.reveal_committed_spin(vi._strip_radius, vi._strip_radius.value)
	# Jaw AF quick configs — wrench path without opening Variables dock.
	_strip_jaw_box = HBoxContainer.new()
	_strip_jaw_box.name = "StripJawAF"
	_strip_jaw_box.visible = false
	_strip_jaw_box.add_theme_constant_override("separation", 2)
	row.add_child(_strip_jaw_box)
	var jaw_lbl = Label.new()
	jaw_lbl.text = "AF"
	jaw_lbl.add_theme_font_size_override("font_size", UiScale.body())
	_strip_jaw_box.add_child(jaw_lbl)
	for af_size in [10, 12, 14]:
		var jb = Button.new()
		jb.name = "StripJaw%d" % af_size
		jb.text = str(af_size)
		jb.custom_minimum_size = Vector2(32, 0)
		jb.tooltip_text = "Set jaw_af = %d (config %d)" % [af_size, af_size]
		jb.focus_mode = Control.FOCUS_CLICK
		jb.pressed.connect(_ctx_jaw_af.bind(af_size))
		_strip_jaw_box.add_child(jb)
	_strip_sketch = Button.new()
	_strip_sketch.text = "Sketch"
	_strip_sketch.tooltip_text = "Sketch on the selected face (then Extrude from the sketch bar)"
	_strip_sketch.pressed.connect(func() -> void: vi.sketch_requested.emit())
	row.add_child(_strip_sketch)
	_strip_look = Button.new()
	_strip_look.text = "Look at"
	_strip_look.tooltip_text = "Orient the camera normal to the selected face"
	_strip_look.pressed.connect(func() -> void: vi._ctx_look_at())
	row.add_child(_strip_look)
	_strip_plane = Button.new()
	_strip_plane.text = "Active plane"
	_strip_plane.tooltip_text = "Use the selected flat face as the body-move plane"
	_strip_plane.pressed.connect(func() -> void: vi._ctx_set_active_plane())
	row.add_child(_strip_plane)
	_strip_hide = Button.new()
	_strip_hide.text = "Hide"
	_strip_hide.pressed.connect(func() -> void: vi._ctx_hide())
	row.add_child(_strip_hide)
	_strip_delete = Button.new()
	_strip_delete.text = "Delete"
	_strip_delete.pressed.connect(func() -> void: vi._ctx_delete())
	row.add_child(_strip_delete)
	_strip_click_focus(row)
	vi._selection_strip.visibility_changed.connect(_layout_selection_strip)
	if not vi.resized.is_connected(_layout_selection_strip):
		vi.resized.connect(_layout_selection_strip)
	if vi.is_inside_tree():
		var vp = vi.get_viewport()
		if vp != null and not vp.size_changed.is_connected(_layout_selection_strip):
			vp.size_changed.connect(_layout_selection_strip)
	for child in row.get_children():
		var c = child as Control
		if c == null:
			continue
		if not c.visibility_changed.is_connected(_layout_selection_strip):
			c.visibility_changed.connect(_layout_selection_strip)
		if not c.item_rect_changed.is_connected(_layout_selection_strip):
			c.item_rect_changed.connect(_layout_selection_strip)

func _build_dim_edit_popup() -> void:
	var vi = host
	vi._dim_edit_popup = PopupPanel.new()
	vi._dim_edit_popup.name = "DimEditPopup"
	vi.add_child(vi._dim_edit_popup)
	var row = HBoxContainer.new()
	vi._dim_edit_popup.add_child(row)
	var lbl = Label.new()
	lbl.text = "Dim:"
	row.add_child(lbl)
	vi._dim_edit_line = LineEdit.new()
	# Wide enough for "45.0" (and a short suffix) without scrolling the tail.
	vi._dim_edit_line.name = "DimEditLine"
	vi._dim_edit_line.custom_minimum_size = Vector2(160, 0)
	vi._dim_edit_line.select_all_on_focus = false
	SxUi.use_armed_replace_select(vi._dim_edit_line)
	vi._dim_edit_line.focus_entered.connect(_on_dim_edit_line_focus_entered)
	vi._dim_edit_line.gui_input.connect(vi._on_dim_edit_line_gui_input)
	vi._dim_edit_line.text_changed.connect(_on_dim_edit_line_text_changed)
	vi._dim_edit_line.text_submitted.connect(_apply_dim_edit)
	row.add_child(vi._dim_edit_line)
	vi._dim_edit_popup.popup_hide.connect(_on_dim_edit_popup_hide)


## Open the in-viewport dimension editor for dimensions[index] (SELECT click
## on the label). Enter commits + re-solves; Esc / clicking away cancels.
func _show_dim_edit(index: int) -> void:
	var vi = host
	if vi.sketch_mode == null or vi._dim_edit_popup == null:
		return
	if index < 0 or index >= vi.sketch_mode.dimensions.size():
		return
	# A deferred re-open must not wipe digits the user already typed.
	if vi._dim_edit_popup.visible and _dim_edit_index == index and vi._dim_edit_typed != "":
		return
	_dim_edit_index = index
	vi._dim_edit_replace = true
	vi._dim_edit_typed = ""
	# The click that opens the editor hovered the label and planted an ✕.
	# Block further plants until the popup closes.
	if vi.measure_overlay != null:
		vi.measure_overlay.set_sketch_measure_blocked(true)
	var dim: Dictionary = vi.sketch_mode.dimensions[index]
	vi._dim_edit_line.text = String.num(vi.sketch_mode._ensure_label_layout()._dimension_display_value(dim), 3)
	var at = Vector2i(vi.get_viewport().get_mouse_position()) + Vector2i(8, 8)
	var win = vi.get_window()
	if win != null:
		at += win.position
	vi._dim_edit_popup.popup(Rect2i(at, Vector2i(240, 40)))
	# Focus after popup() returns so Window focus_entered / tree_exited are
	# not re-entered while the popup is still wiring those connections.
	vi._dim_edit_select_gen += 1
	_focus_dim_edit_line_if_gen.call_deferred(vi._dim_edit_select_gen)

func _reassert_dim_edit_text(_expected: String) -> void:
	var vi = host
	if vi._dim_edit_line == null or not is_instance_valid(vi._dim_edit_line):
		return
	# The call was scheduled with the first key of a burst. Later keys in
	# that same frame already extended `_dim_edit_typed`; putting the old
	# snapshot back is how "45" becomes "4".
	var text = vi._dim_edit_typed
	if str(vi._dim_edit_line.text) == text:
		vi._dim_edit_line.caret_column = text.length()
		vi._dim_edit_line.deselect()
		return
	vi._dim_edit_line.text = text
	vi._dim_edit_line.caret_column = text.length()
	vi._dim_edit_line.deselect()

func _focus_dim_edit_line_if_gen(gen: int) -> void:
	var vi = host
	if gen != vi._dim_edit_select_gen:
		return
	if vi._dim_edit_line == null:
		return
	if not vi._dim_edit_line.has_focus():
		vi._dim_edit_line.grab_focus()
	_select_dim_edit_all_if_gen(gen)

func _on_dim_edit_line_focus_entered() -> void:
	var vi = host
	# Seed writes bump the generation before grab_focus. A late focus_entered
	# must not re-arm replace or select_all the first digit.
	if _dim_edit_seed_seen != vi._dim_edit_seed_gen:
		_dim_edit_seed_seen = vi._dim_edit_seed_gen
		vi._dim_edit_replace = false
		return
	vi._dim_edit_replace = true
	vi._dim_edit_typed = ""
	if vi._dim_edit_line == null:
		return
	# Do not arm_replace_on_focus: its deferred select calls edit(), and the
	# next key is then inserted by LineEdit before this handler runs.
	vi._dim_edit_select_gen += 1
	_select_dim_edit_all_if_gen.call_deferred(vi._dim_edit_select_gen)

func _on_dim_edit_line_text_changed(_new_text: String) -> void:
	var vi = host
	# A pending deferred select_all from the focusing click must not re-select
	# the first typed digit.
	vi._dim_edit_select_gen += 1

func _select_dim_edit_all_if_gen(gen: int) -> void:
	var vi = host
	if gen != vi._dim_edit_select_gen:
		return
	if vi._dim_edit_line == null:
		return
	# Skip once a digit has replaced the value, or the next key deletes it.
	if not vi._dim_edit_replace and not SxUi.replace_armed(vi._dim_edit_line):
		return
	vi._dim_edit_line.select_all()

func _on_dim_edit_popup_hide() -> void:
	var vi = host
	if vi.measure_overlay == null:
		return
	vi.measure_overlay.clear_pair()
	vi.measure_overlay.set_sketch_measure_blocked(false)


## Close the label editor without the Godot 4.7 double disconnect of the
## parent window's focus_entered / tree_exited (embedded FLAG_POPUP hide).
func _hide_dim_edit_popup() -> void:
	var vi = host
	vi._dim_edit_replace = false
	vi._dim_edit_typed = ""
	vi._dim_edit_select_gen += 1
	vi._dim_edit_seed_gen += 1
	if vi._dim_edit_line != null and is_instance_valid(vi._dim_edit_line):
		SxUi.release_line_now(vi._dim_edit_line)
	if vi._dim_edit_popup != null and is_instance_valid(vi._dim_edit_popup):
		var was_popup = vi._dim_edit_popup.get_flag(Window.FLAG_POPUP)
		if was_popup:
			vi._dim_edit_popup.set_flag(Window.FLAG_POPUP, false)
		if vi._dim_edit_popup.visible:
			vi._dim_edit_popup.hide()
		if was_popup:
			vi._dim_edit_popup.set_flag(Window.FLAG_POPUP, true)
	if vi.measure_overlay != null:
		vi.measure_overlay.clear_pair()
		vi.measure_overlay.set_sketch_measure_blocked(false)
	vi.return_viewport_keys()


## Undo / redo / tool keys while the label editor is open but the user has
## not typed. The popup eats the key, so main `_unhandled_input` never sees it.

func _apply_dim_edit(text: String) -> void:
	var vi = host
	vi._dim_edit_replace = false
	vi._dim_edit_typed = ""
	if vi.measure_overlay != null:
		vi.measure_overlay.clear_pair()
	_hide_dim_edit_popup()
	if vi.sketch_mode == null or _dim_edit_index < 0:
		return
	var v = text.to_float()
	if v <= 0.0:
		vi.status.emit("Dimension must be a positive number")
		return
	var dim_index = _dim_edit_index
	# Capture the record first. set_dimension_value rebuilds labels (#154)
	# and the index may no longer be this slot's centre-to-centre dim.
	var edited: Dictionary = {}
	if dim_index < vi.sketch_mode.dimensions.size():
		edited = (vi.sketch_mode.dimensions[dim_index] as Dictionary).duplicate(true)
	var result: String = vi.sketch_mode.set_dimension_value(dim_index, v)
	_dim_edit_index = -1
	if result == "failed":
		vi.status.emit("Dimension rejected — constraints could not be satisfied")
	elif result != "":
		var slot_text = ""
		if vi.sketch_mode.has_method("slot_cc_status_for_dim"):
			slot_text = str(vi.sketch_mode.slot_cc_status_for_dim(dim_index))
		if slot_text == "" and vi.sketch_mode.has_method("slot_cc_status_for_record"):
			edited["value"] = v
			slot_text = str(vi.sketch_mode.slot_cc_status_for_record(edited))
		if slot_text != "":
			vi.status.emit(slot_text)
		else:
			vi.status.emit("Dimension updated")

func _refresh_selection_strip() -> void:
	var vi = host
	if vi._selection_strip == null:
		return
	var has_instance = vi.view != null and vi.view.selected_instance != ""
	var has = (vi.view != null and vi.view.selected_body != "") or has_instance
	# Sketch mode is modal: its toolbar takes the top-center slot, and the
	# strip's body verbs don't apply while sketching.
	var sketching = vi.sketch_mode != null and vi.sketch_mode.active
	# The shield sits on the old Extrude button. A new sketch puts that button
	# back; drop the shield so the finish bar can be clicked.
	if sketching:
		vi._disarm_finish_click_shield()
	vi._selection_strip.visible = has and vi._place_kind == "" and not sketching
	vi._selection_strip.mouse_filter = Control.MOUSE_FILTER_STOP if vi._selection_strip.visible \
			else Control.MOUSE_FILTER_IGNORE
	if vi._shell_chrome != null:
		vi._shell_chrome.sync()
	if not has:
		return
	# Instances get a slim strip: Delete only (modeling ops act on bodies).
	var multi_body = not has_instance and vi.view.selected_bodies.size() >= 2 \
			and vi.view.selected_face == ""
	_strip_fuse.visible = multi_body
	_strip_cut.visible = multi_body
	_strip_common.visible = multi_body
	_strip_group.visible = not has_instance and vi.view.selection_size() > 0
	_strip_similar.visible = not has_instance and vi.view.selected_body != ""
	_strip_fillet.visible = not has_instance
	_strip_chamfer.visible = not has_instance
	_sync_strip_dressup_radius()
	_sync_strip_jaw_af()
	_strip_hole.visible = not has_instance
	_strip_hole_wizard.visible = not has_instance
	_strip_clash.visible = multi_body
	_strip_triball.visible = not has_instance
	_strip_sketch.visible = not has_instance and vi.view.selected_face != ""
	_strip_look.visible = not has_instance and vi.view.selected_face != ""
	_strip_plane.visible = not has_instance and vi.view.selected_face != ""
	_strip_hide.visible = not has_instance
	_strip_delete.visible = true
	_layout_selection_strip()
	call_deferred("_layout_selection_strip")

func selection_strip_global_rect() -> Rect2:
	var vi = host
	if vi._selection_strip == null or not vi._selection_strip.visible:
		return Rect2()
	return vi._selection_strip.get_global_rect()


## Bottom of the part chip row in viewport pixels, including a wrapped second
## line and any panel shadow drawn outside the control rect. -1 when hidden.
func selection_strip_content_bottom() -> float:
	var vi = host
	if vi._selection_strip == null or not vi._selection_strip.visible:
		return -1.0
	var bottom = vi._control_visual_end_y(vi._selection_strip)
	var row = _selection_strip_row()
	if row == null:
		return bottom
	for child in row.get_children():
		var c = child as Control
		if c == null or not c.visible:
			continue
		var r = c.get_global_rect()
		if r.size.x < 1.0 or r.size.y < 1.0:
			continue
		bottom = maxf(bottom, r.end.y)
	return bottom

## Left-anchor SelectionStrip below the menu row and wrap it inside the window.
func _layout_selection_strip() -> void:
	var vi = host
	if vi._selection_strip == null:
		return
	if _layout_strip_busy:
		_strip_layout_again = true
		return
	if not vi._selection_strip.visible:
		if _last_strip_rect != Rect2() or _last_strip_bottom >= 0.0:
			_last_strip_rect = Rect2()
			_last_strip_bottom = -1.0
			vi.selection_strip_laid_out.emit()
		return
	_layout_strip_busy = true
	_strip_layout_again = false
	var x_fixed = _selection_strip_x_fixed()
	var y_fixed = vi._finish_click_strip_y(_selection_strip_y_fixed())
	var vp_w = vi.size.x
	if vi.get_viewport() != null:
		vp_w = vi.get_viewport().get_visible_rect().size.x
	var max_w = maxf(32.0, vp_w - x_fixed - 8.0)
	var content_w = _selection_strip_content_width()
	var w = minf(content_w, max_w)
	vi._selection_strip.position = Vector2(x_fixed, y_fixed)
	vi._selection_strip.custom_minimum_size = Vector2(w, 0.0)
	vi._selection_strip.size.x = w
	var row = _selection_strip_row()
	if row != null:
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.custom_minimum_size.x = 0.0
	vi._selection_strip.reset_size()
	if vi._selection_strip.size.x > w + 0.5:
		vi._selection_strip.size.x = w
	var pad_v = _selection_strip_panel_pad_v()
	var inner_w = maxf(8.0, w - _selection_strip_panel_pad_h())
	var wrapped_h = _selection_strip_wrapped_height(inner_w) + pad_v
	var h = maxf(vi._selection_strip.size.y, wrapped_h)
	vi._selection_strip.size = Vector2(w, h)
	_fit_selection_strip_to_chips()
	_layout_strip_busy = false
	if _strip_layout_again:
		_layout_selection_strip()
	vi._sync_chip_mouse_under_extrude()
	var r = selection_strip_global_rect()
	var bottom = selection_strip_content_bottom()
	if r != _last_strip_rect or not is_equal_approx(bottom, _last_strip_bottom):
		_last_strip_rect = r
		_last_strip_bottom = bottom
		vi.selection_strip_laid_out.emit()


## Grow the strip so a wrapped HFlow line is inside the panel, not drawn
## past the rect the Timeline uses as the chip-row bottom.
func _fit_selection_strip_to_chips() -> void:
	var vi = host
	if vi._selection_strip == null:
		return
	var row = _selection_strip_row()
	if row == null:
		return
	vi._selection_strip.notification(Container.NOTIFICATION_SORT_CHILDREN)
	row.notification(Container.NOTIFICATION_SORT_CHILDREN)
	var pad_bottom = 0.0
	var sb = vi._selection_strip.get_theme_stylebox("panel")
	if sb != null:
		pad_bottom = sb.get_margin(SIDE_BOTTOM)
	var origin_y = vi._selection_strip.get_global_rect().position.y
	var chips_bottom = origin_y
	for child in row.get_children():
		var c = child as Control
		if c == null or not c.visible:
			continue
		var cr = c.get_global_rect()
		if cr.size.y < 1.0:
			continue
		chips_bottom = maxf(chips_bottom, cr.end.y)
	var inner_w = maxf(8.0, vi._selection_strip.size.x - _selection_strip_panel_pad_h())
	var wrapped = _selection_strip_wrapped_height(inner_w) + _selection_strip_panel_pad_v()
	var want = maxf(wrapped, chips_bottom - origin_y + pad_bottom)
	if want > vi._selection_strip.size.y + 0.5:
		vi._selection_strip.size.y = want
		vi._selection_strip.notification(Container.NOTIFICATION_SORT_CHILDREN)
		row.notification(Container.NOTIFICATION_SORT_CHILDREN)

func _selection_strip_row() -> Container:
	var vi = host
	if vi._selection_strip == null:
		return null
	for child in vi._selection_strip.get_children():
		if child is Container:
			return child as Container
	return null

func _selection_strip_x_fixed() -> float:
	var vi = host
	vi._ensure_left_stack_layout_wire()
	var x_fixed = ChromeDock.rail_right
	var left_stack = vi._named_chrome_control("LeftStack")
	if left_stack != null:
		var lr = vi._rect_in_this(left_stack)
		# Largest column width any selection state yields (Modify min 230,
		# plus hidden CardPanel / face-ops rows). Never a function of the
		# strip's own content, so Fillet/Chamfer stay put across states.
		var stack_w = vi._left_stack_column_width(left_stack)
		x_fixed = maxf(x_fixed, lr.position.x + stack_w + 8.0)
	_strip_x_floor = maxf(_strip_x_floor, x_fixed)
	return _strip_x_floor

func _selection_strip_y_fixed() -> float:
	var vi = host
	var y_fixed = ChromeDock.top_inset
	var tc = vi._cached_top_chrome_node()
	if tc != null and tc.visible:
		var tr = vi._rect_in_this(tc)
		y_fixed = maxf(y_fixed, tr.end.y + 4.0)
	return y_fixed

func _selection_strip_content_width() -> float:
	var row := _selection_strip_row()
	if row == null:
		return 1.0
	var h_sep := float(row.get_theme_constant("h_separation"))
	if h_sep <= 0.0:
		h_sep = 6.0
	var sum := 0.0
	var n := 0
	for child in row.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		var cw := c.get_combined_minimum_size().x
		if cw <= 0.0:
			cw = maxf(c.size.x, c.custom_minimum_size.x)
		if n > 0:
			sum += h_sep
		sum += cw
		n += 1
	return maxf(1.0, sum + _selection_strip_panel_pad_h())

func _selection_strip_wrapped_height(inner_w: float) -> float:
	var row := _selection_strip_row()
	if row == null:
		return 0.0
	var h_sep := float(row.get_theme_constant("h_separation"))
	var v_sep := float(row.get_theme_constant("v_separation"))
	if h_sep <= 0.0:
		h_sep = 6.0
	if v_sep <= 0.0:
		v_sep = 4.0
	var x := 0.0
	var row_h := 0.0
	var total := 0.0
	var rows := 0
	for child in row.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		var cs := c.get_combined_minimum_size()
		if cs.x <= 0.0:
			cs.x = maxf(c.size.x, 1.0)
		if cs.y <= 0.0:
			cs.y = maxf(c.size.y, 1.0)
		if x > 0.0 and x + h_sep + cs.x > inner_w + 0.5:
			if rows > 0:
				total += v_sep
			total += row_h
			rows += 1
			x = 0.0
			row_h = 0.0
		if x > 0.0:
			x += h_sep
		x += cs.x
		row_h = maxf(row_h, cs.y)
	if row_h > 0.0:
		if rows > 0:
			total += v_sep
		total += row_h
	return total

func _selection_strip_panel_pad_h() -> float:
	var vi = host
	if vi._selection_strip == null:
		return 0.0
	var sb = vi._selection_strip.get_theme_stylebox("panel")
	if sb == null:
		return 0.0
	return sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)

func _selection_strip_panel_pad_v() -> float:
	var vi = host
	if vi._selection_strip == null:
		return 0.0
	var sb = vi._selection_strip.get_theme_stylebox("panel")
	if sb == null:
		return 0.0
	return sb.get_margin(SIDE_TOP) + sb.get_margin(SIDE_BOTTOM)

func _strip_focus_landed_on_chip() -> bool:
	var vi = host
	var vp = vi.get_viewport()
	if vp == null or vi._selection_strip == null:
		return false
	var f = vp.gui_get_focus_owner()
	if f == null or f == vi:
		return false
	if not vi._selection_strip.is_ancestor_of(f):
		return false
	return f is Button


## Strip chips are clicked, not tab-stops. FOCUS_ALL on AF 10 stole Tab from R.
func _strip_click_focus(n: Node) -> void:
	if n is Button:
		(n as Button).focus_mode = Control.FOCUS_CLICK
	for c in n.get_children():
		_strip_click_focus(c)

func _on_dressup_armed_changed(armed: bool, _is_fillet: bool) -> void:
	var vi = host
	_ensure_dressup_radius_connected()
	_sync_strip_dressup_radius()
	# Do not grab the R field. N2 / rule 39: after arming, view keys 3/4/6/8
	# must still work; the walker clicks the field when they want to type.
	if armed:
		vi.return_viewport_keys()

func _ensure_dressup_radius_connected() -> void:
	var vi = host
	if _dressup_radius_connected or vi.ops_panel == null:
		return
	if vi.ops_panel.has_signal("dressup_radius_changed"):
		vi.ops_panel.dressup_radius_changed.connect(_on_dressup_radius_changed)
		_dressup_radius_connected = true

func _on_dressup_radius_changed(v: float) -> void:
	var vi = host
	if vi._strip_radius == null:
		return
	# Only skip when the user is mid-typing in the strip. A latched partial
	# ("0.0" vs panel 10) is not a user edit — overwrite it.
	# An echo of the number just parsed from this line is the same edit.
	if _strip_line_focused() and _strip_user_typed():
		if _typed_strip_disagrees(v):
			_panel_changed_while_strip_focused = true
		return
	_write_strip_radius(v)


## True when `v` is not the number currently typed in the strip.
## A matching echo must not make commit throw the line away.
func _typed_strip_disagrees(v: float) -> bool:
	var vi = host
	var typed = _parsed_strip_radius()
	if is_nan(typed) or vi._strip_radius == null:
		return true
	var clamped = clampf(typed, vi._strip_radius.min_value, vi._strip_radius.max_value)
	return not is_equal_approx(clamped, v)

func _parsed_strip_radius() -> float:
	var vi = host
	if vi._strip_radius == null:
		return NAN
	var le = vi._strip_radius.get_line_edit()
	if le == null:
		return NAN
	return _parse_strip_radius_text(le.text)


## The typed line is the radius. The spin's `.value` can be a step snap
## (1.5 → 1.53 was a later digit, but a snap must not land either).
func _push_parsed_strip_radius() -> void:
	var vi = host
	if vi.ops_panel == null or not vi.ops_panel.has_method("set_dressup_radius"):
		return
	var parsed = _parsed_strip_radius()
	if is_nan(parsed) or vi._strip_radius == null:
		return
	var clamped = clampf(parsed, vi._strip_radius.min_value, vi._strip_radius.max_value)
	if vi.ops_panel.has_method("dressup_radius") \
			and is_equal_approx(vi.ops_panel.dressup_radius(), clamped):
		return
	vi.ops_panel.set_dressup_radius(clamped)

func _parse_strip_radius_text(text: String) -> float:
	var t := text.strip_edges().replace("mm", "").replace("MM", "").strip_edges()
	if t.is_empty() or t == "." or t == "-" or not t.is_valid_float():
		return NAN
	return float(t)


## True when appending `ch` would clamp past max while the line already
## equals the committed dressup radius (view-key leftover, not typing 17).
func _strip_digit_is_view_overflow(le: LineEdit, ch: String) -> bool:
	var vi = host
	if le == null or ch.is_empty() or vi._strip_radius == null:
		return false
	# Only camera digits (1–4, 6–8). 0/5/9 still type so echo "200" can
	# reach the line (replan19_keys); 7 from failure-shot iso does not.
	if not "1234678".contains(ch):
		return false
	# A replace-on-focus / selection is a new number (7 → 7), not 107.
	if SxUi.replace_armed(le) or le.has_selection():
		return false
	var next_val = _parse_strip_radius_text(str(le.text) + ch)
	if is_nan(next_val) or next_val <= vi._strip_radius.max_value + 1e-6:
		return false
	var current = _parsed_strip_radius()
	if is_nan(current):
		return false
	if vi.ops_panel == null or not vi.ops_panel.has_method("dressup_radius"):
		return false
	return is_equal_approx(current, vi.ops_panel.dressup_radius())

func _strip_line_focused() -> bool:
	var vi = host
	if vi._strip_radius == null:
		return false
	var le = vi._strip_radius.get_line_edit()
	return le != null and le.has_focus()

func _strip_user_typed() -> bool:
	var vi = host
	if vi._strip_radius == null:
		return false
	var le = vi._strip_radius.get_line_edit()
	if le == null:
		return false
	return le.text != _strip_focus_text

func _write_strip_radius(v: float, force := false) -> void:
	var vi = host
	if vi._strip_radius == null:
		return
	var le = vi._strip_radius.get_line_edit()
	if not force and le != null and le.has_focus() and _strip_user_typed():
		return
	_strip_radius_syncing = true
	SxUi.reveal_committed_spin(vi._strip_radius, v)
	if le != null:
		_strip_focus_text = le.text
	_strip_radius_syncing = false

func _commit_strip_radius() -> void:
	var vi = host
	if vi._strip_radius == null or vi.ops_panel == null:
		return
	var armed = vi.ops_panel._pending == OpsPanel.Pending.FILLET_EDGES \
			or vi.ops_panel._pending == OpsPanel.Pending.CHAMFER_EDGES
	if not armed:
		return
	# Unfocused leftover LineEdit (box dim 100, or view-key 107 clamped)
	# must not overwrite the panel value the walker already typed (N5=10).
	if not _strip_line_focused() or _panel_changed_while_strip_focused \
			or not _strip_user_typed():
		if vi.ops_panel.has_method("dressup_radius"):
			_write_strip_radius(vi.ops_panel.dressup_radius())
		return
	var le = vi._strip_radius.get_line_edit()
	var parsed = NAN
	if le != null:
		parsed = _parse_strip_radius_text(le.text)
	if is_nan(parsed):
		if vi.ops_panel.has_method("dressup_radius"):
			_write_strip_radius(vi.ops_panel.dressup_radius())
		return
	var was_editing = _strip_radius_editing
	_strip_radius_editing = false
	var clamped = clampf(parsed, vi._strip_radius.min_value, vi._strip_radius.max_value)
	SxUi.reveal_committed_spin(vi._strip_radius, clamped)
	if vi.ops_panel.has_method("set_dressup_radius"):
		vi.ops_panel.set_dressup_radius(clamped)
	_strip_radius_editing = was_editing
	if le != null:
		_strip_focus_text = le.text

func _sync_strip_dressup_radius() -> void:
	var vi = host
	_ensure_dressup_radius_connected()
	if _strip_radius_box == null:
		return
	var armed = false
	if vi.ops_panel != null:
		armed = vi.ops_panel._pending == OpsPanel.Pending.FILLET_EDGES \
				or vi.ops_panel._pending == OpsPanel.Pending.CHAMFER_EDGES
	_strip_radius_box.visible = armed
	if vi._strip_radius == null:
		return
	if armed:
		# Typed 1 / 1.5 / 10 must not snap to the arrow step.
		vi._strip_radius.min_value = 0.05
		vi._strip_radius.max_value = 100.0
		vi._strip_radius.custom_arrow_step = 0.5
		vi._strip_radius.step = 0.001
	if not armed:
		return
	if _strip_line_focused() and _strip_user_typed():
		if vi.ops_panel != null and vi.ops_panel.has_method("dressup_radius") \
				and _typed_strip_disagrees(vi.ops_panel.dressup_radius()):
			_panel_changed_while_strip_focused = true
		return
	if vi.ops_panel != null and vi.ops_panel.has_method("dressup_radius"):
		_write_strip_radius(vi.ops_panel.dressup_radius())
		var le = vi._strip_radius.get_line_edit()
		if le != null:
			_strip_focus_text = le.text
			SxUi.pin_line_start(le)

func _sync_strip_jaw_af() -> void:
	var vi = host
	if _strip_jaw_box == null:
		return
	# AF 10/12/14 only when this body actually drives jaw_af (a hex opening).
	# A plain extrude has the seeded variable and no jaw, so the chips stay hidden.
	_strip_jaw_box.visible = vi.view != null and vi.view.selected_instance == "" \
			and _body_uses_jaw_af(vi.view.selected_body)


## True when a feature of `body_id` stores a `jaw_af` expression (hex diameter).
func _body_uses_jaw_af(body_id: String) -> bool:
	var vi = host
	if vi.view == null or vi.view.doc == null or body_id == "" \
			or not vi.view.doc.has_method("graph_features"):
		return false
	var own = {}
	var feats: Array = vi.view.doc.graph_features()
	for f in feats:
		if str(f.get("output_body", "")) == body_id:
			var fid = str(f.get("id", ""))
			if fid != "":
				own[fid] = true
	for f in feats:
		var params = str(f.get("params", ""))
		if not params.contains("jaw_af"):
			continue
		if own.has(str(f.get("id", ""))):
			return true
		if str(f.get("output_body", "")) == body_id:
			return true
		var parsed = JSON.parse_string(params)
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		for key in ["target", "blank", "tool", "a", "b", "body"]:
			var id = str(parsed.get(key, ""))
			if id != "" and own.has(id):
				return true
	return false

func _ctx_jaw_af(size: int) -> void:
	var vi = host
	if Time.get_ticks_msec() < vi._post_finish_chip_guard_until_msec:
		return
	if vi.view == null or vi.view.doc == null:
		vi.status.emit("Failed to set jaw_af")
		return
	if not vi.view.doc.set_variable("jaw_af", str(size)):
		vi.status.emit("Failed to set jaw_af")
		return
	var fitted = true
	if vi.ops_panel != null and vi.ops_panel.has_method("reclamp_hex_openings"):
		fitted = vi.ops_panel.reclamp_hex_openings()
	if fitted:
		vi.view.doc.save_configuration(str(size))
		vi.view.doc.activate_configuration(str(size))
	vi.view.graph_changed()
	vi.view.refresh()
	vi.view.document_changed.emit()
	var err = ""
	if vi.view.doc.has_method("last_graph_error"):
		err = str(vi.view.doc.last_graph_error())
	if err != "":
		vi.status.emit("jaw_af = %d (config %d) — regenerate: %s" % [size, size, err])
	else:
		vi.status.emit("jaw_af = %d (config %d)" % [size, size])
