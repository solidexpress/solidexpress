class_name InputContexts
extends RefCounted
## Context handlers for InputQueue. Bound as named actions.


static func gui(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	# Prefer `_input` for model pointers (works when this Control is not the
	# hovered target). Keep `_gui_input` as a fallback for headless tests and
	# for sketch which historically used Control-local events.
	# Length keys during a rubber-band must beat camera nav here too: a canvas
	# click focuses this Control, so Godot delivers the next keys to _gui_input.
	# Unfocused Distance 7.5 (no preview) uses the same gate.
	vi._note_numeric_press_target(event)
	if SxUi.swallow_rejected_echo(event):
		vi.accept_event()
		return true
	if SxUi.press_accepted(event):
		var early_key := event as InputEventKey
		if vi._consume_numeric_select_all(early_key):
			vi.accept_event()
			return true
		if vi._route_prefocus_numeric_key(early_key):
			vi.accept_event()
			return true
		vi._promote_visible_numeric_line()
	if vi._try_route_length_key(event):
		vi.accept_event()
		return true
	if event is InputEventKey and (vi._text_field_has_focus() or vi._sketch_keys_blocked()):
		return true
	var allow_scroll := vi._camera_may_scroll(event)
	if vi.camera != null and vi.camera.is_nav_event(event, allow_scroll):
		if vi.camera.handle_input(event, allow_scroll):
			vi.accept_event()
		return true
	# Place is owned entirely by `_input` — do not swallow `_gui_input` here.
	if vi._place_kind != "" or vi._picking_active_plane:
		return true
	# Up To Surface pick before sketch clicks, same order as `_input`.
	if vi._input_up_to_face_pick(event):
		vi.accept_event()
		return true
	if vi.sketch_mode != null and vi.sketch_mode.active:
		# Dim / distance already own the key; do not re-seed a single digit.
		if event is InputEventKey and vi._sketch_keys_blocked():
			return true
		# `_gui_input` position is local. A chip that `_input` already treated
		# as chrome must not fall through here and become a line point.
		if event is InputEventMouse:
			var gp := vi._pointer_viewport_pos(event as InputEventMouse)
			if vi._over_chrome(gp) or not vi._viewport_owns_pointer(gp):
				vi.accept_event()
				return true
		vi._sketch_input(event)
		return true
	# StatusBar is IGNORE so sketch places through it (K2). `_input` drops
	# that press without marking handled, then this fallback would fillet
	# the solid behind the bar (replan15 C2). Treat off-model chrome as
	# a miss here too — but an in-progress empty-orbit / box-select must
	# keep moving when the cursor crosses the bar (visibility crossing).
	if event is InputEventMouse and not vi._pressed:
		var part_at := vi._pointer_viewport_pos(event as InputEventMouse)
		if vi._over_chrome(part_at) or not vi._viewport_owns_pointer(part_at):
			return true
	if vi._handle_model_pointer(event):
		vi.accept_event()
		return true
	return false


static func unhandled(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	# Headless Viewport.push_input with no GUI focus owner never reaches
	# _input/_gui_input on this Control; leftover 10 still has to seed the blank.
	if vi._try_route_length_key(event):
		vi.get_viewport().set_input_as_handled()
		return true
	# Camera nav before the face pick so a headless middle-drag orbits
	# instead of falling through as an unhandled button.
	var allow_scroll := vi._camera_may_scroll(event)
	if vi.camera != null:
		var block_nav := false
		if event is InputEventKey:
			block_nav = vi._nav_blocked_by_text()
		if not block_nav and vi.camera.is_nav_event(event, allow_scroll):
			if vi.camera.handle_input(event, allow_scroll):
				vi._emit_view_key_status(event)
				vi.get_viewport().set_input_as_handled()
				return true
	if vi._input_up_to_face_pick(event):
		return true
	return false


static func preamble(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	vi._trace_key_press(event)
	vi._note_numeric_press_target(event)
	if SxUi.swallow_rejected_echo(event):
		vi.get_viewport().set_input_as_handled()
		return true
	if event is InputEventKey and vi._commit_enter_on_focused_numeric(event as InputEventKey):
		return true
	if vi.sketch_mode != null and vi.sketch_mode.active:
		vi._remember_extrude_rect()
	vi._track_finish_press_guard(event)
	if vi._swallow_finish_press(event):
		vi.get_viewport().set_input_as_handled()
		return true
	vi._note_finish_press_outside(event)
	# Motion onto the menu bar or a dock never reaches `_gui_input`, so the
	# hover tint has to clear from here. The canvas path still uses `_gui_input`.
	if event is InputEventMouseMotion and vi._place_kind == "" and vi._drag_mode == vi.DragMode.NONE \
			and not vi._pressed:
		var hover_mm := event as InputEventMouseMotion
		var hover_pos := hover_mm.position
		if hover_pos == Vector2.ZERO:
			hover_pos = hover_mm.global_position
		if vi._pointer_off_model(hover_pos):
			vi._update_hover(hover_pos)
	# Strip / other STOP children swallow gui_input; still give the viewport
	# the keys when the press is not on the focused numeric field.
	vi._on_numeric_canvas_press(event)
	if SxUi.press_accepted(event):
		var early := event as InputEventKey
		if vi._consume_numeric_select_all(early):
			return true
		# Click and keys in one frame: the line may not own focus yet.
		if vi._route_prefocus_numeric_key(early):
			vi.get_viewport().set_input_as_handled()
			return true
		# A field can still show a selection after focus was stolen. Put the
		# keyboard back before vi.camera / select-all see the key.
		vi._promote_visible_numeric_line()
	return false


static func view_early(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	if vi._ensure_pointer_gesture().handles().try_tab(event):
		vi.get_viewport().set_input_as_handled()
		return true
	# Camera first — before Control STOP panels so orbit works over docks, and
	# before place so Alt+drag / two-finger pan don't commit a solid.
	# Never steal wheel / two-finger pan from ScrollContainers; pinch always zooms.
	var allow_scroll := vi._camera_may_scroll(event)
	# Magnify must never fall through place/sketch even if scroll gating diffs.
	if event is InputEventMagnifyGesture and vi.camera != null:
		if vi.camera.handle_input(event, true):
			vi.get_viewport().set_input_as_handled()
			return true
	# Enter in this frame released a numeric line. A view key is the vi.camera's
	# even while a sketch has orientation locked (that lock is what made "3"
	# a no-op after Distance Enter). The lock is restored so the sketch view
	# is not left orbitable.
	if vi._viewport_keys_held() and vi.camera != null and event is InputEventKey \
			and SxUi.press_accepted(event):
		var vk := event as InputEventKey
		var was_locked := vi.camera.sketch_orientation_locked
		vi.camera.sketch_orientation_locked = false
		var took := vi.camera.is_nav_event(vk, allow_scroll) and vi.camera.handle_input(vk, allow_scroll)
		vi.camera.sketch_orientation_locked = was_locked
		if took:
			vi._emit_view_key_status(vk)
			vi.get_viewport().set_input_as_handled()
			return true
	return false


static func length_keys(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	# Length keys during a single-DOF rubber-band seed the dim blank before
	# OrbitCamera claims 1/2/3/5/7 as standard views. With no preview they
	# seed Distance (unfocused 7.5). Same seed vi._sketch_input already uses.
	if vi._try_route_length_key(event):
		vi.get_viewport().set_input_as_handled()
		return true
	return false


static func view_nav(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	if SxUi.press_accepted(event) and not vi._text_field_has_focus():
		var ke := event as InputEventKey
		var sketching := vi.sketch_mode != null and vi.sketch_mode.active
		if ke.keycode == KEY_S and not ke.ctrl_pressed and not ke.alt_pressed \
				and not ke.shift_pressed and not sketching:
			if vi._ensure_command_bus().run_handled("marking", {"pos": vi.get_global_mouse_position()}):
				vi.get_viewport().set_input_as_handled()
				return true
	var allow_scroll := vi._camera_may_scroll(event)
	# Suppress vi.camera nav keys while a text edit control owns focus so digits
	# (1/2/3/7) type into numeric fields (e.g. TransformHud / PropertyPanel).
	if vi.camera != null:
		var block_nav := false
		if event is InputEventKey:
			block_nav = vi._nav_blocked_by_text()
		if not block_nav and vi.camera.is_nav_event(event, allow_scroll):
			if vi.camera.handle_input(event, allow_scroll):
				vi._emit_view_key_status(event)
				vi.get_viewport().set_input_as_handled()
				return true
	return false


static func place(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	# Place mode uses viewport mouse coords so ghost/commit work even when the
	# cursor is "over" a sibling Control or Interaction fails hit-tests.
	if vi._place_kind != "" and vi.sketch_mode != null and vi.sketch_mode.active:
		vi._disarm_place(false)
	# One-shot: click a flat face to set the active move plane.
	if vi._picking_active_plane:
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			var mouse_pos := (event as InputEventMouse).position
			if vi._over_chrome(mouse_pos):
				return true
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if not mb.pressed:
				vi.get_viewport().set_input_as_handled()
				return true
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.alt_pressed:
				vi._commit_pick_active_plane(mb.position)
				vi.get_viewport().set_input_as_handled()
				return true
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				vi.cancel_pick_active_plane()
				vi.get_viewport().set_input_as_handled()
				return true
		if SxUi.press_accepted(event):
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				vi.cancel_pick_active_plane()
				vi.get_viewport().set_input_as_handled()
				return true
		return true
	# One-shot: pick face / yellow pad / ground to start or reopen a sketch.
	if vi._picking_sketch_host:
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			var mouse_pos2 := (event as InputEventMouse).position
			if vi._over_chrome(mouse_pos2):
				return true
		if event is InputEventMouseButton:
			var mb2 := event as InputEventMouseButton
			if not mb2.pressed:
				vi.get_viewport().set_input_as_handled()
				return true
			if mb2.button_index == MOUSE_BUTTON_LEFT and not mb2.alt_pressed:
				vi._commit_pick_sketch_host(mb2.position)
				vi.get_viewport().set_input_as_handled()
				return true
			if mb2.button_index == MOUSE_BUTTON_RIGHT:
				vi.cancel_pick_sketch_host()
				vi.get_viewport().set_input_as_handled()
				return true
		if SxUi.press_accepted(event):
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				vi.cancel_pick_sketch_host()
				vi.get_viewport().set_input_as_handled()
				return true
		return true
	if vi._input_up_to_face_pick(event):
		return true
	if vi._place_kind != "":
		# Don't steal clicks aimed at the snap / transform chrome.
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			var mouse_pos := (event as InputEventMouse).position
			if vi._over_chrome(mouse_pos):
				return true
		if event is InputEventMouseMotion:
			# event.position is viewport coords in _input (not Control-local).
			vi._update_ghost((event as InputEventMouseMotion).position)
			vi.get_viewport().set_input_as_handled()
			return true
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if not mb.pressed:
				if vi._ignore_select_release and mb.button_index == MOUSE_BUTTON_LEFT:
					vi._ignore_select_release = false
				vi.get_viewport().set_input_as_handled()
				return true
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.alt_pressed:
				vi._commit_place(mb.position)
				vi.get_viewport().set_input_as_handled()
				return true
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				vi._disarm_place(true)
				vi.get_viewport().set_input_as_handled()
				return true
		if SxUi.press_accepted(event):
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				vi._disarm_place(true)
				vi.get_viewport().set_input_as_handled()
				return true
		return true
	return false


static func sketch(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	# Sketch: same `_input` ownership so it works if Interaction isn't hovered.
	# Do not steal clicks aimed at the sketch toolbar / docks / spinboxes —
	# Fusion/Onshape chrome owns the pointer there. `vi._over_chrome` includes
	# the rail by rect so a stale Interaction hover cannot eat Slot.
	if vi.sketch_mode == null or not vi.sketch_mode.active:
		return false
	if event is InputEventMouse:
		var mouse_pos := (event as InputEventMouse).position
		var left_press := vi._is_left_press(event)
		if left_press:
			var rail_at := mouse_pos
			if event is InputEventMouseButton:
				var rail_gp := (event as InputEventMouseButton).global_position
				if rail_gp != Vector2.ZERO:
					rail_at = rail_gp
			var rail_btn := vi._sketch_rail_button_at(rail_at)
			if rail_btn != null:
				# Switch before Button.pressed. A focused Dim field used
				# to eat the first Select click and keep Line armed.
				vi._activate_sketch_rail_button(rail_btn)
				vi._note_press_drop(str(rail_btn.name), mouse_pos)
				return true
			var cube_at := rail_at
			if vi._try_view_cube_click(cube_at):
				vi.get_viewport().set_input_as_handled()
				return true
		var who := vi._over_chrome_who(mouse_pos)
		if who == "" and left_press:
			who = vi._press_blocker_name(mouse_pos)
		if who != "" or not vi._viewport_owns_pointer(mouse_pos):
			if left_press:
				vi._note_press_drop(who, mouse_pos)
			return true
		vi._sketch_input(event)
		vi.get_viewport().set_input_as_handled()
		return true
	if event is InputEventKey and event.pressed:
		# Tab moves focus. Swallowing it here kept the Extrude Distance
		# field from ever gaining focus that way, so the first key could
		# not replace its value.
		var ke_tab := event as InputEventKey
		if ke_tab.keycode == KEY_TAB and not ke_tab.ctrl_pressed \
				and not ke_tab.alt_pressed and not ke_tab.meta_pressed:
			return true
		if vi._sketch_keys_blocked() and not vi._release_tool_claimed_dim_for_hotkey(event as InputEventKey):
			return true
		var ke_len := event as InputEventKey
		# A focused length field that has not been typed in yet must still
		# receive digits. Falling into vi._sketch_input would accept the key
		# and the LineEdit would never see it.
		if ke_len != null and SxUi.press_accepted(ke_len) and not ke_len.ctrl_pressed \
				and not ke_len.meta_pressed and vi._focused_tracked_numeric() != null \
				and (vi._is_length_type_key(ke_len) \
					or ke_len.keycode == KEY_ENTER or ke_len.keycode == KEY_KP_ENTER \
					or ke_len.keycode == KEY_ESCAPE):
			return true
		if SxUi.press_accepted(event) and not vi._text_field_has_focus() \
				and not event.ctrl_pressed:
			if ke_len.keycode == KEY_SLASH:
				vi._ensure_command_bus().run("command.palette")
				vi.get_viewport().set_input_as_handled()
				return true
		vi._sketch_input(event)
		vi.get_viewport().set_input_as_handled()
		return true
	return false


static func app(vi: ViewportInteraction, item: Dictionary) -> bool:
	var event := item["event"] as InputEvent
	# Select / empty-orbit / handles — also via `_input` so they work when
	# Interaction has size 0 or is under another Control for hit-testing.
	# Keep capturing motion/release after a press even if the cursor drifts
	# over a dock edge.
	var event_pos := Vector2.INF
	if event is InputEventMouse:
		event_pos = (event as InputEventMouse).position
	# A press that started on the Timeline (or the Modify column) keeps its
	# release. Otherwise the mouse-up, now over empty plate, is a model click
	# and the row button never sees it.
	if event is InputEventMouseButton:
		var dock_up := event as InputEventMouseButton
		if not dock_up.pressed and dock_up.button_index == MOUSE_BUTTON_LEFT \
				and vi._suppress_dock_release:
			vi._suppress_dock_release = false
			return true
	if vi._is_left_press(event) and not vi._pressed:
		if vi._try_view_cube_click(event_pos):
			vi.get_viewport().set_input_as_handled()
			return true
		var who2 := vi._over_chrome_who(event_pos)
		if who2 == "":
			who2 = vi._press_blocker_name(event_pos)
		if who2 != "" or not vi._viewport_owns_pointer(event_pos):
			if vi._point_on_dock_panel(event_pos):
				vi._suppress_dock_release = true
			vi._note_press_drop(who2, event_pos)
			return true
	if vi._pressed or vi._viewport_owns_pointer(event_pos):
		if vi._handle_model_pointer(event):
			vi.get_viewport().set_input_as_handled()
			return true

	# Tap X / Y / Z mid body-move to lock the drag to that axis (tap again to free).
	# Handled here (not vi._gui_key) so it works regardless of Control focus.
	# Plain Z only — Ctrl+Z still reaches undo via vi._gui_key when not dragging.
	if SxUi.press_accepted(event) \
			and not event.ctrl_pressed and vi._drag_mode == vi.DragMode.MOVE_BODY:
		var kc := (event as InputEventKey).keycode
		var axis := -1
		match kc:
			KEY_X: axis = vi.AXIS_X
			KEY_Y: axis = vi.AXIS_Y
			KEY_Z: axis = vi.AXIS_Z
		if axis >= 0:
			vi._move_axis_lock = -1 if vi._move_axis_lock == axis else axis
			vi._on_drag(vi._last_drag_pos)  # re-apply preview under the new lock
			vi.queue_redraw()
			vi.get_viewport().set_input_as_handled()
			return true

	if SxUi.press_accepted(event):
		var ke := event as InputEventKey
		var sketching := vi.sketch_mode != null and vi.sketch_mode.active
		if not vi._text_field_has_focus() and not ke.ctrl_pressed and not ke.alt_pressed:
			if ke.keycode == KEY_SLASH:
				if vi._ensure_command_bus().run_handled("command.palette"):
					vi.get_viewport().set_input_as_handled()
					return true
		var pal = vi._ensure_command_bus().command_palette
		if pal != null and pal.is_open() and pal.handle_key(ke):
			vi.get_viewport().set_input_as_handled()
			return true
		# Outside a sketch, Esc clears the focused field, TriBall, and the
		# selection together — even when focus sits on a strip button or spin.
		# Sketch Esc stays in `vi._sketch_input` (this branch is not reached).
		if ke.keycode == KEY_ESCAPE and not sketching:
			vi.cancel_stack()
			vi.get_viewport().set_input_as_handled()
			return true
		# Ctrl+A in a numeric field selects that field's text, not the scene.
		if ke.keycode == KEY_A and (ke.ctrl_pressed or ke.meta_pressed) \
				and not ke.alt_pressed \
				and (SxUi.numeric_field_focused(vi.get_viewport()) or vi._text_field_has_focus()):
			return true
		# View shortcuts belong to the model. A HUD button that took focus on
		# click (Section, Shell) must not swallow K or Delete. A text field
		# still owns its keys.
		if not vi._text_field_has_focus() and vi._gui_key(ke):
			vi.get_viewport().set_input_as_handled()
			return true
		# After fillet/chamfer apply: finish-sketch → Extrude only if still pending.
		if (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER) and not sketching \
				and not SxUi.numeric_field_focused(vi.get_viewport()):
			if vi.ops_panel != null and vi.ops_panel.has_method("waiting_enter") \
					and vi.ops_panel.waiting_enter():
				return false
			var bus = vi._ensure_command_bus()
			if bus.chains.pending != "" and bus.run_handled("command.repeat"):
				vi.get_viewport().set_input_as_handled()
				return true
	return false


static func relayout(main: Node, item: Dictionary) -> bool:
	var event: InputEvent = item["event"] as InputEvent
	if not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	# A press on Modify / Timeline sets the guard. The release often lands
	# outside that rect (the next click, or a headless event whose position
	# is not inside the panel), and the guard used to stay down so
	# ChromeDock.rail_right kept the wide Modify column. Frame then shoved
	# the sketch off the right edge.
	if not mb.pressed:
		if main._relayout_button_down:
			main.note_relayout_release()
		return false
	if main.ops_panel == null or not main.ops_panel.visible or not main.ops_panel.is_visible_in_tree():
		return false
	var pos := mb.global_position
	if pos == Vector2.ZERO:
		pos = mb.position
	if not main.ops_panel.get_global_rect().has_point(pos):
		return false
	main.note_relayout_press(main._now_msec())
	return false


static func app_unhandled(main: Node, item: Dictionary) -> bool:
	var event: InputEvent = item["event"] as InputEvent
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if main.sweep_boss != null and main.sweep_boss.cancel():
				main.get_viewport().set_input_as_handled()
				return true
			if main._file_dialog_is_visible():
				main.file_dialog.hide()
				main.get_viewport().set_input_as_handled()
				return true
			# Same-frame popup_hide: this Esc closed the menu; keep selection
			# (N17 first two Escs). Leftover visible HudView / ViewsDrop
			# on a later Esc must not swallow cancel_stack (third Esc).
			if main._esc_just_closed_menu():
				main.get_viewport().set_input_as_handled()
				return true
			var live_menu := false
			main._suppress_esc_menu_frame = true
			for win in main._esc_menus:
				if win == null or not is_instance_valid(win) or not win.visible:
					continue
				if main._esc_menu_is_live(win):
					live_menu = true
				win.hide()
				win.visible = false
			main._suppress_esc_menu_frame = false
			if live_menu:
				main.get_viewport().set_input_as_handled()
				return true
			if main.interaction != null and main.interaction.has_method("cancel_stack"):
				if bool(main.interaction.cancel_stack()):
					main.get_viewport().set_input_as_handled()
					return true
			else:
				# No cancel_stack yet: drop the gizmo and the selection in this
				# same keypress. Do not return between those two.
				var had_gizmo: bool = main.interaction != null and main.interaction.triball != null \
						and (main.interaction.triball.active or main.interaction.triball.visible)
				if had_gizmo:
					main.interaction.triball.cancel()
					main._on_status("TriBall cancelled")
				var had_sel: bool = main.view != null and (main.view.selected_body != "" \
						or main.view.selection_size() > 0 or main.view.selected_instance != "")
				if had_sel:
					main.view.clear_selection()
					main._update_panel_visibility()
					main._on_status("Selection cleared")
				if had_gizmo or had_sel:
					main.get_viewport().set_input_as_handled()
					return true
			if main.cancel_property_panel():
				main._on_status("Edits cancelled")
				main.get_viewport().set_input_as_handled()
				return true
			if main.view != null and (main.view.selected_body != "" or main.view.selection_size() > 0):
				main.view.clear_selection()
				main._update_panel_visibility()
				main._on_status("Selection cleared")
				main.get_viewport().set_input_as_handled()
				return true
			var hid := false
			if main.show_timeline:
				main.show_timeline = false
				hid = true
			if main.show_variables:
				main.show_variables = false
				hid = true
			if hid:
				main._sync_view_menu_checks()
				main._update_panel_visibility()
				main._on_status("Panels hidden (View ▸ Timeline / Variables to show)")
				main.get_viewport().set_input_as_handled()
				return true
		if event.ctrl_pressed:
			match event.keycode:
				KEY_S:
					if main.has_method("_dispatch_command"):
						main._dispatch_command("file.save")
					else:
						main._save_current()
					main.get_viewport().set_input_as_handled()
					return true
				KEY_O:
					if main.has_method("_dispatch_command"):
						main._dispatch_command("file.open")
					else:
						main._confirm_discard(Callable(main, "_do_open_dialog"))
					main.get_viewport().set_input_as_handled()
					return true
				KEY_Z:
					if SxUi.focus_owner_mid_entry(main.get_viewport()):
						return true
					if main.has_method("_dispatch_command"):
						main._dispatch_command("redo" if event.shift_pressed else "undo")
					main.get_viewport().set_input_as_handled()
					return true
				KEY_Y:
					if SxUi.focus_owner_mid_entry(main.get_viewport()):
						return true
					if main.has_method("_dispatch_command"):
						main._dispatch_command("redo")
					main.get_viewport().set_input_as_handled()
					return true
		elif event.keycode == KEY_F1:
			main.help_overlay.toggle()
			main.get_viewport().set_input_as_handled()
			return true
		elif event.keycode == KEY_SLASH and not event.ctrl_pressed:
			var vi = main.get("interaction")
			if vi != null and vi._text_field_has_focus():
				return false
			if main.has_method("_dispatch_command"):
				main._dispatch_command("command.palette")
			main.get_viewport().set_input_as_handled()
			return true
	return false
