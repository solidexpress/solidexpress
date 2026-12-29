class_name MainUiBuild
extends RefCounted

const _Diagnostics := preload("res://scripts/diagnostics.gd")
const _DiagnosticsPanel := preload("res://scripts/diagnostics_panel.gd")
## UI shell build, theme, status, slicer/drawing dialogs. Main keeps same-name wrappers.

var host: Node

var _current_hint := ""
## Last `kind == "result"` sentence. Hover hints (`hint` / `restore`) write the
## live label after the hold, but tests that assert a command result read this.
var last_result_status := ""
var _draw_bom: CheckBox
var _draw_front: CheckBox
var _draw_iso: CheckBox
var _draw_right: CheckBox
var _draw_scale: OptionButton
var _draw_sheet: OptionButton
var _draw_top: CheckBox
var _drawing_options: ConfirmationDialog
var _hover_traced := ""
var _mode_popup: PopupMenu
var _rail_extrude: Button
var _rail_loft: Button
var _rail_revolve: Button
var _rail_sweep: Button
var _slicer_args: LineEdit
var _slicer_dialog: ConfirmationDialog
var _slicer_exec: LineEdit
var _slicer_preview: Label
var _solid_color_dialog: ConfirmationDialog
var _solid_picker: ColorPicker
var _status_hold_until := 0
var model_space: Node3D
var solid_backdrop_color := Color(1, 1, 1, 1)
var status_label: Label
var status_trace_log: PackedStringArray = []
var voice_capture: VoiceCapture
var voice_executor: VoiceExecutor

func bind(node: Node) -> void:
	host = node


func _build_ui() -> void:
	var main = host
	var ui = CanvasLayer.new()
	ui.name = "UI"
	main.add_child(ui)

	_build_top_menus(ui)
	_build_interaction_layer(ui)
	_build_left_rail(ui)
	_build_card_ops_assembly(ui)
	_build_view_hud_block(ui)
	_build_floating_panels(ui)
	_build_status_bar(ui)
	_build_sketch_chrome(ui)


## Top-left File/Insert/View menus, print strip, and cam/sim rails.
func _build_top_menus(ui: CanvasLayer) -> void:
	var main = host
	# Top-left dock row: File/Insert/View, then PlaceSnapBar (from Interaction).
	main.top_chrome = HBoxContainer.new()
	main.top_chrome.name = "TopChrome"
	main.top_chrome.set_anchors_preset(Control.PRESET_TOP_LEFT)
	main.top_chrome.position = Vector2(Main._CHROME_PAD, Main._CHROME_PAD)
	main.top_chrome.add_theme_constant_override("separation", 4)

	var menu_bar =  PanelContainer.new()
	menu_bar.name = "FileMenu"
	main.top_chrome.add_child(menu_bar)
	var file_btn =  MenuButton.new()
	file_btn.text = "File"
	file_btn.flat = false
	var menu_row =  HBoxContainer.new()
	menu_bar.add_child(menu_row)
	menu_row.add_child(file_btn)
	main._file_popup = file_btn.get_popup()
	_style_menu_button(file_btn)
	main._populate_file_menu()
	main._recent_menu = PopupMenu.new()
	main._recent_menu.name = "RecentMenu"
	_style_popup_menu(main._recent_menu)
	main._file_popup.add_child(main._recent_menu)
	main._file_popup.add_submenu_node_item("Recent", main._recent_menu)
	main._recent_menu.id_pressed.connect(main._on_recent_menu)
	main._file_popup.id_pressed.connect(main._on_file_menu)
	main._file_popup.about_to_popup.connect(main._arm_menu_gesture)
	main._file_popup.popup_hide.connect(main._release_menu_gesture)
	main._load_recent()
	main._rebuild_recent_menu()

	# Edit menu: undo/redo + clipboard for bodies (and sketch entities).
	var edit_btn =  MenuButton.new()
	edit_btn.text = "Edit"
	edit_btn.flat = false
	menu_row.add_child(edit_btn)
	main._edit_popup = edit_btn.get_popup()
	_style_menu_button(edit_btn)
	main._edit_popup.add_item("Undo", 0)
	main._edit_popup.add_item("Redo", 1)
	main._edit_popup.add_separator()
	main._edit_popup.add_item("Cut", 2)
	main._edit_popup.add_item("Copy", 3)
	main._edit_popup.add_item("Paste", 4)
	main._edit_popup.add_item("Paste Special…", 5)
	main._edit_popup.add_separator()
	main._edit_popup.add_item("Select All", 6)
	main._edit_popup.add_item("Delete", 7)
	main._edit_popup.id_pressed.connect(main._on_edit_menu)
	main._edit_popup.about_to_popup.connect(main._refresh_edit_menu)
	_build_paste_special_dialog(ui)

	# Insert menu: components (multi-doc .sxp) + reference geometry.
	var insert_btn =  MenuButton.new()
	insert_btn.name = "InsertMenu"
	insert_btn.text = "Insert"
	insert_btn.flat = false
	menu_row.add_child(insert_btn)
	var insert_popup =  insert_btn.get_popup()
	_style_menu_button(insert_btn)
	insert_popup.add_item("Components…", 10)
	insert_popup.add_item("New Part", 11)
	insert_popup.add_separator()
	insert_popup.add_item("Datum Plane XY", 0)
	insert_popup.add_item("Datum Plane XZ", 1)
	insert_popup.add_item("Datum Plane YZ", 2)
	insert_popup.add_separator()
	insert_popup.add_item("Datum Axis X", 3)
	insert_popup.add_item("Datum Axis Y", 4)
	insert_popup.add_item("Datum Axis Z", 5)
	insert_popup.add_separator()
	insert_popup.add_item("Datum Point at Origin", 6)
	insert_popup.add_separator()
	# Surface Thread alongside Insert for reachability (also available in Ops).
	# Hook: default to Modeled when Mode rail is “Form” once API exists.
	insert_popup.add_item("Thread…", 20)
	insert_popup.add_item("Sketch…", 21)
	insert_popup.add_item("Hex opening…", 22)
	insert_popup.add_item("Hole Wizard…", 23)
	insert_popup.id_pressed.connect(main._on_insert_menu)

	var mode_btn =  MenuButton.new()
	mode_btn.name = "ModeRail"
	mode_btn.text = "Mode"
	mode_btn.flat = false
	mode_btn.tooltip_text = "Draw / Sheet / Cam / Sim / Form / Print — one rail, replaces Modify"
	menu_row.add_child(mode_btn)
	_mode_popup = mode_btn.get_popup()
	_style_menu_button(mode_btn)
	for i in Main.WORK_MODE_BY_MENU.size():
		_mode_popup.add_item(str(Main.WORK_MODE_NAMES[Main.WORK_MODE_BY_MENU[i]]), i)
	_mode_popup.id_pressed.connect(main._on_mode_menu)

	# View menu: entry points for panels that auto-hide when they have no data,
	# plus active-plane pick / reset.
	var view_btn =  MenuButton.new()
	view_btn.text = "View"
	view_btn.flat = false
	menu_row.add_child(view_btn)
	main._view_popup = view_btn.get_popup()
	_style_menu_button(view_btn)
	main._view_popup.add_check_item("Timeline", 4)
	main._view_popup.add_check_item("Variables Panel", 0)
	main._view_popup.add_separator("Background")
	main._view_popup.add_radio_check_item("Shop", 9)
	main._view_popup.add_radio_check_item("Scenic", 5)
	main._view_popup.add_item("Solid…", 10)
	main._view_popup.add_radio_check_item("Transparent", 11)
	main._view_popup.add_separator()
	main._view_popup.add_item("Analyze print…", 6)
	main._view_popup.add_item("Reset panel layout", 7)
	main._view_popup.add_separator()
	main._view_popup.add_item("Set Active Plane…", 1)
	main._view_popup.add_item("Reset Active Plane (ground)", 2)
	main._view_popup.add_item("Unhide all", 3)
	main._view_popup.add_separator()
	main._view_popup.add_check_item("Temporary Axes", 8)
	main._install_orientation_menu()
	main._sync_view_menu_checks()
	main._view_popup.id_pressed.connect(func(id: int) -> void:
		if id == 4:
			main.show_timeline = not main.show_timeline
			main._sync_view_menu_checks()
			main._update_panel_visibility()
			_on_status("Timeline shown" if main.show_timeline else "Timeline hidden")
		elif id == 0:
			main.show_variables = not main.show_variables
			main._sync_view_menu_checks()
			main._update_panel_visibility()
		elif id == 5:
			main._on_view_backdrop_menu("scenic")
		elif id == 9:
			main._on_view_backdrop_menu("shop")
		elif id == 10:
			main._on_view_backdrop_menu("solid")
		elif id == 11:
			main._on_view_backdrop_menu("transparent")
		elif id == 6:
			main._on_mode_menu(5)  # Form
			main._on_print_analyze()
		elif id == 7:
			main._reset_panel_layout()
		elif id == 1:
			main.interaction.arm_pick_active_plane()
		elif id == 2:
			main.interaction.reset_active_plane()
		elif id == 3:
			if main.view != null:
				main.view.unhide_all()
				_on_status("All shown")
		elif id == 8:
			main._toggle_temp_axes()
		elif id == 90:
			main.normal_to_view()
		elif id >= 100:
			var idx =  main._view_popup.get_item_index(id)
			if idx >= 0:
				main._apply_named_standard_view(str(main._view_popup.get_item_metadata(idx))))

	main.print_strip = Main._PrintStrip.new()
	main.print_strip.name = "PrintStrip"
	main.print_strip.visible = false
	main.top_chrome.add_child(main.print_strip)
	main.print_strip.view = main.view
	main.print_strip.bed_ghost = main.bed_ghost
	main.print_strip.analyze_requested.connect(main._on_print_analyze)
	main.print_strip.orient_requested.connect(main._on_print_orient)
	if main.print_strip.has_signal("create_requested"):
		main.print_strip.create_requested.connect(func() -> void: main._on_mode_menu(0))
	if main.print_strip.has_signal("checks_requested"):
		main.print_strip.checks_requested.connect(main.print_strip.toggle_checks)
	if main.print_strip.has_signal("fit_requested"):
		main.print_strip.fit_requested.connect(main.print_strip.toggle_fit)
	if main.print_strip.has_signal("checklist_requested"):
		main.print_strip.checklist_requested.connect(main.print_strip.run_checklist)


## Interaction overlay, left stack, and mode overlays.
func _build_interaction_layer(ui: CanvasLayer) -> void:
	var main = host
	# Interaction overlay under chrome (full-rect input); snap bar joins TopChrome.
	main.interaction = ViewportInteraction.new()
	main.interaction.name = "Interaction"
	main.interaction.view = main.view
	main.interaction.camera = main.camera
	main.interaction.model_space = model_space
	main.interaction.sketch_mode = main.sketch_mode
	main.interaction.top_chrome = main.top_chrome
	ui.add_child(main.interaction)
	main.interaction._ensure_input_queue()
	main.interaction.input_queue.bind_app_host(main)
	main._ensure_command_bus()
	ui.add_child(main.top_chrome)

	# Tall-block temp / context menus stack here so they never share File's Y band.
	main.left_stack = VBoxContainer.new()
	main.left_stack.name = "LeftStack"
	main.left_stack.set_anchors_preset(Control.PRESET_TOP_LEFT)
	main.left_stack.position = Vector2(Main._CHROME_PAD, 48.0)
	main.left_stack.add_theme_constant_override("separation", int(Main._STACK_GAP))
	main.left_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.left_stack.minimum_size_changed.connect(main.left_stack.reset_size, CONNECT_DEFERRED)
	ui.add_child(main.left_stack)

	# Mode overlays sit under chrome and stay hidden in Model (layout suite).
	main.drawing_sheet = DrawingSheet.new()
	ui.add_child(main.drawing_sheet)
	main.drawing_sheet.tool_status.connect(_on_status)
	main.sheet_metal_view = SheetMetalView.new()
	ui.add_child(main.sheet_metal_view)
	main.sheet_metal_view.tool_status.connect(_on_status)

	main.cam_rail = Main._CamRail.new()
	main.cam_rail.name = "CamRail"
	main.cam_rail.view = main.view
	main.cam_rail.visible = false
	main.cam_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.cam_rail.status.connect(_on_status)
	main.left_stack.add_child(main.cam_rail)
	main.cam_rail.attach_overlay(model_space)

	main.sim_rail = Main._SimRail.new()
	main.sim_rail.name = "SimRail"
	main.sim_rail.view = main.view
	main.sim_rail.visible = false
	main.sim_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.sim_rail.status.connect(_on_status)
	main.left_stack.add_child(main.sim_rail)
	main.sim_overlay = Main._SimOverlay.new()
	main.sim_overlay.view = main.view
	model_space.add_child(main.sim_overlay)
	main.sim_physics = Main._SimPhysics.new()
	main.sim_physics.view = main.view
	main.add_child(main.sim_physics)
	main.sim_physics.status.connect(_on_status)
	main.sim_rail.overlay = main.sim_overlay
	main.sim_rail.physics = main.sim_physics
	main.sim_badge = Label.new()
	main.sim_badge.name = "SimBadge"
	main.sim_badge.text = ""
	main.sim_badge.visible = false
	main.sim_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(main.sim_badge)
	main.sim_overlay.badge = main.sim_badge

	_build_slicer_dialog(ui)
	_build_drawing_options_dialog(ui)
	main._build_insert_components_dialog(ui)
	_build_datum_offset_dialog(ui)

	main.file_dialog = FileDialog.new()
	main.file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	main.file_dialog.min_size = Vector2i(700, 460)
	main.file_dialog.file_selected.connect(main._on_file_selected)
	main.file_dialog.files_selected.connect(main._on_files_selected)
	main.file_dialog.close_requested.connect(main._on_file_dialog_dismissed)
	main.file_dialog.canceled.connect(main._on_file_dialog_dismissed)
	main.file_dialog.window_input.connect(main._on_file_dialog_window_input)
	ui.add_child(main.file_dialog)
	main._wire_file_name_edit()
	if not main.file_dialog.visibility_changed.is_connected(main._on_file_dialog_visibility_changed):
		main.file_dialog.visibility_changed.connect(main._on_file_dialog_visibility_changed)

	main.confirm_dialog = ConfirmationDialog.new()
	main.confirm_dialog.dialog_text = "Discard unsaved changes?"
	main.confirm_dialog.confirmed.connect(main._on_discard_confirmed)
	main.confirm_dialog.visibility_changed.connect(main._on_discard_dialog_visibility)
	main._connect_popup_esc(main.confirm_dialog)
	ui.add_child(main.confirm_dialog)
	main._empty_sketch_dialog = ConfirmationDialog.new()
	main._empty_sketch_dialog.dialog_text = "This sketch is empty. Exiting discards it without adding a feature."
	main._empty_sketch_dialog.confirmed.connect(main._on_empty_sketch_discard_confirmed)
	main._connect_popup_esc(main._empty_sketch_dialog)
	ui.add_child(main._empty_sketch_dialog)


## Left icon rail: Sketch, finish verbs, primitives, catalog.
func _build_left_rail(_ui: CanvasLayer) -> void:
	var main = host
	# Left icon rail: Sketch, finish verbs, then primitives (leftover 3).
	# Box under Sketch was the accidental click target when File/New closed.
	main.palette = PanelContainer.new()
	main.palette.name = "Palette"
	main.palette.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	main.left_stack.add_child(main.palette)
	var vbox =  VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	main.palette.add_child(vbox)
	var sketch_btn =  UIIcons.button("sketch", "Sketch",
		"Sketch: click a face or the ground — line, circle, polygon, constraints")
	sketch_btn.name = "PaletteSketch"
	sketch_btn.pressed.connect(main._request_sketch)
	vbox.add_child(sketch_btn)
	vbox.add_child(HSeparator.new())
	# Finish verbs for selected sketch pads (SW/Fusion left-rail reachability).
	_rail_extrude = UIIcons.button("extrude", "",
		"Extrude: select a closed sketch pad, then Extrude")
	_rail_extrude.pressed.connect(main._rail_finish_extrude)
	vbox.add_child(_rail_extrude)
	_rail_revolve = UIIcons.button("revolve", "",
		"Revolve: select a closed sketch pad with an axis, then Revolve")
	_rail_revolve.pressed.connect(main._rail_finish_revolve)
	vbox.add_child(_rail_revolve)
	_rail_sweep = UIIcons.button("arc", "",
		"Swept Boss: pick a profile sketch and a path sketch, then OK")
	_rail_sweep.name = "SweepBoss"
	_rail_sweep.set_meta("sx_auto", "sweep:Boss")
	_rail_sweep.pressed.connect(main._rail_finish_sweep)
	vbox.add_child(_rail_sweep)
	_rail_loft = UIIcons.button("area", "",
		"Loft: Ctrl+click 2+ profile pads, then Loft")
	_rail_loft.pressed.connect(main._rail_finish_loft)
	vbox.add_child(_rail_loft)
	var prim_label =  Label.new()
	prim_label.name = "PrimitivesLabel"
	prim_label.text = "Primitives"
	prim_label.add_theme_font_size_override("font_size", UiScale.body())
	vbox.add_child(prim_label)
	for entry in [["box", "Box"], ["cylinder", "Cylinder"], ["sphere", "Sphere"],
			["cone", "Cone"], ["torus", "Torus"]]:
		var btn =  PaletteButton.new(entry[0], entry[1])
		btn.name = "palette:%s" % entry[0]
		btn.set_meta("sx_auto", "palette:%s" % entry[0])
		btn.insert_requested.connect(_on_palette_insert)
		vbox.add_child(btn)
	# Wave 6.5: simple mechanic-tool catalog (shop tooling).
	vbox.add_child(HSeparator.new())
	for entry in [
			["driver_bit", "Hex driver blank (AF from jaw_af or 10 mm)"],
			["hex_socket", "Hex socket blank (internal hex)"],
			["wrench_open", "Open-end wrench head (blank)"],
			["nozzle", "Nozzle hex (blank)"],
		]:
		var b =  UIIcons.button(entry[0], "", entry[1])
		match entry[0]:
			"driver_bit":
				b.pressed.connect(func() -> void:
					var _id =  main.view.insert_hex_driver_blank())
			"hex_socket":
				b.pressed.connect(func() -> void:
					var _id =  main.view.insert_hex_socket_blank())
			"wrench_open":
				b.pressed.connect(func() -> void:
					var _id =  main.view.insert_open_end_blank())
			"nozzle":
				b.pressed.connect(func() -> void:
					# Represent nozzle hex as a short driver blank for now.
					var _id =  main.view.insert_hex_driver_blank(7.0, 6.0))
		vbox.add_child(b)


## Selection card, ops panel, and assembly browser.
func _build_card_ops_assembly(ui: CanvasLayer) -> void:
	var main = host
	# Selection properties card — docks under the left rail when shown.
	main.card_box = PanelContainer.new()
	main.card_box.name = "CardPanel"
	main.card_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.card_box.custom_minimum_size = Vector2(Main._CARD_W, Main._CARD_H)
	main.left_stack.add_child(main.card_box)
	var card_vbox =  VBoxContainer.new()
	main.card_box.add_child(card_vbox)
	var card_title =  Label.new()
	card_title.text = "Selection"
	card_vbox.add_child(card_title)
	main.card_panel = RichTextLabel.new()
	main.card_panel.fit_content = false
	main.card_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.card_panel.custom_minimum_size = Vector2(260, 80)
	main.card_panel.add_theme_font_size_override("normal_font_size", UiScale.body())
	card_vbox.add_child(main.card_panel)

	# Editable semantic-card free text: aliases (one line) and notes.
	var alias_label =  Label.new()
	alias_label.text = "Aliases (what you'd call this)"
	alias_label.add_theme_font_size_override("font_size", UiScale.body())
	card_vbox.add_child(alias_label)
	main.alias_edit = LineEdit.new()
	main.alias_edit.placeholder_text = "e.g. the mounting face"
	main.alias_edit.text_submitted.connect(func(t: String) -> void: main._save_card_text(t, main.notes_edit.text))
	card_vbox.add_child(main.alias_edit)
	var notes_label =  Label.new()
	notes_label.text = "Notes (intent, constraints, context)"
	notes_label.add_theme_font_size_override("font_size", UiScale.body())
	card_vbox.add_child(notes_label)
	main.notes_edit = TextEdit.new()
	main.notes_edit.custom_minimum_size = Vector2(260, 40)
	main.notes_edit.add_theme_font_size_override("font_size", UiScale.body())
	main.notes_edit.focus_exited.connect(func() -> void:
		main._save_card_text(main.alias_edit.text, main.notes_edit.text))
	card_vbox.add_child(main.notes_edit)
	main.alias_edit.focus_exited.connect(func() -> void:
		main._save_card_text(main.alias_edit.text, main.notes_edit.text))

	# Right, below card panel: context operations for the selection.
	main.ops_panel = OpsPanel.new()
	main.ops_panel.name = "OpsPanel"
	main.ops_panel.view = main.view
	main.ops_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.left_stack.add_child(main.ops_panel)
	main.ops_panel.status.connect(_on_status)
	main.interaction.ops_panel = main.ops_panel
	main.ops_panel.interaction = main.interaction
	main.ops_panel.dressup_armed_changed.connect(main.interaction._on_dressup_armed_changed)
	if main.ops_panel.has_signal("sketch_requested"):
		main.ops_panel.sketch_requested.connect(main._request_sketch)

	# Right, second column: assembly browser (auto-hides when no instances).
	main.assembly_panel = AssemblyPanel.new()
	main.assembly_panel.name = "AssemblyPanel"
	main.assembly_panel.view = main.view
	# Dock to the RIGHT edge — never span the plate center.
	# (Old offset_left=-652 put the left edge near mid-screen on 1280px.)
	main.assembly_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	main.assembly_panel.anchor_left = 1.0
	main.assembly_panel.anchor_right = 1.0
	main.assembly_panel.anchor_top = 1.0
	main.assembly_panel.anchor_bottom = 1.0
	main.assembly_panel.offset_left = -264.0
	main.assembly_panel.offset_right = -Main._CHROME_PAD
	main.assembly_panel.offset_top = -280.0
	main.assembly_panel.offset_bottom = -100.0
	main.assembly_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	main.assembly_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	main.assembly_panel.visible = false
	ui.add_child(main.assembly_panel)
	main.interaction.assembly_panel = main.assembly_panel
	main.assembly_panel.status.connect(_on_status)
	main.assembly_panel.instance_selected.connect(func(id: String) -> void:
		var node =  main.view.instance_node(id)
		if node != null:
			main.camera.pivot = model_space.to_global(node.position)
			main.camera._update_transform()
			_on_status("Instance focused"))
	var inter := InterferencePanel.new()
	inter.name = "InterferencePanel"
	inter.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	inter.visible = false
	ui.add_child(inter)
	inter.fit_requested.connect(func(pair: Dictionary) -> void:
		main._ensure_command_bus().run("asm.fit_check_view", pair))
	var checks := PrintChecksPanel.new()
	checks.name = "PrintChecksPanel"
	checks.visible = false
	checks.view = main.view
	ui.add_child(checks)
	if main.print_strip != null:
		main.print_strip.checks_panel = checks
	checks.bed_face_picked.connect(func(face_id: String) -> void:
		main._ensure_command_bus().run("print.set_orientation", {"face": face_id}))
	var fitp := PrintFitPanel.new()
	fitp.name = "PrintFitPanel"
	fitp.visible = false
	fitp.view = main.view
	ui.add_child(fitp)
	if main.print_strip != null:
		main.print_strip.fit_panel = fitp
	var clp := PrintChecklistPanel.new()
	clp.name = "PrintChecklistPanel"
	clp.visible = false
	clp.view = main.view
	ui.add_child(clp)
	var libp := FeatureLibraryPanel.new()
	libp.name = "FeatureLibraryPanel"
	libp.visible = false
	libp.bus = main._ensure_command_bus()
	ui.add_child(libp)


## ViewHud, mouse bindings, and HUD frame.
func _build_view_hud_block(ui: CanvasLayer) -> void:
	var main = host
	# Far bottom-right (above the status bar; same chrome pad as File/Insert/View).
	main.view_hud = ViewHud.new()
	main.view_hud.name = "ViewHud"
	main.view_hud.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	main.view_hud.anchor_left = 1.0
	main.view_hud.anchor_right = 1.0
	main.view_hud.anchor_top = 1.0
	main.view_hud.anchor_bottom = 1.0
	# Zero-width at the right pad; grow left/up so content sets size.
	main.view_hud.offset_left = -Main._CHROME_PAD
	main.view_hud.offset_right = -Main._CHROME_PAD
	# Status bar is 30 px tall — sit just above it with chrome pad.
	main.view_hud.offset_top = -(30.0 + Main._CHROME_PAD)
	main.view_hud.offset_bottom = -(30.0 + Main._CHROME_PAD)
	main.view_hud.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	main.view_hud.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ui.add_child(main.view_hud)
	main.view_hud.set_camera(main.camera)
	main.view_hud.display_cycle_requested.connect(func() -> void:
		var mode: int = main.view.cycle_display_mode()
		_on_status("Display: " + ["Shaded", "Shaded + Edges", "Wireframe"][mode])
		main.view_hud.sync_from_view(main.view))
	main.view_hud.section_toggle_requested.connect(func() -> void:
		main.interaction.toggle_section()
		main.view_hud.sync_from_view(main.view))
	main.view_hud.section_menu_requested.connect(func() -> void:
		if main.view.doc != null and main.view.doc.body_ids().is_empty():
			_on_status("Section: no bodies")
			main.view_hud.unpress_section()
		else:
			main.view_hud.open_section_popup())
	main.view_hud.section_plane_requested.connect(func(plane_name: String) -> void:
		main.interaction.apply_section_plane(plane_name)
		main.view_hud.sync_from_view(main.view))
	main.view_hud.zebra_toggle_requested.connect(func(on: bool) -> void:
		main.view.set_zebra(on)
		main.view_hud.sync_from_view(main.view)
		_on_status("Zebra on" if on else "Zebra off"))
	main.view_hud.explode_toggle_requested.connect(func(on: bool) -> void:
		var moved: int = main.view.doc.explode_assembly(0.8 if on else 0.0)
		main.view.refresh()
		main.view_hud.sync_from_view(main.view)
		if moved == 0:
			_on_status("Nothing to explode")
		else:
			_on_status("Exploded %d part(s)" % moved if on else "Collapsed to assembled"))
	main.camera.framed.connect(_on_status)
	# HUD Frame is F (selection or all). Same OrbitCamera path as the F key.
	main.view_hud.fit_requested.connect(func() -> void:
		main.camera.frame_selection_or_all(false))
	main.view_hud.save_view_requested.connect(main._on_save_named_view)
	main.view_hud.view_restore_requested.connect(func(view_name: String) -> void:
		if main.camera.restore_named_view(view_name):
			_on_status("Restored view “%s”" % view_name)
		else:
			_on_status("No saved view “%s”" % view_name))
	main.view_hud.view_delete_requested.connect(func(view_name: String) -> void:
		if main.camera.remove_named_view(view_name):
			main.view_hud.sync_named_views(main.camera.named_view_list())
			_on_status("Deleted view “%s”" % view_name)
		else:
			_on_status("No saved view “%s”" % view_name))
	main.view_hud.default_view_requested.connect(main._on_default_view)
	# Fusion mouse bindings are the only supported preset (no menu).
	main.camera.nav_preset = OrbitCamera.NavPreset.FUSION
	main.view_hud.sync_from_view(main.view)
	main.view_hud.sync_named_views(main.camera.named_view_list())


## Floating Timeline / Variables.
func _build_floating_panels(ui: CanvasLayer) -> void:
	var main = host
	# Floating Timeline / Variables — movable, corner+% remembered.
	main.timeline = TimelinePanel.new()
	main.timeline.name = "Timeline"
	main.timeline.view = main.view
	ui.add_child(main.timeline)
	main.timeline.status.connect(_on_status)
	main.timeline.feature_selected.connect(main._on_timeline_feature_selected)
	main.ops_panel.timeline_panel = main.timeline
	if main.timeline.property_panel != null:
		main.timeline.property_panel.closed.connect(func() -> void:
			main._sync_view_menu_checks()
			main._update_panel_visibility())

	main.variables_panel = VariablesPanel.new()
	main.variables_panel.name = "Variables"
	main.variables_panel.view = main.view
	ui.add_child(main.variables_panel)
	main.variables_panel.status.connect(_on_status)
	main.panel_layout = PanelLayout.new()
	main.panel_layout.bind(main)
	var diag_panel = _DiagnosticsPanel.new()
	diag_panel.name = "Diagnostics"
	ui.add_child(diag_panel)
	_Diagnostics.of(main)
	main._apply_chrome_docks()


## Bottom status bar.
func _build_status_bar(ui: CanvasLayer) -> void:
	var main = host
	# Bottom: status bar. IGNORE so a Circle/Line place near the bottom of
	# the 1280 canvas is not eaten (replan17 K2 drop:not-owner:StatusBar).
	var status_bar =  PanelContainer.new()
	status_bar.name = "StatusBar"
	status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_bar.anchor_top = 1.0
	status_bar.offset_top = -30
	ui.add_child(status_bar)
	status_label = Label.new()
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_label.text = Main.IDLE_STATUS
	status_label.add_theme_font_size_override("font_size", UiScale.body())
	status_bar.add_child(status_label)
	main._apply_chrome_docks()


## Sketch rail, on-canvas chips, and session signals.
func _build_sketch_chrome(ui: CanvasLayer) -> void:
	var main = host
	# Compact left-rail sketch primaries (icons only); variants live on-canvas.
	main.sketch_toolbar = PanelContainer.new()
	main.sketch_toolbar.name = "SketchTools"
	main.sketch_toolbar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	main.sketch_toolbar.custom_minimum_size = Vector2(0, 0)
	main.sketch_toolbar.visible = false
	main.left_stack.add_child(main.sketch_toolbar)
	var sk_scroll =  ScrollContainer.new()
	sk_scroll.name = "SketchRailScroll"
	# Width follows the Exit Sketch label (leftover 13); do not lock to 44 px.
	# Height is the live column down to the status bar (_fit_sketch_rail), not
	# a fixed ~350 px clip (sx-036 A1).
	sk_scroll.custom_minimum_size = Vector2(0, 0)
	sk_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sk_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sk_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# PASS so a wheel does not capture the next LMB; child tool buttons own clicks.
	sk_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	main.sketch_toolbar.add_child(sk_scroll)
	main._sketch_rail_scroll = sk_scroll
	var rows =  VBoxContainer.new()
	rows.name = "SketchRailRows"
	rows.add_theme_constant_override("separation", 1)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sk_scroll.add_child(rows)
	var exit_btn =  UIIcons.button("ok", "Exit Sketch",
		"Exit Sketch: save and return to the previous view")
	exit_btn.name = "ExitSketch"
	exit_btn.pressed.connect(main._on_exit_sketch_pressed)
	rows.add_child(exit_btn)
	main._compact_sketch_rail_button(exit_btn)
	var exit_sep =  HSeparator.new()
	exit_sep.custom_minimum_size.y = 4.0
	rows.add_child(exit_sep)
	main._sketch_rail_buttons.clear()
	var rail_group =  ButtonGroup.new()
	rail_group.allow_unpress = false
	for spec in SketchToolSpec.rail_specs():
		var b =  UIIcons.button(spec.icon, spec.label, spec.rail_hint)
		b.name = "Tool%s" % spec.label.replace(" ", "")
		b.toggle_mode = true
		b.button_group = rail_group
		b.set_meta("sx_tool", spec.id)
		# Bind the enum now (not the loop index) so Slot after Ellipse cannot
		# pick up a neighbour's tool id. `pressed` keeps FilmUI.emit working;
		# `toggled` only arms on press-on so unpressing Rect cannot re-arm Rect.
		var tool_id =  int(spec.id)
		b.pressed.connect(main._on_sketch_rail_tool.bind(tool_id))
		b.toggled.connect(main._on_sketch_rail_toggled.bind(tool_id))
		main._sketch_rail_buttons.append(b)
		rows.add_child(b)
		main._compact_sketch_rail_button(b)
		if spec.id == SketchMode.Tool.RECT:
			var jaw =  UIIcons.button("wrench_open", "Jaw",
				"Jaw: open-end wrench jaw. Click 1 = centre, click 2 = end of the long side, click 3 = half the width")
			jaw.name = "JawTool"
			jaw.toggle_mode = true
			jaw.button_group = rail_group
			jaw.pressed.connect(main.sketch_mode.start_jaw_tool)
			rows.add_child(jaw)
			main._compact_sketch_rail_button(jaw)
	var auto_def =  UIIcons.button("solve", "Auto Dim",
		"Auto-define live — weak dims on each solve; type a value to strengthen; click again to promote")
	auto_def.name = "AutoDefine"
	auto_def.toggle_mode = true
	auto_def.toggled.connect(func(on: bool) -> void:
		main.sketch_mode._ensure_constrain().set_auto_define_live(on))
	rows.add_child(auto_def)
	main._compact_sketch_rail_button(auto_def)
	var tail_sep =  HSeparator.new()
	tail_sep.custom_minimum_size.y = 4.0
	rows.add_child(tail_sep)
	main.dof_label = Label.new()
	main.dof_label.text = "—"
	main.dof_label.tooltip_text = "Sketch degrees of freedom (0 = fully constrained)"
	main.dof_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main.dof_label.custom_minimum_size.y = 16.0
	main.dof_label.add_theme_font_size_override("font_size", UiScale.caption())
	rows.add_child(main.dof_label)
	var snap_toggle =  CheckBox.new()
	snap_toggle.name = "SnapToggle"
	snap_toggle.text = "Snap"
	snap_toggle.clip_text = true
	snap_toggle.tooltip_text = "Snap to grid / endpoints"
	snap_toggle.button_pressed = main.sketch_mode.snap_enabled
	snap_toggle.custom_minimum_size.y = 22.0
	snap_toggle.toggled.connect(main.sketch_mode.set_snap)
	rows.add_child(snap_toggle)
	var infer_toggle =  CheckBox.new()
	infer_toggle.name = "InferToggle"
	infer_toggle.text = "Infer"
	infer_toggle.clip_text = true
	infer_toggle.tooltip_text = "Infer constraints while drawing"
	infer_toggle.button_pressed = main.sketch_mode.infer_enabled
	infer_toggle.custom_minimum_size.y = 22.0
	infer_toggle.toggled.connect(main.sketch_mode.set_infer)
	rows.add_child(infer_toggle)
	# Kept for tests / voice that still read these nodes.
	main.dim_value = SpinBox.new()
	main.dim_value.visible = false
	main.dim_value.min_value = 0.01
	main.dim_value.max_value = 10000
	main.dim_value.step = 0.0
	main.dim_value.custom_arrow_step = 0.5
	main.dim_value.set_meta("sx_exact_kind", "length")
	main.dim_value.value = 10
	rows.add_child(main.dim_value)
	main.extrude_distance = SpinBox.new()
	main.extrude_distance.visible = false
	main.extrude_distance.min_value = -1000
	main.extrude_distance.max_value = 1000
	main.extrude_distance.step = 0.0
	main.extrude_distance.custom_arrow_step = 1.0
	main.extrude_distance.value = 20
	rows.add_child(main.extrude_distance)
	main.finish_op = OptionButton.new()
	main.finish_op.visible = false
	for op_name in ["New", "Cut", "Fuse"]:
		main.finish_op.add_item(op_name)
	rows.add_child(main.finish_op)

	# On-canvas sketch chips (variants, selection actions, finish).
	main.sketch_chrome = SketchContextChrome.new()
	main.sketch_chrome.name = "SketchContextChrome"
	main.sketch_chrome.sketch_mode = main.sketch_mode
	main.sketch_chrome.visible = false
	ui.add_child(main.sketch_chrome)
	main.sweep_boss = SweepBoss.new()
	main.sweep_boss.build(ui)
	main.sweep_boss.status = _on_status
	main.sweep_boss.apply = main._apply_swept_boss
	main.edit_component = Main._EditComponent.new()
	main.edit_component.view = main.view
	main.edit_component.status = _on_status
	main.edit_component.build(ui)
	main.edit_component.changed.connect(main._update_panel_visibility)
	main.sketch_mode.offset_ui = main.sketch_chrome.offset_tool
	main.sketch_mode.pattern_ui = main.sketch_chrome.pattern_tool
	if main.sketch_mode.pattern_ui != null:
		main.sketch_mode.pattern_ui.on_ok = main.sketch_mode.apply_circular_pattern
		main.sketch_mode.pattern_ui.reset_centre()
	main.sketch_chrome.variant_chosen.connect(main._on_sketch_variant)
	main.sketch_mode.tool_variant_changed.connect(main.sketch_chrome.sync_variant_highlight)
	main.sketch_chrome.action_chosen.connect(main._on_sketch_action)
	main.sketch_chrome.finish_requested.connect(main._on_sketch_finish)
	var temp_axes_btn =  UIIcons.button("revolve", "Temporary Axes",
			"Show or hide temporary revolve axes")
	temp_axes_btn.name = "TemporaryAxes"
	temp_axes_btn.visible = false
	temp_axes_btn.set_meta("sx_auto", "menu:TemporaryAxes")
	temp_axes_btn.pressed.connect(main._toggle_temp_axes)
	ui.add_child(temp_axes_btn)
	main.sketch_chrome.dim_submitted.connect(main._on_sketch_dim_submitted)
	# WP1 owns the signal. Until it exists, skip the connect so the shell still
	# boots; run_rung01_replan_shell.gd fails that gap instead of skipping it.
	if main.sketch_chrome.has_signal("dim_rejected"):
		main.sketch_chrome.dim_rejected.connect(main._on_sketch_dim_rejected)
	if main.sketch_chrome.has_signal("distance_rejected"):
		main.sketch_chrome.distance_rejected.connect(main._on_sketch_distance_rejected)
	main.sketch_mode.preview_distance_changed.connect(main._on_sketch_preview_distance)
	main.interaction.sketch_chrome = main.sketch_chrome

	main.view.selection_changed.connect(main._on_selection_changed)
	main.view.document_changed.connect(main._on_document_changed)
	main.interaction.place_changed.connect(func(_active: bool) -> void: main._update_left_rail())
	main.interaction.sketch_requested.connect(main._request_sketch)
	main.interaction.sketch_host_picked.connect(main._on_sketch_host_picked)
	main.interaction.sketch_pad_clicked.connect(main._on_sketch_pad_clicked)
	main.interaction.paste_special_requested.connect(main.edit_paste_special)
	main._update_panel_visibility()
	main.interaction.status.connect(_on_status)
	main.interaction.hover_hint.connect(_on_hover_hint)
	main._install_esc_menu_watch()
	main.sketch_mode.status.connect(_on_status)
	main.sketch_mode.finished.connect(func(_id: String) -> void: main._on_sketch_session_ended())
	main.sketch_mode.finished.connect(main._on_component_solid)
	main.sketch_mode.cancelled.connect(func() -> void:
		main._on_sketch_session_ended()
		_on_status("Sketch cancelled")
	)
	main.sketch_mode.selection_changed.connect(main._on_sketch_selection)
	main.sketch_mode.solve_updated.connect(main._on_sketch_solve)

	# Tone down wheel/trackpad jumps on docks and PopupMenus (~45% slower).
	UiScroll.soften_tree(ui)
	main._attach_move_delta_to_stack()
	main._order_left_stack()
	main._reflow_left_stack()
	main._apply_chrome_docks()

## Window theme: readable default font that does not track window size.
## PopupPanel / PopupMenu panels are opaque (sx-033 leftover 11).

func _apply_ui_theme() -> void:
	var main = host
	var theme =  Theme.new()
	var body =  UiScale.body()
	theme.default_font_size = body
	for t in ["Label", "Button", "CheckBox", "CheckButton", "MenuButton",
			"LineEdit", "TextEdit", "OptionButton", "PopupMenu"]:
		theme.set_font_size("font_size", t, body)
	theme.set_font_size("normal_font_size", "RichTextLabel", body)
	var panel =  _opaque_popup_panel_style()
	theme.set_stylebox("panel", "PopupPanel", panel)
	theme.set_stylebox("panel", "PopupMenu", panel)
	main.get_window().theme = theme
	var tree =  main.get_tree()
	if tree != null and not tree.node_added.is_connected(_on_popup_node_added):
		tree.node_added.connect(_on_popup_node_added)

## Existing dark panel colour, fully opaque, 1 px border, 6 px content margin.
func _opaque_popup_panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.16, 0.17, 0.20, 1.0)
	s.set_border_width_all(1)
	s.border_color = Color(0.22, 0.23, 0.26, 1.0)
	s.set_content_margin_all(6)
	return s

func _on_popup_node_added(n: Node) -> void:
	_opaque_popup_window(n)

func _opaque_popup_window(n: Node) -> void:
	if not (n is PopupPanel or n is PopupMenu):
		return
	var win := n as Window
	win.transparent = false
	win.transparent_bg = false
	# Child Windows do not inherit get_window().theme; override so HUD / orient /
	# dim / timeline popups see the same opaque panel as the menu bar.
	win.add_theme_stylebox_override("panel", _opaque_popup_panel_style())

func _style_menu_button(btn: MenuButton) -> void:
	var fs := UiScale.body()
	btn.add_theme_font_size_override("font_size", fs)
	_style_popup_menu(btn.get_popup())

func _style_popup_menu(popup: PopupMenu) -> void:
	var main = host
	if popup == null:
		return
	popup.add_theme_font_size_override("font_size", UiScale.body())
	_opaque_popup_window(popup)
	main._connect_popup_esc(popup)
	main._trace_popup(popup)

func _print_target() -> String:
	var main = host
	if main.view != null and main.view.selected_body != "":
		return main.view.selected_body
	if main.view != null and main.view.doc != null:
		var ids: PackedStringArray = main.view.doc.body_ids()
		if ids.size() > 0:
			return ids[0]
	return ""

func set_view_backdrop(kind: String) -> void:
	var main = host
	match kind:
		"scenic":
			main.view_backdrop = Main.ViewBackdrop.SCENIC
			main.show_scenic_bg = true
		"solid":
			main.view_backdrop = Main.ViewBackdrop.SOLID
			main.show_scenic_bg = false
		"transparent":
			main.view_backdrop = Main.ViewBackdrop.TRANSPARENT
			main.show_scenic_bg = false
		_:
			main.view_backdrop = Main.ViewBackdrop.SHOP
			main.show_scenic_bg = false
	main._sync_view_menu_checks()
	main._sync_world_background()
	if main.view != null and main.view.has_method("set_scenic_reflections"):
		main.view.set_scenic_reflections(main.view_backdrop == Main.ViewBackdrop.SCENIC)
	match main.view_backdrop:
		Main.ViewBackdrop.SCENIC:
			_on_status("Scenic background")
		Main.ViewBackdrop.SOLID:
			_on_status("Solid background")
		Main.ViewBackdrop.TRANSPARENT:
			_on_status("Transparent background")
		_:
			_on_status("Shop background")

func _open_solid_backdrop_picker() -> void:
	var main = host
	if _solid_color_dialog == null:
		_solid_color_dialog = ConfirmationDialog.new()
		_solid_color_dialog.name = "SolidBackdropDialog"
		_solid_color_dialog.title = "Solid background"
		_solid_color_dialog.dialog_text = ""
		_solid_picker = ColorPicker.new()
		_solid_picker.edit_alpha = false
		_solid_picker.color = solid_backdrop_color
		_solid_color_dialog.add_child(_solid_picker)
		_solid_color_dialog.confirmed.connect(func() -> void:
			if _solid_picker != null:
				solid_backdrop_color = _solid_picker.color
			set_view_backdrop("solid"))
		main.add_child(_solid_color_dialog)
		_opaque_popup_window(_solid_color_dialog)
	_solid_picker.color = solid_backdrop_color
	_solid_color_dialog.popup_centered()

func _build_datum_offset_dialog(parent: Node) -> void:
	var main = host
	main._datum_dialog = ConfirmationDialog.new()
	main._datum_dialog.title = "Datum offset"
	main._datum_dialog.ok_button_text = "Add"
	main._datum_dialog.dialog_hide_on_ok = true
	var body =  VBoxContainer.new()
	main._datum_dialog.add_child(body)
	var row =  HBoxContainer.new()
	body.add_child(row)
	var lbl =  Label.new()
	lbl.text = "Offset"
	row.add_child(lbl)
	main._datum_offset = SpinBox.new()
	SxUi.configure_spin(main._datum_offset, -10000.0, 10000.0, 1.0, 10.0)
	main._datum_offset.suffix = "mm"
	row.add_child(main._datum_offset)
	var hint =  Label.new()
	hint.text = "Offset along the plane normal (0 = through origin)"
	hint.add_theme_font_size_override("font_size", UiScale.caption())
	body.add_child(hint)
	main._datum_dialog.confirmed.connect(_on_datum_offset_confirmed)
	parent.add_child(main._datum_dialog)

func _on_datum_offset_confirmed() -> void:
	var main = host
	var off =  main._datum_offset.value
	var origin =  Vector3.ZERO
	var normal =  Vector3(0, 0, 1)
	match main._pending_datum_id:
		0:
			origin = Vector3(0, 0, off)
			normal = Vector3(0, 0, 1)
		1:
			origin = Vector3(0, off, 0)
			normal = Vector3(0, 1, 0)
		2:
			origin = Vector3(off, 0, 0)
			normal = Vector3(1, 0, 0)
		_:
			main._pending_datum_id = -1
			return
	main._pending_datum_id = -1
	var fid =  ""
	if main.view.doc.has_method("graph_add_datum_plane"):
		fid = main.view.doc.graph_add_datum_plane(origin, normal)
	else:
		var did: String = main.view.doc.add_datum_plane(origin, normal)
		if did != "":
			main.view.graph_changed()
			_on_status("Datum plane added at offset %.1f mm" % off)
		else:
			_on_status("Datum creation failed")
		return
	if fid != "":
		main.view.graph_changed()
		main.open_feature_params(fid)
		_on_status("Datum plane on timeline at offset %.1f mm" % off)
	else:
		_on_status("Datum creation failed")

func _hint_tick() -> void:
	var main = host
	if status_label == null or _status_hold_until <= 0:
		return
	if main._now_msec() < _status_hold_until:
		return
	_status_hold_until = 0
	if _current_hint != "" and status_label.text != _current_hint:
		_set_status_label(_current_hint, "restore")

func _set_status_label(text: String, kind: String) -> void:
	var main = host
	if status_label == null:
		return
	if kind == "result":
		last_result_status = text
	status_label.text = text
	var trace =  OS.get_environment("SX_INPUT_TRACE") == "1"
	if not trace and SxUi.trace_enabled():
		trace = true
	if not trace:
		return
	var seconds =  Time.get_unix_time_from_system()
	if main._clock_override_msec >= 0:
		seconds = float(main._clock_override_msec) / 1000.0
	var line =  "[status-trace] t=%.3f kind=%s text=%s" % [seconds, kind, text]
	status_trace_log.append(line)
	printerr(line)

func _on_status(text: String) -> void:
	var main = host
	if text != "":
		_set_status_label(text, "result")
		_status_hold_until = main._now_msec() + Main.STATUS_HOLD_MS
	elif _status_claims_selection():
		# Empty-space deselect used to emit "" and this drop left the old
		# "Selected body …" on screen (walk 1 N17, probe f006).
		_set_status_label("Selection cleared", "result")
		_status_hold_until = main._now_msec() + Main.STATUS_HOLD_MS
	# Timeline double-click calls begin_edit without the pad-click path, so
	# sketch chrome (Exit Sketch, tools) would stay hidden. Show it whenever
	# a live session has no rail yet.
	if main.sketch_mode != null and main.sketch_mode.active \
			and main.sketch_toolbar != null and not main.sketch_toolbar.visible:
		main._on_sketch_session_started(text)

func _status_claims_selection() -> bool:
	if status_label == null:
		return false
	var t := str(status_label.text)
	return t.begins_with("Selected ") or t.ends_with(" selected")

## Hover copy yields while a command result is still on the hold timer.
## A hint that arrives during the hold is kept and written when the hold ends.
func _on_hover_hint(text: String) -> void:
	var main = host
	var target =  "none" if text == "" else text
	if target != _hover_traced:
		_hover_traced = target
		main._trace_hover(target)
	if text == "":
		var previous =  _current_hint
		_current_hint = ""
		if previous != "" and status_label != null and status_label.text == previous:
			_set_status_label(Main.IDLE_STATUS, "idle")
		return
	_current_hint = text
	if main._now_msec() < _status_hold_until:
		return
	if status_label != null and status_label.text == text:
		return
	_set_status_label(text, "hint")

func _build_paste_special_dialog(parent: Node) -> void:
	var main = host
	main._paste_special_dialog = ConfirmationDialog.new()
	main._paste_special_dialog.title = "Paste Special"
	main._paste_special_dialog.ok_button_text = "Paste"
	main._paste_special_dialog.dialog_hide_on_ok = true
	var body =  VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	main._paste_special_dialog.add_child(body)
	main._paste_in_place = CheckBox.new()
	main._paste_in_place.text = "In place (zero offset)"
	body.add_child(main._paste_in_place)
	main._paste_as_instance = CheckBox.new()
	main._paste_as_instance.text = "Paste as linked instance"
	main._paste_as_instance.tooltip_text = "Place an instance of the clipboard source body instead of a new body copy"
	body.add_child(main._paste_as_instance)
	var row =  HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	main._paste_ox = _paste_spin(row, "ΔX", 0.0)
	main._paste_oy = _paste_spin(row, "ΔY", 0.0)
	main._paste_oz = _paste_spin(row, "ΔZ", 0.0)
	main._paste_in_place.toggled.connect(func(on: bool) -> void:
		main._paste_ox.editable = not on
		main._paste_oy.editable = not on
		main._paste_oz.editable = not on)
	main._paste_special_dialog.confirmed.connect(main._on_paste_special_confirmed)
	parent.add_child(main._paste_special_dialog)

func _build_slicer_dialog(parent: Node) -> void:
	var main = host
	_slicer_dialog = ConfirmationDialog.new()
	_slicer_dialog.title = "Open in Slicer"
	_slicer_dialog.ok_button_text = "Open"
	_slicer_dialog.dialog_hide_on_ok = true
	var body =  VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_slicer_dialog.add_child(body)
	var exec_row =  HBoxContainer.new()
	body.add_child(exec_row)
	var exec_lbl =  Label.new()
	exec_lbl.text = "Executable"
	exec_lbl.custom_minimum_size = Vector2(90, 0)
	exec_row.add_child(exec_lbl)
	_slicer_exec = LineEdit.new()
	_slicer_exec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slicer_exec.placeholder_text = "/usr/bin/prusa-slicer"
	exec_row.add_child(_slicer_exec)
	var browse =  Button.new()
	browse.text = "Browse…"
	browse.pressed.connect(func() -> void:
		main._file_action = Main.FileAction.NONE
		var dlg =  FileDialog.new()
		dlg.access = FileDialog.ACCESS_FILESYSTEM
		dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		dlg.title = "Slicer executable"
		dlg.file_selected.connect(func(p: String) -> void:
			_slicer_exec.text = p
			_refresh_slicer_preview()
			dlg.queue_free())
		main.add_child(dlg)
		dlg.popup_centered(Vector2i(700, 460)))
	exec_row.add_child(browse)
	var args_row =  HBoxContainer.new()
	body.add_child(args_row)
	var args_lbl =  Label.new()
	args_lbl.text = "Args"
	args_lbl.custom_minimum_size = Vector2(90, 0)
	args_row.add_child(args_lbl)
	_slicer_args = LineEdit.new()
	_slicer_args.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slicer_args.placeholder_text = "--open"
	args_row.add_child(_slicer_args)
	_slicer_preview = Label.new()
	_slicer_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_slicer_preview.add_theme_font_size_override("font_size", UiScale.caption())
	body.add_child(_slicer_preview)
	_slicer_exec.text_changed.connect(func(_t: String) -> void: _refresh_slicer_preview())
	_slicer_args.text_changed.connect(func(_t: String) -> void: _refresh_slicer_preview())
	_slicer_dialog.confirmed.connect(_on_slicer_confirmed)
	parent.add_child(_slicer_dialog)

func _show_slicer_dialog() -> void:
	var settings := SlicerSettings.load_settings()
	_slicer_exec.text = str(settings.get("exec", ""))
	if _slicer_exec.text == "":
		# Leave empty — Browse… is the reliable path. Common names are hints only.
		_slicer_exec.placeholder_text = "prusa-slicer / orca-slicer / bambu-studio"
	var args: PackedStringArray = settings.get("args", PackedStringArray())
	_slicer_args.text = " ".join(args) if args.size() > 0 else ""
	_refresh_slicer_preview()
	_slicer_dialog.popup_centered()

func _refresh_slicer_preview() -> void:
	if _slicer_preview == null:
		return
	_slicer_preview.text = "Will spawn: %s %s <per-body .3mf>" % [
		_slicer_exec.text, _slicer_args.text]

func _on_slicer_confirmed() -> void:
	var main = host
	var exec_path =  _slicer_exec.text.strip_edges()
	if exec_path == "":
		_on_status("No slicer registered — pick an executable")
		return
	var args =  SlicerSettings._split_args(_slicer_args.text)
	SlicerSettings.save_settings(exec_path, args)
	var res =  OpenInSlicer.open_in_slicer(main.view.doc, OS.has_feature("headless"))
	var n: int = (res.get("files", PackedStringArray()) as PackedStringArray).size()
	if n > 0:
		_on_status("Open in Slicer prepared %d file(s)" % n)
	else:
		_on_status("Open in Slicer failed (no bodies to export)")

func _build_drawing_options_dialog(parent: Node) -> void:
	_drawing_options = ConfirmationDialog.new()
	_drawing_options.title = "Export Drawing"
	_drawing_options.ok_button_text = "Export…"
	_drawing_options.dialog_hide_on_ok = true
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_drawing_options.add_child(body)
	var sheet_row := HBoxContainer.new()
	body.add_child(sheet_row)
	var sheet_lbl := Label.new()
	sheet_lbl.text = "Sheet"
	sheet_lbl.custom_minimum_size = Vector2(80, 0)
	sheet_row.add_child(sheet_lbl)
	_draw_sheet = OptionButton.new()
	for s in ["A4", "A3", "A2", "Letter", "Tabloid"]:
		_draw_sheet.add_item(s)
	_draw_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_row.add_child(_draw_sheet)
	var scale_row := HBoxContainer.new()
	body.add_child(scale_row)
	var scale_lbl := Label.new()
	scale_lbl.text = "Scale"
	scale_lbl.custom_minimum_size = Vector2(80, 0)
	scale_row.add_child(scale_lbl)
	_draw_scale = OptionButton.new()
	for s in ["1:1", "1:2", "1:5", "2:1"]:
		_draw_scale.add_item(s)
	_draw_scale.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_row.add_child(_draw_scale)
	_draw_front = CheckBox.new()
	_draw_front.text = "Front"
	_draw_front.button_pressed = true
	body.add_child(_draw_front)
	_draw_top = CheckBox.new()
	_draw_top.text = "Top"
	_draw_top.button_pressed = true
	body.add_child(_draw_top)
	_draw_right = CheckBox.new()
	_draw_right.text = "Right"
	_draw_right.button_pressed = true
	body.add_child(_draw_right)
	_draw_iso = CheckBox.new()
	_draw_iso.text = "Isometric"
	body.add_child(_draw_iso)
	_draw_bom = CheckBox.new()
	_draw_bom.text = "BOM table"
	body.add_child(_draw_bom)
	_drawing_options.confirmed.connect(_on_drawing_options_confirmed)
	parent.add_child(_drawing_options)

func _show_drawing_options() -> void:
	var main = host
	if main.view != null and main.view.doc != null:
		main.view.doc.ensure_drawing_sheet()
	_drawing_options.popup_centered()

func _on_drawing_options_confirmed() -> void:
	var main = host
	if main.view != null and main.view.doc != null:
		main.view.doc.ensure_drawing_sheet()
		main.view.doc.refresh_drawing_dims()
		# Scale text on the live sheet preview.
		var scales =  [1.0, 0.5, 0.2, 2.0]
		var sc: float = scales[_draw_scale.selected] if _draw_scale.selected < scales.size() else 1.0
		if main.drawing_sheet != null:
			main.drawing_sheet.scale_text = _draw_scale.get_item_text(_draw_scale.selected)
			main.drawing_sheet.set_preview(main.view.doc.drawing_preview())
		_on_status("Drawing %s @ %s — pick a save path" % [
			_draw_sheet.get_item_text(_draw_sheet.selected),
			_draw_scale.get_item_text(_draw_scale.selected)])
	var action =  main._pending_draw_action
	main._pending_draw_action = Main.FileAction.NONE
	match action:
		Main.FileAction.EXPORT_DRAWING:
			main._show_file_dialog(Main.FileAction.EXPORT_DRAWING, FileDialog.FILE_MODE_SAVE_FILE, "*.svg ; SVG drawing")
		Main.FileAction.EXPORT_DRAWING_DXF:
			main._show_file_dialog(Main.FileAction.EXPORT_DRAWING_DXF, FileDialog.FILE_MODE_SAVE_FILE, "*.dxf ; DXF drawing")
		Main.FileAction.EXPORT_DRAWING_PDF:
			main._show_file_dialog(Main.FileAction.EXPORT_DRAWING_PDF, FileDialog.FILE_MODE_SAVE_FILE, "*.pdf ; PDF drawing")
		_:
			pass

func _paste_spin(parent: Container, label: String, value: float) -> SpinBox:
	var box := HBoxContainer.new()
	parent.add_child(box)
	var lbl := Label.new()
	lbl.text = label
	box.add_child(lbl)
	var spin := SpinBox.new()
	spin.min_value = -1e6
	spin.max_value = 1e6
	spin.step = 0.0
	spin.custom_arrow_step = 0.1
	spin.value = value
	spin.suffix = "mm"
	spin.custom_minimum_size = Vector2(96, 0)
	box.add_child(spin)
	return spin

## Palette Box/Cylinder/… click. Ignored while File or Discard is closing so
## the mouse-up that hides them cannot arm place (leftover 3).
func _on_palette_insert(kind: String) -> void:
	var main = host
	if main._palette_insert_blocked:
		return
	if main.interaction != null:
		main.interaction.insert_at_center(kind)
