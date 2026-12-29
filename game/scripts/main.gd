# Application composition root: 3D world (camera, light, grid, DocumentView)
# inside a Z-up ModelSpace) plus the 2D UI shell (palette, card panel, status
# bar). Phase 1 drag-and-drop experience.
class_name Main
extends Node3D

const _CamRail := preload("res://scripts/cam_rail.gd")
const _SimRail := preload("res://scripts/sim_rail.gd")
const _SimOverlay := preload("res://scripts/sim_overlay.gd")
const _SimPhysics := preload("res://scripts/sim_physics.gd")
const _PrintStrip := preload("res://scripts/print_strip.gd")
const ChromeDock := preload("res://scripts/chrome_dock.gd")
const PanelLayout := preload("res://scripts/panel_layout.gd")
const _EditComponent := preload("res://scripts/edit_component.gd")
const ViewportExport := preload("res://scripts/viewport_export.gd")

var model_space: Node3D:
	get:
		return _ensure_ui_build().model_space
	set(v):
		_ensure_ui_build().model_space = v
var view: DocumentView
var camera: OrbitCamera
var view_framing: ViewFraming
var interaction: ViewportInteraction
var command_bus: CommandBus
var file_dialogs: MainFileDialogs
var sketch_host: MainSketchHost
var world_builder: WorldEnvironmentBuilder
var ui_build: MainUiBuild
var film_hooks
## Canyon HDRI world env; section mode swaps to a flat clear color.
var _world_env: WorldEnvironment
var bed_ghost: PrintBedGhost
var card_panel: RichTextLabel
var card_box: PanelContainer
var status_label: Label:
	get:
		return _ensure_ui_build().status_label
	set(v):
		_ensure_ui_build().status_label = v
var show_variables := false  # View-menu toggle (default off — plate stays clear)
var customize_mode := false
var customize_model_path := ""
var show_timeline := false  # View-menu toggle ONLY — never auto-show on feature create
var show_scenic_bg := false  # Canyon HDRI; default flat for readable cuts
## View → Shop / Scenic / Solid… / Transparent (VS #11).
enum ViewBackdrop { SHOP, SCENIC, SOLID, TRANSPARENT }
var view_backdrop: ViewBackdrop = ViewBackdrop.SHOP
var solid_backdrop_color:
	get:
		return _ensure_ui_build().solid_backdrop_color
	set(v):
		_ensure_ui_build().solid_backdrop_color = v
var _solid_color_dialog: ConfirmationDialog:
	get:
		return _ensure_ui_build()._solid_color_dialog
	set(v):
		_ensure_ui_build()._solid_color_dialog = v
var _solid_picker: ColorPicker:
	get:
		return _ensure_ui_build()._solid_picker
	set(v):
		_ensure_ui_build()._solid_picker = v
## Films set this so View → Scenic cannot flip the locked flat background.
var presentation_lock := false
var show_temp_axes := true
var _view_popup: PopupMenu
var autosave_timer: Timer:
	get:
		return _ensure_file_dialogs().autosave_timer
	set(v):
		_ensure_file_dialogs().autosave_timer = v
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
var voice_capture: VoiceCapture:
	get:
		return _ensure_ui_build().voice_capture
	set(v):
		_ensure_ui_build().voice_capture = v
var voice_executor: VoiceExecutor:
	get:
		return _ensure_ui_build().voice_executor
	set(v):
		_ensure_ui_build().voice_executor = v
var variables_panel: VariablesPanel
var ops_panel: OpsPanel
var assembly_panel: AssemblyPanel
var view_hud: ViewHud
var drawing_sheet: DrawingSheet
var sheet_metal_view: SheetMetalView
var print_strip
var cam_rail
var sim_rail
var sim_overlay
var sim_physics
var sim_badge: Label
var palette: PanelContainer
var top_chrome: Control
var left_stack: VBoxContainer
## Owns Timeline / Assembly / ViewHud stacking so no two floating panels overlap.
var panel_layout: PanelLayout
var _rail_extrude: Button:
	get:
		return _ensure_ui_build()._rail_extrude
	set(v):
		_ensure_ui_build()._rail_extrude = v
var _rail_revolve: Button:
	get:
		return _ensure_ui_build()._rail_revolve
	set(v):
		_ensure_ui_build()._rail_revolve = v
var _rail_sweep: Button:
	get:
		return _ensure_ui_build()._rail_sweep
	set(v):
		_ensure_ui_build()._rail_sweep = v
var _rail_loft: Button:
	get:
		return _ensure_ui_build()._rail_loft
	set(v):
		_ensure_ui_build()._rail_loft = v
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
var _last_export_dir: String:
	get:
		return _ensure_file_dialogs()._last_export_dir
	set(v):
		_ensure_file_dialogs()._last_export_dir = v
enum FileAction { NONE, OPEN, SAVE_AS, IMPORT_STEP, IMPORT_STL, EXPORT_STEP, EXPORT_STL, EXPORT_CONTEXT, EXPORT_DRAWING, INSERT_SXP, IMPORT_DXF, EXPORT_3MF, EXPORT_GLTF, EXPORT_DRAWING_DXF, EXPORT_DRAWING_PDF, OPEN_IN_SLICER, EXPORT_IMAGE }
enum WorkMode { MODEL, DRAW, SHEET, FORM, CAM, SIM, PRINT }
var _file_action: FileAction = FileAction.NONE
var _pending_discard: Callable = Callable()
var _file_popup: PopupMenu
var _mode_popup: PopupMenu:
	get:
		return _ensure_ui_build()._mode_popup
	set(v):
		_ensure_ui_build()._mode_popup = v
var _work_mode: WorkMode = WorkMode.MODEL
const WORK_MODE_NAMES := {
	WorkMode.MODEL: "Model",
	WorkMode.DRAW: "Draw",
	WorkMode.SHEET: "Sheet",
	WorkMode.FORM: "Form",
	WorkMode.CAM: "Cam",
	WorkMode.SIM: "Sim",
	WorkMode.PRINT: "Print",
}
const WORK_MODE_BY_MENU: Array = [
	WorkMode.MODEL, WorkMode.DRAW, WorkMode.SHEET, WorkMode.CAM, WorkMode.SIM, WorkMode.FORM,
	WorkMode.PRINT,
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
var _status_hold_until: int:
	get:
		return _ensure_ui_build()._status_hold_until
	set(v):
		_ensure_ui_build()._status_hold_until = v
## Last non-empty hover hint while the pointer is on a target. Restored when
## a result's hold ends, without another pointer event.
var _current_hint: String:
	get:
		return _ensure_ui_build()._current_hint
	set(v):
		_ensure_ui_build()._current_hint = v
## Tests set this to drive the hold without sleeping. -1 uses the real clock.
var _clock_override_msec := -1
## N23 may not move the Timeline or the Modify column while a left press is
## down on either, or for this long after the last such press. The pending
## dock is applied once the guard ends.
const TIMELINE_RELAYOUT_GUARD_MSEC := 600
var _relayout_press_msec: int:
	get:
		return -1 if panel_layout == null else panel_layout._relayout_press_msec
	set(v):
		if panel_layout != null:
			panel_layout._relayout_press_msec = v
var _relayout_button_down := false
var _relayout_pending: bool:
	get:
		return false if panel_layout == null else panel_layout._relayout_pending
	set(v):
		if panel_layout != null:
			panel_layout._relayout_pending = v
var _pinned_timeline_y: float:
	get:
		return -1.0 if panel_layout == null else panel_layout._pinned_timeline_y
	set(v):
		if panel_layout != null:
			panel_layout._pinned_timeline_y = v
## [status-trace] lines, kept so a headless test can read the hold gap.
var status_trace_log: PackedStringArray:
	get:
		return _ensure_ui_build().status_trace_log
	set(v):
		_ensure_ui_build().status_trace_log = v
var popup_trace_log: PackedStringArray:
	get:
		var h = _ensure_film_hooks()
		return h.popup_trace_log if h != null else PackedStringArray()
	set(v):
		var h = _ensure_film_hooks()
		if h != null:
			h.popup_trace_log = v
## [hover-trace] lines. A repeat of the same target is not recorded.
var hover_trace_log: PackedStringArray:
	get:
		var h = _ensure_film_hooks()
		return h.hover_trace_log if h != null else PackedStringArray()
	set(v):
		var h = _ensure_film_hooks()
		if h != null:
			h.hover_trace_log = v
var _hover_traced: String:
	get:
		return _ensure_ui_build()._hover_traced
	set(v):
		_ensure_ui_build()._hover_traced = v
## True while File menu / discard dialog is in the pointer gesture that closes
## them, so a mouse-up on Box does not arm place (leftover 3).
var _palette_insert_blocked := false
## Empty-sketch Exit Sketch confirm (leftover 13). Separate from discard-new.
var _empty_sketch_dialog: ConfirmationDialog
## Filename LineEdit text captured on Export 3MF OK (leftover 14).
var _export_3mf_accept_name: String:
	get:
		return _ensure_file_dialogs()._export_3mf_accept_name
	set(v):
		_ensure_file_dialogs()._export_3mf_accept_name = v
## Path LineEdit (not get_line_edit) captured on Export 3MF OK while the
## dialog is still visible. Typing there does not update current_dir until
## Enter; after hide() the field is not is_visible_in_tree().
var _export_3mf_path_dir: String:
	get:
		return _ensure_file_dialogs()._export_3mf_path_dir
	set(v):
		_ensure_file_dialogs()._export_3mf_path_dir = v
var _paste_special_dialog: ConfirmationDialog
var _paste_ox: SpinBox
var _paste_oy: SpinBox
var _paste_oz: SpinBox
var _paste_in_place: CheckBox
var _slicer_dialog: ConfirmationDialog:
	get:
		return _ensure_ui_build()._slicer_dialog
	set(v):
		_ensure_ui_build()._slicer_dialog = v
var _slicer_exec: LineEdit:
	get:
		return _ensure_ui_build()._slicer_exec
	set(v):
		_ensure_ui_build()._slicer_exec = v
var _slicer_args: LineEdit:
	get:
		return _ensure_ui_build()._slicer_args
	set(v):
		_ensure_ui_build()._slicer_args = v
var _slicer_preview: Label:
	get:
		return _ensure_ui_build()._slicer_preview
	set(v):
		_ensure_ui_build()._slicer_preview = v
var _drawing_options: ConfirmationDialog:
	get:
		return _ensure_ui_build()._drawing_options
	set(v):
		_ensure_ui_build()._drawing_options = v
var _draw_scale: OptionButton:
	get:
		return _ensure_ui_build()._draw_scale
	set(v):
		_ensure_ui_build()._draw_scale = v
var _draw_sheet: OptionButton:
	get:
		return _ensure_ui_build()._draw_sheet
	set(v):
		_ensure_ui_build()._draw_sheet = v
var _draw_front: CheckBox:
	get:
		return _ensure_ui_build()._draw_front
	set(v):
		_ensure_ui_build()._draw_front = v
var _draw_top: CheckBox:
	get:
		return _ensure_ui_build()._draw_top
	set(v):
		_ensure_ui_build()._draw_top = v
var _draw_right: CheckBox:
	get:
		return _ensure_ui_build()._draw_right
	set(v):
		_ensure_ui_build()._draw_right = v
var _draw_iso: CheckBox:
	get:
		return _ensure_ui_build()._draw_iso
	set(v):
		_ensure_ui_build()._draw_iso = v
var _draw_bom: CheckBox:
	get:
		return _ensure_ui_build()._draw_bom
	set(v):
		_ensure_ui_build()._draw_bom = v
var _pending_draw_action: FileAction = FileAction.NONE
var _insert_dialog: ConfirmationDialog:
	get:
		return _ensure_file_dialogs()._insert_dialog
	set(v):
		_ensure_file_dialogs()._insert_dialog = v
var _insert_list: VBoxContainer:
	get:
		return _ensure_file_dialogs()._insert_list
	set(v):
		_ensure_file_dialogs()._insert_list = v
var _insert_ox: SpinBox:
	get:
		return _ensure_file_dialogs()._insert_ox
	set(v):
		_ensure_file_dialogs()._insert_ox = v
var _insert_oy: SpinBox:
	get:
		return _ensure_file_dialogs()._insert_oy
	set(v):
		_ensure_file_dialogs()._insert_oy = v
var _insert_oz: SpinBox:
	get:
		return _ensure_file_dialogs()._insert_oz
	set(v):
		_ensure_file_dialogs()._insert_oz = v
var _insert_path: String:
	get:
		return _ensure_file_dialogs()._insert_path
	set(v):
		_ensure_file_dialogs()._insert_path = v
var _insert_checks: Array:
	get:
		return _ensure_file_dialogs()._insert_checks
	set(v):
		_ensure_file_dialogs()._insert_checks = v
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
var _last_autosaved_revision: int:
	get:
		return _ensure_file_dialogs()._last_autosaved_revision
	set(v):
		_ensure_file_dialogs()._last_autosaved_revision = v


func _ready() -> void:
	add_to_group("sx_main")
	get_tree().set_auto_accept_quit(false)
	if _try_customize_cli():
		return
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
	_ensure_command_bus()
	_start_automation_bridge()
	_apply_customize_gui()


func _ensure_film_hooks():
	if film_hooks != null:
		return film_hooks
	var scr = load("res://addons/sx_test_bridge/film_hooks.gd")
	if scr == null:
		return null
	film_hooks = scr.new()
	film_hooks.bind(self)
	return film_hooks

func _ensure_ui_build() -> MainUiBuild:
	if ui_build == null:
		ui_build = MainUiBuild.new()
		ui_build.bind(self)
	return ui_build

func _ensure_world_builder() -> WorldEnvironmentBuilder:
	if world_builder == null:
		world_builder = WorldEnvironmentBuilder.new()
		world_builder.bind(self)
	return world_builder

func _ensure_sketch_host() -> MainSketchHost:
	if sketch_host == null:
		sketch_host = MainSketchHost.new()
		sketch_host.bind(self)
	return sketch_host

func _ensure_file_dialogs() -> MainFileDialogs:
	if file_dialogs == null:
		file_dialogs = MainFileDialogs.new()
		file_dialogs.bind(self)
	return file_dialogs

func _ensure_command_bus() -> CommandBus:
	if command_bus == null:
		command_bus = CommandBus.new()
		command_bus.bind(self)
	elif command_bus.main != self:
		command_bus.bind(self)
	return command_bus


func _cmdline_tokens() -> PackedStringArray:
	var out := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		out.append(a)
	for a in OS.get_cmdline_args():
		out.append(a)
	return out


func _try_customize_cli() -> bool:
	var args := _cmdline_tokens()
	var idx := -1
	for i in range(args.size()):
		if str(args[i]) == "--customize-cli":
			idx = i
			break
	if idx < 0:
		return false
	var rest: PackedStringArray = PackedStringArray()
	for i in range(idx + 1, args.size()):
		rest.append(args[i])
	var native := ProjectSettings.globalize_path("res://../build/sxkernel/sx_customize_cli")
	if FileAccess.file_exists(native):
		var output := []
		var code := OS.execute(native, rest, output, true)
		for line in output:
			print(line)
		get_tree().quit(code)
		return true
	var mode := ""
	var model := ""
	var params_path := ""
	var out_path := ""
	var i := 0
	while i < rest.size():
		var a := str(rest[i])
		if a == "--emit-schema" and i + 1 < rest.size():
			mode = "schema"
			model = str(rest[i + 1])
			i += 2
			continue
		if a == "--render" and i + 1 < rest.size():
			mode = "render"
			model = str(rest[i + 1])
			i += 2
			continue
		if a == "--params" and i + 1 < rest.size():
			params_path = str(rest[i + 1])
			i += 2
			continue
		if a == "--out" and i + 1 < rest.size():
			out_path = str(rest[i + 1])
			i += 2
			continue
		i += 1
	var doc := SxDocument.new()
	if model == "" or not doc.load(ProjectSettings.globalize_path(model) if model.begins_with("res://") or model.begins_with("user://") else model):
		print("{\"ok\":false,\"code\":\"load.failed\",\"message\":\"load failed\"}")
		get_tree().quit(3)
		return true
	if mode == "schema":
		print(doc.emit_parameter_schema())
		get_tree().quit(0)
		return true
	var text := "{}"
	if params_path == "-" or params_path == "":
		pass
	else:
		var f := FileAccess.open(params_path, FileAccess.READ)
		if f:
			text = f.get_as_text()
	var r: Dictionary = doc.customize_render(text, out_path)
	print(JSON.stringify(r))
	get_tree().quit(int(r.get("exit_code", 1)))
	return true


func _apply_customize_gui() -> void:
	var args := _cmdline_tokens()
	var path := ""
	for i in range(args.size()):
		if str(args[i]) == "--customize" and i + 1 < args.size():
			path = str(args[i + 1])
			break
	if path == "":
		return
	customize_mode = true
	customize_model_path = path
	if path.begins_with("res://") or path.begins_with("user://"):
		path = ProjectSettings.globalize_path(path)
	if view != null and view.doc != null:
		view.doc.load(path)
		view.refresh()
		view.document_changed.emit()
	show_variables = true
	show_timeline = false
	if variables_panel != null:
		variables_panel.customize_mode = true
		variables_panel.refresh()
	if top_chrome != null:
		top_chrome.visible = false
	if left_stack != null:
		left_stack.visible = false
	_update_panel_visibility()
	_on_status("Customizer — " + customize_model_path)


func _dispatch_command(name: String, args: Dictionary = {}) -> bool:
	var bus := _ensure_command_bus()
	if bus.applying:
		return false
	bus.run(name, args)
	return true


## Test-only. Listens on 127.0.0.1 when SX_AUTOMATION=1. Release builds
## stay closed unless that variable is set in the environment.
func _start_automation_bridge() -> void:
	if OS.get_environment("SX_AUTOMATION") != "1":
		return
	var bridge_script := load("res://addons/sx_test_bridge/automation_bridge.gd")
	if bridge_script == null:
		push_error("SX_AUTOMATION=1 but sx_test_bridge failed to load")
		return
	var bridge: Node = bridge_script.new()
	bridge.name = "AutomationBridge"
	add_child(bridge)


## Empty when `win_size` is already within 8 px of the usable rect minus
## decorations. Otherwise the rect the window should occupy.
static func window_fit_rect(usable: Rect2i, win_size: Vector2i, decor: Vector2i) -> Rect2i:
	return PanelLayout.window_fit_rect(usable, win_size, decor)


func _fit_window_to_screen() -> void:
	if panel_layout == null:
		return
	await panel_layout._fit_window_to_screen()


func _build_world() -> void:
	return _ensure_world_builder()._build_world()



func _on_section_changed(_enabled: bool) -> void:
	return _ensure_world_builder()._on_section_changed(_enabled)



func _sync_world_background() -> void:
	return _ensure_world_builder()._sync_world_background()



func apply_film_presentation() -> void:
	var h = _ensure_film_hooks()
	if h != null:
		h.apply_film_presentation()



func apply_film_look(key_energy: float = 1.65, part_color: Color = Color(0.78, 0.84, 0.92), emission: float = 0.16) -> void:
	var h = _ensure_film_hooks()
	if h != null:
		h.apply_film_look(key_energy, part_color, emission)



func film_prepare_outro() -> void:
	var h = _ensure_film_hooks()
	if h != null:
		h.film_prepare_outro()



func _close_film_popups() -> void:
	var h = _ensure_film_hooks()
	if h != null:
		h._close_film_popups()



func _make_canyon_environment() -> Environment:
	return _ensure_world_builder()._make_canyon_environment()



func _apply_shop_ao(e: Environment) -> void:
	return _ensure_world_builder()._apply_shop_ao(e)



func _build_ui() -> void:
	return _ensure_ui_build()._build_ui()


func _apply_ui_theme() -> void:
	return _ensure_ui_build()._apply_ui_theme()



func _opaque_popup_panel_style() -> StyleBoxFlat:
	return _ensure_ui_build()._opaque_popup_panel_style()



func _on_popup_node_added(n: Node) -> void:
	return _ensure_ui_build()._on_popup_node_added(n)



func _opaque_popup_window(n: Node) -> void:
	return _ensure_ui_build()._opaque_popup_window(n)



func _style_menu_button(btn: MenuButton) -> void:
	return _ensure_ui_build()._style_menu_button(btn)



func _style_popup_menu(popup: PopupMenu) -> void:
	return _ensure_ui_build()._style_popup_menu(popup)



func _trace_popup(popup: PopupMenu) -> void:
	var h = _ensure_film_hooks()
	if h != null:
		h._trace_popup(popup)



func trace_named_popup(popup: Window, shown: String) -> void:
	var h = _ensure_film_hooks()
	if h != null:
		h.trace_named_popup(popup, shown)



func _on_popup_trace(kind: String, popup: Window) -> void:
	var h = _ensure_film_hooks()
	if h != null:
		h._on_popup_trace(kind, popup)



func _input_trace_on() -> bool:
	var h = _ensure_film_hooks()
	if h != null:
		return h._input_trace_on()
	return OS.get_environment("SX_INPUT_TRACE") == "1" or SxUi.trace_enabled()



func _trace_seconds() -> float:
	var h = _ensure_film_hooks()
	if h != null:
		return h._trace_seconds()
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
	if panel_layout == null:
		return
	panel_layout._on_viewport_resized()


## View menu Orientation section. Same ids and keys as OrbitCamera.standard_view_table.
func _ensure_view_framing() -> ViewFraming:
	if view_framing == null:
		view_framing = ViewFraming.new()
		view_framing.bind(self)
	return view_framing


func _install_orientation_menu() -> void:
	_ensure_view_framing()._install_orientation_menu()


## Menu bar, HUD View list, and the number keys share this.
## Ctrl+8 and View → Normal To. The active sketch wins. With no sketch, a
## named origin plane in `view.datum_focus` is framed from its BASIS row.
func normal_to_view() -> void:
	_ensure_view_framing().normal_to_view()


func _apply_named_standard_view(view_id: String) -> void:
	_ensure_view_framing()._apply_named_standard_view(view_id)


func _on_default_view(view_id: String) -> void:
	_ensure_view_framing()._on_default_view(view_id)


func _on_save_named_view(view_name: String) -> void:
	_ensure_view_framing()._on_save_named_view(view_name)


func _on_sketch_solve(dofs: int, solve_status: String, conflicts: int) -> void:
	return _ensure_sketch_host()._on_sketch_solve(dofs, solve_status, conflicts)



func _apply_constraint(type: String, value: float) -> void:
	return _ensure_sketch_host()._apply_constraint(type, value)



func _apply_dimension(value: float = NAN) -> void:
	return _ensure_sketch_host()._apply_dimension(value)



func _on_sketch_selection(ids: Array) -> void:
	return _ensure_sketch_host()._on_sketch_selection(ids)



func _build_autosave() -> void:
	return _ensure_file_dialogs()._build_autosave()



func _autosave() -> void:
	return _ensure_file_dialogs()._autosave()



func _request_sketch() -> void:
	return _ensure_sketch_host()._request_sketch()



func _start_sketch() -> void:
	return _ensure_sketch_host()._start_sketch()



func _start_sketch_on_plane(origin: Vector3, x_dir: Vector3, y_dir: Vector3) -> void:
	return _ensure_sketch_host()._start_sketch_on_plane(origin, x_dir, y_dir)



func _on_sketch_host_picked(kind: String, face_id: String, body_id: String, pad_fid: String) -> void:
	return _ensure_sketch_host()._on_sketch_host_picked(kind, face_id, body_id, pad_fid)



func _on_sketch_pad_clicked(fid: String, additive: bool = false) -> void:
	return _ensure_sketch_host()._on_sketch_pad_clicked(fid, additive)



func _refresh_merge_chrome() -> void:
	return _ensure_sketch_host()._refresh_merge_chrome()



func _sketch_pad_role(fid: String) -> String:
	return _ensure_sketch_host()._sketch_pad_role(fid)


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
	return _ensure_sketch_host()._on_timeline_feature_selected(fid, ftype)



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
	if _dispatch_command("sketch.action", {"action": action}):
		return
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
	return _ensure_sketch_host()._start_sketch_on_face(face_id, body_id)



func _start_sketch_on_ground() -> void:
	return _ensure_sketch_host()._start_sketch_on_ground()



func _on_sketch_session_started(msg: String) -> void:
	return _ensure_sketch_host()._on_sketch_session_started(msg)



func _on_sketch_session_ended() -> void:
	return _ensure_sketch_host()._on_sketch_session_ended()



func _remember_sketch_host_face() -> void:
	return _ensure_sketch_host()._remember_sketch_host_face()



func _release_sketch_host_face() -> void:
	return _ensure_sketch_host()._release_sketch_host_face()



func _on_sketch_rail_toggled(on: bool, t: int) -> void:
	return _ensure_sketch_host()._on_sketch_rail_toggled(on, t)



func _on_sketch_rail_tool(t: int) -> void:
	return _ensure_sketch_host()._on_sketch_rail_tool(t)



func _sync_rail_after_sketch_history() -> void:
	return _ensure_sketch_host()._sync_rail_after_sketch_history()



func _sync_sketch_rail_highlight(tool: int) -> void:
	if panel_layout == null:
		return
	panel_layout._sync_sketch_rail_highlight(tool)


func _reset_sketch_rail_scroll() -> void:
	if panel_layout == null:
		return
	panel_layout._reset_sketch_rail_scroll()


func _on_sketch_tool_changed(tool: int) -> void:
	return _ensure_sketch_host()._on_sketch_tool_changed(tool)



func _variant_kind_for(tool: int) -> String:
	return _ensure_sketch_host()._variant_kind_for(tool)



func _on_sketch_selection_chips() -> void:
	return _ensure_sketch_host()._on_sketch_selection_chips()



func _on_sketch_variant(kind: String, variant: String) -> void:
	return _ensure_sketch_host()._on_sketch_variant(kind, variant)



func _apply_dimension_from_chrome() -> void:
	return _ensure_sketch_host()._apply_dimension_from_chrome()



func _on_sketch_preview_distance(distance: float) -> void:
	return _ensure_sketch_host()._on_sketch_preview_distance(distance)



func _on_sketch_dim_submitted(value: float) -> void:
	return _ensure_sketch_host()._on_sketch_dim_submitted(value)



func _on_sketch_dim_rejected(raw: String) -> void:
	return _ensure_sketch_host()._on_sketch_dim_rejected(raw)



func _on_sketch_distance_rejected(raw: String) -> void:
	return _ensure_sketch_host()._on_sketch_distance_rejected(raw)



func _extrude_end_label(end: String) -> String:
	return _ensure_sketch_host()._extrude_end_label(end)



func _distance_line_raw_text() -> String:
	return _ensure_sketch_host()._distance_line_raw_text()



func _on_sketch_finish(op: String, distance: float, end: String = "blind", thin_thickness: float = 0.0, thin_type: String = "one_side", flip_side: bool = false, selected_contours: Array = []) -> void:
	return _ensure_sketch_host()._on_sketch_finish(op, distance, end, thin_thickness, thin_type, flip_side, selected_contours)



func _selected_entity() -> String:
	return _ensure_sketch_host()._selected_entity()



func _save_card_text(alias_text: String, notes_text: String) -> void:
	return _ensure_sketch_host()._save_card_text(alias_text, notes_text)



func _on_selection_changed(_body: String, _face: String) -> void:
	return _ensure_sketch_host()._on_selection_changed(_body, _face)



func _on_document_changed() -> void:
	return _ensure_sketch_host()._on_document_changed()



## Context panels only occupy screen space while toggled on (View menu) and
## they have content. Timeline / Variables default OFF so the plate stays clear
## on small screens — pull them up when editing history or equations.
func _update_panel_visibility() -> void:
	if panel_layout == null:
		return
	panel_layout._update_panel_visibility()


## Place Timeline / Variables in a tight left column (never over plate center).
func _apply_chrome_docks() -> void:
	if panel_layout == null:
		return
	panel_layout._apply_chrome_docks()


func _dock_assembly_right(_vp: Vector2 = Vector2.ZERO) -> void:
	if panel_layout == null:
		return
	panel_layout._dock_assembly_right(_vp)


## Push Timeline / Variables using ChromeDock (resize / rail width changes).
func _sync_bottom_docks() -> void:
	if panel_layout == null:
		return
	panel_layout._sync_bottom_docks()


func _on_mode_menu(id: int) -> void:
	if _dispatch_command("mode.menu", {"id": id}):
		return
	if id < 0 or id >= WORK_MODE_BY_MENU.size():
		return
	_work_mode = WORK_MODE_BY_MENU[id]
	_on_status(str(WORK_MODE_NAMES[_work_mode]) + " mode")
	_update_left_rail()
	_update_mode_overlays()


func _print_target() -> String:
	return _ensure_ui_build()._print_target()



func _on_print_analyze() -> void:
	if _dispatch_command("print.analyze"):
		return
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
	if _dispatch_command("print.orient"):
		return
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
	if panel_layout == null:
		return
	panel_layout._update_mode_overlays()


func _update_left_rail() -> void:
	if panel_layout == null:
		return
	panel_layout._update_left_rail()


## Selection card sits under the visible left rail (palette / modify / sketch).
func _schedule_card_dock() -> void:
	if panel_layout == null:
		return
	await panel_layout._schedule_card_dock()


func _attach_move_delta_to_stack() -> void:
	if panel_layout == null:
		return
	panel_layout._attach_move_delta_to_stack()


func _order_left_stack() -> void:
	if panel_layout == null:
		return
	panel_layout._order_left_stack()


func _left_stack_top() -> float:
	if panel_layout == null:
		return 0.0
	return panel_layout._left_stack_top()


## Icon + label at a fixed row height. Theme content margins otherwise keep
## each button near 36 px, and 19 of those plus the DOF tail do not fit in
## an 800 px window even when the rail uses the full column.
func _compact_sketch_rail_button(b: Button) -> void:
	if panel_layout == null:
		return
	panel_layout._compact_sketch_rail_button(b)


func _ensure_rail_accent_bar(b: Button) -> void:
	if panel_layout == null:
		return
	panel_layout._ensure_rail_accent_bar(b)


func _on_rail_accent_toggled(_on: bool, b: Button) -> void:
	if panel_layout == null:
		return
	panel_layout._on_rail_accent_toggled(_on, b)


## Hover must not keep the armed fill. A lost mouse-up leaves press_attempt
## set, and Godot then draws DRAW_PRESSED while the pointer is over the button
## even though it is no longer the armed tool.
func _relax_stuck_rail_press(b: Button) -> void:
	if panel_layout == null:
		return
	panel_layout._relax_stuck_rail_press(b)


func _rail_style_is_armed(box: StyleBox) -> bool:
	if panel_layout == null:
		return false
	return panel_layout._rail_style_is_armed(box)


## The hover style is the unarmed look. If it aliases the pressed style, or
## it picked up the 3 px accent bar, replace it from the normal style.
func _split_rail_hover_from_armed(b: Button) -> void:
	if panel_layout == null:
		return
	panel_layout._split_rail_hover_from_armed(b)


func _sync_rail_accent_bars() -> void:
	if panel_layout == null:
		return
	panel_layout._sync_rail_accent_bars()


## Size the sketch rail to the open column: top of the left stack down to the
## status bar. A fixed scroll height left Trim and the tools below it off
## screen at 1280×800 while the rest of the column sat empty (sx-036 A1).
func _fit_sketch_rail(stack_top: float) -> void:
	if panel_layout == null:
		return
	panel_layout._fit_sketch_rail(stack_top)


## Rail scroll's right edge + 4 px while sketching; 0 after exit and when the
## rail is hidden. Resize republishes through `_fit_sketch_rail`.
func _publish_sketch_rail_right() -> void:
	if panel_layout == null:
		return
	panel_layout._publish_sketch_rail_right()


func _reflow_left_stack() -> void:
	if panel_layout == null:
		return
	panel_layout._reflow_left_stack()


func _clamp_left_stack_above_status() -> void:
	if panel_layout == null:
		return
	panel_layout._clamp_left_stack_above_status()


func open_feature_params(fid: String, lead: String = "") -> void:
	return _ensure_sketch_host().open_feature_params(fid, lead)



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
	if _dispatch_command("view.backdrop", {"kind": kind}):
		return
	if presentation_lock:
		_on_status("Background locked (presentation)")
		return
	if kind == "solid":
		_open_solid_backdrop_picker()
		return
	set_view_backdrop(kind)


func set_view_backdrop(kind: String) -> void:
	return _ensure_ui_build().set_view_backdrop(kind)



func _open_solid_backdrop_picker() -> void:
	return _ensure_ui_build()._open_solid_backdrop_picker()


func _toggle_temp_axes() -> void:
	if _dispatch_command("view.temp_axes"):
		return
	show_temp_axes = not show_temp_axes
	if sketch_mode != null:
		sketch_mode.temp_axes_visible = show_temp_axes
		if sketch_mode.active:
			sketch_mode._redraw()
	_sync_view_menu_checks()
	_on_status("Temporary Axes on" if show_temp_axes else "Temporary Axes off")


func _reset_panel_layout() -> void:
	if panel_layout == null:
		return
	panel_layout._reset_panel_layout()


func cancel_property_panel() -> bool:
	return _ensure_sketch_host().cancel_property_panel()



func _rail_finish_extrude() -> void:
	if _dispatch_command("rail.extrude"):
		return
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
	if _dispatch_command("rail.revolve"):
		return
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
	if _dispatch_command("rail.sweep"):
		return
	if sweep_boss != null and sweep_boss.one_shot_ready(selected_sketch_pads, _sketch_pad_role):
		_sweep_profile_along_path()
		return
	if sweep_boss != null:
		sweep_boss.arm()
		return
	_sweep_profile_along_path()


func _rail_finish_loft() -> void:
	if _dispatch_command("rail.loft"):
		return
	_loft_selected_sketches(false)


func _build_datum_offset_dialog(parent: Node) -> void:
	return _ensure_ui_build()._build_datum_offset_dialog(parent)



func _on_datum_offset_confirmed() -> void:
	return _ensure_ui_build()._on_datum_offset_confirmed()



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
	if panel_layout == null:
		return
	panel_layout.note_relayout_press(at_msec)


func pin_timeline_top(y: float) -> void:
	if panel_layout == null:
		return
	panel_layout.pin_timeline_top(y)


func pinned_timeline_top() -> float:
	if panel_layout == null:
		return -1.0
	return panel_layout.pinned_timeline_top()


func _pin_guarded_timeline() -> void:
	if panel_layout == null:
		return
	panel_layout._pin_guarded_timeline()


func note_relayout_release() -> void:
	if panel_layout == null:
		return
	panel_layout.note_relayout_release()


func _relayout_guarded() -> bool:
	if panel_layout == null:
		return false
	return panel_layout._relayout_guarded()


func _flush_relayout_guard() -> void:
	if panel_layout == null:
		return
	panel_layout._flush_relayout_guard()


func _input(event: InputEvent) -> void:
	# Named APP relayout. Do not push PHASE_INPUT: Interaction owns that drain.
	_iq_handle_relayout({"event": event})


func _iq_handle_relayout(item: Dictionary) -> bool:
	return InputContexts.relayout(self, item)


func _hint_tick() -> void:
	return _ensure_ui_build()._hint_tick()



func _trace_hover(target: String) -> void:
	var h = _ensure_film_hooks()
	if h != null:
		h._trace_hover(target)



func _set_status_label(text: String, kind: String) -> void:
	return _ensure_ui_build()._set_status_label(text, kind)



func _on_status(text: String) -> void:
	return _ensure_ui_build()._on_status(text)



func _status_claims_selection() -> bool:
	return _ensure_ui_build()._status_claims_selection()



func _on_hover_hint(text: String) -> void:
	return _ensure_ui_build()._on_hover_hint(text)



func _build_paste_special_dialog(parent: Node) -> void:
	return _ensure_ui_build()._build_paste_special_dialog(parent)



func _build_slicer_dialog(parent: Node) -> void:
	return _ensure_ui_build()._build_slicer_dialog(parent)



func _show_slicer_dialog() -> void:
	return _ensure_ui_build()._show_slicer_dialog()



func _refresh_slicer_preview() -> void:
	return _ensure_ui_build()._refresh_slicer_preview()



func _on_slicer_confirmed() -> void:
	return _ensure_ui_build()._on_slicer_confirmed()



func _build_drawing_options_dialog(parent: Node) -> void:
	return _ensure_ui_build()._build_drawing_options_dialog(parent)



func _show_drawing_options() -> void:
	return _ensure_ui_build()._show_drawing_options()



func _on_drawing_options_confirmed() -> void:
	return _ensure_ui_build()._on_drawing_options_confirmed()



func _paste_spin(parent: Container, label: String, value: float) -> SpinBox:
	return _ensure_ui_build()._paste_spin(parent, label, value)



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
	if _dispatch_command("edit.menu", {"id": id}):
		return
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
	_ensure_command_bus().run("undo")


func edit_redo() -> void:
	_ensure_command_bus().run("redo")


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
	_ensure_command_bus().run("cut")


func edit_copy() -> void:
	_ensure_command_bus().run("copy")


func edit_paste() -> void:
	_ensure_command_bus().run("paste")


func edit_paste_special() -> void:
	if _dispatch_command("paste_special"):
		return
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
	_ensure_command_bus().run("select_all")


func edit_delete() -> void:
	_ensure_command_bus().run("delete")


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
	if _dispatch_command("file.menu", {"id": id}):
		return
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


func _on_palette_insert(kind: String) -> void:
	return _ensure_ui_build()._on_palette_insert(kind)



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
	return _ensure_sketch_host()._on_exit_sketch_pressed()



func _on_empty_sketch_discard_confirmed() -> void:
	return _ensure_sketch_host()._on_empty_sketch_discard_confirmed()



func _load_recent() -> void:
	return _ensure_file_dialogs()._load_recent()



func _save_recent() -> void:
	return _ensure_file_dialogs()._save_recent()



func _push_recent(path: String) -> void:
	return _ensure_file_dialogs()._push_recent(path)



func _rebuild_recent_menu() -> void:
	return _ensure_file_dialogs()._rebuild_recent_menu()



func _on_recent_menu(id: int) -> void:
	if _dispatch_command("file.recent", {"id": id}):
		return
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
	return SxQuery.state_snapshot(self)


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
	if _dispatch_command("insert.menu", {"id": id}):
		return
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


func _insert_new_part() -> void:
	return _ensure_file_dialogs()._insert_new_part()



func _on_component_solid(body_id: String) -> void:
	return _ensure_file_dialogs()._on_component_solid(body_id)



func _adopt_new_part_body(body_id: String) -> void:
	return _ensure_file_dialogs()._adopt_new_part_body(body_id)



func _toggle_edit_component() -> void:
	if _dispatch_command("edit.component"):
		return
	if edit_component == null:
		return
	edit_component.toggle()
	_update_panel_visibility()


func insert_components_from(path: String, translation := Vector3.ZERO, body_filter: PackedStringArray = PackedStringArray()) -> bool:
	return _ensure_file_dialogs().insert_components_from(path, translation, body_filter)



func insert_components_from_paths(paths: PackedStringArray, translation := Vector3.ZERO) -> int:
	return _ensure_file_dialogs().insert_components_from_paths(paths, translation)



func _insert_sxp_selection(paths: PackedStringArray) -> void:
	return _ensure_file_dialogs()._insert_sxp_selection(paths)



func _on_files_selected(paths: PackedStringArray) -> void:
	return _ensure_file_dialogs()._on_files_selected(paths)



func _build_insert_components_dialog(parent: Node) -> void:
	return _ensure_file_dialogs()._build_insert_components_dialog(parent)



func _show_insert_components_chooser(path: String) -> void:
	return _ensure_file_dialogs()._show_insert_components_chooser(path)



func _on_insert_components_confirmed() -> void:
	return _ensure_file_dialogs()._on_insert_components_confirmed()



func _user_home_dir() -> String:
	return _ensure_file_dialogs()._user_home_dir()



func _document_dir() -> String:
	return _ensure_file_dialogs()._document_dir()



func _export_3mf_filename() -> String:
	return _ensure_file_dialogs()._export_3mf_filename()



func _export_3mf_start_dir() -> String:
	return _ensure_file_dialogs()._export_3mf_start_dir()



func _export_3mf_is_bare_name(typed: String) -> bool:
	return _ensure_file_dialogs()._export_3mf_is_bare_name(typed)



func _export_3mf_dialog_dir() -> String:
	return _ensure_file_dialogs()._export_3mf_dialog_dir()



func _snapshot_export_3mf_path_dir() -> String:
	return _ensure_file_dialogs()._snapshot_export_3mf_path_dir()



func _resolve_export_3mf_path(typed: String, dialog_path: String) -> String:
	return _ensure_file_dialogs()._resolve_export_3mf_path(typed, dialog_path)



func _with_3mf_extension(path: String) -> String:
	return _ensure_file_dialogs()._with_3mf_extension(path)



func _glued_absolute_export_path(typed: String) -> String:
	return _ensure_file_dialogs()._glued_absolute_export_path(typed)



func set_file_dialog_directory(path: String) -> void:
	return _ensure_file_dialogs().set_file_dialog_directory(path)



func _file_dialog_name_edit() -> LineEdit:
	return _ensure_file_dialogs()._file_dialog_name_edit()



func _export_3mf_line_edit_live() -> LineEdit:
	return _ensure_file_dialogs()._export_3mf_line_edit_live()



func _focus_file_name_field(select_all := true) -> void:
	return _ensure_file_dialogs()._focus_file_name_field(select_all)



func _deferred_focus_file_name_field(select_all := true) -> void:
	return _ensure_file_dialogs()._deferred_focus_file_name_field(select_all)



func _select_file_name_next_frame(select_all := true) -> void:
	return _ensure_file_dialogs()._select_file_name_next_frame(select_all)



func _focus_export_3mf_filename() -> void:
	return _ensure_file_dialogs()._focus_export_3mf_filename()



func _deferred_focus_export_3mf_filename() -> void:
	return _ensure_file_dialogs()._deferred_focus_export_3mf_filename()



func _on_export_3mf_name_gui_input(event: InputEvent) -> void:
	return _ensure_file_dialogs()._on_export_3mf_name_gui_input(event)



func _select_export_3mf_name_next_frame() -> void:
	return _ensure_file_dialogs()._select_export_3mf_name_next_frame()



func _on_export_3mf_name_changed(new_text: String) -> void:
	return _ensure_file_dialogs()._on_export_3mf_name_changed(new_text)



func _watch_export_3mf_path_edit() -> void:
	return _ensure_file_dialogs()._watch_export_3mf_path_edit()



func _on_export_3mf_path_changed(new_text: String) -> void:
	return _ensure_file_dialogs()._on_export_3mf_path_changed(new_text)



func _on_file_dialog_ok_pressed() -> void:
	return _ensure_file_dialogs()._on_file_dialog_ok_pressed()



func _on_file_dialog_dismissed() -> void:
	return _ensure_file_dialogs()._on_file_dialog_dismissed()



func _wire_file_name_edit() -> void:
	return _ensure_file_dialogs()._wire_file_name_edit()



func _on_file_name_focus_entered() -> void:
	return _ensure_file_dialogs()._on_file_name_focus_entered()



func consume_save_as_suggested_name() -> void:
	return _ensure_file_dialogs().consume_save_as_suggested_name()



func _restore_save_as_selection() -> void:
	return _ensure_file_dialogs()._restore_save_as_selection()



func _on_file_name_gui_input(event: InputEvent) -> void:
	return _ensure_file_dialogs()._on_file_name_gui_input(event)



func _on_file_dialog_window_input(event: InputEvent) -> void:
	return _ensure_file_dialogs()._on_file_dialog_window_input(event)



func _file_dialog_is_visible() -> bool:
	return _ensure_file_dialogs()._file_dialog_is_visible()



func _sync_open_button(_unused: Variant = null) -> void:
	return _ensure_file_dialogs()._sync_open_button(_unused)



func _hook_open_file_lists() -> void:
	return _ensure_file_dialogs()._hook_open_file_lists()



func _hook_one_open_list(lst: ItemList) -> void:
	return _ensure_file_dialogs()._hook_one_open_list(lst)



func _on_file_dialog_visibility_changed() -> void:
	return _ensure_file_dialogs()._on_file_dialog_visibility_changed()



func _on_open_file_tree_selected() -> void:
	return _ensure_file_dialogs()._on_open_file_tree_selected()



func _apply_open_list_name(raw: String) -> void:
	return _ensure_file_dialogs()._apply_open_list_name(raw)



## Hide any Window this file is currently showing. Returns true if at least one
## was visible (so WM close must not quit).
func _hide_visible_owned_windows() -> bool:
	if panel_layout == null:
		return false
	return panel_layout._hide_visible_owned_windows()


func _show_file_dialog(action: FileAction, mode: FileDialog.FileMode, filter: String) -> void:
	return _ensure_file_dialogs()._show_file_dialog(action, mode, filter)



func _save_current() -> void:
	return _ensure_file_dialogs()._save_current()



func _on_file_selected(path: String) -> void:
	return _ensure_file_dialogs()._on_file_selected(path)



func _export_image_to(path: String) -> void:
	await _ensure_file_dialogs()._export_image_to(path)



func export_image(path: String) -> bool:
	return await _ensure_file_dialogs().export_image(path)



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
		if transparent:
			return ViewportExport.make_alpha_fixture()
		var w := 1280
		var h := 800
		if vp != null:
			var sz := vp.get_visible_rect().size
			w = maxi(int(sz.x), 8)
			h = maxi(int(sz.y), 8)
		return ViewportExport.make_shop_plate(w, h)
	if transparent:
		img = ViewportExport.ensure_rgba(img)
		if not ViewportExport.has_transparent_pixel(img):
			img = _punch_shop_alpha(img)
		if not ViewportExport.has_transparent_pixel(img):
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



func _on_files_dropped(files: PackedStringArray) -> void:
	return _ensure_file_dialogs()._on_files_dropped(files)



func _import_step_file(path: String) -> bool:
	return _ensure_file_dialogs()._import_step_file(path)



func _import_stl_file(path: String) -> bool:
	return _ensure_file_dialogs()._import_stl_file(path)



func _after_import_select(body: String, fid: String) -> void:
	return _ensure_file_dialogs()._after_import_select(body, fid)



func _import_svg_to_surface(path: String) -> bool:
	return _ensure_file_dialogs()._import_svg_to_surface(path)



func _pick_under_cursor() -> Dictionary:
	if interaction == null or view == null:
		return {}
	return interaction._ensure_click_targets()._pick_under_cursor()

func _load_svg_texture(path: String) -> Texture2D:
	return _ensure_file_dialogs()._load_svg_texture(path)



func _svg_size_for_current_surface(face: String, body: String, tex: Texture2D) -> Vector2:
	return _ensure_file_dialogs()._svg_size_for_current_surface(face, body, tex)



func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# Child FileDialog / confirm / other Windows: hide that window only.
		# A close of the main window with nothing up still confirms/quits.
		if _hide_visible_owned_windows():
			return
		_confirm_discard(func() -> void: get_tree().quit())


func _unhandled_input(event: InputEvent) -> void:
	# Named APP action (not the viewport drain). Tests call this directly;
	# Godot also delivers here independently of ViewportInteraction.
	_iq_handle_app_unhandled({"event": event})


func _iq_handle_app_unhandled(item: Dictionary) -> bool:
	return InputContexts.app_unhandled(self, item)
