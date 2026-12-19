# Application composition root: 3D world (camera, light, grid, DocumentView)
# inside a Z-up ModelSpace) plus the 2D UI shell (palette, card panel, status
# bar). Phase 1 drag-and-drop experience.
extends Node3D

const _CamRail := preload("res://scripts/cam_rail.gd")
const _SimRail := preload("res://scripts/sim_rail.gd")
const _PrintStrip := preload("res://scripts/print_strip.gd")
const ChromeDock := preload("res://scripts/chrome_dock.gd")
const PanelLayout := preload("res://scripts/panel_layout.gd")
const _EditComponent := preload("res://scripts/edit_component.gd")
const ViewportExport := preload("res://scripts/viewport_export.gd")

var model_space: Node3D
var view: DocumentView
var camera: OrbitCamera
var interaction: ViewportInteraction
## Canyon HDRI world env; section mode swaps to a flat clear color.
var _world_env: WorldEnvironment
var bed_ghost: PrintBedGhost
var card_panel: RichTextLabel
var card_box: PanelContainer
var status_label: Label
var show_variables := false  # View-menu toggle (default off — plate stays clear)
var show_timeline := false  # View-menu toggle ONLY — never auto-show on feature create
var show_scenic_bg := false  # Canyon HDRI; default flat for readable cuts
## View → Shop / Scenic / Solid… / Transparent (VS #11).
enum ViewBackdrop { SHOP, SCENIC, SOLID, TRANSPARENT }
var view_backdrop: ViewBackdrop = ViewBackdrop.SHOP
var solid_backdrop_color := Color(1, 1, 1, 1)
var _solid_color_dialog: ConfirmationDialog
var _solid_picker: ColorPicker
## Films set this so View → Scenic cannot flip the locked flat background.
var presentation_lock := false
var show_temp_axes := true
var _view_popup: PopupMenu
var autosave_timer: Timer
var sketch_mode: SketchMode
var sketch_toolbar: PanelContainer
var _sketch_rail_scroll: ScrollContainer
var _sketch_rail_buttons: Array[Button] = []
var sketch_chrome: SketchContextChrome
## Multi-selected sketch pad feature ids (Ctrl+click outside sketch mode).
var selected_sketch_pads: Array[String] = []
## Timeline-selected Path feature (for sweep-along-path UI).
var selected_path_fid := ""
var timeline: TimelinePanel
var help_overlay: HelpOverlay
var voice_capture: VoiceCapture
var voice_executor: VoiceExecutor
var variables_panel: VariablesPanel
var ops_panel: OpsPanel
var assembly_panel: AssemblyPanel
var view_hud: ViewHud
var drawing_sheet: DrawingSheet
var sheet_metal_view: SheetMetalView
var print_strip
var cam_rail
var sim_rail
var palette: PanelContainer
var top_chrome: Control
var left_stack: VBoxContainer
## Owns Timeline / Assembly / ViewHud stacking so no two floating panels overlap.
var panel_layout: PanelLayout
var _rail_extrude: Button
var _rail_revolve: Button
var _rail_sweep: Button
var _rail_loft: Button
var sweep_boss: SweepBoss
var edit_component
var dim_value: SpinBox
var _datum_offset: SpinBox
var _datum_dialog: ConfirmationDialog
var _pending_datum_id := -1
var finish_op: OptionButton
var dof_label: Label
var alias_edit: LineEdit
var notes_edit: TextEdit
var file_dialog: FileDialog
var confirm_dialog: ConfirmationDialog
var current_path := ""
## Directory of the last successful 3MF export. Empty until one succeeds.
var _last_export_dir := ""
enum FileAction { NONE, OPEN, SAVE_AS, IMPORT_STEP, IMPORT_STL, EXPORT_STEP, EXPORT_STL, EXPORT_CONTEXT, EXPORT_DRAWING, INSERT_SXP, IMPORT_DXF, EXPORT_3MF, EXPORT_GLTF, EXPORT_DRAWING_DXF, EXPORT_DRAWING_PDF, OPEN_IN_SLICER, EXPORT_IMAGE }
enum WorkMode { MODEL, DRAW, SHEET, FORM, CAM, SIM }
var _file_action: FileAction = FileAction.NONE
var _pending_discard: Callable = Callable()
var _file_popup: PopupMenu
var _mode_popup: PopupMenu
var _work_mode: WorkMode = WorkMode.MODEL
const WORK_MODE_NAMES := {
	WorkMode.MODEL: "Model",
	WorkMode.DRAW: "Draw",
	WorkMode.SHEET: "Sheet",
	WorkMode.FORM: "Form",
	WorkMode.CAM: "Cam",
	WorkMode.SIM: "Sim",
}
const WORK_MODE_BY_MENU: Array = [
	WorkMode.MODEL, WorkMode.DRAW, WorkMode.SHEET, WorkMode.CAM, WorkMode.SIM, WorkMode.FORM,
]
var _edit_popup: PopupMenu
var _recent_menu: PopupMenu
## Process frame of the last menu-bar / HUD popup hide. Esc in that frame
## is consumed by the menu (keep selection). Leftover visible windows on a
## later Esc must not (walk 1 N17 third Esc).
var _esc_menu_frame := -1
var _esc_menus: Array[Window] = []
## The popup that currently owns Esc. Cleared on popup_hide even if the
## Window stays visible (leftover HudView). Walk 1 N17's third Esc.
var _esc_live_menu: Window = null
## True while Main is hiding leftover watched menus so popup_hide does not
## stamp `_esc_menu_frame` and swallow the next cancel_stack.
var _suppress_esc_menu_frame := false
## Time.get_ticks_msec() until which hover hints must not replace the status.
var _status_hold_until := 0
## Last non-empty hover hint while the pointer is on a target. Restored when
## a result's hold ends, without another pointer event.
var _current_hint := ""
## Tests set this to drive the hold without sleeping. -1 uses the real clock.
var _clock_override_msec := -1
## N23 may not move the Timeline or the Modify column while a left press is
## down on either, or for this long after the last such press. The pending
## dock is applied once the guard ends.
const TIMELINE_RELAYOUT_GUARD_MSEC := 600
var _relayout_press_msec := -1
var _relayout_button_down := false
var _relayout_pending := false
var _pinned_timeline_y := -1.0
## [status-trace] lines, kept so a headless test can read the hold gap.
var status_trace_log: PackedStringArray = []
var popup_trace_log: PackedStringArray = []
## [hover-trace] lines. A repeat of the same target is not recorded.
var hover_trace_log: PackedStringArray = []
var _hover_traced := ""
## True while File menu / discard dialog is in the pointer gesture that closes
## them, so a mouse-up on Box does not arm place (leftover 3).
var _palette_insert_blocked := false
## Empty-sketch Exit Sketch confirm (leftover 13). Separate from discard-new.
var _empty_sketch_dialog: ConfirmationDialog
## Filename LineEdit text captured on Export 3MF OK (leftover 14).
var _export_3mf_accept_name := ""
## Path LineEdit (not get_line_edit) captured on Export 3MF OK while the
## dialog is still visible. Typing there does not update current_dir until
## Enter; after hide() the field is not is_visible_in_tree().
var _export_3mf_path_dir := ""
var _paste_special_dialog: ConfirmationDialog
var _paste_ox: SpinBox
var _paste_oy: SpinBox
var _paste_oz: SpinBox
var _paste_in_place: CheckBox
var _slicer_dialog: ConfirmationDialog
var _slicer_exec: LineEdit
var _slicer_args: LineEdit
var _slicer_preview: Label
var _drawing_options: ConfirmationDialog
var _draw_scale: OptionButton
var _draw_sheet: OptionButton
var _draw_front: CheckBox
var _draw_top: CheckBox
var _draw_right: CheckBox
var _draw_iso: CheckBox
var _draw_bom: CheckBox
var _pending_draw_action: FileAction = FileAction.NONE
var _insert_dialog: ConfirmationDialog
var _insert_list: VBoxContainer
var _insert_ox: SpinBox
var _insert_oy: SpinBox
var _insert_oz: SpinBox
var _insert_path := ""
var _insert_checks: Array = []  # CheckBox per body
var _paste_as_instance: CheckBox
var _recent: Array = []  # paths, most recent first (max 8)
const _RECENT_CLEAR_ID := 100
const _RECENT_CFG := "user://recent.cfg"
## Top + left chrome margins. LeftStack sits below measured TopChrome.
const _CHROME_PAD := 4.0
const _STACK_GAP := 4.0
const _RAIL_ICON_W := 44.0
const _CARD_W := 280.0
const _CARD_H := 140.0
## Keep the left stack (rail + card) clear of the bottom timeline.
const _LEFT_STACK_LIMIT := 470.0
## Sketch-rail rows at 1280×800 (sx-036 A1). ~30 px keeps Exit Sketch through
## Auto Dim inside the rail without scrolling; labels stay on the buttons.
const _SKETCH_RAIL_ROW_H := 30.0
## Armed rail tool: this many pixels of UIIcons.ACCENT on the left edge.
## The fill is a darker accent so the bar is not the same colour as the body.
const _RAIL_ACCENT_BAR_PX := 3
const _RAIL_ARMED_FILL_MIX := 0.32
## Status bar is offset_top = -30. Leave that strip clear of the sketch rail.
const _STATUS_BAR_H := 30.0
## Keep the labelled rail at least as wide as the 36 px glyph column so the
## finish bar still docks where Extrude's second click expects empty canvas.
const _SKETCH_RAIL_MIN_W := 125.0
## Command results stay on the status line this long; hover hints yield.
const STATUS_HOLD_MS := 2500
const IDLE_STATUS := "empty-drag / Alt-drag / two-finger orbit · middle / 3-finger pan · wheel zoom · F fit · 1/2/3/7 views · click select · drag to move · drag face to push/pull · Del delete · Ctrl+Z/Y undo · Ctrl+S save"


func _finish_op_name() -> String:
	return ["new", "cut", "fuse"][finish_op.selected]
var extrude_distance: SpinBox
var _last_saved_revision := 0
## Revision last written to user://autosave.sxp. Kept apart from
## _last_saved_revision so an autosave never hides the Discard prompt.
var _last_autosaved_revision := 0


func _ready() -> void:
	add_to_group("sx_main")
	get_tree().set_auto_accept_quit(false)
	# Ensure window/display scale is finalized (macOS Retina may report 1.0
	# on the very first frame). Defer one frame before computing UiScale.
	await get_tree().process_frame
	UiScale.refresh()
	_apply_ui_theme()
	_build_world()
	_build_ui()
	if interaction != null and not interaction.selection_strip_laid_out.is_connected(_apply_chrome_docks):
		interaction.selection_strip_laid_out.connect(_apply_chrome_docks)
	_build_autosave()
	# OS file drops (STL / SVG / STEP / .sxp) onto the viewport.
	get_window().files_dropped.connect(_on_files_dropped)
	# Scale is DPI-based — keep it put on plain resize; only reflow docks.
	get_viewport().size_changed.connect(_on_viewport_resized)
	# Keyboard cheat sheet on F1, above everything else.
	help_overlay = HelpOverlay.new()
	add_child(help_overlay)
	# Hold-V push-to-talk → STT (optional) → SxVoice interpreter → actions.
	voice_capture = VoiceCapture.new()
	voice_capture.name = "VoiceCapture"
	voice_capture.status.connect(_on_status)
	add_child(voice_capture)
	voice_executor = VoiceExecutor.new()
	voice_executor.view = view
	voice_executor.camera = camera
	voice_executor.sketch_mode = sketch_mode
	voice_executor.interaction = interaction
	voice_executor.status.connect(_on_status)
	voice_capture.set_transcript_provider(voice_executor.handle_text)
	voice_capture.utterance_ready.connect(func(path: String) -> void:
		if path != "":
			voice_executor.handle_wav(path))
	_fit_window_to_screen()
	SessionState.bind_app(self)
	_start_automation_bridge()


## Test-only. Listens on 127.0.0.1 when SX_AUTOMATION=1. Release builds
## stay closed unless that variable is set in the environment.
func _start_automation_bridge() -> void:
	if OS.get_environment("SX_AUTOMATION") != "1":
		return
	var bridge_script := load("res://scripts/automation_bridge.gd")
	if bridge_script == null:
		push_error("SX_AUTOMATION=1 but automation_bridge.gd failed to load")
		return
	var bridge: Node = bridge_script.new()
	bridge.name = "AutomationBridge"
	add_child(bridge)


## Empty when `win_size` is already within 8 px of the usable rect minus
## decorations. Otherwise the rect the window should occupy.
static func window_fit_rect(usable: Rect2i, win_size: Vector2i, decor: Vector2i) -> Rect2i:
	var want := usable.size - decor
	if win_size.x >= want.x - 8 and win_size.y >= want.y - 8:
		return Rect2i()
	return Rect2i(usable.position, want)


func _fit_window_to_screen() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("SX_TEST_WINDOW") != "":
		return
	var win := get_window()
	if win == null or win.mode == Window.MODE_FULLSCREEN or win.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
		return
	win.mode = Window.MODE_MAXIMIZED
	for _i in 3:
		await get_tree().process_frame
	var id := win.get_window_id()
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen(id))
	var decor := DisplayServer.window_get_size_with_decorations(id) - DisplayServer.window_get_size(id)
	var r := window_fit_rect(usable, win.size, decor)
	if r.size != Vector2i.ZERO:
		win.mode = Window.MODE_WINDOWED
		win.position = r.position
		win.size = r.size


func _build_world() -> void:
	camera = OrbitCamera.new()
	camera.name = "Camera"
	add_child(camera)
	# view/model_space wired after they exist (end of _build_world).

	# Soft key light for crisp shadows; canyon HDRI supplies most illumination
	# and the specular/reflection content metals need.
	var sun := DirectionalLight3D.new()
	sun.name = "KeyLight"
	sun.rotation_degrees = Vector3(-45, -30, 0)
	sun.light_energy = 0.55
	sun.shadow_enabled = true
	add_child(sun)

	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = _make_canyon_environment()
	add_child(_world_env)
	_sync_world_background()  # flat shop default (scenic is View-opt-in)

	# Kernel is Z-up; Godot is Y-up. ModelSpace maps kernel +Z to world +Y.
	model_space = Node3D.new()
	model_space.name = "ModelSpace"
	model_space.basis = Basis(Vector3.RIGHT, -PI / 2.0)
	add_child(model_space)

	view = DocumentView.new()
	view.name = "DocumentView"
	view.section_changed.connect(_on_section_changed)
	model_space.add_child(view)
	# Canvas cap, above the other overlays so the cut colour wins the wall
	# pixel. The polygons stay on the cut, so the HUD stays clear.
	var cap_layer := CanvasLayer.new()
	cap_layer.name = "SectionCapLayer"
	cap_layer.layer = 5
	add_child(cap_layer)
	var cap := SectionCap.new()
	cap.name = "SectionCap"
	cap.view = view
	cap_layer.add_child(cap)
	# Bed ghost overlay (hidden by default; Form only).
	bed_ghost = PrintBedGhost.new()
	bed_ghost.name = "PrintBedGhost"
	model_space.add_child(bed_ghost)

	sketch_mode = SketchMode.new()
	sketch_mode.name = "SketchMode"
	sketch_mode.view = view
	sketch_mode.camera = camera
	model_space.add_child(sketch_mode)

	# Grid (+ origin plate) comes from WorldGizmos (mounted by ViewportInteraction).
	# RGB origin sticks live on ViewHud as OriginTriadHud.
	camera.view = view
	camera.model_space = model_space


## Section cuts / sketch ortho reveal the infinite sky through the workplane;
## a flat clear color reads better than the canyon panorama in those modes.
func _on_section_changed(_enabled: bool) -> void:
	_sync_world_background()
	if view_hud != null and view != null:
		view_hud.sync_from_view(view)


## Shop / Scenic / Solid / Transparent. Section and live sketch still flatten
## Scenic to Shop so cuts and entities stay readable. Transparent keeps IBL
## (sky for reflections) with an alpha-0 clear colour.
func _sync_world_background() -> void:
	if _world_env == null or _world_env.environment == null:
		return
	if presentation_lock:
		show_scenic_bg = false
		view_backdrop = ViewBackdrop.SHOP
	var e := _world_env.environment
	var flatten := presentation_lock \
			or (view != null and view.section_enabled) \
			or (sketch_mode != null and sketch_mode.active)
	var mode := view_backdrop
	if flatten and mode == ViewBackdrop.SCENIC:
		mode = ViewBackdrop.SHOP
	show_scenic_bg = (mode == ViewBackdrop.SCENIC) and not flatten
	e.ssr_enabled = show_scenic_bg
	match mode:
		ViewBackdrop.SCENIC:
			if e.sky != null:
				e.background_mode = Environment.BG_SKY
			else:
				e.background_mode = Environment.BG_COLOR
				e.background_color = ViewportExport.SHOP_BG
		ViewBackdrop.SOLID:
			e.background_mode = Environment.BG_COLOR
			e.background_color = Color(solid_backdrop_color.r, solid_backdrop_color.g,
					solid_backdrop_color.b, 1.0)
		ViewBackdrop.TRANSPARENT:
			e.background_mode = Environment.BG_COLOR
			e.background_color = Color(0, 0, 0, 0)
		_:
			e.background_mode = Environment.BG_COLOR
			e.background_color = ViewportExport.SHOP_BG


## Lock the flat backdrop, hide origin-plane quads. Camera pose is set by
## FilmPresentation (oblique iso fitted to the workplane).
func apply_film_presentation() -> void:
	presentation_lock = true
	show_scenic_bg = false
	view_backdrop = ViewBackdrop.SHOP
	_sync_world_background()
	if view != null and view.has_method("set_origin_planes_visible"):
		view.set_origin_planes_visible(false)
	if view != null and view.has_method("set_scenic_reflections"):
		view.set_scenic_reflections(false)
	_sync_view_menu_checks()


## Brighter key + readable part albedo for films. Does not change app defaults
## unless called (FilmPresentation.apply).
func apply_film_look(
		key_energy: float = 1.65,
		part_color: Color = Color(0.78, 0.84, 0.92),
		emission: float = 0.16) -> void:
	var sun := get_node_or_null("KeyLight") as DirectionalLight3D
	if sun == null:
		for c in get_children():
			if c is DirectionalLight3D:
				sun = c
				break
	if sun != null:
		sun.light_energy = key_energy
		sun.light_color = Color(0.96, 0.97, 1.0)
	if _world_env != null and _world_env.environment != null:
		var e := _world_env.environment
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.70, 0.74, 0.82)
		e.ambient_light_energy = 1.15
		e.tonemap_exposure = 1.12
	if view != null and view.has_method("apply_film_body_look"):
		view.apply_film_body_look(part_color, emission)


## End-shot hygiene: close popups, leave sketch, drop picks, hide gizmos/dims/planes.
func film_prepare_outro() -> void:
	_close_film_popups()
	if sketch_mode != null and sketch_mode.active:
		sketch_mode.exit_sketch()
	selected_sketch_pads.clear()
	selected_path_fid = ""
	if view != null:
		view.clear_selection()
		if view.has_method("set_origin_planes_visible"):
			view.set_origin_planes_visible(false)
	if interaction != null:
		if interaction.triball != null and interaction.triball.has_method("cancel"):
			interaction.triball.cancel()
		if interaction.world_gizmos != null:
			interaction.world_gizmos.set_gizmos_visible(false)
		if interaction.transform_hud != null:
			interaction.transform_hud.hide_dims()
			interaction.transform_hud.hide_move_delta()
		if interaction.measure_overlay != null:
			interaction.measure_overlay.clear_all()
	_update_panel_visibility()


## Hide exclusive/transient Windows and PopupMenus so the outro is not a dialog.
func _close_film_popups() -> void:
	var main_win := get_window()
	var from: Node = get_tree().root if get_tree() != null else self
	for node in from.find_children("*", "Window", true, false):
		var win := node as Window
		if win == null or not win.visible:
			continue
		if win == main_win:
			continue
		win.hide()
	for popup in from.find_children("*", "Popup", true, false):
		if popup.visible:
			popup.hide()


## Canyon HDRI as infinite background + IBL. The sky shader pins the workplane
## to the bottom of the panorama so scenic detail sits above the active plane.
func _make_canyon_environment() -> Environment:
	var panorama: Texture2D = load("res://canyon_hdri/textures/canyon_lighting_4k.hdr") as Texture2D
	var sky_shader: Shader = load("res://canyon_hdri/resources/canyon_floor_sky.gdshader") as Shader
	if panorama == null or sky_shader == null:
		push_warning("Canyon HDRI assets missing — falling back to flat ambient")
		var fallback := Environment.new()
		fallback.background_mode = Environment.BG_COLOR
		fallback.background_color = Color(0.16, 0.17, 0.20)
		fallback.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		fallback.ambient_light_color = Color(0.55, 0.57, 0.62)
		fallback.ambient_light_energy = 0.7
		_apply_shop_ao(fallback)
		return fallback

	var mat := ShaderMaterial.new()
	mat.shader = sky_shader
	mat.set_shader_parameter("source_panorama", panorama)
	mat.set_shader_parameter("energy_multiplier", 1.0)
	# Keep the polar-stretched nadir under the workplane (not on the horizon).
	mat.set_shader_parameter("underside_v_frac", 0.32)

	var sky := Sky.new()
	sky.sky_material = mat
	# Match the pack defaults (radiance_size = 5 → 1024, quality process).
	sky.radiance_size = Sky.RADIANCE_SIZE_1024
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	var e := Environment.new()
	# Shop default is flat; sky assets stay loaded for View → Scenic.
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.16, 0.17, 0.20)
	e.sky = sky
	e.background_energy_multiplier = 1.0
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.57, 0.62)
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.0
	_apply_shop_ao(e)
	e.ssr_enabled = false
	return e


func _apply_shop_ao(e: Environment) -> void:
	e.ssao_enabled = true
	e.ssao_radius = 0.04
	e.ssao_intensity = 0.6


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)

	# Top-left dock row: File/Insert/View, then PlaceSnapBar (from Interaction).
	top_chrome = HBoxContainer.new()
	top_chrome.name = "TopChrome"
	top_chrome.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_chrome.position = Vector2(_CHROME_PAD, _CHROME_PAD)
	top_chrome.add_theme_constant_override("separation", 4)

	var menu_bar := PanelContainer.new()
	menu_bar.name = "FileMenu"
	top_chrome.add_child(menu_bar)
	var file_btn := MenuButton.new()
	file_btn.text = "File"
	file_btn.flat = false
	var menu_row := HBoxContainer.new()
	menu_bar.add_child(menu_row)
	menu_row.add_child(file_btn)
	_file_popup = file_btn.get_popup()
	_style_menu_button(file_btn)
	_populate_file_menu()
	_recent_menu = PopupMenu.new()
	_recent_menu.name = "RecentMenu"
	_style_popup_menu(_recent_menu)
	_file_popup.add_child(_recent_menu)
	_file_popup.add_submenu_node_item("Recent", _recent_menu)
	_recent_menu.id_pressed.connect(_on_recent_menu)
	_file_popup.id_pressed.connect(_on_file_menu)
	_file_popup.about_to_popup.connect(_arm_menu_gesture)
	_file_popup.popup_hide.connect(_release_menu_gesture)
	_load_recent()
	_rebuild_recent_menu()

	# Edit menu: undo/redo + clipboard for bodies (and sketch entities).
	var edit_btn := MenuButton.new()
	edit_btn.text = "Edit"
	edit_btn.flat = false
	menu_row.add_child(edit_btn)
	_edit_popup = edit_btn.get_popup()
	_style_menu_button(edit_btn)
	_edit_popup.add_item("Undo", 0)
	_edit_popup.add_item("Redo", 1)
	_edit_popup.add_separator()
	_edit_popup.add_item("Cut", 2)
	_edit_popup.add_item("Copy", 3)
	_edit_popup.add_item("Paste", 4)
	_edit_popup.add_item("Paste Special…", 5)
	_edit_popup.add_separator()
	_edit_popup.add_item("Select All", 6)
	_edit_popup.add_item("Delete", 7)
	_edit_popup.id_pressed.connect(_on_edit_menu)
	_edit_popup.about_to_popup.connect(_refresh_edit_menu)
	_build_paste_special_dialog(ui)

	# Insert menu: components (multi-doc .sxp) + reference geometry.
	var insert_btn := MenuButton.new()
	insert_btn.name = "InsertMenu"
	insert_btn.text = "Insert"
	insert_btn.flat = false
	menu_row.add_child(insert_btn)
	var insert_popup := insert_btn.get_popup()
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
	insert_popup.id_pressed.connect(_on_insert_menu)

	var mode_btn := MenuButton.new()
	mode_btn.name = "ModeRail"
	mode_btn.text = "Mode"
	mode_btn.flat = false
	mode_btn.tooltip_text = "Draw / Sheet / Cam / Sim / Form — one rail, replaces Modify"
	menu_row.add_child(mode_btn)
	_mode_popup = mode_btn.get_popup()
	_style_menu_button(mode_btn)
	for i in WORK_MODE_BY_MENU.size():
		_mode_popup.add_item(str(WORK_MODE_NAMES[WORK_MODE_BY_MENU[i]]), i)
	_mode_popup.id_pressed.connect(_on_mode_menu)

	# View menu: entry points for panels that auto-hide when they have no data,
	# plus active-plane pick / reset.
	var view_btn := MenuButton.new()
	view_btn.text = "View"
	view_btn.flat = false
	menu_row.add_child(view_btn)
	_view_popup = view_btn.get_popup()
	_style_menu_button(view_btn)
	_view_popup.add_check_item("Timeline", 4)
	_view_popup.add_check_item("Variables Panel", 0)
	_view_popup.add_separator("Background")
	_view_popup.add_radio_check_item("Shop", 9)
	_view_popup.add_radio_check_item("Scenic", 5)
	_view_popup.add_item("Solid…", 10)
	_view_popup.add_radio_check_item("Transparent", 11)
	_view_popup.add_separator()
	_view_popup.add_item("Analyze print…", 6)
	_view_popup.add_item("Reset panel layout", 7)
	_view_popup.add_separator()
	_view_popup.add_item("Set Active Plane…", 1)
	_view_popup.add_item("Reset Active Plane (ground)", 2)
	_view_popup.add_item("Unhide all", 3)
	_view_popup.add_separator()
	_view_popup.add_check_item("Temporary Axes", 8)
	_install_orientation_menu()
	_sync_view_menu_checks()
	_view_popup.id_pressed.connect(func(id: int) -> void:
		if id == 4:
			show_timeline = not show_timeline
			_sync_view_menu_checks()
			_update_panel_visibility()
			_on_status("Timeline shown" if show_timeline else "Timeline hidden")
		elif id == 0:
			show_variables = not show_variables
			_sync_view_menu_checks()
			_update_panel_visibility()
		elif id == 5:
			_on_view_backdrop_menu("scenic")
		elif id == 9:
			_on_view_backdrop_menu("shop")
		elif id == 10:
			_on_view_backdrop_menu("solid")
		elif id == 11:
			_on_view_backdrop_menu("transparent")
		elif id == 6:
			_on_mode_menu(5)  # Form
			_on_print_analyze()
		elif id == 7:
			_reset_panel_layout()
		elif id == 1:
			interaction.arm_pick_active_plane()
		elif id == 2:
			interaction.reset_active_plane()
		elif id == 3:
			if view != null:
				view.unhide_all()
				_on_status("All shown")
		elif id == 8:
			_toggle_temp_axes()
		elif id == 90:
			normal_to_view()
		elif id >= 100:
			var idx := _view_popup.get_item_index(id)
			if idx >= 0:
				_apply_named_standard_view(str(_view_popup.get_item_metadata(idx))))

	print_strip = _PrintStrip.new()
	print_strip.name = "PrintStrip"
	print_strip.visible = false
	top_chrome.add_child(print_strip)
	print_strip.view = view
	print_strip.bed_ghost = bed_ghost
	print_strip.analyze_requested.connect(_on_print_analyze)
	print_strip.orient_requested.connect(_on_print_orient)
	if print_strip.has_signal("create_requested"):
		print_strip.create_requested.connect(func() -> void: _on_mode_menu(0))

	# Interaction overlay under chrome (full-rect input); snap bar joins TopChrome.
	interaction = ViewportInteraction.new()
	interaction.name = "Interaction"
	interaction.view = view
	interaction.camera = camera
	interaction.model_space = model_space
	interaction.sketch_mode = sketch_mode
	interaction.top_chrome = top_chrome
	ui.add_child(interaction)
	ui.add_child(top_chrome)

	# Tall-block temp / context menus stack here so they never share File's Y band.
	left_stack = VBoxContainer.new()
	left_stack.name = "LeftStack"
	left_stack.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left_stack.position = Vector2(_CHROME_PAD, 48.0)
	left_stack.add_theme_constant_override("separation", int(_STACK_GAP))
	left_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_stack.minimum_size_changed.connect(left_stack.reset_size, CONNECT_DEFERRED)
	ui.add_child(left_stack)

	# Mode overlays sit under chrome and stay hidden in Model (layout suite).
	drawing_sheet = DrawingSheet.new()
	ui.add_child(drawing_sheet)
	drawing_sheet.tool_status.connect(_on_status)
	sheet_metal_view = SheetMetalView.new()
	ui.add_child(sheet_metal_view)
	sheet_metal_view.tool_status.connect(_on_status)

	cam_rail = _CamRail.new()
	cam_rail.name = "CamRail"
	cam_rail.view = view
	cam_rail.visible = false
	cam_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cam_rail.status.connect(_on_status)
	left_stack.add_child(cam_rail)
	cam_rail.attach_overlay(model_space)

	sim_rail = _SimRail.new()
	sim_rail.name = "SimRail"
	sim_rail.view = view
	sim_rail.visible = false
	sim_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sim_rail.status.connect(_on_status)
	left_stack.add_child(sim_rail)

	_build_slicer_dialog(ui)
	_build_drawing_options_dialog(ui)
	_build_insert_components_dialog(ui)
	_build_datum_offset_dialog(ui)

	file_dialog = FileDialog.new()
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.min_size = Vector2i(700, 460)
	file_dialog.file_selected.connect(_on_file_selected)
	file_dialog.files_selected.connect(_on_files_selected)
	file_dialog.close_requested.connect(_on_file_dialog_dismissed)
	file_dialog.canceled.connect(_on_file_dialog_dismissed)
	file_dialog.window_input.connect(_on_file_dialog_window_input)
	ui.add_child(file_dialog)
	_wire_file_name_edit()
	if not file_dialog.visibility_changed.is_connected(_on_file_dialog_visibility_changed):
		file_dialog.visibility_changed.connect(_on_file_dialog_visibility_changed)

	confirm_dialog = ConfirmationDialog.new()
	confirm_dialog.dialog_text = "Discard unsaved changes?"
	confirm_dialog.confirmed.connect(_on_discard_confirmed)
	confirm_dialog.visibility_changed.connect(_on_discard_dialog_visibility)
	_connect_popup_esc(confirm_dialog)
	ui.add_child(confirm_dialog)
	_empty_sketch_dialog = ConfirmationDialog.new()
	_empty_sketch_dialog.dialog_text = "This sketch is empty. Exiting discards it without adding a feature."
	_empty_sketch_dialog.confirmed.connect(_on_empty_sketch_discard_confirmed)
	_connect_popup_esc(_empty_sketch_dialog)
	ui.add_child(_empty_sketch_dialog)

	# Left icon rail: Sketch, finish verbs, then primitives (leftover 3).
	# Box under Sketch was the accidental click target when File/New closed.
	palette = PanelContainer.new()
	palette.name = "Palette"
	palette.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_stack.add_child(palette)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	palette.add_child(vbox)
	var sketch_btn := UIIcons.button("sketch", "Sketch",
		"Sketch: click a face or the ground — line, circle, polygon, constraints")
	sketch_btn.name = "PaletteSketch"
	sketch_btn.pressed.connect(_request_sketch)
	vbox.add_child(sketch_btn)
	vbox.add_child(HSeparator.new())
	# Finish verbs for selected sketch pads (SW/Fusion left-rail reachability).
	_rail_extrude = UIIcons.button("extrude", "",
		"Extrude: select a closed sketch pad, then Extrude")
	_rail_extrude.pressed.connect(_rail_finish_extrude)
	vbox.add_child(_rail_extrude)
	_rail_revolve = UIIcons.button("revolve", "",
		"Revolve: select a closed sketch pad with an axis, then Revolve")
	_rail_revolve.pressed.connect(_rail_finish_revolve)
	vbox.add_child(_rail_revolve)
	_rail_sweep = UIIcons.button("arc", "",
		"Swept Boss: pick a profile sketch and a path sketch, then OK")
	_rail_sweep.name = "SweepBoss"
	_rail_sweep.set_meta("sx_auto", "sweep:Boss")
	_rail_sweep.pressed.connect(_rail_finish_sweep)
	vbox.add_child(_rail_sweep)
	_rail_loft = UIIcons.button("area", "",
		"Loft: Ctrl+click 2+ profile pads, then Loft")
	_rail_loft.pressed.connect(_rail_finish_loft)
	vbox.add_child(_rail_loft)
	var prim_label := Label.new()
	prim_label.name = "PrimitivesLabel"
	prim_label.text = "Primitives"
	prim_label.add_theme_font_size_override("font_size", UiScale.body())
	vbox.add_child(prim_label)
	for entry in [["box", "Box"], ["cylinder", "Cylinder"], ["sphere", "Sphere"],
			["cone", "Cone"], ["torus", "Torus"]]:
		var btn := PaletteButton.new(entry[0], entry[1])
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
		var b := UIIcons.button(entry[0], "", entry[1])
		match entry[0]:
			"driver_bit":
				b.pressed.connect(func() -> void:
					var _id := view.insert_hex_driver_blank())
			"hex_socket":
				b.pressed.connect(func() -> void:
					var _id := view.insert_hex_socket_blank())
			"wrench_open":
				b.pressed.connect(func() -> void:
					var _id := view.insert_open_end_blank())
			"nozzle":
				b.pressed.connect(func() -> void:
					# Represent nozzle hex as a short driver blank for now.
					var _id := view.insert_hex_driver_blank(7.0, 6.0))
		vbox.add_child(b)

	# Selection properties card — docks under the left rail when shown.
	card_box = PanelContainer.new()
	card_box.name = "CardPanel"
	card_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_box.custom_minimum_size = Vector2(_CARD_W, _CARD_H)
	left_stack.add_child(card_box)
	var card_vbox := VBoxContainer.new()
	card_box.add_child(card_vbox)
	var card_title := Label.new()
	card_title.text = "Selection"
	card_vbox.add_child(card_title)
	card_panel = RichTextLabel.new()
	card_panel.fit_content = false
	card_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_panel.custom_minimum_size = Vector2(260, 80)
	card_panel.add_theme_font_size_override("normal_font_size", UiScale.body())
	card_vbox.add_child(card_panel)

	# Editable semantic-card free text: aliases (one line) and notes.
	var alias_label := Label.new()
	alias_label.text = "Aliases (what you'd call this)"
	alias_label.add_theme_font_size_override("font_size", UiScale.body())
	card_vbox.add_child(alias_label)
	alias_edit = LineEdit.new()
	alias_edit.placeholder_text = "e.g. the mounting face"
	alias_edit.text_submitted.connect(func(t: String) -> void: _save_card_text(t, notes_edit.text))
	card_vbox.add_child(alias_edit)
	var notes_label := Label.new()
	notes_label.text = "Notes (intent, constraints, context)"
	notes_label.add_theme_font_size_override("font_size", UiScale.body())
	card_vbox.add_child(notes_label)
	notes_edit = TextEdit.new()
	notes_edit.custom_minimum_size = Vector2(260, 40)
	notes_edit.add_theme_font_size_override("font_size", UiScale.body())
	notes_edit.focus_exited.connect(func() -> void:
		_save_card_text(alias_edit.text, notes_edit.text))
	card_vbox.add_child(notes_edit)
	alias_edit.focus_exited.connect(func() -> void:
		_save_card_text(alias_edit.text, notes_edit.text))

	# Right, below card panel: context operations for the selection.
	ops_panel = OpsPanel.new()
	ops_panel.name = "OpsPanel"
	ops_panel.view = view
	ops_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_stack.add_child(ops_panel)
	ops_panel.status.connect(_on_status)
	interaction.ops_panel = ops_panel
	ops_panel.interaction = interaction
	ops_panel.dressup_armed_changed.connect(interaction._on_dressup_armed_changed)
	if ops_panel.has_signal("sketch_requested"):
		ops_panel.sketch_requested.connect(_request_sketch)

	# Right, second column: assembly browser (auto-hides when no instances).
	assembly_panel = AssemblyPanel.new()
	assembly_panel.name = "AssemblyPanel"
	assembly_panel.view = view
	# Dock to the RIGHT edge — never span the plate center.
	# (Old offset_left=-652 put the left edge near mid-screen on 1280px.)
	assembly_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	assembly_panel.anchor_left = 1.0
	assembly_panel.anchor_right = 1.0
	assembly_panel.anchor_top = 1.0
	assembly_panel.anchor_bottom = 1.0
	assembly_panel.offset_left = -264.0
	assembly_panel.offset_right = -_CHROME_PAD
	assembly_panel.offset_top = -280.0
	assembly_panel.offset_bottom = -100.0
	assembly_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	assembly_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	assembly_panel.visible = false
	ui.add_child(assembly_panel)
	interaction.assembly_panel = assembly_panel
	assembly_panel.status.connect(_on_status)
	assembly_panel.instance_selected.connect(func(id: String) -> void:
		var node := view.instance_node(id)
		if node != null:
			camera.pivot = model_space.to_global(node.position)
			camera._update_transform()
			_on_status("Instance focused"))

	# Far bottom-right (above the status bar; same chrome pad as File/Insert/View).
	view_hud = ViewHud.new()
	view_hud.name = "ViewHud"
	view_hud.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	view_hud.anchor_left = 1.0
	view_hud.anchor_right = 1.0
	view_hud.anchor_top = 1.0
	view_hud.anchor_bottom = 1.0
	# Zero-width at the right pad; grow left/up so content sets size.
	view_hud.offset_left = -_CHROME_PAD
	view_hud.offset_right = -_CHROME_PAD
	# Status bar is 30 px tall — sit just above it with chrome pad.
	view_hud.offset_top = -(30.0 + _CHROME_PAD)
	view_hud.offset_bottom = -(30.0 + _CHROME_PAD)
	view_hud.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	view_hud.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ui.add_child(view_hud)
	view_hud.set_camera(camera)
	view_hud.display_cycle_requested.connect(func() -> void:
		var mode: int = view.cycle_display_mode()
		_on_status("Display: " + ["Shaded", "Shaded + Edges", "Wireframe"][mode])
		view_hud.sync_from_view(view))
	view_hud.section_toggle_requested.connect(func() -> void:
		interaction.toggle_section()
		view_hud.sync_from_view(view))
	view_hud.section_menu_requested.connect(func() -> void:
		if view.doc != null and view.doc.body_ids().is_empty():
			_on_status("Section: no bodies")
			view_hud.unpress_section()
		else:
			view_hud.open_section_popup())
	view_hud.section_plane_requested.connect(func(plane_name: String) -> void:
		interaction.apply_section_plane(plane_name)
		view_hud.sync_from_view(view))
	view_hud.zebra_toggle_requested.connect(func(on: bool) -> void:
		view.set_zebra(on)
		view_hud.sync_from_view(view)
		_on_status("Zebra on" if on else "Zebra off"))
	view_hud.explode_toggle_requested.connect(func(on: bool) -> void:
		var moved: int = view.doc.explode_assembly(0.8 if on else 0.0)
		view.refresh()
		view_hud.sync_from_view(view)
		if moved == 0:
			_on_status("Nothing to explode")
		else:
			_on_status("Exploded %d part(s)" % moved if on else "Collapsed to assembled"))
	camera.framed.connect(_on_status)
	# HUD Frame is F (selection or all). Same OrbitCamera path as the F key.
	view_hud.fit_requested.connect(func() -> void:
		camera.frame_selection_or_all(false))
	view_hud.save_view_requested.connect(_on_save_named_view)
	view_hud.view_restore_requested.connect(func(view_name: String) -> void:
		if camera.restore_named_view(view_name):
			_on_status("Restored view “%s”" % view_name)
		else:
			_on_status("No saved view “%s”" % view_name))
	view_hud.view_delete_requested.connect(func(view_name: String) -> void:
		if camera.remove_named_view(view_name):
			view_hud.sync_named_views(camera.named_view_list())
			_on_status("Deleted view “%s”" % view_name)
		else:
			_on_status("No saved view “%s”" % view_name))
	view_hud.default_view_requested.connect(_on_default_view)
	# Fusion mouse bindings are the only supported preset (no menu).
	camera.nav_preset = OrbitCamera.NavPreset.FUSION
	view_hud.sync_from_view(view)
	view_hud.sync_named_views(camera.named_view_list())

	# Floating Timeline / Variables — movable, corner+% remembered.
	timeline = TimelinePanel.new()
	timeline.name = "Timeline"
	timeline.view = view
	ui.add_child(timeline)
	timeline.status.connect(_on_status)
	timeline.feature_selected.connect(_on_timeline_feature_selected)
	ops_panel.timeline_panel = timeline
	if timeline.property_panel != null:
		timeline.property_panel.closed.connect(func() -> void:
			_sync_view_menu_checks()
			_update_panel_visibility())

	variables_panel = VariablesPanel.new()
	variables_panel.name = "Variables"
	variables_panel.view = view
	ui.add_child(variables_panel)
	variables_panel.status.connect(_on_status)
	panel_layout = PanelLayout.new()
	panel_layout.bind(self)
	_apply_chrome_docks()

	# Bottom: status bar. IGNORE so a Circle/Line place near the bottom of
	# the 1280 canvas is not eaten (replan17 K2 drop:not-owner:StatusBar).
	var status_bar := PanelContainer.new()
	status_bar.name = "StatusBar"
	status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_bar.anchor_top = 1.0
	status_bar.offset_top = -30
	ui.add_child(status_bar)
	status_label = Label.new()
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_label.text = IDLE_STATUS
	status_label.add_theme_font_size_override("font_size", UiScale.body())
	status_bar.add_child(status_label)
	_apply_chrome_docks()

	# Compact left-rail sketch primaries (icons only); variants live on-canvas.
	sketch_toolbar = PanelContainer.new()
	sketch_toolbar.name = "SketchTools"
	sketch_toolbar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sketch_toolbar.custom_minimum_size = Vector2(0, 0)
	sketch_toolbar.visible = false
	left_stack.add_child(sketch_toolbar)
	var sk_scroll := ScrollContainer.new()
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
	sketch_toolbar.add_child(sk_scroll)
	_sketch_rail_scroll = sk_scroll
	var rows := VBoxContainer.new()
	rows.name = "SketchRailRows"
	rows.add_theme_constant_override("separation", 1)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sk_scroll.add_child(rows)
	var exit_btn := UIIcons.button("ok", "Exit Sketch",
		"Exit Sketch: save and return to the previous view")
	exit_btn.name = "ExitSketch"
	exit_btn.pressed.connect(_on_exit_sketch_pressed)
	rows.add_child(exit_btn)
	_compact_sketch_rail_button(exit_btn)
	var exit_sep := HSeparator.new()
	exit_sep.custom_minimum_size.y = 4.0
	rows.add_child(exit_sep)
	_sketch_rail_buttons.clear()
	var rail_group := ButtonGroup.new()
	rail_group.allow_unpress = false
	for spec in SketchToolSpec.rail_specs():
		var b := UIIcons.button(spec.icon, spec.label, spec.rail_hint)
		b.name = "Tool%s" % spec.label.replace(" ", "")
		b.toggle_mode = true
		b.button_group = rail_group
		b.set_meta("sx_tool", spec.id)
		# Bind the enum now (not the loop index) so Slot after Ellipse cannot
		# pick up a neighbour's tool id. `pressed` keeps FilmUI.emit working;
		# `toggled` only arms on press-on so unpressing Rect cannot re-arm Rect.
		var tool_id := int(spec.id)
		b.pressed.connect(_on_sketch_rail_tool.bind(tool_id))
		b.toggled.connect(_on_sketch_rail_toggled.bind(tool_id))
		_sketch_rail_buttons.append(b)
		rows.add_child(b)
		_compact_sketch_rail_button(b)
		if spec.id == SketchMode.Tool.RECT:
			var jaw := UIIcons.button("wrench_open", "Jaw",
				"Jaw: open-end wrench jaw. Click 1 = centre, click 2 = end of the long side, click 3 = half the width")
			jaw.name = "JawTool"
			jaw.toggle_mode = true
			jaw.button_group = rail_group
			jaw.pressed.connect(sketch_mode.start_jaw_tool)
			rows.add_child(jaw)
			_compact_sketch_rail_button(jaw)
	var auto_def := UIIcons.button("solve", "Auto Dim",
		"Auto-define — promote weak dims until DOF 0")
	auto_def.name = "AutoDefine"
	auto_def.pressed.connect(func() -> void: sketch_mode.auto_define())
	rows.add_child(auto_def)
	_compact_sketch_rail_button(auto_def)
	var tail_sep := HSeparator.new()
	tail_sep.custom_minimum_size.y = 4.0
	rows.add_child(tail_sep)
	dof_label = Label.new()
	dof_label.text = "—"
	dof_label.tooltip_text = "Sketch degrees of freedom (0 = fully constrained)"
	dof_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dof_label.custom_minimum_size.y = 16.0
	dof_label.add_theme_font_size_override("font_size", UiScale.caption())
	rows.add_child(dof_label)
	var snap_toggle := CheckBox.new()
	snap_toggle.name = "SnapToggle"
	snap_toggle.text = "Snap"
	snap_toggle.clip_text = true
	snap_toggle.tooltip_text = "Snap to grid / endpoints"
	snap_toggle.button_pressed = sketch_mode.snap_enabled
	snap_toggle.custom_minimum_size.y = 22.0
	snap_toggle.toggled.connect(sketch_mode.set_snap)
	rows.add_child(snap_toggle)
	var infer_toggle := CheckBox.new()
	infer_toggle.name = "InferToggle"
	infer_toggle.text = "Infer"
	infer_toggle.clip_text = true
	infer_toggle.tooltip_text = "Infer constraints while drawing"
	infer_toggle.button_pressed = sketch_mode.infer_enabled
	infer_toggle.custom_minimum_size.y = 22.0
	infer_toggle.toggled.connect(sketch_mode.set_infer)
	rows.add_child(infer_toggle)
	# Kept for tests / voice that still read these nodes.
	dim_value = SpinBox.new()
	dim_value.visible = false
	dim_value.min_value = 0.01
	dim_value.max_value = 10000
	dim_value.step = 0.0
	dim_value.custom_arrow_step = 0.5
	dim_value.value = 10
	rows.add_child(dim_value)
	extrude_distance = SpinBox.new()
	extrude_distance.visible = false
	extrude_distance.min_value = -1000
	extrude_distance.max_value = 1000
	extrude_distance.step = 0.0
	extrude_distance.custom_arrow_step = 1.0
	extrude_distance.value = 20
	rows.add_child(extrude_distance)
	finish_op = OptionButton.new()
	finish_op.visible = false
	for op_name in ["New", "Cut", "Fuse"]:
		finish_op.add_item(op_name)
	rows.add_child(finish_op)

	# On-canvas sketch chips (variants, selection actions, finish).
	sketch_chrome = SketchContextChrome.new()
	sketch_chrome.name = "SketchContextChrome"
	sketch_chrome.sketch_mode = sketch_mode
	sketch_chrome.visible = false
	ui.add_child(sketch_chrome)
	sweep_boss = SweepBoss.new()
	sweep_boss.build(ui)
	sweep_boss.status = _on_status
	sweep_boss.apply = _apply_swept_boss
	edit_component = _EditComponent.new()
	edit_component.view = view
	edit_component.status = _on_status
	edit_component.build(ui)
	edit_component.changed.connect(_update_panel_visibility)
	sketch_mode.offset_ui = sketch_chrome.offset_tool
	sketch_mode.pattern_ui = sketch_chrome.pattern_tool
	if sketch_mode.pattern_ui != null:
		sketch_mode.pattern_ui.on_ok = sketch_mode.apply_circular_pattern
		sketch_mode.pattern_ui.reset_centre()
	sketch_chrome.variant_chosen.connect(_on_sketch_variant)
	sketch_mode.tool_variant_changed.connect(sketch_chrome.sync_variant_highlight)
	sketch_chrome.action_chosen.connect(_on_sketch_action)
	sketch_chrome.finish_requested.connect(_on_sketch_finish)
	var temp_axes_btn := UIIcons.button("revolve", "Temporary Axes",
			"Show or hide temporary revolve axes")
	temp_axes_btn.name = "TemporaryAxes"
	temp_axes_btn.visible = false
	temp_axes_btn.set_meta("sx_auto", "menu:TemporaryAxes")
	temp_axes_btn.pressed.connect(_toggle_temp_axes)
	ui.add_child(temp_axes_btn)
	sketch_chrome.dim_submitted.connect(_on_sketch_dim_submitted)
	# WP1 owns the signal. Until it exists, skip the connect so the shell still
	# boots; run_rung01_replan_shell.gd fails that gap instead of skipping it.
	if sketch_chrome.has_signal("dim_rejected"):
		sketch_chrome.dim_rejected.connect(_on_sketch_dim_rejected)
	if sketch_chrome.has_signal("distance_rejected"):
		sketch_chrome.distance_rejected.connect(_on_sketch_distance_rejected)
	sketch_mode.preview_distance_changed.connect(_on_sketch_preview_distance)
	interaction.sketch_chrome = sketch_chrome

	view.selection_changed.connect(_on_selection_changed)
	view.document_changed.connect(_on_document_changed)
	interaction.place_changed.connect(func(_active: bool) -> void: _update_left_rail())
	interaction.sketch_requested.connect(_request_sketch)
	interaction.sketch_host_picked.connect(_on_sketch_host_picked)
	interaction.sketch_pad_clicked.connect(_on_sketch_pad_clicked)
	interaction.paste_special_requested.connect(edit_paste_special)
	_update_panel_visibility()
	interaction.status.connect(_on_status)
	interaction.hover_hint.connect(_on_hover_hint)
	_install_esc_menu_watch()
	sketch_mode.status.connect(_on_status)
	sketch_mode.finished.connect(func(_id: String) -> void: _on_sketch_session_ended())
	sketch_mode.finished.connect(_on_component_solid)
	sketch_mode.cancelled.connect(func() -> void:
		_on_sketch_session_ended()
		_on_status("Sketch cancelled")
	)
	sketch_mode.selection_changed.connect(_on_sketch_selection)
	sketch_mode.solve_updated.connect(_on_sketch_solve)

	# Tone down wheel/trackpad jumps on docks and PopupMenus (~45% slower).
	UiScroll.soften_tree(ui)
	_attach_move_delta_to_stack()
	_order_left_stack()
	_reflow_left_stack()
	_apply_chrome_docks()

## Window theme: readable default font that does not track window size.
## PopupPanel / PopupMenu panels are opaque (sx-033 leftover 11).
func _apply_ui_theme() -> void:
	var theme := Theme.new()
	var body := UiScale.body()
	theme.default_font_size = body
	for t in ["Label", "Button", "CheckBox", "CheckButton", "MenuButton",
			"LineEdit", "TextEdit", "OptionButton", "PopupMenu"]:
		theme.set_font_size("font_size", t, body)
	theme.set_font_size("normal_font_size", "RichTextLabel", body)
	var panel := _opaque_popup_panel_style()
	theme.set_stylebox("panel", "PopupPanel", panel)
	theme.set_stylebox("panel", "PopupMenu", panel)
	get_window().theme = theme
	var tree := get_tree()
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
	if popup == null:
		return
	popup.add_theme_font_size_override("font_size", UiScale.body())
	_opaque_popup_window(popup)
	_connect_popup_esc(popup)
	_trace_popup(popup)


func _trace_popup(popup: PopupMenu) -> void:
	if popup == null or popup.has_meta("_sx_popup_traced"):
		return
	var shown := str(popup.name)
	var parent := popup.get_parent()
	if parent is MenuButton and str((parent as MenuButton).text) != "":
		if shown == "" or shown.begins_with("@") or shown == "PopupMenu":
			shown = str((parent as MenuButton).text)
			popup.name = shown
	elif shown == "":
		shown = "PopupMenu"
	trace_named_popup(popup, shown)


## Show/hide trace for a popup the menu bar does not own (finish-bar
## OptionButtons, HUD View ▼). `shown` is the trace name, not the node name.
func trace_named_popup(popup: Window, shown: String) -> void:
	if popup == null or popup.has_meta("_sx_popup_traced"):
		return
	popup.set_meta("_sx_popup_traced", true)
	popup.set_meta("_sx_popup_trace_name", shown)
	popup.about_to_popup.connect(_on_popup_trace.bind("show", popup))
	popup.popup_hide.connect(_on_popup_trace.bind("hide", popup))


func _on_popup_trace(kind: String, popup: Window) -> void:
	if popup == null or not _input_trace_on():
		return
	var shown := str(popup.get_meta("_sx_popup_trace_name", popup.name))
	var line := "[popup-trace] t=%.3f %s %s" % [_trace_seconds(), kind, shown]
	popup_trace_log.append(line)
	printerr(line)


func _input_trace_on() -> bool:
	if OS.get_environment("SX_INPUT_TRACE") == "1":
		return true
	return SxUi.trace_enabled()


func _trace_seconds() -> float:
	if _clock_override_msec >= 0:
		return float(_clock_override_msec) / 1000.0
	return Time.get_unix_time_from_system()


## Esc on a menu or dialog this file owns hides that window and runs cancel_stack
## in the same keypress (leftover 4). PopupMenu otherwise swallows Esc.
func _connect_popup_esc(win: Window) -> void:
	if win == null or win.has_meta("_sx_esc_connected"):
		return
	win.set_meta("_sx_esc_connected", true)
	win.window_input.connect(func(event: InputEvent) -> void:
		_on_owned_window_esc(event, win))


## Record menu-bar and HUD popups so a closing Esc does not fall through
## into cancel_stack / selection clear.
func _install_esc_menu_watch() -> void:
	for btn in find_children("*", "MenuButton", true, false):
		var pop: PopupMenu = btn.get_popup()
		_trace_popup(pop)
		_watch_esc_popup(pop)
		if pop == null:
			continue
		for child in pop.get_children():
			if child is PopupMenu:
				_trace_popup(child)
				_watch_esc_popup(child)
	if view_hud == null:
		return
	for node in view_hud.find_children("*", "Popup", true, false):
		if node is Window:
			_watch_esc_popup(node)
	var views := view_hud.find_child("ViewsPopup", true, false) as Window
	trace_named_popup(views, "HudView")


func _watch_esc_popup(win: Window) -> void:
	if win == null or win.has_meta("_sx_esc_menu_watched"):
		return
	win.set_meta("_sx_esc_menu_watched", true)
	_esc_menus.append(win)
	if win.has_signal("about_to_popup") and not win.about_to_popup.is_connected(_on_esc_menu_about_to_popup):
		win.about_to_popup.connect(_on_esc_menu_about_to_popup.bind(win))
	if not win.popup_hide.is_connected(_on_esc_menu_hide):
		win.popup_hide.connect(_on_esc_menu_hide)
	_connect_popup_esc(win)


func _on_esc_menu_about_to_popup(win: Window) -> void:
	_esc_live_menu = win


func _on_esc_menu_hide() -> void:
	_esc_live_menu = null
	if _suppress_esc_menu_frame:
		return
	_esc_menu_frame = Engine.get_process_frames()
	# View ▸ HUD / File menus leave focus on the chip that opened them.
	# The next Esc must reach cancel_stack (walk 1 N17), not stay on ▼.
	if interaction != null and interaction.has_method("return_viewport_keys"):
		interaction.return_viewport_keys()
	if view_hud != null:
		var drop := view_hud.find_child("ViewsDrop", true, false) as Control
		if drop != null and drop.has_focus():
			drop.release_focus()
	# Hide sibling leftovers (HudView still "visible" after hide) so a later
	# Esc is not delivered into that Window.
	_suppress_esc_menu_frame = true
	for win in _esc_menus:
		if win != null and is_instance_valid(win) and win.visible:
			win.hide()
	_suppress_esc_menu_frame = false


## True when this Esc closed a menu, or a watched menu is still up.
func _esc_closed_menu() -> bool:
	if _esc_just_closed_menu():
		return true
	for win in _esc_menus:
		if win != null and is_instance_valid(win) and win.visible:
			return true
	return false


## Same process frame as popup_hide. cancel_stack uses this so a later Esc
## still clears the body selection (walk 1 N17).
func _esc_just_closed_menu() -> bool:
	return _esc_menu_frame == Engine.get_process_frames()


## Live = the popup that just opened (`about_to_popup`). Leftover HudView
## can stay visible and focused after hide; it is not `_esc_live_menu`.
func _esc_menu_is_live(win: Window) -> bool:
	if win == null or not is_instance_valid(win) or not win.visible:
		return false
	return win == _esc_live_menu


func _on_owned_window_esc(event: InputEvent, win: Window) -> void:
	if win == null or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	# Capture before hide(): leftover HudView is visible but unfocused.
	# Its hide must not stamp `_esc_menu_frame` or cancel_stack skips
	# Selection cleared (walk 1 N17 third Esc).
	var live := _esc_menu_is_live(win)
	if not live:
		_suppress_esc_menu_frame = true
	win.hide()
	win.visible = false
	_suppress_esc_menu_frame = false
	if not live:
		_esc_menu_frame = -1
	if interaction != null and interaction.has_method("cancel_stack"):
		interaction.cancel_stack()
	if win.get_viewport() != null:
		win.get_viewport().set_input_as_handled()


## Resize expands the 3D viewport only — menu/chrome scale stays DPI-fixed.
## Redock so fixed-pixel panels don't clip when the window shrinks.
func _on_viewport_resized() -> void:
	if left_stack == null:
		return
	_update_left_rail()
	_reflow_left_stack()
	_apply_chrome_docks()


## View menu Orientation section. Same ids and keys as OrbitCamera.standard_view_table.
func _install_orientation_menu() -> void:
	_view_popup.add_separator("Orientation")
	var n := 0
	for entry in OrbitCamera.standard_view_table():
		var id := 100 + n
		n += 1
		_view_popup.add_item(str(entry["label"]), id)
		var idx := _view_popup.get_item_index(id)
		_view_popup.set_item_metadata(idx, str(entry["id"]))
		var ev := InputEventKey.new()
		ev.keycode = int(entry["key"]) as Key
		var sc := Shortcut.new()
		sc.events.append(ev)
		_view_popup.set_item_shortcut(idx, sc, false)
	_view_popup.add_separator()
	_view_popup.add_item("Normal To", 90)


## Menu bar, HUD View list, and the number keys share this.
## Ctrl+8 and View → Normal To. The active sketch wins. With no sketch, a
## named origin plane in `view.datum_focus` is framed from its BASIS row.
func normal_to_view() -> void:
	if camera == null:
		return
	if sketch_mode != null and sketch_mode.active:
		var center: Vector3 = sketch_mode.plane.origin
		var radius := 40.0
		var ext: Dictionary = sketch_mode.sketch_extents(0.2) if sketch_mode.has_method("sketch_extents") else {}
		if not ext.is_empty():
			center = ext.get("center", center)
			radius = float(ext.get("radius", radius))
		camera.enter_sketch_view(sketch_mode.plane_normal(), center, radius, sketch_mode.plane_y)
		_on_status("Normal to")
		return
	var focus := ""
	if view != null:
		focus = str(view.get("datum_focus"))
	var row := OriginPlanes.row(focus)
	if row.is_empty():
		_on_status("Normal to needs an active sketch")
		return
	camera.enter_sketch_view(row["normal"], Vector3.ZERO, DocumentView.DATUM_PLANE_HALF, row["y"])
	_on_status("Normal to")


func _apply_named_standard_view(view_id: String) -> void:
	if camera == null:
		return
	if camera.apply_standard_view_id(view_id):
		var spec := OrbitCamera.standard_view_by_id(view_id)
		_on_status("%s view" % str(spec["label"]))
	else:
		_on_status("Unknown view “%s”" % view_id)


func _on_default_view(view_id: String) -> void:
	# Immediate apply (no tween) so UI / tests see the pose right away.
	_apply_named_standard_view(view_id)


func _on_save_named_view(view_name: String) -> void:
	view_name = view_name.strip_edges()
	if view_name == "":
		return
	camera.save_named_view(view_name)
	view_hud.sync_named_views(camera.named_view_list())
	_on_status("Saved view “%s” — pick it under Views to restore" % view_name)


func _on_sketch_solve(dofs: int, solve_status: String, conflicts: int) -> void:
	if dof_label == null:
		return
	if dofs < 0:
		dof_label.text = "—"
		dof_label.remove_theme_color_override("font_color")
		_on_sketch_selection_chips()
		return
	if conflicts > 0 or solve_status == "failed":
		dof_label.text = "!"
		dof_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
	elif dofs == 0:
		dof_label.text = "OK"
		dof_label.add_theme_color_override("font_color", Color(0.35, 0.85, 0.45))
	else:
		dof_label.text = "%d" % dofs
		dof_label.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0))
	_on_sketch_selection_chips()


func _apply_constraint(type: String, value: float) -> void:
	var result := sketch_mode.constrain(type, value)
	if result == "":
		if sketch_mode.last_relation_note != "":
			pass  # constrain() already named the miss / conflict
		else:
			_on_status("Select entities with the Sel tool first (%s)" % type)
	elif sketch_mode.last_relation_note != "":
		pass  # constrain() already named the conflict or redundant set
	else:
		var shown := type
		if type == "vertical":
			shown = "Vertical"
		elif type == "horizontal":
			shown = "Horizontal"
		_on_status("%s: %s" % [shown, result])


func _apply_dimension(value: float = NAN) -> void:
	var v := value
	if is_nan(v):
		v = sketch_chrome.dim_value() if sketch_chrome else dim_value.value
	# DimSpin is always millimetres. Two non-parallel lines already show a
	# ° callout: the typed number is degrees. Committing 17 mm start-to-start
	# yanked the 17° CL off the origin (film_spanner clicks 22→23).
	if sketch_mode != null and sketch_mode.apply_chrome_dimension(v):
		return
	var kind := "distance"
	if sketch_mode.selected.size() == 1:
		var t: String = sketch_mode.sketch.entity_info(sketch_mode.selected[0]).get("type", "")
		if t == "circle" or t == "arc":
			kind = "radius"
	dim_value.value = v
	_apply_constraint(kind, v)


func _on_sketch_selection(ids: Array) -> void:
	var v := sketch_mode.measured_value()
	if v > 0.0:
		dim_value.value = v
	if ids.is_empty():
		_on_status("No sketch entities")
	elif ids.size() == 1:
		_on_status("Selected 1 sketch entity")
	else:
		_on_status("Selected %d sketch entities" % ids.size())


func _build_autosave() -> void:
	autosave_timer = Timer.new()
	autosave_timer.wait_time = 60.0
	autosave_timer.autostart = true
	autosave_timer.timeout.connect(_autosave)
	add_child(autosave_timer)


func _autosave() -> void:
	var rev: int = view.doc.revision()
	if rev == _last_saved_revision or rev == _last_autosaved_revision:
		return
	var path := ProjectSettings.globalize_path("user://autosave.sxp")
	if view.save(path):
		_last_autosaved_revision = rev


func _request_sketch() -> void:
	# Fast path: face already selected → start immediately; else arm pick mode.
	if sketch_mode.active:
		return
	if view.selected_face != "":
		_start_sketch_on_face(view.selected_face, view.selected_body)
		return
	interaction.arm_pick_sketch_host()


## Compatibility entry for tests / callers that skip the pick-host step.
func _start_sketch() -> void:
	if sketch_mode.active:
		return
	if view.selected_face != "":
		_start_sketch_on_face(view.selected_face, view.selected_body)
	else:
		_start_sketch_on_ground()


## Explicit plane (films / path legs) — same chrome as ground/face entry.
func _start_sketch_on_plane(origin: Vector3, x_dir: Vector3, y_dir: Vector3) -> void:
	if sketch_mode.active:
		return
	if sketch_mode.begin_on_plane(origin, x_dir, y_dir):
		_on_sketch_session_started("Sketch on plane")


func _on_sketch_host_picked(kind: String, face_id: String, body_id: String, pad_fid: String) -> void:
	if kind == "pad" and pad_fid != "":
		_on_sketch_pad_clicked(pad_fid, false)
	elif kind == "face":
		_start_sketch_on_face(face_id, body_id)
	elif kind == "datum":
		OriginPlanes.begin(self, face_id)
	else:
		_start_sketch_on_ground()


func _on_sketch_pad_clicked(fid: String, additive: bool = false) -> void:
	if sketch_mode.active:
		return
	if sweep_boss != null and sweep_boss.consume_pad(fid, _sketch_pad_role(fid)):
		return
	# Ctrl/Cmd+click accumulates pads for Merge sketches… (SW 3D-sketch substitute).
	var multi := additive or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
	if multi:
		if fid in selected_sketch_pads:
			selected_sketch_pads.erase(fid)
		else:
			selected_sketch_pads.append(fid)
		_refresh_merge_chrome()
		_on_status("%d sketch pad(s) selected — Merge sketches…" % selected_sketch_pads.size())
		return
	selected_sketch_pads.clear()
	if sketch_chrome != null:
		sketch_chrome.hide_selection_actions()
	if sketch_mode.begin_edit(fid):
		_on_sketch_session_started("Editing sketch")
		view.refresh_sketch_pads(sketch_mode.editing_fid)


func _refresh_merge_chrome() -> void:
	if sketch_chrome == null:
		return
	var actions := _sketch_to_3d_actions()
	if actions.is_empty():
		sketch_chrome.hide_selection_actions()
		if not sketch_mode.active:
			sketch_chrome.visible = false
		return
	sketch_chrome.visible = true
	sketch_chrome.show_sketch_to_3d_menu(actions, get_viewport().get_mouse_position())


## Classify a committed sketch pad for multi-sketch → 3D workflows.
func _sketch_pad_role(fid: String) -> String:
	return SweepBoss.role(view.doc.graph_get_sketch(fid))

func _sketch_to_3d_actions() -> Array:
	var actions: Array = []
	var n := selected_sketch_pads.size()
	if n == 0:
		return actions
	var profiles := 0
	var rails := 0
	for fid in selected_sketch_pads:
		match _sketch_pad_role(fid):
			"profile":
				profiles += 1
			"rail":
				rails += 1
	# Open rails alone → Path (single rail or merge).
	if profiles == 0 and rails >= 1:
		if rails == 1:
			actions.append("use_as_path")
		else:
			actions.append("merge_join")
			actions.append("merge_spline")
			actions.append("merge_composite")
	# Loft: 2+ profiles; open rails in the same selection become guide curves.
	if profiles >= 2:
		actions.append("loft_ruled")
		actions.append("loft_smooth")
	# Sweep: explicit Path on timeline, or one-shot profile + rail(s).
	if profiles == 1:
		if rails >= 1 or selected_path_fid != "":
			actions.append("sweep_path")
	if actions.is_empty() and n >= 2:
		# Mixed or unknown — offer everything.
		actions.append("merge_join")
		actions.append("merge_spline")
		actions.append("loft_ruled")
	if not actions.is_empty():
		actions.append("merge_clear")
	return actions


func _on_timeline_feature_selected(fid: String, ftype: String) -> void:
	if sweep_boss != null and sweep_boss.armed() and ftype == "sketch":
		sweep_boss.consume_pad(fid, _sketch_pad_role(fid))
		return
	if ftype == "path":
		selected_path_fid = fid
		_on_status("Path selected — Ctrl+click a profile pad, then Sweep along path")
	else:
		selected_path_fid = ""
	_refresh_merge_chrome()


func _loft_selected_sketches(ruled: bool) -> void:
	var profiles := PackedStringArray()
	var guides := PackedStringArray()
	for fid in selected_sketch_pads:
		match _sketch_pad_role(fid):
			"profile":
				profiles.append(fid)
			"rail":
				guides.append(fid)
	if profiles.size() < 2:
		_on_status("Select 2+ closed profile pads (Ctrl+click) to loft; open rails become guides")
		return
	var loft_fid: String = view.doc.graph_add_loft(profiles, ruled, guides)
	if loft_fid == "":
		_on_status("Loft failed — need closed profiles on separate planes")
		return
	selected_sketch_pads.clear()
	selected_path_fid = ""
	_refresh_merge_chrome()
	var guide_note := ""
	if guides.size() > 0:
		guide_note = " + %d guide(s)" % guides.size()
	_on_status("Loft solid created (%s%s)" % [("ruled" if ruled else "smooth"), guide_note])
	view.refresh()
	_on_document_changed()


func _sweep_profile_along_path(contact: bool = false) -> String:
	var profiles := PackedStringArray()
	var rails := PackedStringArray()
	for fid in selected_sketch_pads:
		match _sketch_pad_role(fid):
			"profile":
				profiles.append(fid)
			"rail":
				rails.append(fid)
	if profiles.size() != 1:
		_on_status("Select exactly one closed profile pad for Sweep")
		return ""
	var prof_fid: String = profiles[0]
	var path_fid := selected_path_fid
	var guides := PackedStringArray()
	if path_fid != "":
		# Explicit Path on timeline — open rails in the selection are guides.
		guides = rails
	elif rails.size() >= 1:
		# One-shot: build Path from selected rails, then sweep.
		path_fid = view.doc.graph_add_path(rails, "join_endpoints")
		if path_fid == "":
			_on_status("Could not create Path from selected rail(s)")
			return ""
		selected_path_fid = path_fid
	else:
		_on_status("Select a Path on the timeline, or select profile + rail(s)")
		return ""
	var sw_fid: String = view.doc.graph_add_sweep_along_path(prof_fid, path_fid, guides, contact)
	if sw_fid == "":
		var err := str(view.doc.last_graph_error())
		_on_status("Sweep along path failed" if err == "" else "Sweep along path failed (%s)" % err)
		return ""
	selected_sketch_pads.clear()
	_refresh_merge_chrome()
	var note := ""
	if guides.size() > 0:
		note = " + %d guide(s)" % guides.size()
	_on_status("Sweep solid created along path%s" % note)
	view.refresh()
	_on_document_changed()
	return sw_fid


func _apply_swept_boss(profile: String, path: String) -> void:
	selected_sketch_pads.clear()
	selected_sketch_pads.append(profile)
	selected_sketch_pads.append(path)
	selected_path_fid = ""
	var sw_fid := _sweep_profile_along_path(false)
	if not _sweep_needs_contact(sw_fid):
		return
	if sw_fid != "":
		view.doc.undo()
	var path_feat := selected_path_fid
	selected_sketch_pads.clear()
	selected_sketch_pads.append(profile)
	if path_feat == "":
		selected_sketch_pads.append(path)
		selected_path_fid = ""
	else:
		selected_path_fid = path_feat
	_sweep_profile_along_path(true)


func _sweep_needs_contact(sw_fid: String) -> bool:
	if sw_fid == "":
		return true
	# Fuse onto an existing body is allowed to sit off-centre (candlestick
	# handle on +X). Contact-retry would offset the ellipse by a radius.
	for f in view.doc.graph_features():
		if str(f.get("id", "")) != sw_fid:
			continue
		var parsed: Variant = JSON.parse_string(str(f.get("params", "{}")))
		if typeof(parsed) == TYPE_DICTIONARY and str(parsed.get("op", "new")) == "fuse":
			return false
		break
	var bodies: PackedStringArray = view.doc.body_ids()
	if bodies.is_empty():
		return true
	var bb: Dictionary = view.doc.measure_bbox(bodies[0])
	if bb.is_empty():
		return true
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	return mn.x > 0.5 or mx.x < -0.5 or absf((mn.x + mx.x) * 0.5) > 1.0


func _merge_selected_sketches(mode: String) -> void:
	if selected_sketch_pads.is_empty():
		_on_status("Select open rail pad(s) to create a Path")
		return
	var fids := PackedStringArray()
	for fid in selected_sketch_pads:
		fids.append(fid)
	var path_fid: String = view.doc.graph_add_path(fids, mode)
	if path_fid == "":
		_on_status("Merge sketches failed")
		return
	selected_sketch_pads.clear()
	selected_path_fid = path_fid
	_refresh_merge_chrome()
	_on_status("Path created — Ctrl+click profile pad, then Sweep along path")
	view.refresh()
	_on_document_changed()


func _on_sketch_action(action: String) -> void:
	match action:
		"use_as_path":
			_merge_selected_sketches("join_endpoints")
			return
		"merge_join":
			_merge_selected_sketches("join_endpoints")
			return
		"merge_spline":
			_merge_selected_sketches("bridge_spline")
			return
		"merge_composite":
			_merge_selected_sketches("composite")
			return
		"merge_clear":
			selected_sketch_pads.clear()
			_refresh_merge_chrome()
			return
		"loft_ruled":
			_loft_selected_sketches(true)
			return
		"loft_smooth":
			_loft_selected_sketches(false)
			return
		"sweep_path":
			_sweep_profile_along_path()
			return
		"shaft_lines":
			sketch_mode.shaft_lines_selected()
		"fillet":
			sketch_mode.fillet_selected(sketch_chrome.dim_value() if sketch_chrome else 2.0)
		"chamfer":
			sketch_mode.chamfer_selected(sketch_chrome.dim_value() if sketch_chrome else 2.0)
		"offset":
			sketch_mode.offset_selected(sketch_chrome.dim_value() if sketch_chrome else 2.0)
		"construction":
			sketch_mode.toggle_construction_selected()
		"delete":
			sketch_mode.delete_selected_entities()
		"split":
			if not sketch_mode.selected.is_empty():
				var info: Dictionary = sketch_mode.sketch.entity_info(sketch_mode.selected[0])
				if info.get("type") == "line":
					var mid: Vector2 = (info["start"] + info["end"]) * 0.5
					sketch_mode.split_at(mid)
		"pattern":
			sketch_mode.pattern_selected(10.0, 0.0, 3)
		"mirror":
			sketch_mode.mirror_selected()
		"block":
			sketch_mode.create_block("Block%d" % (sketch_mode.blocks.size() + 1))
		"dimension":
			_apply_dimension_from_chrome()
		"done":
			# Finish-bar Done ends the open line chain but keeps the sketch session.
			if sketch_mode != null and sketch_mode.active:
				sketch_mode.end_chain()
		"revolve":
			sketch_mode.finish_revolve(TAU, _finish_op_name())
		"spline_fit":
			sketch_mode.set_spline_handle_mode("fit")
		"spline_poles":
			sketch_mode.set_spline_handle_mode("pole")
		"spline_comb":
			sketch_mode.toggle_spline_comb()
		"horizontal", "vertical", "parallel", "perpendicular", "equal", "coincident", \
		"tangent", "midpoint", "symmetric", "concentric", "collinear":
			_apply_constraint(action, 0.0)
		"parallel?", "perpendicular?", "equal?":
			var verb := action.trim_suffix("?")
			var cid := sketch_mode.promote_propose(verb)
			_on_status("Proposed %s" % verb if cid != "" else "Nothing to propose")
		_:
			_on_status("Sketch action: %s" % action)


func _start_sketch_on_face(face_id: String, body_id: String) -> void:
	var origin := Vector3.ZERO
	var normal := Vector3(0, 0, 1)
	var plane_msg := "Sketch on ground (XY)"
	sketch_mode.target_fid = ""
	if face_id != "" and body_id == "" and view.has_method("body_of_face"):
		body_id = view.body_of_face(face_id)
	if face_id != "" and body_id != "":
		sketch_mode.target_fid = view.feature_of_body(body_id)
		var fn := view.face_normal(body_id, face_id)
		var plane: Dictionary = SketchMode.derive_face_plane(
			view.doc, face_id, body_id, fn)
		plane_msg = plane["message"]
		if not plane["ok"]:
			_on_status(plane_msg)
			return
		origin = plane["origin"]
		normal = plane["normal"]
		var side := SketchMode._support_side(view.doc, body_id, face_id, normal)
		sketch_mode.begin(origin, normal, {
			"host": sketch_mode.target_fid,
			"normal": normal,
			"side": side,
			"face": face_id,
		})
		_on_sketch_session_started(plane_msg)
		return
	sketch_mode.begin(origin, normal)
	_on_sketch_session_started(plane_msg)


func _start_sketch_on_ground() -> void:
	sketch_mode.target_fid = ""
	sketch_mode.begin(Vector3.ZERO, Vector3(0, 0, 1))
	_on_sketch_session_started("Sketch on ground (XY)")


func _on_sketch_session_started(msg: String) -> void:
	if interaction != null and interaction.has_method("_sync_view_cube_place_through"):
		interaction._sync_view_cube_place_through()
	if interaction != null and interaction.world_gizmos != null:
		interaction.world_gizmos.set_grid_visible(true)
	if sketch_mode != null:
		sketch_mode.temp_axes_visible = show_temp_axes
	_remember_sketch_host_face()
	_update_panel_visibility()
	_sync_world_background()
	interaction.refresh_selection_chrome()
	interaction.refresh_sketch_intersections()
	# begin / begin_edit already published the chip via refresh_dof_state.
	# Leave that text alone: a reopened jaw keeps its number, an empty sketch
	# stays "—". A placeholder here used to wipe the count on every reopen.
	view.refresh_sketch_pads(sketch_mode.editing_fid if sketch_mode.editing_fid != "" else "_active")
	_reset_sketch_rail_scroll()
	if sketch_mode != null:
		_sync_sketch_rail_highlight(int(sketch_mode.tool))
	if sketch_chrome != null:
		sketch_chrome.visible = true
		# show_for_session owns Blind/New reset vs same-owner keep (Save As).
		var fid := ""
		if sketch_mode != null:
			fid = str(sketch_mode.editing_fid)
		sketch_chrome.show_for_session(true, fid)
	if not sketch_mode.tool_changed.is_connected(_on_sketch_tool_changed):
		sketch_mode.tool_changed.connect(_on_sketch_tool_changed)
	if not sketch_mode.selection_actions_needed.is_connected(_on_sketch_selection_chips):
		sketch_mode.selection_actions_needed.connect(_on_sketch_selection_chips)
	_on_status(msg)


func _on_sketch_session_ended() -> void:
	# Cancel and save both land here. End the finish-bar face pick before the
	# next part-mode Esc, and drop the host face so its card does not cover
	# the rail. A body the extrude finish just selected is not the host face
	# and stays.
	if interaction != null and interaction.world_gizmos != null:
		interaction.world_gizmos.set_grid_visible(false)
	if interaction != null and interaction.has_method("drop_up_to_face_pick"):
		interaction.drop_up_to_face_pick()
	_release_sketch_host_face()
	_update_panel_visibility()
	_sync_world_background()
	interaction.refresh_selection_chrome()
	view.refresh_sketch_pads("")
	if sketch_chrome != null:
		sketch_chrome.show_for_session(false)
		sketch_chrome.hide_variants()
		sketch_chrome.hide_selection_actions()
		sketch_chrome.visible = false


## Face sketches opened from a selected face remember that face. Ground and
## plane sketches do not, unless the current face already lies on the plane.
func _remember_sketch_host_face() -> void:
	if sketch_mode == null or view == null:
		return
	if sketch_mode.host_face_id != "":
		return
	var face := view.selected_face
	if face != "" and sketch_mode.face_lies_on_plane(face):
		sketch_mode.host_face_id = face


## The face used to enter the sketch is not a part-mode selection. Drop that
## face even when a body is also selected, and drop hover frozen while the
## sketch camera owned the pointer. A finished extrude selects the body with
## no face; that body stays. A multi-face or edge pick keeps everything except
## the host face.
func _release_sketch_host_face() -> void:
	if view == null or sketch_mode == null:
		return
	var host := str(sketch_mode.host_face_id)
	sketch_mode.host_face_id = ""
	var face := host
	if face == "" or (view.selected_face != face and not view.selected_faces.has(face)):
		# Naming can replace the id. A lone selected face that still lies on
		# the sketch plane is that host.
		if view.selected_faces.size() == 1 and view.selected_edges.is_empty() \
				and view.selected_bodies.is_empty() and view.selected_instance == "" \
				and sketch_mode.face_lies_on_plane(view.selected_face):
			face = view.selected_face
		else:
			face = ""
	if face != "":
		view.drop_face(face)
	# Hover is not updated while the sketch is active, so the pre-sketch
	# highlight (tan/gold) is still painted after Exit. The restored camera
	# makes that screen point a different model hit.
	view.clear_hover()


func _on_sketch_rail_toggled(on: bool, t: int) -> void:
	if on:
		_on_sketch_rail_tool(t)


func _on_sketch_rail_tool(t: int) -> void:
	# The extrude click shield and a focused size blank must not eat the next
	# canvas press (sx-038 N4: first Polygon centre click).
	if interaction != null and interaction.has_method("_disarm_finish_click_shield"):
		interaction._disarm_finish_click_shield()
	if sketch_chrome != null:
		# A focused Extrude Distance blank must not take the next canvas press.
		if sketch_chrome.has_method("release_distance_focus"):
			sketch_chrome.release_distance_focus()
		# Circle keeps a radius blank the user already focused. Every other
		# rail tool drops that focus so the size field cannot eat the centre.
		if t != int(SketchMode.Tool.CIRCLE) and sketch_chrome.has_method("release_dim_focus"):
			sketch_chrome.release_dim_focus()
	if sketch_mode != null:
		sketch_mode.set_tool(t as SketchMode.Tool)


func _sync_rail_after_sketch_history() -> void:
	if sketch_mode == null:
		return
	_sync_sketch_rail_highlight(int(sketch_mode.tool))


func _sync_sketch_rail_highlight(tool: int) -> void:
	var jaw_armed := sketch_mode != null and sketch_mode.is_jaw_armed()
	# Centerline is a Line variant. The rail has no button for tool 15,
	# so the Line button stays lit while it is armed.
	var shown := tool
	if shown == int(SketchMode.Tool.CENTERLINE):
		shown = int(SketchMode.Tool.LINE)
	var armed: Button = null
	var buttons: Array[Button] = []
	for b in _sketch_rail_buttons:
		if b == null or not is_instance_valid(b):
			continue
		buttons.append(b)
		var id := int(b.get_meta("sx_tool", -1))
		var want := id == shown
		if jaw_armed and id == int(SketchMode.Tool.RECT):
			want = false
		if want:
			armed = b
	var jaw: Button = null
	if sketch_toolbar != null:
		jaw = sketch_toolbar.find_child("JawTool", true, false) as Button
	if jaw != null and is_instance_valid(jaw):
		buttons.append(jaw)
		if jaw_armed:
			armed = jaw
	# set_pressed_no_signal does not unpress the rest of the group. Clear every
	# button first, then press the armed one, so a rail click and a key (L/D/T/C/S)
	# cannot leave the previous button's pressed flag set.
	for b in buttons:
		if b.button_pressed:
			b.set_pressed_no_signal(false)
	if armed != null:
		armed.set_pressed_no_signal(true)
	for b in buttons:
		if b != armed:
			_relax_stuck_rail_press(b)
			_split_rail_hover_from_armed(b)
	_sync_rail_accent_bars()


func _reset_sketch_rail_scroll() -> void:
	if _sketch_rail_scroll != null:
		_sketch_rail_scroll.scroll_vertical = 0


func _on_sketch_tool_changed(tool: int) -> void:
	if interaction != null and interaction.has_method("_sync_view_cube_place_through"):
		interaction._sync_view_cube_place_through()
	_sync_sketch_rail_highlight(tool)
	if sketch_chrome == null:
		return
	if sketch_chrome.has_method("sync_for_tool"):
		sketch_chrome.sync_for_tool()
	var variants: Array = sketch_mode.variants_for_tool(tool as SketchMode.Tool)
	if variants.is_empty():
		sketch_chrome.hide_variants()
		return
	# Dock beside the left sketch rail — NOT under the cursor. Putting the
	# chip bar on the mouse swallowed the first Line/Circle/Polygon click.
	var rail_x := 56.0
	if sketch_toolbar != null and sketch_toolbar.visible:
		rail_x = sketch_toolbar.global_position.x + sketch_toolbar.size.x + 8.0
	if sketch_chrome.has_method("place_variant_row"):
		sketch_chrome.show_variants(_variant_kind_for(tool), variants, Vector2(rail_x, 0.0))
		sketch_chrome.place_variant_row(rail_x)
	else:
		# WP1 publishes place_variant_row. Keep chips visible until that lands.
		sketch_chrome.show_variants(_variant_kind_for(tool), variants, Vector2(rail_x, 80.0))


func _variant_kind_for(tool: int) -> String:
	return SketchToolSpec.of(tool).family


func _on_sketch_selection_chips() -> void:
	if sketch_chrome == null or not sketch_mode.active:
		return
	# Undo/redo clears the selection. Rebuilding Parallel? / Equal? /
	# Perpendicular? here left those chips up through the next redo (sx-037 N20).
	# propose_verbs() scans every line in the sketch, so an empty selection
	# (Esc, empty click, Delete, undo) must hide the chips before that scan.
	if sketch_mode.is_undo_restoring() or sketch_mode.selected.is_empty():
		sketch_chrome.hide_selection_actions()
		return
	var acts: Array = sketch_mode.selection_actions()
	for verb in sketch_mode.propose_verbs():
		if verb not in acts:
			acts.append(verb)
	if acts.is_empty():
		sketch_chrome.hide_selection_actions()
	else:
		# Dock to the live SketchTools right edge. Do not follow the pointer:
		# a click on the Ø20 rim sits over the rail, and a too-wide HBox then
		# clamps to x=8 and paints over Arc/Point (sx-033 A1).
		var rail_x := 60.0
		if sketch_toolbar != null and sketch_toolbar.visible:
			rail_x = sketch_toolbar.global_position.x + sketch_toolbar.size.x + 8.0
		sketch_chrome.show_selection_actions(acts, Vector2(rail_x, 0.0))


func _on_sketch_variant(kind: String, variant: String) -> void:
	if kind == "line":
		if variant == "centerline":
			sketch_mode.set_tool(SketchMode.Tool.CENTERLINE)
		else:
			sketch_mode.set_tool(SketchMode.Tool.LINE)
		return
	sketch_mode.set_tool_variant(variant)


func _apply_dimension_from_chrome() -> void:
	var v: float = sketch_chrome.dim_value() if sketch_chrome else dim_value.value
	_apply_dimension(v)


func _on_sketch_preview_distance(distance: float) -> void:
	if sketch_chrome == null or distance <= 0.0:
		return
	sketch_chrome.set_dim_value(distance)
	dim_value.value = distance


func _on_sketch_dim_submitted(value: float) -> void:
	dim_value.value = value
	if sketch_mode != null and sketch_mode.active \
			and sketch_mode.has_single_dof_preview():
		if sketch_mode.commit_at_length(value):
			if sketch_mode.tool == SketchMode.Tool.CIRCLE:
				sketch_mode.circle_radius = maxf(value, 0.01)
			var sentence := ""
			if sketch_mode.has_method("last_commit_text"):
				sentence = str(sketch_mode.last_commit_text())
			if sentence != "":
				_on_status(sentence)
			else:
				_on_status("Length %.4f mm" % value)
			if sketch_chrome != null:
				sketch_chrome.release_dim_focus()
			return
	# Slot radius lives in the dim blank until the first centre is down.
	# Enter must not fall through to "Select entities with the Sel tool first".
	if sketch_mode != null and sketch_mode.active \
			and sketch_mode.tool == SketchMode.Tool.SLOT \
			and not sketch_mode.has_single_dof_preview():
		sketch_mode.slot_radius = maxf(value, 0.01)
		_on_status("Slot radius %.4f — click the first centre, then the second (or type the length)" % sketch_mode.slot_radius)
		if sketch_chrome != null:
			sketch_chrome.release_dim_focus()
		return
	_apply_dimension(value)


## Unparseable dim blank (WP1 emits dim_rejected). Success stays on
## _on_sketch_dim_submitted and does not re-read the LineEdit.
func _on_sketch_dim_rejected(raw: String) -> void:
	_on_status("Cannot read dimension: " + raw)


func _on_sketch_distance_rejected(raw: String) -> void:
	_on_status("Cannot read distance: " + raw)


func _extrude_end_label(end: String) -> String:
	match end:
		"through_all":
			return "Through All"
		"midplane":
			return "Midplane"
		"to_face":
			return "Up To Surface"
		_:
			return "Blind"


func _distance_line_raw_text() -> String:
	if sketch_chrome == null:
		return ""
	if sketch_chrome.has_method("_distance_raw_text"):
		return str(sketch_chrome._distance_raw_text())
	if sketch_chrome._extrude_spin == null:
		return ""
	var edit: LineEdit = sketch_chrome._extrude_spin.get_line_edit()
	if edit == null:
		return ""
	return edit.text


func _on_sketch_finish(op: String, distance: float, end: String = "blind",
		thin_thickness: float = 0.0, thin_type: String = "one_side",
		flip_side: bool = false, selected_contours: Array = []) -> void:
	extrude_distance.value = distance
	match op:
		"cut": finish_op.selected = 1
		"fuse": finish_op.selected = 2
		_: finish_op.selected = 0
	# Blind Distance is unused once End is Up To Surface. Capture the solved
	# sketch-to-face depth before finish_extrude leaves the session.
	var status_dist := distance
	var have_uts_depth := false
	if end == "to_face" and sketch_mode != null \
			and sketch_mode.has_method("up_to_surface_depth"):
		var solved := sketch_mode.up_to_surface_depth()
		if is_finite(solved):
			status_dist = solved
			have_uts_depth = true
	var draft := 0.0
	var inward := true
	if sketch_chrome != null and sketch_chrome.has_method("draft_deg"):
		draft = sketch_chrome.draft_deg()
	sketch_mode.finish_extrude(distance, op, end, thin_thickness, thin_type, flip_side,
			selected_contours, draft, inward)
	if absf(draft) >= 75.0 and sketch_mode != null and sketch_mode.active:
		if sketch_chrome != null and sketch_chrome.has_method("set_draft_deg"):
			sketch_chrome.set_draft_deg(15.0)
	# Failures keep the sketch open and already wrote the failure sentence.
	if sketch_mode != null and not sketch_mode.active:
		if end == "to_face" and not have_uts_depth:
			_on_status("Extrude %s" % _extrude_end_label(end))
		elif absf(draft) > 1e-6:
			_on_status("Cut Blind %.4f mm, draft %.0f° inward" % [absf(status_dist), draft] if op == "cut"
					else "Extrude %s %.4f mm, draft %.0f°" % [_extrude_end_label(end), status_dist, draft])
		else:
			_on_status("Extrude %s %.4f mm" % [_extrude_end_label(end), status_dist])
		# FinishBar / Extrude chip kept focus after the session ended, so Esc
		# never reached cancel_stack (walk 1 N17 third Esc).
		if interaction != null and interaction.has_method("return_viewport_keys"):
			interaction.return_viewport_keys()


func _selected_entity() -> String:
	return view.selected_face if view.selected_face != "" else view.selected_body


func _save_card_text(alias_text: String, notes_text: String) -> void:
	var target := _selected_entity()
	if target == "":
		return
	view.doc.set_card_alias(target, alias_text)
	view.doc.set_card_notes(target, notes_text)
	card_panel.text = view.selection_card()
	_on_status("Card text saved")


func _on_selection_changed(_body: String, _face: String) -> void:
	var md := view.selection_card()
	card_panel.text = md if md != "" else "[i]nothing selected[/i]"
	var target := _selected_entity()
	alias_edit.text = view.doc.get_card_alias(target) if target != "" else ""
	notes_edit.text = view.doc.get_card_notes(target) if target != "" else ""
	alias_edit.editable = target != ""
	notes_edit.editable = target != ""
	_update_panel_visibility()
	if view_hud != null:
		view_hud.sync_from_view(view)


func _on_document_changed() -> void:
	_on_selection_changed(view.selected_body, view.selected_face)


## Context panels only occupy screen space while toggled on (View menu) and
## they have content. Timeline / Variables default OFF so the plate stays clear
## on small screens — pull them up when editing history or equations.
func _update_panel_visibility() -> void:
	var sketching := sketch_mode != null and sketch_mode.active
	card_box.visible = _selected_entity() != "" and not sketching
	var has_feats: bool = view.doc.graph_features().size() > 0
	# Hard gate: Timeline only when the user asked (View ▸ Timeline).
	timeline.visible = show_timeline and has_feats and not sketching
	if not timeline.visible and timeline.property_panel != null:
		timeline.property_panel.visible = false
	variables_panel.visible = show_variables and not sketching
	_apply_chrome_docks()
	_update_left_rail()
	_schedule_card_dock()


## Place Timeline / Variables in a tight left column (never over plate center).
func _apply_chrome_docks() -> void:
	if timeline == null or variables_panel == null:
		return
	if _relayout_guarded():
		_relayout_pending = true
		return
	var rail_right := _CHROME_PAD + _RAIL_ICON_W + 8.0
	if left_stack != null:
		var stack_w := maxf(left_stack.size.x, left_stack.get_combined_minimum_size().x)
		stack_w = maxf(stack_w, _RAIL_ICON_W)
		rail_right = maxf(rail_right, left_stack.position.x + stack_w + 8.0)
	ChromeDock.rail_right = rail_right
	var vp := get_viewport().get_visible_rect().size if get_viewport() != null \
			else Vector2(1280, 720)
	if vp.x < 400.0:
		vp = Vector2(1280, 720)
	# Right of the icon rail, and right of the Modify column when that stack
	# is on screen, so Timeline never covers the Radius field.
	var dock_left := _CHROME_PAD + _RAIL_ICON_W + 8.0
	if left_stack != null and left_stack.visible:
		var stack_right := left_stack.position.x + maxf(
				left_stack.size.x, left_stack.get_combined_minimum_size().x)
		for child in left_stack.get_children():
			if not (child is Control):
				continue
			var column := child as Control
			if not column.visible:
				continue
			stack_right = maxf(stack_right, column.get_global_rect().end.x)
		dock_left = maxf(dock_left, stack_right + 8.0)
	var max_w := minf(220.0, vp.x * 0.28)
	var top := ChromeDock.top_inset
	# Part chip row keeps its fixed x (N3). When it overlaps this column,
	# drop the Timeline under the row's real bottom (wrap included) plus a
	# fixed physical gap, instead of covering the left chips.
	var timeline_top := top
	var strip := interaction.selection_strip_global_rect() if interaction != null else Rect2()
	var chip_bottom := -1.0
	if interaction != null and interaction.has_method("selection_strip_content_bottom"):
		chip_bottom = interaction.selection_strip_content_bottom()
	if chip_bottom >= 0.0 and strip.size != Vector2.ZERO \
			and strip.end.x > dock_left and strip.position.x < dock_left + max_w:
		timeline_top = maxf(top, chip_bottom + ChromeDock.TIMELINE_CHIP_GAP)
	ChromeDock.timeline_min_top = timeline_top
	var max_h := maxf(120.0, vp.y - timeline_top - ChromeDock.bottom_inset - 8.0)
	if timeline.visible:
		timeline.custom_minimum_size = Vector2(max_w, 120)
		timeline.size = Vector2(max_w, minf(200.0, max_h * 0.45))
	if variables_panel.visible:
		var vh := minf(220.0, maxf(120.0, vp.y - top - ChromeDock.bottom_inset))
		variables_panel.custom_minimum_size = Vector2(max_w, 120)
		variables_panel.size = Vector2(max_w, vh)
	# Assembly: only with real assembly content.
	if assembly_panel != null:
		var has_inst: bool = false
		if view != null and view.doc != null:
			has_inst = view.doc.instance_list().size() > 0
		var sketching_now := sketch_mode != null and sketch_mode.active
		# Own visibility here so assembly_panel.refresh cannot park a wide panel
		# on the plate (connectors alone must not open it).
		var editing_part: bool = edit_component != null and bool(edit_component.active)
		var want_asm: bool = (has_inst or editing_part) and not sketching_now
		assembly_panel.visible = want_asm
	if panel_layout != null:
		panel_layout.reflow(self)


func _dock_assembly_right(_vp: Vector2 = Vector2.ZERO) -> void:
	if panel_layout != null:
		panel_layout.reflow(self)


## Push Timeline / Variables using ChromeDock (resize / rail width changes).
func _sync_bottom_docks() -> void:
	_apply_chrome_docks()


func _on_mode_menu(id: int) -> void:
	if id < 0 or id >= WORK_MODE_BY_MENU.size():
		return
	_work_mode = WORK_MODE_BY_MENU[id]
	_on_status(str(WORK_MODE_NAMES[_work_mode]) + " mode")
	_update_left_rail()
	_update_mode_overlays()


func _print_target() -> String:
	if view != null and view.selected_body != "":
		return view.selected_body
	if view != null and view.doc != null:
		var ids: PackedStringArray = view.doc.body_ids()
		if ids.size() > 0:
			return ids[0]
	return ""


func _on_print_analyze() -> void:
	if view == null or view.doc == null:
		return
	var r: Dictionary = view.doc.print_analyze(_print_target())
	# Seed paint maps for Wave 6.3 — and turn Thickness on so the mechanic sees it.
	if view.has_method("set_paint_data"):
		view.call("set_paint_data", r)
	if print_strip != null and is_instance_valid(print_strip._thickness_toggle):
		if not print_strip._thickness_toggle.button_pressed:
			print_strip._thickness_toggle.set_pressed_no_signal(true)
		if view.has_method("set_thickness_paint"):
			view.call("set_thickness_paint", true)
	var digest := str(r.get("digest", ""))
	if print_strip != null:
		print_strip.set_digest(digest)
	_on_status(digest if digest != "" else "Print check: nothing to analyze")
	if view.selected_body != "":
		card_panel.text = view.selection_card() + "\n\n" + digest


func _on_print_orient() -> void:
	if view == null or view.doc == null:
		return
	var r: Dictionary = view.doc.print_orient(_print_target())
	# Seed paint maps after orient as well.
	if view.has_method("set_paint_data"):
		view.call("set_paint_data", r)
	var digest := str(r.get("digest", ""))
	if print_strip != null:
		print_strip.set_digest(digest)
	_on_status("Oriented — " + digest)
	if view.has_method("set_print_preview"):
		view.call("set_print_preview", true)
	view.refresh()


func _update_mode_overlays() -> void:
	if drawing_sheet != null:
		if _work_mode == WorkMode.DRAW and view != null and view.doc != null:
			view.doc.ensure_drawing_sheet()
			view.doc.refresh_drawing_dims()
			drawing_sheet.set_preview(view.doc.drawing_preview())
		drawing_sheet.show_sheet(_work_mode == WorkMode.DRAW)
	if sheet_metal_view != null:
		var flat := 0.0
		if view != null and view.doc != null:
			flat = view.doc.sheet_flat_length(30.0, 30.0, 1.5, 0.44, 1.5)
		sheet_metal_view.show_split(_work_mode == WorkMode.SHEET, flat, 0.44)
	if print_strip != null:
		print_strip.visible = _work_mode == WorkMode.FORM
		if _work_mode == WorkMode.FORM and print_strip.has_method("sync_from_doc"):
			print_strip.sync_from_doc()
	if view != null and view.has_method("set_print_preview"):
		view.call("set_print_preview", _work_mode == WorkMode.FORM)
	if cam_rail != null:
		cam_rail.visible = _work_mode == WorkMode.CAM
		if _work_mode != WorkMode.CAM:
			cam_rail.clear_path()
	if sim_rail != null:
		sim_rail.visible = _work_mode == WorkMode.SIM
	# Bed ghost visible in Form only (gate the toggle).
	if bed_ghost != null:
		var on := false
		if print_strip != null and is_instance_valid(print_strip._bed_toggle):
			on = print_strip._bed_toggle.button_pressed
		bed_ghost.visible = (_work_mode == WorkMode.FORM) and on


func _update_left_rail() -> void:
	if palette == null or ops_panel == null:
		return
	var sketching := sketch_mode != null and sketch_mode.active
	if sketch_toolbar != null:
		sketch_toolbar.visible = sketching
	if sketching:
		palette.visible = false
		ops_panel.visible = false
		if cam_rail: cam_rail.visible = false
		if sim_rail: sim_rail.visible = false
		# A Timeline pencil press guards chrome docks so the panel cannot jump
		# under the pointer. That same guard used to skip the left-stack fit,
		# leaving SketchTools at height 0 for the next 600 ms so Exit / Select
		# were not clickable. Size the rail now; the pending reflow still runs
		# when the guard ends, and the timeline pin is unchanged.
		if _relayout_guarded():
			_relayout_pending = true
			_fit_sketch_rail(_left_stack_top())
			if left_stack != null:
				left_stack.reset_size()
		else:
			_reflow_left_stack()
		return
	var placing := interaction != null and interaction.is_placing()
	var has_body := view.selected_body != ""
	ops_panel.visible = has_body and _work_mode == WorkMode.MODEL
	if _work_mode == WorkMode.CAM or _work_mode == WorkMode.SIM or _work_mode == WorkMode.DRAW \
			or _work_mode == WorkMode.SHEET or _work_mode == WorkMode.FORM:
		palette.visible = false
		ops_panel.visible = false
		return
	if has_body and not placing:
		palette.visible = false
	else:
		palette.visible = true
	_reflow_left_stack()


## Selection card sits under the visible left rail (palette / modify / sketch).
func _schedule_card_dock() -> void:
	# OpsPanel clamps height one frame after dock; wait so we measure TopChrome.
	await get_tree().process_frame
	await get_tree().process_frame
	_reflow_left_stack()


func _attach_move_delta_to_stack() -> void:
	if interaction == null or interaction.transform_hud == null or left_stack == null:
		return
	var panel: Control = interaction.transform_hud.move_delta_panel()
	if panel == null:
		return
	var parent := panel.get_parent()
	if parent == left_stack:
		return
	if parent != null:
		parent.remove_child(panel)
	left_stack.add_child(panel)


func _order_left_stack() -> void:
	if left_stack == null:
		return
	var order: Array = [palette, ops_panel, sketch_toolbar, cam_rail, sim_rail]
	if interaction != null and interaction.transform_hud != null:
		order.append(interaction.transform_hud.move_delta_panel())
	order.append(card_box)
	var idx := 0
	for node in order:
		if node == null or node.get_parent() != left_stack:
			continue
		left_stack.move_child(node, idx)
		idx += 1


func _left_stack_top() -> float:
	if top_chrome == null:
		return _CHROME_PAD + 36.0
	top_chrome.reset_size()
	var h := maxf(top_chrome.size.y, top_chrome.get_combined_minimum_size().y)
	# Before the first layout pass the File row can still report 0.
	if h < 24.0:
		h = 32.0
	return _CHROME_PAD + h + _STACK_GAP


## Icon + label at a fixed row height. Theme content margins otherwise keep
## each button near 36 px, and 19 of those plus the DOF tail do not fit in
## an 800 px window even when the rail uses the full column.
func _compact_sketch_rail_button(b: Button) -> void:
	b.custom_minimum_size.y = _SKETCH_RAIL_ROW_H
	b.add_theme_font_size_override("font_size", UiScale.body())
	# Glyphs rasterize at 2× (36 px for an 18 px icon) and otherwise force a
	# ~38 px row. Cap the drawn icon so the label row can sit at 30 px.
	b.add_theme_constant_override("icon_max_width", 16)
	for state_name in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		if not b.has_theme_stylebox(state_name):
			continue
		var src := b.get_theme_stylebox(state_name)
		if src == null:
			continue
		# duplicate(true) so border widths are not shared with the theme style
		# the next state (or the next button) still reads.
		var dup := src.duplicate(true) as StyleBox
		if dup == null:
			continue
		# Style margin (border / expand) is what makes the default button ~38 px.
		# Content margin alone cannot shrink below that, so zero the vertical
		# expand and keep a 1 px content pad. custom_minimum_size then holds 30.
		if dup is StyleBoxFlat:
			var flat := dup as StyleBoxFlat
			# Expand draws outside the control. The rail ScrollContainer clips
			# that, which is how a left border disappears. Keep every edge
			# inside the button rect.
			flat.set_expand_margin_all(0.0)
			flat.set_border_width(SIDE_TOP, 0)
			flat.set_border_width(SIDE_BOTTOM, 0)
			# The focus ring is drawn after the pressed style. A 2 px left
			# border there would cover the accent bar, so the ring stays empty.
			if state_name == "focus":
				flat.set_border_width_all(0)
			# Armed tool: darker accent fill plus a pure-accent left bar the
			# hover style lacks. Same colour for both reads as a flat fill.
			if state_name == "pressed" or state_name == "hover_pressed":
				var accent := Color.html(UIIcons.ACCENT)
				var fill := accent.lerp(Color(0.08, 0.11, 0.16, 1.0), _RAIL_ARMED_FILL_MIX)
				fill.a = 1.0
				flat.bg_color = fill
				flat.border_color = accent
				flat.border_blend = false
				flat.anti_aliasing = false
				flat.set_corner_radius_all(0)
				flat.set_border_width(SIDE_LEFT, _RAIL_ACCENT_BAR_PX)
				flat.set_border_width(SIDE_RIGHT, 0)
		dup.set_content_margin(SIDE_TOP, 1.0)
		dup.set_content_margin(SIDE_BOTTOM, 1.0)
		# Deep copy. A shallow duplicate can alias the theme style, so painting
		# the armed fill onto "pressed" also paints "hover" and the previous
		# tool stays lit after the pointer moves on.
		b.add_theme_stylebox_override(state_name, dup)
	# Theme types often omit hover_pressed; the armed bar has to exist on
	# that state too, not only on pressed.
	var armed_box := b.get_theme_stylebox("pressed")
	if armed_box is StyleBoxFlat:
		var hover_armed := armed_box.duplicate(true) as StyleBoxFlat
		hover_armed.set_border_width(SIDE_LEFT, _RAIL_ACCENT_BAR_PX)
		hover_armed.border_color = Color.html(UIIcons.ACCENT)
		b.add_theme_stylebox_override("hover_pressed", hover_armed)
	# Button draws the focus ring after the stylebox. A child rect is painted
	# later, so the 3 px bar stays on top of the fill and of that ring, and
	# it stays inside the clip rect (no expand margin).
	_ensure_rail_accent_bar(b)
	_split_rail_hover_from_armed(b)


func _ensure_rail_accent_bar(b: Button) -> void:
	var bar := b.get_node_or_null("RailAccentBar") as ColorRect
	if bar == null:
		bar = ColorRect.new()
		bar.name = "RailAccentBar"
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_left = 0.0
		bar.anchor_top = 0.0
		bar.anchor_right = 0.0
		bar.anchor_bottom = 1.0
		bar.offset_left = 0.0
		bar.offset_top = 0.0
		bar.offset_right = float(_RAIL_ACCENT_BAR_PX)
		bar.offset_bottom = 0.0
		bar.grow_horizontal = Control.GROW_DIRECTION_END
		bar.grow_vertical = Control.GROW_DIRECTION_BOTH
		bar.z_index = 1
		b.clip_contents = false
		b.add_child(bar)
		if not b.toggled.is_connected(_on_rail_accent_toggled):
			b.toggled.connect(_on_rail_accent_toggled.bind(b))
	bar.color = Color.html(UIIcons.ACCENT)
	bar.visible = b.button_pressed


func _on_rail_accent_toggled(_on: bool, b: Button) -> void:
	var bar := b.get_node_or_null("RailAccentBar") as ColorRect
	if bar != null:
		bar.visible = b.button_pressed
		bar.color = Color.html(UIIcons.ACCENT)
	if not b.button_pressed:
		_relax_stuck_rail_press(b)


## Hover must not keep the armed fill. A lost mouse-up leaves press_attempt
## set, and Godot then draws DRAW_PRESSED while the pointer is over the button
## even though it is no longer the armed tool.
func _relax_stuck_rail_press(b: Button) -> void:
	if b == null or not is_instance_valid(b) or not b.toggle_mode:
		return
	if b.button_pressed:
		return
	var mode := b.get_draw_mode()
	if mode != BaseButton.DRAW_PRESSED and mode != BaseButton.DRAW_HOVER_PRESSED:
		return
	b.disabled = true
	b.disabled = false
	b.set_pressed_no_signal(false)
	b.queue_redraw()


func _rail_style_is_armed(box: StyleBox) -> bool:
	if not (box is StyleBoxFlat):
		return false
	var flat := box as StyleBoxFlat
	if flat.get_border_width(SIDE_LEFT) < _RAIL_ACCENT_BAR_PX:
		return false
	var accent := Color.html(UIIcons.ACCENT)
	var c := flat.border_color
	return absf(c.r - accent.r) <= 0.05 and absf(c.g - accent.g) <= 0.05 \
			and absf(c.b - accent.b) <= 0.05 and c.a >= 0.85


## The hover style is the unarmed look. If it aliases the pressed style, or
## it picked up the 3 px accent bar, replace it from the normal style.
func _split_rail_hover_from_armed(b: Button) -> void:
	if b == null or not is_instance_valid(b):
		return
	var hover := b.get_theme_stylebox("hover")
	var pressed := b.get_theme_stylebox("pressed")
	if hover != pressed and not _rail_style_is_armed(hover):
		return
	var normal := b.get_theme_stylebox("normal")
	if normal == null:
		return
	var clean := normal.duplicate(true) as StyleBox
	if clean == null:
		return
	if clean is StyleBoxFlat:
		var flat := clean as StyleBoxFlat
		flat.set_border_width(SIDE_LEFT, 0)
		flat.set_border_width(SIDE_RIGHT, 0)
		flat.set_expand_margin_all(0.0)
	b.add_theme_stylebox_override("hover", clean)


func _sync_rail_accent_bars() -> void:
	if sketch_toolbar == null:
		return
	for c in sketch_toolbar.find_children("*", "Button", true, false):
		var b := c as Button
		if b == null:
			continue
		var bar := b.get_node_or_null("RailAccentBar") as ColorRect
		if bar == null:
			continue
		bar.color = Color.html(UIIcons.ACCENT)
		bar.visible = b.button_pressed


## Size the sketch rail to the open column: top of the left stack down to the
## status bar. A fixed scroll height left Trim and the tools below it off
## screen at 1280×800 while the rest of the column sat empty (sx-036 A1).
func _fit_sketch_rail(stack_top: float) -> void:
	if sketch_toolbar == null:
		return
	if not sketch_toolbar.visible:
		if sketch_toolbar.custom_minimum_size.y != 0.0:
			sketch_toolbar.custom_minimum_size.y = 0.0
		_publish_sketch_rail_right()
		return
	var vp_h := 800.0
	if get_viewport() != null:
		vp_h = get_viewport().get_visible_rect().size.y
	var avail := maxf(_SKETCH_RAIL_ROW_H * 8.0, vp_h - stack_top - _STATUS_BAR_H - _STACK_GAP)
	sketch_toolbar.custom_minimum_size = Vector2(_SKETCH_RAIL_MIN_W, avail)
	if _sketch_rail_scroll != null:
		_sketch_rail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_publish_sketch_rail_right()


## Rail scroll's right edge + 4 px while sketching; 0 after exit and when the
## rail is hidden. Resize republishes through `_fit_sketch_rail`.
func _publish_sketch_rail_right() -> void:
	if sketch_toolbar == null or not sketch_toolbar.visible \
			or sketch_mode == null or not sketch_mode.active:
		ChromeDock.sketch_rail_right = 0.0
		return
	var box: Control = _sketch_rail_scroll if _sketch_rail_scroll != null else sketch_toolbar
	var rect := box.get_global_rect()
	var end_x := rect.end.x
	if rect.size.x < 8.0:
		end_x = box.global_position.x + maxf(box.get_combined_minimum_size().x, 120.0)
	ChromeDock.sketch_rail_right = end_x + 4.0


func _reflow_left_stack() -> void:
	if left_stack == null or not is_instance_valid(left_stack):
		return
	if _relayout_guarded():
		_relayout_pending = true
		return
	var top := _left_stack_top()
	left_stack.position = Vector2(_CHROME_PAD, top)
	_fit_sketch_rail(top)
	var limit := _LEFT_STACK_LIMIT
	if timeline != null and timeline.visible:
		limit = minf(limit, timeline.get_global_rect().position.y - _STACK_GAP)
	else:
		var vp_h := get_viewport().get_visible_rect().size.y if get_viewport() else 900.0
		limit = minf(limit, vp_h - 42.0)
	var max_h := maxf(80.0, limit - top)
	if card_box != null and card_box.get_parent() == left_stack:
		var used := 0.0
		for c in left_stack.get_children():
			if c == card_box or not (c is Control) or not (c as Control).visible:
				continue
			var cc := c as Control
			used += maxf(cc.size.y, cc.get_combined_minimum_size().y) + _STACK_GAP
		var card_h := minf(_CARD_H, maxf(80.0, max_h - used))
		card_box.custom_minimum_size = Vector2(_CARD_W, card_h)
	left_stack.reset_size()
	left_stack.clip_contents = true
	call_deferred("_clamp_left_stack_above_status")
	# Rail width may have changed (Modify ↔ Palette ↔ Sketch): re-dock the
	# floating panels so they never land on top of the icons.
	_sync_bottom_docks()


func _clamp_left_stack_above_status() -> void:
	if left_stack == null or not is_instance_valid(left_stack):
		return
	var vp_h := get_viewport().get_visible_rect().size.y if get_viewport() else 900.0
	var status_top := vp_h - ChromeDock.bottom_inset
	var ui_root := get_node_or_null("UI")
	var sb: Control = null
	if ui_root != null:
		sb = ui_root.find_child("StatusBar", true, false) as Control
	if sb != null and sb.visible:
		status_top = minf(status_top, sb.get_global_rect().position.y)
	var want := maxf(40.0, status_top - 8.0 - left_stack.position.y)
	if left_stack.size.y > want:
		left_stack.size.y = want


## After creating a feature: open params ONLY if Timeline is already user-shown.
## Never force Timeline on — that broke "hidden until requested."
func open_feature_params(fid: String, lead: String = "") -> void:
	if fid == "" or timeline == null:
		return
	var head := "Feature created" if lead == "" else lead
	if not show_timeline:
		_on_status(head + " — View ▸ Timeline to edit parameters")
		return
	_update_panel_visibility()
	timeline.refresh()
	timeline._select_feature(fid)
	if timeline.property_panel != null and timeline.property_panel.visible:
		_on_status(head + " — adjust parameters (Esc cancels, deselect keeps)")
	else:
		_on_status(head + " — edit Params (JSON) if needed")


## Keep View menu checkboxes honest with show_* flags.
func _sync_view_menu_checks() -> void:
	if _view_popup == null:
		return
	var ti := _view_popup.get_item_index(4)
	var vi := _view_popup.get_item_index(0)
	if ti >= 0:
		_view_popup.set_item_checked(ti, show_timeline)
	if vi >= 0:
		_view_popup.set_item_checked(vi, show_variables)
	var shop_i := _view_popup.get_item_index(9)
	var sc_i := _view_popup.get_item_index(5)
	var tr_i := _view_popup.get_item_index(11)
	if shop_i >= 0:
		_view_popup.set_item_checked(shop_i, view_backdrop == ViewBackdrop.SHOP)
	if sc_i >= 0:
		_view_popup.set_item_checked(sc_i, view_backdrop == ViewBackdrop.SCENIC)
	if tr_i >= 0:
		_view_popup.set_item_checked(tr_i, view_backdrop == ViewBackdrop.TRANSPARENT)
	var ai := _view_popup.get_item_index(8)
	if ai >= 0:
		_view_popup.set_item_checked(ai, show_temp_axes)


func _on_view_backdrop_menu(kind: String) -> void:
	if presentation_lock:
		_on_status("Background locked (presentation)")
		return
	if kind == "solid":
		_open_solid_backdrop_picker()
		return
	set_view_backdrop(kind)


func set_view_backdrop(kind: String) -> void:
	match kind:
		"scenic":
			view_backdrop = ViewBackdrop.SCENIC
			show_scenic_bg = true
		"solid":
			view_backdrop = ViewBackdrop.SOLID
			show_scenic_bg = false
		"transparent":
			view_backdrop = ViewBackdrop.TRANSPARENT
			show_scenic_bg = false
		_:
			view_backdrop = ViewBackdrop.SHOP
			show_scenic_bg = false
	_sync_view_menu_checks()
	_sync_world_background()
	if view != null and view.has_method("set_scenic_reflections"):
		view.set_scenic_reflections(view_backdrop == ViewBackdrop.SCENIC)
	match view_backdrop:
		ViewBackdrop.SCENIC:
			_on_status("Scenic background")
		ViewBackdrop.SOLID:
			_on_status("Solid background")
		ViewBackdrop.TRANSPARENT:
			_on_status("Transparent background")
		_:
			_on_status("Shop background")


func _open_solid_backdrop_picker() -> void:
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
		add_child(_solid_color_dialog)
		_opaque_popup_window(_solid_color_dialog)
	_solid_picker.color = solid_backdrop_color
	_solid_color_dialog.popup_centered()

func _toggle_temp_axes() -> void:
	show_temp_axes = not show_temp_axes
	if sketch_mode != null:
		sketch_mode.temp_axes_visible = show_temp_axes
		if sketch_mode.active:
			sketch_mode._redraw()
	_sync_view_menu_checks()
	_on_status("Temporary Axes on" if show_temp_axes else "Temporary Axes off")


func _reset_panel_layout() -> void:
	if FileAccess.file_exists(ChromeDock.CFG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ChromeDock.CFG_PATH))
	_apply_chrome_docks()
	_on_status("Panel layout reset")


## Esc / Cancel: close PropertyPanel if open.
func cancel_property_panel() -> bool:
	if timeline == null or timeline.property_panel == null:
		return false
	if not timeline.property_panel.visible:
		return false
	if not timeline.property_panel.has_pending_edits():
		return false
	timeline.property_panel.cancel_edits()
	_sync_view_menu_checks()
	_update_panel_visibility()
	return true


func _rail_finish_extrude() -> void:
	# Do not send a stale 20. WP1's distance_line_parses is the suffix-aware
	# gate; extrude_distance() is only called when that line is one float.
	if sketch_chrome != null and sketch_chrome.has_method("distance_line_parses"):
		if not sketch_chrome.distance_line_parses():
			_on_status("Cannot read distance: " + _distance_line_raw_text())
			return
	var dist := 20.0
	if sketch_chrome != null and sketch_chrome.has_method("extrude_distance"):
		dist = sketch_chrome.extrude_distance()
	elif sketch_chrome != null and sketch_chrome._extrude_spin != null:
		dist = sketch_chrome._extrude_spin.value
	if selected_sketch_pads.size() == 1:
		if sketch_mode.begin_edit(selected_sketch_pads[0]):
			_on_sketch_session_started("Extrude sketch")
			_on_sketch_finish("new", dist)
			return
	if sketch_mode != null and sketch_mode.active:
		_on_sketch_finish("new", dist)
		return
	_on_status("Extrude: select a closed sketch pad (or enter Sketch and draw a profile)")


func _rail_finish_revolve() -> void:
	if selected_sketch_pads.size() == 1:
		if sketch_mode.begin_edit(selected_sketch_pads[0]):
			_on_sketch_session_started("Revolve sketch")
			sketch_mode.finish_revolve(TAU, "new")
			return
	if sketch_mode != null and sketch_mode.active:
		sketch_mode.finish_revolve(TAU, "new")
		return
	_on_status("Revolve: select a closed sketch pad first")


func _rail_finish_sweep() -> void:
	if sweep_boss != null and sweep_boss.one_shot_ready(selected_sketch_pads, _sketch_pad_role):
		_sweep_profile_along_path()
		return
	if sweep_boss != null:
		sweep_boss.arm()
		return
	_sweep_profile_along_path()


func _rail_finish_loft() -> void:
	_loft_selected_sketches(false)


func _build_datum_offset_dialog(parent: Node) -> void:
	_datum_dialog = ConfirmationDialog.new()
	_datum_dialog.title = "Datum offset"
	_datum_dialog.ok_button_text = "Add"
	_datum_dialog.dialog_hide_on_ok = true
	var body := VBoxContainer.new()
	_datum_dialog.add_child(body)
	var row := HBoxContainer.new()
	body.add_child(row)
	var lbl := Label.new()
	lbl.text = "Offset"
	row.add_child(lbl)
	_datum_offset = SpinBox.new()
	SxUi.configure_spin(_datum_offset, -10000.0, 10000.0, 1.0, 10.0)
	_datum_offset.suffix = "mm"
	row.add_child(_datum_offset)
	var hint := Label.new()
	hint.text = "Offset along the plane normal (0 = through origin)"
	hint.add_theme_font_size_override("font_size", UiScale.caption())
	body.add_child(hint)
	_datum_dialog.confirmed.connect(_on_datum_offset_confirmed)
	parent.add_child(_datum_dialog)


func _on_datum_offset_confirmed() -> void:
	var off := _datum_offset.value
	var origin := Vector3.ZERO
	var normal := Vector3(0, 0, 1)
	match _pending_datum_id:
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
			_pending_datum_id = -1
			return
	_pending_datum_id = -1
	var fid := ""
	if view.doc.has_method("graph_add_datum_plane"):
		fid = view.doc.graph_add_datum_plane(origin, normal)
	else:
		var did: String = view.doc.add_datum_plane(origin, normal)
		if did != "":
			view.graph_changed()
			_on_status("Datum plane added at offset %.1f mm" % off)
		else:
			_on_status("Datum creation failed")
		return
	if fid != "":
		view.graph_changed()
		open_feature_params(fid)
		_on_status("Datum plane on timeline at offset %.1f mm" % off)
	else:
		_on_status("Datum creation failed")


func _now_msec() -> int:
	if _clock_override_msec >= 0:
		return _clock_override_msec
	return Time.get_ticks_msec()


func _process(_delta: float) -> void:
	_hint_tick()
	_pin_guarded_timeline()
	_flush_relayout_guard()


## A left press on the Timeline or the Modify column. `down` stays true until
## the matching release so a held button cannot relayout under the pointer.
func note_relayout_press(at_msec: int) -> void:
	_relayout_press_msec = at_msec
	_relayout_button_down = true


func pin_timeline_top(y: float) -> void:
	_pinned_timeline_y = y


func pinned_timeline_top() -> float:
	return _pinned_timeline_y


func _pin_guarded_timeline() -> void:
	if not _relayout_guarded():
		_pinned_timeline_y = -1.0
		return
	if timeline == null or _pinned_timeline_y < 0.0 or not timeline.visible:
		return
	var gy: float = timeline.get_global_rect().position.y
	if absf(gy - _pinned_timeline_y) <= 0.5:
		return
	var dy := _pinned_timeline_y - gy
	timeline.position.y += dy
	timeline.offset_top += dy
	timeline.offset_bottom += dy


func note_relayout_release() -> void:
	_relayout_button_down = false
	_flush_relayout_guard()


func _relayout_guarded() -> bool:
	if _relayout_button_down:
		return true
	if _relayout_press_msec < 0:
		return false
	return _now_msec() < _relayout_press_msec + TIMELINE_RELAYOUT_GUARD_MSEC


func _flush_relayout_guard() -> void:
	if _relayout_guarded() or not _relayout_pending:
		return
	_relayout_pending = false
	_apply_chrome_docks()
	_update_left_rail()


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	# A press on Modify / Timeline sets the guard. The release often lands
	# outside that rect (the next click, or a headless event whose position
	# is not inside the panel), and the guard used to stay down so
	# ChromeDock.rail_right kept the wide Modify column. Frame then shoved
	# the sketch off the right edge.
	if not mb.pressed:
		if _relayout_button_down:
			note_relayout_release()
		return
	if ops_panel == null or not ops_panel.visible or not ops_panel.is_visible_in_tree():
		return
	var pos := mb.global_position
	if pos == Vector2.ZERO:
		pos = mb.position
	if not ops_panel.get_global_rect().has_point(pos):
		return
	note_relayout_press(_now_msec())


func _hint_tick() -> void:
	if status_label == null or _status_hold_until <= 0:
		return
	if _now_msec() < _status_hold_until:
		return
	_status_hold_until = 0
	if _current_hint != "" and status_label.text != _current_hint:
		_set_status_label(_current_hint, "restore")


func _trace_hover(target: String) -> void:
	if not _input_trace_on():
		return
	var line := "[hover-trace] t=%.3f target=%s" % [_trace_seconds(), target]
	hover_trace_log.append(line)
	printerr(line)


func _set_status_label(text: String, kind: String) -> void:
	if status_label == null:
		return
	status_label.text = text
	var trace := OS.get_environment("SX_INPUT_TRACE") == "1"
	if not trace and SxUi.trace_enabled():
		trace = true
	if not trace:
		return
	var seconds := Time.get_unix_time_from_system()
	if _clock_override_msec >= 0:
		seconds = float(_clock_override_msec) / 1000.0
	var line := "[status-trace] t=%.3f kind=%s text=%s" % [seconds, kind, text]
	status_trace_log.append(line)
	printerr(line)


func _on_status(text: String) -> void:
	if text != "":
		_set_status_label(text, "result")
		_status_hold_until = _now_msec() + STATUS_HOLD_MS
	elif _status_claims_selection():
		# Empty-space deselect used to emit "" and this drop left the old
		# "Selected body …" on screen (walk 1 N17, probe f006).
		_set_status_label("Selection cleared", "result")
		_status_hold_until = _now_msec() + STATUS_HOLD_MS
	# Timeline double-click calls begin_edit without the pad-click path, so
	# sketch chrome (Exit Sketch, tools) would stay hidden. Show it whenever
	# a live session has no rail yet.
	if sketch_mode != null and sketch_mode.active \
			and sketch_toolbar != null and not sketch_toolbar.visible:
		_on_sketch_session_started(text)


func _status_claims_selection() -> bool:
	if status_label == null:
		return false
	var t := str(status_label.text)
	return t.begins_with("Selected ") or t.ends_with(" selected")


## Hover copy yields while a command result is still on the hold timer.
## A hint that arrives during the hold is kept and written when the hold ends.
func _on_hover_hint(text: String) -> void:
	var target := "none" if text == "" else text
	if target != _hover_traced:
		_hover_traced = target
		_trace_hover(target)
	if text == "":
		var previous := _current_hint
		_current_hint = ""
		if previous != "" and status_label != null and status_label.text == previous:
			_set_status_label(IDLE_STATUS, "idle")
		return
	_current_hint = text
	if _now_msec() < _status_hold_until:
		return
	if status_label != null and status_label.text == text:
		return
	_set_status_label(text, "hint")


func _build_paste_special_dialog(parent: Node) -> void:
	_paste_special_dialog = ConfirmationDialog.new()
	_paste_special_dialog.title = "Paste Special"
	_paste_special_dialog.ok_button_text = "Paste"
	_paste_special_dialog.dialog_hide_on_ok = true
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_paste_special_dialog.add_child(body)
	_paste_in_place = CheckBox.new()
	_paste_in_place.text = "In place (zero offset)"
	body.add_child(_paste_in_place)
	_paste_as_instance = CheckBox.new()
	_paste_as_instance.text = "Paste as linked instance"
	_paste_as_instance.tooltip_text = "Place an instance of the clipboard source body instead of a new body copy"
	body.add_child(_paste_as_instance)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	_paste_ox = _paste_spin(row, "ΔX", 0.0)
	_paste_oy = _paste_spin(row, "ΔY", 0.0)
	_paste_oz = _paste_spin(row, "ΔZ", 0.0)
	_paste_in_place.toggled.connect(func(on: bool) -> void:
		_paste_ox.editable = not on
		_paste_oy.editable = not on
		_paste_oz.editable = not on)
	_paste_special_dialog.confirmed.connect(_on_paste_special_confirmed)
	parent.add_child(_paste_special_dialog)


func _build_slicer_dialog(parent: Node) -> void:
	_slicer_dialog = ConfirmationDialog.new()
	_slicer_dialog.title = "Open in Slicer"
	_slicer_dialog.ok_button_text = "Open"
	_slicer_dialog.dialog_hide_on_ok = true
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_slicer_dialog.add_child(body)
	var exec_row := HBoxContainer.new()
	body.add_child(exec_row)
	var exec_lbl := Label.new()
	exec_lbl.text = "Executable"
	exec_lbl.custom_minimum_size = Vector2(90, 0)
	exec_row.add_child(exec_lbl)
	_slicer_exec = LineEdit.new()
	_slicer_exec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slicer_exec.placeholder_text = "/usr/bin/prusa-slicer"
	exec_row.add_child(_slicer_exec)
	var browse := Button.new()
	browse.text = "Browse…"
	browse.pressed.connect(func() -> void:
		_file_action = FileAction.NONE
		var dlg := FileDialog.new()
		dlg.access = FileDialog.ACCESS_FILESYSTEM
		dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		dlg.title = "Slicer executable"
		dlg.file_selected.connect(func(p: String) -> void:
			_slicer_exec.text = p
			_refresh_slicer_preview()
			dlg.queue_free())
		add_child(dlg)
		dlg.popup_centered(Vector2i(700, 460)))
	exec_row.add_child(browse)
	var args_row := HBoxContainer.new()
	body.add_child(args_row)
	var args_lbl := Label.new()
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
	var exec_path := _slicer_exec.text.strip_edges()
	if exec_path == "":
		_on_status("No slicer registered — pick an executable")
		return
	var args := SlicerSettings._split_args(_slicer_args.text)
	SlicerSettings.save_settings(exec_path, args)
	var res := OpenInSlicer.open_in_slicer(view.doc, OS.has_feature("headless"))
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
	if view != null and view.doc != null:
		view.doc.ensure_drawing_sheet()
	_drawing_options.popup_centered()


func _on_drawing_options_confirmed() -> void:
	if view != null and view.doc != null:
		view.doc.ensure_drawing_sheet()
		view.doc.refresh_drawing_dims()
		# Scale text on the live sheet preview.
		var scales := [1.0, 0.5, 0.2, 2.0]
		var sc: float = scales[_draw_scale.selected] if _draw_scale.selected < scales.size() else 1.0
		if drawing_sheet != null:
			drawing_sheet.scale_text = _draw_scale.get_item_text(_draw_scale.selected)
			drawing_sheet.set_preview(view.doc.drawing_preview())
		_on_status("Drawing %s @ %s — pick a save path" % [
			_draw_sheet.get_item_text(_draw_sheet.selected),
			_draw_scale.get_item_text(_draw_scale.selected)])
	var action := _pending_draw_action
	_pending_draw_action = FileAction.NONE
	match action:
		FileAction.EXPORT_DRAWING:
			_show_file_dialog(FileAction.EXPORT_DRAWING, FileDialog.FILE_MODE_SAVE_FILE, "*.svg ; SVG drawing")
		FileAction.EXPORT_DRAWING_DXF:
			_show_file_dialog(FileAction.EXPORT_DRAWING_DXF, FileDialog.FILE_MODE_SAVE_FILE, "*.dxf ; DXF drawing")
		FileAction.EXPORT_DRAWING_PDF:
			_show_file_dialog(FileAction.EXPORT_DRAWING_PDF, FileDialog.FILE_MODE_SAVE_FILE, "*.pdf ; PDF drawing")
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


func _refresh_edit_menu() -> void:
	if _edit_popup == null:
		return
	var sketching := sketch_mode != null and sketch_mode.active
	var has_sel := false
	var has_clip := false
	if sketching:
		has_sel = not sketch_mode.selected.is_empty()
		has_clip = sketch_mode.has_entity_clipboard()
	else:
		has_sel = view != null and view.selection_size() > 0
		has_clip = view != null and view.has_clipboard()
	if sketching:
		_edit_popup.set_item_disabled(_edit_popup.get_item_index(0), not sketch_mode.can_undo())
		_edit_popup.set_item_disabled(_edit_popup.get_item_index(1), not sketch_mode.can_redo())
	else:
		_edit_popup.set_item_disabled(_edit_popup.get_item_index(0), view == null or not view.doc.can_undo())
		_edit_popup.set_item_disabled(_edit_popup.get_item_index(1), view == null or not view.doc.can_redo())
	_edit_popup.set_item_disabled(_edit_popup.get_item_index(2), not has_sel)
	_edit_popup.set_item_disabled(_edit_popup.get_item_index(3), not has_sel)
	_edit_popup.set_item_disabled(_edit_popup.get_item_index(4), not has_clip)
	_edit_popup.set_item_disabled(_edit_popup.get_item_index(5), not has_clip or sketching)
	_edit_popup.set_item_disabled(_edit_popup.get_item_index(7), not has_sel)


func _on_edit_menu(id: int) -> void:
	match id:
		0: edit_undo()
		1: edit_redo()
		2: edit_cut()
		3: edit_copy()
		4: edit_paste()
		5: edit_paste_special()
		6: edit_select_all()
		7: edit_delete()


func edit_undo() -> void:
	if sketch_mode != null and sketch_mode.active:
		var label := sketch_mode.undo()
		_sync_rail_after_sketch_history()
		_on_status("Undo: " + label if label != "" else "Nothing to undo")
		return
	if view == null:
		return
	view.undo()
	_sync_dof_after_part_history()
	_on_status("Undo")
	if interaction != null:
		interaction._refresh_transform_hud()
		interaction._refresh_selection_strip()


func edit_redo() -> void:
	if sketch_mode != null and sketch_mode.active:
		var label := sketch_mode.redo()
		_sync_rail_after_sketch_history()
		_on_status("Redo: " + label if label != "" else "Nothing to redo")
		return
	if view == null:
		return
	view.redo()
	_sync_dof_after_part_history()
	_on_status("Redo")
	if interaction != null:
		interaction._refresh_transform_hud()
		interaction._refresh_selection_strip()


## Part-level undo/redo can delete and restore a sketch feature. An editor that
## is already open reloads that profile and recomputes the DOF chip. A closed
## editor recomputes when the sketch is opened again (pencil, Timeline
## double-click, or rail Sketch on the pad) via refresh_dof_state.
func _sync_dof_after_part_history() -> void:
	if sketch_mode == null or not sketch_mode.active:
		return
	var fid := str(sketch_mode.editing_fid)
	if fid != "":
		var loaded: Variant = null
		if view != null and view.doc != null and view.doc.has_method("graph_get_sketch"):
			loaded = view.doc.graph_get_sketch(fid)
		if loaded == null:
			sketch_mode.cancel()
			return
		# Reload without a second "Editing sketch" line. Do not push the
		# in-memory sketch back (that re-emits Failed to update sketch).
		if not sketch_mode.begin_edit(fid, false):
			sketch_mode.cancel()
			return
	sketch_mode.refresh_dof_state()


func edit_cut() -> void:
	if sketch_mode != null and sketch_mode.active:
		var n := sketch_mode.cut_selected_entities()
		_on_status("Cut %d sketch entities" % n if n > 0 else "Nothing to cut")
		return
	if view == null:
		return
	var n2 := view.cut_selection()
	_on_status("Cut %d" % n2 if n2 > 1 else ("Cut" if n2 == 1 else "Nothing to cut"))
	if interaction != null:
		interaction._refresh_transform_hud()
		interaction._refresh_selection_strip()


func edit_copy() -> void:
	if sketch_mode != null and sketch_mode.active:
		var n := sketch_mode.copy_selected_entities()
		_on_status("Copied %d sketch entities" % n if n > 0 else "Nothing to copy")
		return
	if view == null:
		return
	var n2 := view.copy_selection()
	_on_status("Copied %d" % n2 if n2 > 1 else ("Copied" if n2 == 1 else "Copy needs a selection"))


func edit_paste() -> void:
	if sketch_mode != null and sketch_mode.active:
		var made: Array = sketch_mode.paste_entities()
		_on_status("Pasted %d sketch entities" % made.size() if not made.is_empty() else "Clipboard empty")
		return
	if view == null:
		return
	var created: Array = view.paste_clipboard()
	if created.is_empty():
		_on_status("Clipboard empty")
	else:
		_on_status("Pasted %d" % created.size() if created.size() > 1 else "Pasted")
	if interaction != null:
		interaction._refresh_transform_hud()
		interaction._refresh_selection_strip()


func edit_paste_special() -> void:
	if sketch_mode != null and sketch_mode.active:
		_on_status("Paste Special is for model bodies")
		return
	if view == null or not view.has_clipboard():
		_on_status("Clipboard empty")
		return
	var step := view.clipboard_paste_step()
	_paste_in_place.button_pressed = false
	_paste_ox.editable = true
	_paste_oy.editable = true
	_paste_oz.editable = true
	_paste_ox.value = step.x
	_paste_oy.value = step.y
	_paste_oz.value = step.z
	_paste_special_dialog.popup_centered()


func _on_paste_special_confirmed() -> void:
	if view == null:
		return
	var offset := Vector3.ZERO
	if not _paste_in_place.button_pressed:
		offset = Vector3(_paste_ox.value, _paste_oy.value, _paste_oz.value)
	if _paste_as_instance != null and _paste_as_instance.button_pressed:
		var n := view.paste_clipboard_as_instances(offset)
		_on_status("Paste Special (instance) → %d" % n if n > 1 else ("Paste Special (instance)" if n == 1 else "Clipboard empty"))
	else:
		var created: Array = view.paste_clipboard(offset)
		if created.is_empty():
			_on_status("Clipboard empty")
		else:
			_on_status("Paste Special → %d" % created.size() if created.size() > 1 else "Paste Special")
	if interaction != null:
		interaction._refresh_transform_hud()
		interaction._refresh_selection_strip()


func edit_select_all() -> void:
	if interaction != null:
		interaction._select_all()
	elif sketch_mode != null and sketch_mode.active:
		var n := sketch_mode.select_all_entities()
		_on_status("Selected %d sketch entities" % n if n > 0 else "No sketch entities")


func edit_delete() -> void:
	if sketch_mode != null and sketch_mode.active:
		if not sketch_mode.delete_selected_constraint():
			var n := sketch_mode.delete_selected_entities()
			_on_status("Deleted %d" % n if n > 0 else "Nothing to delete")
		return
	if interaction != null:
		interaction._delete_selection()


func _file_menu_rows() -> Array:
	return [
		{label="New", menu_id=0, kind="new"},
		{label="New Assembly", menu_id=16, kind="new_assembly"},
		{label="Open...", menu_id=1, kind="open"},
		{label="Save", menu_id=2, kind="save"},
		{label="Save As...", menu_id=3, kind="dialog", action=FileAction.SAVE_AS, mode=FileDialog.FILE_MODE_SAVE_FILE, filter="*.sxp ; SolidExpress"},
		{kind="sep"},
		{label="Import STEP...", menu_id=4, kind="dialog", action=FileAction.IMPORT_STEP, mode=FileDialog.FILE_MODE_OPEN_FILE, filter="*.step, *.stp ; STEP"},
		{label="Import STL...", menu_id=9, kind="dialog", action=FileAction.IMPORT_STL, mode=FileDialog.FILE_MODE_OPEN_FILE, filter="*.stl ; STL"},
		{label="Import DXF...", menu_id=10, kind="dialog", action=FileAction.IMPORT_DXF, mode=FileDialog.FILE_MODE_OPEN_FILE, filter="*.dxf ; DXF"},
		{label="Export STEP...", menu_id=5, kind="dialog", action=FileAction.EXPORT_STEP, mode=FileDialog.FILE_MODE_SAVE_FILE, filter="*.step, *.stp ; STEP"},
		{label="Export STL...", menu_id=6, kind="dialog", action=FileAction.EXPORT_STL, mode=FileDialog.FILE_MODE_SAVE_FILE, filter="*.stl ; STL"},
		{label="Export 3MF...", menu_id=11, kind="dialog", action=FileAction.EXPORT_3MF, mode=FileDialog.FILE_MODE_SAVE_FILE, filter="*.3mf ; 3MF"},
		{label="Export glTF...", menu_id=12, kind="dialog", action=FileAction.EXPORT_GLTF, mode=FileDialog.FILE_MODE_SAVE_FILE, filter="*.gltf ; glTF"},
		{label="Export Image...", menu_id=17, kind="dialog", action=FileAction.EXPORT_IMAGE, mode=FileDialog.FILE_MODE_SAVE_FILE, filter="*.png ; PNG"},
		{label="Open in Slicer...", menu_id=15, kind="slicer"},
		{kind="sep"},
		{label="Export AI Context...", menu_id=7, kind="dialog", action=FileAction.EXPORT_CONTEXT, mode=FileDialog.FILE_MODE_SAVE_FILE, filter="*.md ; Markdown"},
		{label="Export Drawing (SVG)...", menu_id=8, kind="drawing", action=FileAction.EXPORT_DRAWING},
		{label="Export Drawing (DXF)...", menu_id=13, kind="drawing", action=FileAction.EXPORT_DRAWING_DXF},
		{label="Export Drawing (PDF)...", menu_id=14, kind="drawing", action=FileAction.EXPORT_DRAWING_PDF},
		{kind="sep"},
	]


func _populate_file_menu() -> void:
	for row in _file_menu_rows():
		if str(row.get("kind", "")) == "sep":
			_file_popup.add_separator()
		elif row.has("label"):
			_file_popup.add_item(str(row.label), int(row.menu_id))


func file_menu_id_labels() -> Dictionary:
	var out := {}
	for row in _file_menu_rows():
		if row.has("menu_id") and row.has("label"):
			out[int(row.menu_id)] = str(row.label)
	return out


func _on_file_menu(id: int) -> void:
	for row in _file_menu_rows():
		if int(row.get("menu_id", -1)) != id:
			continue
		match str(row.get("kind", "")):
			"new":
				_confirm_discard(_do_new)
			"new_assembly":
				_confirm_discard(_do_new_assembly)
			"open":
				_confirm_discard(_do_open_dialog)
			"save":
				_save_current()
			"slicer":
				_show_slicer_dialog()
			"drawing":
				_pending_draw_action = row.action
				_show_drawing_options()
			"dialog":
				_show_file_dialog(row.action, row.mode, str(row.filter))
		return


func _do_new() -> void:
	_reset_to_empty_document("part")


func _do_new_assembly() -> void:
	_reset_to_empty_document("assembly")


## Headless suites / FilmHarness: drop C-pad hold, selection, and solver
## scratch so a later film in the same process cannot inherit hexkey state.
func reset_for_suite() -> void:
	SessionState.pending = SessionState.Reason.SUITE_BOOT
	_reset_to_empty_document("part")


func _reset_to_empty_document(kind: String) -> void:
	if SessionState.pending != SessionState.Reason.SUITE_BOOT:
		SessionState.pending = SessionState.Reason.NEW
	# Discard, do not commit: File → New / Open throws the document away.
	if sketch_mode != null and sketch_mode.active:
		sketch_mode.cancel()
	if SessionState.pending != SessionState.Reason.SUITE_BOOT:
		SessionState.pending = SessionState.Reason.NEW
	selected_sketch_pads.clear()
	selected_path_fid = ""
	if sweep_boss != null:
		sweep_boss.cancel()
	if interaction != null:
		if interaction.has_method("reset_document_session"):
			interaction.reset_document_session()
		elif interaction.has_method("_disarm_place"):
			interaction._disarm_place(false)
			if interaction.triball != null:
				interaction.triball.cancel()
	if kind == "assembly":
		view.new_assembly()
	else:
		view.new_document()
	if edit_component != null:
		edit_component.view = view
		edit_component.reset()
	if view.has_method("set_origin_planes_visible"):
		view.set_origin_planes_visible(false)
	if interaction != null and interaction.world_gizmos != null:
		interaction.world_gizmos.set_grid_visible(false)
	current_path = ""
	_reset_document_tool_state()
	# Empty shop on the Top plane (XY through the origin). The Box primitive
	# stays on the palette; New must not insert or select a body (that armed
	# the selection strip and ate the next click).
	if interaction != null:
		interaction.reset_active_plane()
		if interaction.triball != null:
			interaction.triball.cancel()
	if camera != null:
		# Top: looking down model +Z. Same pose as the 3 key, without a sketch lock.
		camera.apply_standard_view_id("top")
	_last_saved_revision = view.doc.revision()
	show_timeline = false
	show_variables = false
	show_scenic_bg = false
	if not presentation_lock:
		view_backdrop = ViewBackdrop.SHOP
	_sync_view_menu_checks()
	_sync_world_background()
	if view != null and view.has_method("set_scenic_reflections"):
		view.set_scenic_reflections(false)
	_update_panel_visibility()
	if kind == "assembly":
		_on_status("New — empty assembly, origin planes, mmgs")
	else:
		_on_status("New — empty part, Top plane (XY). View ▸ Timeline to edit features")


func _do_open_dialog() -> void:
	_show_file_dialog(FileAction.OPEN, FileDialog.FILE_MODE_OPEN_FILE, "*.sxp ; SolidExpress")


func _document_is_dirty() -> bool:
	if view.doc.revision() == _last_saved_revision:
		return false
	return view.doc.body_ids().size() > 0 or view.doc.graph_features().size() > 0


func _confirm_discard(action: Callable) -> void:
	if not _document_is_dirty():
		action.call()
		return
	_pending_discard = action
	confirm_dialog.popup_centered()


func _on_discard_confirmed() -> void:
	var action := _pending_discard
	_pending_discard = Callable()
	if action.is_valid():
		action.call()


func _on_discard_dialog_visibility() -> void:
	if confirm_dialog == null:
		return
	if confirm_dialog.visible:
		_arm_menu_gesture()
	else:
		_release_menu_gesture()


## Palette Box/Cylinder/… click. Ignored while File or Discard is closing so
## the mouse-up that hides them cannot arm place (leftover 3).
func _on_palette_insert(kind: String) -> void:
	if _palette_insert_blocked:
		return
	if interaction != null:
		interaction.insert_at_center(kind)


func _arm_menu_gesture() -> void:
	_palette_insert_blocked = true


func _release_menu_gesture() -> void:
	call_deferred("_release_menu_gesture_deferred")


func _release_menu_gesture_deferred() -> void:
	if _file_popup != null and _file_popup.visible:
		return
	if confirm_dialog != null and confirm_dialog.visible:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		call_deferred("_release_menu_gesture_deferred")
		return
	_palette_insert_blocked = false


func _on_exit_sketch_pressed() -> void:
	if sketch_mode == null:
		return
	if sketch_mode.has_method("is_empty_new_sketch") and sketch_mode.is_empty_new_sketch():
		if _empty_sketch_dialog != null:
			_empty_sketch_dialog.popup_centered()
		return
	sketch_mode.exit_sketch()
	if sketch_mode.active:
		sketch_mode.cancel()
		_on_status("Sketch edit discarded — last saved profile kept")


func _on_empty_sketch_discard_confirmed() -> void:
	if sketch_mode != null:
		sketch_mode.exit_sketch()


func _load_recent() -> void:
	_recent.clear()
	var cfg := ConfigFile.new()
	if cfg.load(_RECENT_CFG) != OK:
		return
	var files: Variant = cfg.get_value("recent", "files", [])
	if files is Array:
		for p in files:
			if typeof(p) == TYPE_STRING and str(p) != "":
				_recent.append(str(p))
		if _recent.size() > 8:
			_recent.resize(8)


func _save_recent() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("recent", "files", _recent)
	cfg.save(_RECENT_CFG)


func _push_recent(path: String) -> void:
	if path == "":
		return
	_recent.erase(path)
	_recent.push_front(path)
	while _recent.size() > 8:
		_recent.pop_back()
	_save_recent()
	_rebuild_recent_menu()


func _rebuild_recent_menu() -> void:
	if _recent_menu == null:
		return
	_recent_menu.clear()
	for i in range(_recent.size()):
		_recent_menu.add_item(str(_recent[i]), i)
	if _recent.size() > 0:
		_recent_menu.add_separator()
	_recent_menu.add_item("Clear Recent", _RECENT_CLEAR_ID)


func _on_recent_menu(id: int) -> void:
	if id == _RECENT_CLEAR_ID:
		_recent.clear()
		_save_recent()
		_rebuild_recent_menu()
		return
	if id < 0 or id >= _recent.size():
		return
	var path: String = str(_recent[id])
	if not FileAccess.file_exists(path):
		_recent.remove_at(id)
		_save_recent()
		_rebuild_recent_menu()
		_on_status("Missing file removed from recent: " + path)
		return
	_confirm_discard(func() -> void: _open_document(path))


func _open_document(path: String) -> void:
	SessionState.pending = SessionState.Reason.OPEN
	if sketch_mode != null and sketch_mode.active:
		sketch_mode.cancel()
	if view.load_from(path):
		current_path = path
		_last_saved_revision = view.doc.revision()
		_push_recent(path)
		_reset_document_tool_state()
		if camera != null:
			camera.frame_contents()
		_on_status("Opened " + path)
	else:
		_on_status("Open failed: " + path)


## File → New and a successful Open drop the previous document's tool numbers
## and put Extrude distance back to the default.
func _reset_document_tool_state() -> void:
	if not SessionState.is_running():
		SessionState.reset(SessionState.effective_reason(SessionState.Reason.NEW)); return
	if sweep_boss != null:
		sweep_boss.cancel()
	if extrude_distance != null:
		extrude_distance.value = 20
	if sketch_chrome != null:
		sketch_chrome.reset_finish_defaults()
		if sketch_chrome.has_method("sync_for_tool"):
			sketch_chrome.sync_for_tool()


## Camera-independent app+model dump (walk leftover-state hunt).
func state_snapshot() -> Dictionary:
	return SxStateSnapshot.capture(self)


## Diagnostic snapshot for mode-teardown / isolation tests.
func session_scratch() -> Dictionary:
	var out := {
		"selected_pads": selected_sketch_pads.size(),
		"path_fid": selected_path_fid,
		"sweep_armed": sweep_boss != null and sweep_boss.armed(),
	}
	if sketch_mode != null and sketch_mode.has_method("session_scratch"):
		out["sketch"] = sketch_mode.session_scratch()
	if interaction != null and interaction.has_method("session_scratch"):
		out["interaction"] = interaction.session_scratch()
	return out


func _on_insert_menu(id: int) -> void:
	if id == 10:
		_show_file_dialog(FileAction.INSERT_SXP, FileDialog.FILE_MODE_OPEN_FILES,
			"*.sxp ; SolidExpress")
		return
	if id == 11:
		_insert_new_part()
		return
	if id == 20:
		if ops_panel != null:
			var tid: String = ""
			# Prefer returning the created feature id from apply; fall back to last thread.
			ops_panel._apply_thread()
			for f in view.doc.graph_features():
				if str(f.get("type", "")) == "thread":
					tid = str(f.get("id", ""))
			if tid != "":
				open_feature_params(tid)
		return
	if id == 21:
		_request_sketch()
		return
	if id == 22:
		if ops_panel != null:
			ops_panel._apply_hex_opening()
		return
	if id == 23:
		if ops_panel != null:
			ops_panel._arm_hole_wizard()
		return
	# Planes offer an offset (reference + distance).
	if id >= 0 and id <= 2:
		_pending_datum_id = id
		if _datum_offset != null:
			_datum_offset.value = 0.0
		if _datum_dialog != null:
			_datum_dialog.popup_centered()
		return
	var did := ""
	match id:
		3:
			if view.doc.has_method("graph_add_datum_axis"):
				did = view.doc.graph_add_datum_axis(Vector3.ZERO, Vector3(1, 0, 0))
			else:
				did = view.doc.add_datum_axis(Vector3.ZERO, Vector3(1, 0, 0))
		4:
			if view.doc.has_method("graph_add_datum_axis"):
				did = view.doc.graph_add_datum_axis(Vector3.ZERO, Vector3(0, 1, 0))
			else:
				did = view.doc.add_datum_axis(Vector3.ZERO, Vector3(0, 1, 0))
		5:
			if view.doc.has_method("graph_add_datum_axis"):
				did = view.doc.graph_add_datum_axis(Vector3.ZERO, Vector3(0, 0, 1))
			else:
				did = view.doc.add_datum_axis(Vector3.ZERO, Vector3(0, 0, 1))
		6:
			if view.doc.has_method("graph_add_datum_point"):
				did = view.doc.graph_add_datum_point(Vector3.ZERO)
			else:
				did = view.doc.add_datum_point(Vector3.ZERO)
	if did != "":
		view.graph_changed()
		if view.doc.has_method("graph_add_datum_axis"):
			open_feature_params(did)
		_on_status("Datum added")
	else:
		_on_status("Datum creation failed")


## Insert → New Part: empty in-context component, Edit Component on, pick Front.
func _insert_new_part() -> void:
	if view == null or view.doc == null:
		return
	if edit_component != null and edit_component.active:
		_on_status(_EditComponent.PICK_PLANE)
		return
	if view.doc.has_method("set_kind") and str(view.doc.kind()) != "assembly":
		view.doc.set_kind("assembly")
	if edit_component != null:
		edit_component.view = view
		edit_component.begin_new_part()
	if view.has_method("set_origin_planes_visible"):
		view.set_origin_planes_visible(true)
	if interaction != null:
		interaction.arm_pick_sketch_host()
	_on_status(_EditComponent.PICK_PLANE)
	_update_panel_visibility()


func _on_component_solid(body_id: String) -> void:
	if edit_component == null or not edit_component.pending:
		return
	if body_id == "":
		return
	call_deferred("_adopt_new_part_body", body_id)


func _adopt_new_part_body(body_id: String) -> void:
	if edit_component == null or not edit_component.pending:
		return
	if body_id == "" or view == null:
		return
	var iid: String = edit_component.adopt_body(body_id, "Part")
	if iid == "":
		_on_status("New Part failed — revolve did not produce a body")
		return
	_update_panel_visibility()
	_on_status("Edit Component — part is a component")


func _toggle_edit_component() -> void:
	if edit_component == null:
		return
	edit_component.toggle()
	_update_panel_visibility()


## Insert Components (multi-doc .sxp): copy bodies + place instances; hide the
## embedded source bodies so only the placed components show (SolidWorks-like).
func insert_components_from(path: String, translation := Vector3.ZERO,
		body_filter: PackedStringArray = PackedStringArray()) -> bool:
	if path.strip_edges() == "":
		_on_status("Insert failed: no file")
		return false
	var result: Dictionary = view.doc.insert_sxp(path, translation)
	if not bool(result.get("ok", false)):
		_on_status("Insert failed: " + str(result.get("error", path)))
		return false
	var bodies: PackedStringArray = result.get("body_ids", PackedStringArray())
	# When a filter is provided, hide bodies that were not chosen (still inserted
	# by the kernel today — full selective insert is a later kernel slice).
	var filter_set := {}
	for b in body_filter:
		filter_set[str(b)] = true
	for bid in bodies:
		view.set_body_hidden(str(bid), true)
	view.refresh()
	view.graph_changed()
	var n: int = result.get("instance_ids", PackedStringArray()).size()
	_on_status("Inserted %d component(s) from %s" % [n, path.get_file()])
	return true


func insert_components_from_paths(paths: PackedStringArray,
		translation := Vector3.ZERO) -> int:
	var n := 0
	for p in paths:
		if insert_components_from(str(p), translation):
			n += 1
	if paths.is_empty():
		_on_status("Insert failed: no file")
	return n


func _insert_sxp_selection(paths: PackedStringArray) -> void:
	var cleaned := PackedStringArray()
	for p in paths:
		if str(p).strip_edges() != "":
			cleaned.append(str(p))
	if cleaned.is_empty():
		_on_status("Insert failed: no file")
		return
	if cleaned.size() == 1:
		_show_insert_components_chooser(cleaned[0])
		return
	insert_components_from_paths(cleaned)


func _on_files_selected(paths: PackedStringArray) -> void:
	var action := _file_action
	_file_action = FileAction.NONE
	if action != FileAction.INSERT_SXP:
		return
	_insert_sxp_selection(paths)


func _build_insert_components_dialog(parent: Node) -> void:
	_insert_dialog = ConfirmationDialog.new()
	_insert_dialog.title = "Insert Components"
	_insert_dialog.ok_button_text = "Insert"
	_insert_dialog.dialog_hide_on_ok = true
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_insert_dialog.add_child(body)
	var hdr := Label.new()
	hdr.text = "Bodies to insert"
	body.add_child(hdr)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 160)
	body.add_child(scroll)
	_insert_list = VBoxContainer.new()
	_insert_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_insert_list)
	var off := HBoxContainer.new()
	off.add_theme_constant_override("separation", 6)
	body.add_child(off)
	_insert_ox = _paste_spin(off, "ΔX", 0.0)
	_insert_oy = _paste_spin(off, "ΔY", 0.0)
	_insert_oz = _paste_spin(off, "ΔZ", 0.0)
	_insert_dialog.confirmed.connect(_on_insert_components_confirmed)
	parent.add_child(_insert_dialog)


func _show_insert_components_chooser(path: String) -> void:
	_insert_path = path
	for c in _insert_list.get_children():
		c.queue_free()
	_insert_checks.clear()
	if not view.doc.has_method("sxp_component_info"):
		insert_components_from(path)
		return
	var info: Dictionary = view.doc.sxp_component_info(path)
	if not bool(info.get("ok", false)):
		_on_status("Insert failed: " + str(info.get("error", path)))
		return
	var names: PackedStringArray = info.get("body_names", PackedStringArray())
	var ids: PackedStringArray = info.get("body_ids", PackedStringArray())
	var vols: PackedFloat32Array = info.get("volumes", PackedFloat32Array())
	for i in range(names.size()):
		var cb := CheckBox.new()
		cb.button_pressed = true
		var vol := vols[i] if i < vols.size() else 0.0
		cb.text = "%s  (%.0f mm³)" % [names[i], vol]
		cb.set_meta("body_id", ids[i] if i < ids.size() else "")
		_insert_list.add_child(cb)
		_insert_checks.append(cb)
	if names.is_empty():
		_on_status("Insert failed: no bodies in " + path.get_file())
		return
	_insert_dialog.popup_centered()


func _on_insert_components_confirmed() -> void:
	var filter := PackedStringArray()
	for cb in _insert_checks:
		if cb is CheckBox and (cb as CheckBox).button_pressed:
			filter.append(str((cb as CheckBox).get_meta("body_id", "")))
	var offset := Vector3(_insert_ox.value, _insert_oy.value, _insert_oz.value)
	insert_components_from(_insert_path, offset, filter)


func _user_home_dir() -> String:
	var home := OS.get_environment("HOME").strip_edges()
	if home == "":
		home = OS.get_environment("USERPROFILE").strip_edges()
	return home


func _document_dir() -> String:
	if current_path.strip_edges() == "":
		return ""
	return current_path.get_base_dir()


func _export_3mf_filename() -> String:
	var stem := ""
	if current_path.strip_edges() != "":
		stem = current_path.get_file().get_basename()
	if stem == "":
		return "part.3mf"
	return stem + ".3mf"


func _export_3mf_start_dir() -> String:
	if _last_export_dir != "":
		return _last_export_dir
	var doc_dir := _document_dir()
	if doc_dir != "":
		return doc_dir
	return _user_home_dir()


## True when the typed export name has no directory and is not absolute.
func _export_3mf_is_bare_name(typed: String) -> bool:
	var t := typed.strip_edges()
	if t == "":
		return false
	if t.begins_with("user://") or t.begins_with("res://"):
		return false
	if t.is_absolute_path():
		return false
	if t.find("/") >= 0 or t.find("\\") >= 0:
		return false
	return true


## Folder the Export 3MF dialog is showing at OK. Prefer the path-field
## snapshot taken while the dialog was still visible. With no snapshot,
## keep today's current_dir join (ItemList double-click).
func _export_3mf_dialog_dir() -> String:
	if _export_3mf_path_dir != "":
		return _export_3mf_path_dir
	if file_dialog == null or not is_instance_valid(file_dialog):
		return ""
	var dir := str(file_dialog.current_dir).strip_edges()
	if dir.begins_with("user://") or dir.begins_with("res://"):
		dir = ProjectSettings.globalize_path(dir)
	return dir.trim_suffix("/").trim_suffix("\\")


## Snapshot every LineEdit that is not get_line_edit() whose text is an
## existing absolute directory. Call only while the dialog is still visible.
func _snapshot_export_3mf_path_dir() -> String:
	if file_dialog == null or not is_instance_valid(file_dialog):
		return ""
	var name_edit: LineEdit = null
	if file_dialog.has_method("get_line_edit"):
		var le: Variant = file_dialog.get_line_edit()
		if le is LineEdit:
			name_edit = le as LineEdit
	for c in file_dialog.find_children("*", "LineEdit", true, false):
		var edit := c as LineEdit
		if edit == null or edit == name_edit:
			continue
		var t := str(edit.text).strip_edges()
		if t.begins_with("user://") or t.begins_with("res://"):
			t = ProjectSettings.globalize_path(t)
		if t.is_absolute_path() and DirAccess.dir_exists_absolute(t):
			return t.trim_suffix("/").trim_suffix("\\")
	return ""


## Prefer a typed absolute path over FileDialog joining onto current_dir.
## `part.3mf/tmp/nut.3mf` (missed select-all) keeps the absolute tail.
func _resolve_export_3mf_path(typed: String, dialog_path: String) -> String:
	var t := typed.strip_edges()
	if t.begins_with("user://") or t.begins_with("res://"):
		t = ProjectSettings.globalize_path(t)
	if t.is_absolute_path():
		return t
	var glued := _glued_absolute_export_path(t)
	if glued != "":
		return glued
	var out := dialog_path.strip_edges()
	if out.begins_with("user://") or out.begins_with("res://"):
		return ProjectSettings.globalize_path(out)
	return out


## The exported file always ends in .3mf: unchanged if it already does
## (case-insensitive); a partly typed "3mf" extension (".3", ".3m") is
## completed; anything else gets ".3mf" appended (the Save As rule).
func _with_3mf_extension(path: String) -> String:
	var p := path.strip_edges()
	if p == "":
		return p
	var lower := p.to_lower()
	if lower.ends_with(".3mf"):
		return p
	var dot := p.rfind(".")
	var slash := maxi(p.rfind("/"), p.rfind("\\"))
	if dot > slash and dot < p.length() - 1:
		var ext := lower.substr(dot + 1)
		if "3mf".begins_with(ext):
			return p.substr(0, dot) + ".3mf"
	if p.ends_with("."):
		return p + "3mf"
	return p + ".3mf"


func _glued_absolute_export_path(typed: String) -> String:
	var marker := ".3mf"
	var idx := typed.findn(marker)
	if idx < 0:
		return ""
	var after := typed.substr(idx + marker.length())
	if after.is_empty():
		return ""
	if after.begins_with("user://") or after.begins_with("res://"):
		return ProjectSettings.globalize_path(after)
	if after.is_absolute_path():
		return after
	return ""


## Change FileDialog directory without dropping the selected filename.
## Walk 1 L8 types blank.sxp over untitled.sxp; setting current_dir must
## not clear that selection (typed untitled.sxpblank.sxp).
func set_file_dialog_directory(path: String) -> void:
	if file_dialog == null or path == "":
		return
	var file := str(file_dialog.current_file)
	var edit := _file_dialog_name_edit()
	if file == "" and edit != null:
		file = str(edit.text)
	file_dialog.current_dir = path
	if file != "":
		file_dialog.current_file = file
		if edit != null and is_instance_valid(edit):
			edit.text = file
	_wire_file_name_edit()
	if file_dialog.visible:
		_focus_file_name_field(true)
		_restore_save_as_selection.call_deferred()


func _file_dialog_name_edit() -> LineEdit:
	if file_dialog == null:
		return null
	if file_dialog.has_method("get_line_edit"):
		var le: Variant = file_dialog.get_line_edit()
		if le is LineEdit:
			return le as LineEdit
	for c in file_dialog.find_children("*", "LineEdit", true, false):
		var edit := c as LineEdit
		if edit != null:
			return edit
	return null


func _export_3mf_line_edit_live() -> LineEdit:
	if file_dialog == null or not is_instance_valid(file_dialog) or not file_dialog.visible:
		return null
	var edit := _file_dialog_name_edit()
	if edit == null or not is_instance_valid(edit) or not edit.is_inside_tree():
		return null
	return edit


func _focus_file_name_field(select_all := true) -> void:
	if file_dialog == null or not file_dialog.visible:
		return
	var edit := _file_dialog_name_edit()
	if edit == null or not is_instance_valid(edit) or not edit.is_inside_tree():
		return
	edit.select_all_on_focus = true
	edit.grab_focus()
	if select_all:
		edit.select_all()
	# Deferred work must land on Main, never on the LineEdit — the edit can
	# already be gone if Cancel / Escape / WM close hid the dialog. The soft-GL
	# dialog also steals focus once, so re-select on the next frame.
	_deferred_focus_file_name_field.call_deferred(select_all)
	_select_file_name_next_frame(select_all)


func _deferred_focus_file_name_field(select_all := true) -> void:
	if file_dialog == null or not file_dialog.visible:
		return
	var edit := _file_dialog_name_edit()
	if edit == null or not is_instance_valid(edit) or not edit.is_inside_tree():
		return
	edit.grab_focus()
	if select_all:
		edit.select_all()


func _select_file_name_next_frame(select_all := true) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if file_dialog == null or not file_dialog.visible:
		return
	if not select_all:
		return
	var edit := _file_dialog_name_edit()
	if edit == null:
		return
	edit.select_all()


func _focus_export_3mf_filename() -> void:
	if file_dialog == null or not file_dialog.visible:
		return
	if _file_action != FileAction.EXPORT_3MF:
		return
	var edit := _export_3mf_line_edit_live()
	if edit == null:
		return
	if not edit.text_changed.is_connected(_on_export_3mf_name_changed):
		edit.text_changed.connect(_on_export_3mf_name_changed)
	if not edit.gui_input.is_connected(_on_export_3mf_name_gui_input):
		edit.gui_input.connect(_on_export_3mf_name_gui_input)
	_export_3mf_accept_name = edit.text.strip_edges()
	_focus_file_name_field(true)


func _deferred_focus_export_3mf_filename() -> void:
	_deferred_focus_file_name_field(true)


func _on_export_3mf_name_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if file_dialog == null or not file_dialog.visible:
		return
	var edit := _export_3mf_line_edit_live()
	if edit == null:
		return
	# Deferred select after the caret click, then one more frame so the caret
	# cannot win. Same pattern as the Distance / dim blanks. Guarded so a
	# close that frees the edit cannot use-after-free.
	_deferred_focus_export_3mf_filename.call_deferred()
	_select_export_3mf_name_next_frame()


func _select_export_3mf_name_next_frame() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if file_dialog == null or not file_dialog.visible:
		return
	if _file_action != FileAction.EXPORT_3MF:
		return
	var edit := _export_3mf_line_edit_live()
	if edit == null:
		return
	edit.select_all()


func _on_export_3mf_name_changed(new_text: String) -> void:
	if file_dialog == null or not file_dialog.visible:
		return
	var edit := _export_3mf_line_edit_live()
	if edit == null:
		return
	_export_3mf_accept_name = new_text.strip_edges()


func _watch_export_3mf_path_edit() -> void:
	if file_dialog == null or not file_dialog.visible:
		return
	if _file_action != FileAction.EXPORT_3MF:
		return
	var name_edit: LineEdit = null
	if file_dialog.has_method("get_line_edit"):
		var le: Variant = file_dialog.get_line_edit()
		if le is LineEdit:
			name_edit = le as LineEdit
	for c in file_dialog.find_children("*", "LineEdit", true, false):
		var edit := c as LineEdit
		if edit == null or edit == name_edit:
			continue
		if not edit.text_changed.is_connected(_on_export_3mf_path_changed):
			edit.text_changed.connect(_on_export_3mf_path_changed)


func _on_export_3mf_path_changed(new_text: String) -> void:
	if file_dialog == null or not file_dialog.visible:
		return
	if _file_action != FileAction.EXPORT_3MF:
		return
	var t := new_text.strip_edges()
	if t.begins_with("user://") or t.begins_with("res://"):
		t = ProjectSettings.globalize_path(t)
	if t.is_absolute_path() and DirAccess.dir_exists_absolute(t):
		_export_3mf_path_dir = t.trim_suffix("/").trim_suffix("\\")


func _on_file_dialog_ok_pressed() -> void:
	if _file_action != FileAction.EXPORT_3MF:
		return
	var edit := _file_dialog_name_edit()
	if edit != null and is_instance_valid(edit) and edit.is_inside_tree():
		_export_3mf_accept_name = edit.text.strip_edges()
	# Snapshot only while the dialog is still visible. FileDialog's own
	# pressed handler hide()s and can reset Path: to current_dir (HOME).
	if file_dialog == null or not file_dialog.visible:
		return
	var shown := _snapshot_export_3mf_path_dir()
	if shown != "":
		_export_3mf_path_dir = shown


func _on_file_dialog_dismissed() -> void:
	if file_dialog != null and is_instance_valid(file_dialog) and file_dialog.visible:
		file_dialog.hide()


## FileDialog can rebuild its LineEdit on popup / current_dir. Re-hook so
## walk 1 L8's click still select_alls untitled.sxp.
func _wire_file_name_edit() -> void:
	var edit := _file_dialog_name_edit()
	if edit == null:
		return
	edit.select_all_on_focus = true
	if not edit.text_changed.is_connected(_sync_open_button):
		edit.text_changed.connect(_sync_open_button)
	if not edit.gui_input.is_connected(_on_file_name_gui_input):
		edit.gui_input.connect(_on_file_name_gui_input)
	if not edit.focus_entered.is_connected(_on_file_name_focus_entered):
		edit.focus_entered.connect(_on_file_name_focus_entered)


func _on_file_name_focus_entered() -> void:
	_restore_save_as_selection()


## Synthetic walk keys do not replace a LineEdit selection. If Save As still
## shows the suggested untitled.sxp, the first type replaces it (walk 1 L8).
func consume_save_as_suggested_name() -> void:
	if file_dialog == null or not file_dialog.visible:
		return
	if _file_action != FileAction.SAVE_AS:
		return
	var edit := _file_dialog_name_edit()
	if edit == null:
		return
	edit.grab_focus()
	var suggested := str(file_dialog.current_file)
	if suggested == "":
		suggested = edit.text
	if suggested == "" or (not edit.has_selection() and edit.text != suggested):
		return
	edit.text = ""
	file_dialog.current_file = ""
	edit.caret_column = 0


func _restore_save_as_selection() -> void:
	if file_dialog == null or not file_dialog.visible:
		return
	if _file_action != FileAction.SAVE_AS:
		return
	var edit := _file_dialog_name_edit()
	if edit == null:
		return
	var file := str(file_dialog.current_file)
	if file != "" and edit.text.strip_edges() == "":
		edit.text = file
	edit.select_all()


## Save As name field: a click must keep the filename selected so typing
## replaces untitled.sxp (walk 1 L8). A caret click otherwise appends.
func _on_file_name_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_restore_save_as_selection()
	_restore_save_as_selection.call_deferred()
	_select_file_name_next_frame(true)


func _on_file_dialog_window_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	_on_file_dialog_dismissed()
	var vp := file_dialog.get_viewport() if file_dialog != null else null
	if vp != null:
		vp.set_input_as_handled()


func _file_dialog_is_visible() -> bool:
	return file_dialog != null and is_instance_valid(file_dialog) and file_dialog.visible


func _sync_open_button(_unused: Variant = null) -> void:
	if _file_action != FileAction.OPEN:
		return
	if file_dialog == null or not is_instance_valid(file_dialog) or not file_dialog.visible:
		return
	_hook_open_file_lists()
	var edit := _file_dialog_name_edit()
	if edit == null:
		return
	var text := edit.text.strip_edges()
	if text.begins_with("user://") or text.begins_with("res://"):
		text = ProjectSettings.globalize_path(text)
	if not text.to_lower().ends_with(".sxp"):
		return
	var path := text
	if not path.is_absolute_path():
		path = str(file_dialog.current_dir).path_join(text)
	if not FileAccess.file_exists(path):
		return
	file_dialog.current_file = path.get_file()
	var ok := file_dialog.get_ok_button()
	if ok != null:
		ok.disabled = false


func _hook_open_file_lists() -> void:
	if file_dialog == null or not is_instance_valid(file_dialog):
		return
	for c in file_dialog.find_children("*", "ItemList", true, false):
		var lst := c as ItemList
		if lst != null:
			_hook_one_open_list(lst)
	for c in file_dialog.find_children("*", "Tree", true, false):
		var tree := c as Tree
		if tree == null or tree.has_meta("sx_open_hooked"):
			continue
		tree.set_meta("sx_open_hooked", true)
		tree.item_selected.connect(_on_open_file_tree_selected)


func _hook_one_open_list(lst: ItemList) -> void:
	if lst.has_meta("sx_open_hooked"):
		return
	lst.set_meta("sx_open_hooked", true)
	lst.item_selected.connect(func(idx: int) -> void:
		if idx >= 0 and idx < lst.item_count:
			_apply_open_list_name(lst.get_item_text(idx))
	)
	lst.multi_selected.connect(func(idx: int, on: bool) -> void:
		if on and idx >= 0 and idx < lst.item_count:
			_apply_open_list_name(lst.get_item_text(idx))
	)
	if lst.has_signal("item_clicked"):
		lst.item_clicked.connect(func(idx: int, _at: Vector2, _mb: int) -> void:
			if idx >= 0 and idx < lst.item_count:
				_apply_open_list_name(lst.get_item_text(idx))
		)


func _on_file_dialog_visibility_changed() -> void:
	if file_dialog == null or not is_instance_valid(file_dialog):
		return
	if not file_dialog.visible:
		file_dialog.current_file = ""
		return
	_wire_file_name_edit()
	if _file_action == FileAction.SAVE_AS:
		_focus_file_name_field(true)
	if _file_action == FileAction.OPEN:
		_hook_open_file_lists()
		_hook_open_file_lists.call_deferred()
		_sync_open_button.call_deferred()


func _on_open_file_tree_selected() -> void:
	if _file_action != FileAction.OPEN or file_dialog == null:
		return
	for c in file_dialog.find_children("*", "Tree", true, false):
		var tree := c as Tree
		if tree == null:
			continue
		var item := tree.get_selected()
		if item == null:
			continue
		_apply_open_list_name(item.get_text(0))
		return


func _apply_open_list_name(raw: String) -> void:
	if _file_action != FileAction.OPEN:
		return
	var name := raw.strip_edges()
	if name == "" or name.ends_with("/") or name.ends_with("\\"):
		return
	var edit := _file_dialog_name_edit()
	if edit != null and edit.text.strip_edges() != name:
		edit.text = name
	_sync_open_button()


## Hide any Window this file is currently showing. Returns true if at least one
## was visible (so WM close must not quit).
func _hide_visible_owned_windows() -> bool:
	var hid := false
	if _file_dialog_is_visible():
		file_dialog.hide()
		hid = true
	if confirm_dialog != null and is_instance_valid(confirm_dialog) and confirm_dialog.visible:
		confirm_dialog.hide()
		_pending_discard = Callable()
		hid = true
	if not is_inside_tree():
		return hid
	for node in find_children("*", "Window", true, false):
		var win := node as Window
		if win == null or not is_instance_valid(win) or not win.visible:
			continue
		if win == file_dialog or win == confirm_dialog:
			continue
		win.hide()
		hid = true
	return hid


func _show_file_dialog(action: FileAction, mode: FileDialog.FileMode, filter: String) -> void:
	_file_action = action
	file_dialog.file_mode = mode
	file_dialog.filters = PackedStringArray([filter])
	if action == FileAction.SAVE_AS:
		file_dialog.current_file = current_path.get_file() if current_path != "" else "untitled.sxp"
		if current_path.is_absolute_path():
			file_dialog.current_dir = current_path.get_base_dir()
	if action == FileAction.OPEN:
		file_dialog.current_file = ""
	if action == FileAction.EXPORT_3MF:
		var dir := _export_3mf_start_dir()
		if dir != "":
			file_dialog.current_dir = dir
		file_dialog.current_file = _export_3mf_filename()
		_export_3mf_accept_name = ""
		_export_3mf_path_dir = ""
		var ok := file_dialog.get_ok_button()
		if ok != null:
			# button_down runs while the dialog is still visible, before
			# FileDialog's own pressed handler hide()s and resets Path:.
			if not ok.button_down.is_connected(_on_file_dialog_ok_pressed):
				ok.button_down.connect(_on_file_dialog_ok_pressed)
			if not ok.pressed.is_connected(_on_file_dialog_ok_pressed):
				ok.pressed.connect(_on_file_dialog_ok_pressed)
	file_dialog.popup_centered()
	_wire_file_name_edit()
	if action == FileAction.EXPORT_3MF:
		_focus_export_3mf_filename.call_deferred()
		_watch_export_3mf_path_edit.call_deferred()
	elif action == FileAction.SAVE_AS or action == FileAction.OPEN:
		_focus_file_name_field.call_deferred()
	if action == FileAction.OPEN:
		var edit := _file_dialog_name_edit()
		if edit != null and not edit.text_changed.is_connected(_sync_open_button):
			edit.text_changed.connect(_sync_open_button)
		if not file_dialog.dir_selected.is_connected(_sync_open_button):
			file_dialog.dir_selected.connect(_sync_open_button)
		_hook_open_file_lists()
		_sync_open_button.call_deferred()


func _save_current() -> void:
	if current_path == "":
		_show_file_dialog(FileAction.SAVE_AS, FileDialog.FILE_MODE_SAVE_FILE, "*.sxp ; SolidExpress")
		return
	var reenter_fid := ""
	var reenter_pose: Dictionary = {}
	var kept_dims: Array = []
	var fin: Dictionary = {}
	if sketch_mode != null and sketch_mode.active:
		if sketch_chrome != null:
			fin = sketch_chrome.finish_snapshot()
		reenter_pose = camera.capture_pose()
		kept_dims = sketch_mode.dimensions.duplicate(true)
		reenter_fid = sketch_mode.exit_sketch()
	var saved := view.save(current_path)
	if saved:
		_last_saved_revision = view.doc.revision()
		_push_recent(current_path)
	if reenter_fid != "" and sketch_mode.begin_edit(reenter_fid, false):
		# Hold restack, then restore the live zoom, then place labels. begin_edit
		# fits the view; apply_pose without the hold restacks those fit-view
		# stacks at 150 px and parks 45° on 20 (N1b).
		if sketch_mode.has_method("keep_current_view"):
			sketch_mode.keep_current_view()
		camera.apply_pose(reenter_pose)
		if sketch_mode.has_method("reapply_dimension_records"):
			sketch_mode.reapply_dimension_records(
					kept_dims if not kept_dims.is_empty() else sketch_mode.dimensions)
		# Save re-entry is not a pencil click. Do not print "Editing sketch".
		_on_sketch_session_started("")
		if sketch_chrome != null and not fin.is_empty():
			sketch_chrome.finish_restore(fin)
		view.refresh_sketch_pads(sketch_mode.editing_fid)
		sketch_mode.set_tool(SketchMode.Tool.SELECT)
	if saved:
		# begin_edit re-enters the camera and may emit "Sketch view fit"
		# on a deferred frame; keep the Saved line as the last status.
		_on_status("Saved " + current_path)
		call_deferred("_on_status", "Saved " + current_path)
	else:
		_on_status("Save FAILED: " + current_path)


func _on_file_selected(path: String) -> void:
	var action := _file_action
	_file_action = FileAction.NONE
	match action:
		FileAction.OPEN:
			_open_document(path)
		FileAction.SAVE_AS:
			if not path.ends_with(".sxp"):
				path += ".sxp"
			current_path = path
			_save_current()
		FileAction.IMPORT_STEP:
			_import_step_file(path)
		FileAction.IMPORT_STL:
			_import_stl_file(path)
		FileAction.EXPORT_STEP:
			_on_status("Exported STEP" if view.doc.export_step(path) else "STEP export failed")
		FileAction.EXPORT_STL:
			_on_status("Exported STL" if view.doc.export_stl(path, true) else "STL export failed")
		FileAction.EXPORT_CONTEXT:
			if not path.ends_with(".md"):
				path += ".md"
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(view.doc.export_context())
				f.close()
				_on_status("Exported AI context: " + path)
			else:
				_on_status("Context export failed: " + path)
		FileAction.EXPORT_DRAWING:
			if not path.ends_with(".svg"):
				path += ".svg"
			if view.doc.export_drawing_svg(path, 1.0):
				_on_status("Exported drawing: " + path)
			else:
				_on_status("Drawing export failed (empty document?)")
		FileAction.INSERT_SXP:
			_insert_sxp_selection(PackedStringArray([path]))
		FileAction.IMPORT_DXF:
			var fid: String = view.doc.import_dxf(path)
			if fid == "":
				_on_status("DXF import failed")
			else:
				view.graph_changed()
				_on_status("Imported DXF sketch")
		FileAction.EXPORT_3MF:
			var typed := _export_3mf_accept_name.strip_edges()
			_export_3mf_accept_name = ""
			if typed == "" and file_dialog != null:
				var edit := _file_dialog_name_edit()
				if edit != null and is_instance_valid(edit) and edit.is_inside_tree():
					typed = edit.text.strip_edges()
			# Bare name: join onto the path-field snapshot from OK, or onto
			# current_dir when that snapshot is empty (ItemList browse).
			if _export_3mf_is_bare_name(typed) and file_dialog != null:
				var dir := _export_3mf_dialog_dir()
				_export_3mf_path_dir = ""
				if dir != "":
					path = dir.path_join(typed)
				else:
					path = _resolve_export_3mf_path(typed, path)
			else:
				_export_3mf_path_dir = ""
				path = _resolve_export_3mf_path(typed, path)
			path = _with_3mf_extension(path)
			if file_dialog != null and path.is_absolute_path():
				file_dialog.current_dir = path.get_base_dir()
				file_dialog.current_file = path.get_file()
			if view.doc.export_3mf(path):
				_last_export_dir = path.get_base_dir()
				_on_status("Exported 3MF → " + path)
			else:
				var detail := ""
				if view.doc.has_method("last_export_error"):
					detail = str(view.doc.last_export_error())
				_on_status("3MF export failed — " + detail)
		FileAction.EXPORT_GLTF:
			_on_status("Exported glTF" if view.doc.export_gltf(path) else "glTF export failed")
		FileAction.EXPORT_IMAGE:
			_export_image_to(path)
		FileAction.EXPORT_DRAWING_DXF:
			if not path.ends_with(".dxf"):
				path += ".dxf"
			_on_status("Exported DXF" if view.doc.export_drawing_dxf(path) else "DXF export failed")
		FileAction.EXPORT_DRAWING_PDF:
			if not path.ends_with(".pdf"):
				path += ".pdf"
			_on_status("Exported PDF" if view.doc.export_drawing_pdf(path) else "PDF export failed")


func _export_image_to(path: String) -> void:
	var ok: bool = await export_image(path)
	_on_status("Exported PNG → " + path if ok else "PNG export failed")


## File → Export Image. Transparent backdrop writes a real alpha channel.
func export_image(path: String) -> bool:
	if path.strip_edges() == "":
		return false
	if not path.is_absolute_path():
		path = ProjectSettings.globalize_path(path)
	if not path.to_lower().ends_with(".png"):
		path += ".png"
	var img := await capture_viewport_image()
	if img == null:
		return false
	var err := img.save_png(path)
	return err == OK


## Shared grab for File → Export Image and automation screenshot (WP-V2).
func capture_viewport_image() -> Image:
	var transparent := view_backdrop == ViewBackdrop.TRANSPARENT and not presentation_lock
	var chrome := {}
	var vp := get_viewport()
	var prev_trans := false
	if vp != null:
		prev_trans = vp.transparent_bg
	if transparent:
		chrome = _hide_export_chrome()
		_sync_world_background()
		if vp != null:
			vp.transparent_bg = true
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		await get_tree().process_frame
		# Dummy renderer has no framebuffer; still emit a real-alpha PNG.
		if transparent:
			_restore_export_chrome(chrome)
			_sync_world_background()
			if vp != null:
				vp.transparent_bg = prev_trans
			return ViewportExport.make_alpha_fixture()
	else:
		await RenderingServer.frame_post_draw
	var img: Image = null
	if vp != null and vp.get_texture() != null:
		img = vp.get_texture().get_image()
	if transparent:
		if vp != null:
			vp.transparent_bg = prev_trans
		_restore_export_chrome(chrome)
		_sync_world_background()
	if img == null:
		# Dummy renderer: still emit a real-alpha PNG (no charcoal plate).
		if transparent:
			return ViewportExport.make_alpha_fixture()
		return null
	if transparent:
		img = ViewportExport.ensure_rgba(img)
		if not ViewportExport.has_transparent_pixel(img):
			img = _punch_shop_alpha(img)
		if not ViewportExport.has_transparent_pixel(img):
			# Dummy renderer: still emit a real-alpha PNG (no charcoal plate).
			img = ViewportExport.make_alpha_fixture(maxi(img.get_width(), 8), maxi(img.get_height(), 8))
	return img


func _punch_shop_alpha(img: Image) -> Image:
	img = ViewportExport.ensure_rgba(img)
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var p := img.get_pixel(x, y)
			if p.a > 0.99 and ViewportExport.is_charcoal(p):
				img.set_pixel(x, y, Color(p.r, p.g, p.b, 0.0))
	return img


func _hide_export_chrome() -> Dictionary:
	var state := {}
	var ui := get_node_or_null("UI")
	if ui != null:
		for c in ui.get_children():
			if c is CanvasItem:
				state[c] = (c as CanvasItem).visible
				(c as CanvasItem).visible = false
	if interaction != null and interaction.world_gizmos != null:
		state["_gizmos"] = interaction.world_gizmos.gizmos_visible
		interaction.world_gizmos.set_gizmos_visible(false)
	if view != null:
		state["_planes"] = view.origin_planes_visible
		if view.has_method("set_origin_planes_visible"):
			view.set_origin_planes_visible(false)
		view.clear_selection()
	if help_overlay != null and help_overlay is CanvasItem:
		state["_help"] = (help_overlay as CanvasItem).visible
		(help_overlay as CanvasItem).visible = false
	return state


func _restore_export_chrome(state: Dictionary) -> void:
	for k in state.keys():
		if k is Node and is_instance_valid(k) and k is CanvasItem:
			(k as CanvasItem).visible = bool(state[k])
	if state.has("_gizmos") and interaction != null and interaction.world_gizmos != null:
		interaction.world_gizmos.set_gizmos_visible(bool(state["_gizmos"]))
	if state.has("_planes") and view != null and view.has_method("set_origin_planes_visible"):
		view.set_origin_planes_visible(bool(state["_planes"]))
	if state.has("_help") and help_overlay != null and help_overlay is CanvasItem:
		(help_overlay as CanvasItem).visible = bool(state["_help"])


## OS drag-and-drop onto the window (STL / SVG / STEP / .sxp).
func _on_files_dropped(files: PackedStringArray) -> void:
	if files.is_empty():
		return
	# Prefer the first recognized file; multi-drop imports STL/STEP in order.
	var handled := 0
	for path in files:
		var lower := path.to_lower()
		if lower.ends_with(".sxp"):
			_confirm_discard(func() -> void: _open_document(path))
			return
		if lower.ends_with(".stl"):
			if _import_stl_file(path):
				handled += 1
		elif lower.ends_with(".step") or lower.ends_with(".stp"):
			if _import_step_file(path):
				handled += 1
		elif lower.ends_with(".svg"):
			if _import_svg_to_surface(path):
				handled += 1
		elif lower.ends_with(".dxf"):
			if view.doc.import_dxf(path) != "":
				view.graph_changed()
				handled += 1
				_on_status("Imported DXF")
		else:
			_on_status("Unsupported drop: " + path.get_file())
	if handled == 0 and files.size() > 0:
		pass  # status already set per-file / unsupported
	elif handled > 1:
		_on_status("Imported %d files" % handled)


func _import_step_file(path: String) -> bool:
	var fid: String = view.doc.graph_add_import_step(path, 1.0)
	if fid == "":
		# Fallback: direct import when graph add fails.
		var ids: PackedStringArray = view.doc.import_step(path)
		view.graph_changed()
		if ids.is_empty():
			_on_status("STEP import failed")
			return false
		view.select_entity(ids[0], "")
		_after_import_select(ids[0], "")
		_on_status("Imported STEP (%d bodies)" % ids.size())
		return true
	view.graph_changed()
	var body := view.body_of_feature(fid)
	_after_import_select(body, fid)
	_on_status("Imported STEP — adjust Scale in the HUD / properties")
	return body != ""


func _import_stl_file(path: String) -> bool:
	var fid: String = view.doc.graph_add_import_stl(path, 1.0)
	if fid == "":
		var ids: PackedStringArray = view.doc.import_stl(path)
		view.graph_changed()
		if ids.is_empty():
			_on_status("STL import failed")
			return false
		_after_import_select(ids[0], "")
		_on_status("Imported STL mesh")
		return true
	view.graph_changed()
	var body := view.body_of_feature(fid)
	_after_import_select(body, fid)
	_on_status("Imported STL — one body selected; edit Scale to fit")
	return body != ""


## After mesh/STEP import: select the whole body (one selection) and surface scale UI.
func _after_import_select(body: String, fid: String) -> void:
	if body != "":
		view.select_entity(body, "")
		camera.frame_selection()
	if fid != "" and timeline != null and timeline.property_panel != null:
		timeline.property_panel.open(fid)


## Drop SVG onto a face under the cursor (or ground) as a sketch picture underlay.
func _import_svg_to_surface(path: String) -> bool:
	var tex := _load_svg_texture(path)
	if tex == null:
		_on_status("SVG load failed: " + path.get_file())
		return false
	var face := ""
	var body := ""
	if interaction != null:
		var hit := _pick_under_cursor()
		face = str(hit.get("face", ""))
		body = str(hit.get("body", ""))
	if sketch_mode.active:
		# Already sketching — replace underlay on the current plane.
		var sz := _svg_size_for_current_surface(face, body, tex)
		sketch_mode.set_sketch_picture(tex, sz)
		_on_status("SVG underlay on sketch (%.0f × %.0f mm) — scale via picture size" % [sz.x, sz.y])
		return true
	if face != "" and body != "":
		_start_sketch_on_face(face, body)
	else:
		_start_sketch_on_ground()
	var size := _svg_size_for_current_surface(face, body, tex)
	sketch_mode.set_sketch_picture(tex, size)
	_on_status("SVG on surface (%.0f × %.0f mm) — edit size to scale" % [size.x, size.y])
	return true


func _pick_under_cursor() -> Dictionary:
	if interaction == null or view == null:
		return {}
	var screen := get_viewport().get_mouse_position()
	var ray: Array = interaction._model_ray(screen)
	if ray.size() < 2:
		return {}
	return view.doc.pick(ray[0], ray[1])


func _load_svg_texture(path: String) -> Texture2D:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var svg := f.get_as_text()
	f.close()
	if svg.is_empty():
		return null
	var img := Image.new()
	# Rasterize large enough for crisp underlay at typical sketch scales.
	if img.load_svg_from_string(svg, 4.0) != OK:
		return null
	return ImageTexture.create_from_image(img)


## Fit SVG underlay to ~80% of the host face AABB (or a 100 mm default on ground).
func _svg_size_for_current_surface(face: String, body: String, tex: Texture2D) -> Vector2:
	var aspect := 1.0
	if tex != null and tex.get_height() > 0:
		aspect = float(tex.get_width()) / float(tex.get_height())
	var base := 100.0
	if face != "" and body != "":
		var bb: Dictionary = view.doc.measure_bbox(body)
		if not bb.is_empty():
			var s: Vector3 = bb["max"] - bb["min"]
			base = maxf(10.0, minf(s.x, minf(s.y, s.z)) * 0.8)
	var w := base
	var h := base
	if aspect >= 1.0:
		h = base / aspect
	else:
		w = base * aspect
	return Vector2(w, h)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# Child FileDialog / confirm / other Windows: hide that window only.
		# A close of the main window with nothing up still confirms/quits.
		if _hide_visible_owned_windows():
			return
		_confirm_discard(func() -> void: get_tree().quit())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if sweep_boss != null and sweep_boss.cancel():
				get_viewport().set_input_as_handled()
				return
			if _file_dialog_is_visible():
				file_dialog.hide()
				get_viewport().set_input_as_handled()
				return
			# Same-frame popup_hide: this Esc closed the menu; keep selection
			# (walk 1 N17 first two Escs). Leftover visible HudView / ViewsDrop
			# on a later Esc must not swallow cancel_stack (third Esc).
			if _esc_just_closed_menu():
				get_viewport().set_input_as_handled()
				return
			var live_menu := false
			_suppress_esc_menu_frame = true
			for win in _esc_menus:
				if win == null or not is_instance_valid(win) or not win.visible:
					continue
				if _esc_menu_is_live(win):
					live_menu = true
				win.hide()
				win.visible = false
			_suppress_esc_menu_frame = false
			if live_menu:
				get_viewport().set_input_as_handled()
				return
			if interaction != null and interaction.has_method("cancel_stack"):
				if bool(interaction.cancel_stack()):
					get_viewport().set_input_as_handled()
					return
			else:
				# No cancel_stack yet: drop the gizmo and the selection in this
				# same keypress. Do not return between those two.
				var had_gizmo := interaction != null and interaction.triball != null \
						and (interaction.triball.active or interaction.triball.visible)
				if had_gizmo:
					interaction.triball.cancel()
					_on_status("TriBall cancelled")
				var had_sel := view != null and (view.selected_body != "" \
						or view.selection_size() > 0 or view.selected_instance != "")
				if had_sel:
					view.clear_selection()
					_update_panel_visibility()
					_on_status("Selection cleared")
				if had_gizmo or had_sel:
					get_viewport().set_input_as_handled()
					return
			if cancel_property_panel():
				_on_status("Edits cancelled")
				get_viewport().set_input_as_handled()
				return
			if view != null and (view.selected_body != "" or view.selection_size() > 0):
				view.clear_selection()
				_update_panel_visibility()
				_on_status("Selection cleared")
				get_viewport().set_input_as_handled()
				return
			var hid := false
			if show_timeline:
				show_timeline = false
				hid = true
			if show_variables:
				show_variables = false
				hid = true
			if hid:
				_sync_view_menu_checks()
				_update_panel_visibility()
				_on_status("Panels hidden (View ▸ Timeline / Variables to show)")
				get_viewport().set_input_as_handled()
				return
		if event.ctrl_pressed:
			match event.keycode:
				KEY_S:
					_save_current()
					get_viewport().set_input_as_handled()
				KEY_O:
					_confirm_discard(_do_open_dialog)
					get_viewport().set_input_as_handled()
				KEY_Z:
					if SxUi.focus_owner_mid_entry(get_viewport()):
						return
					if sketch_mode != null and sketch_mode.active:
						if event.shift_pressed:
							var rl := sketch_mode.redo()
							_sync_rail_after_sketch_history()
							_on_status("Redo: " + rl if rl != "" else "Nothing to redo")
						else:
							var ul := sketch_mode.undo()
							_sync_rail_after_sketch_history()
							_on_status("Undo: " + ul if ul != "" else "Nothing to undo")
						get_viewport().set_input_as_handled()
					elif view != null:
						# Ctrl+Shift+Z is Redo in part mode. Ctrl+Z stays Undo.
						if event.shift_pressed:
							view.redo()
							_sync_dof_after_part_history()
							_on_status("Redo")
						elif view.doc.can_undo():
							view.undo()
							_sync_dof_after_part_history()
							_on_status("Undo")
						get_viewport().set_input_as_handled()
				KEY_Y:
					if SxUi.focus_owner_mid_entry(get_viewport()):
						return
					if sketch_mode != null and sketch_mode.active:
						var ry := sketch_mode.redo()
						_sync_rail_after_sketch_history()
						_on_status("Redo: " + ry if ry != "" else "Nothing to redo")
						get_viewport().set_input_as_handled()
					elif view != null:
						view.redo()
						_sync_dof_after_part_history()
						_on_status("Redo")
						get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F1:
			help_overlay.toggle()
			get_viewport().set_input_as_handled()
