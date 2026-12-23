class_name SxFilmHooks
extends RefCounted
## Film / trace / viewport-capture hooks used by the test add-on. Main keeps same-name wrappers.

var host: Node

var hover_trace_log: PackedStringArray = []
var popup_trace_log: PackedStringArray = []

func bind(node: Node) -> void:
	host = node


## Lock the flat backdrop, hide origin-plane quads. Camera pose is set by
## FilmPresentation (oblique iso fitted to the workplane).
func apply_film_presentation() -> void:
	var main = host
	main.presentation_lock = true
	main.show_scenic_bg = false
	main.view_backdrop = Main.ViewBackdrop.SHOP
	main._sync_world_background()
	if main.view != null and main.view.has_method("set_origin_planes_visible"):
		main.view.set_origin_planes_visible(false)
	if main.view != null and main.view.has_method("set_scenic_reflections"):
		main.view.set_scenic_reflections(false)
	main._sync_view_menu_checks()

## Brighter key + readable part albedo for films. Does not change app defaults
## unless called (FilmPresentation.apply).
func apply_film_look( key_energy: float = 1.65, part_color: Color = Color(0.78, 0.84, 0.92), emission: float = 0.16) -> void:
	var main = host
	var sun =  main.get_node_or_null("KeyLight") as DirectionalLight3D
	if sun == null:
		for c in main.get_children():
			if c is DirectionalLight3D:
				sun = c
				break
	if sun != null:
		sun.light_energy = key_energy
		sun.light_color = Color(0.96, 0.97, 1.0)
	if main._world_env != null and main._world_env.environment != null:
		var e =  main._world_env.environment
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.70, 0.74, 0.82)
		e.ambient_light_energy = 1.15
		e.tonemap_exposure = 1.12
	if main.view != null and main.view.has_method("apply_film_body_look"):
		main.view.apply_film_body_look(part_color, emission)

## End-shot hygiene: close popups, leave sketch, drop picks, hide gizmos/dims/planes.
func film_prepare_outro() -> void:
	var main = host
	_close_film_popups()
	if main.sketch_mode != null and main.sketch_mode.active:
		main.sketch_mode.exit_sketch()
	main.selected_sketch_pads.clear()
	main.selected_path_fid = ""
	if main.view != null:
		main.view.clear_selection()
		if main.view.has_method("set_origin_planes_visible"):
			main.view.set_origin_planes_visible(false)
	if main.interaction != null:
		if main.interaction.triball != null and main.interaction.triball.has_method("cancel"):
			main.interaction.triball.cancel()
		if main.interaction.world_gizmos != null:
			main.interaction.world_gizmos.set_gizmos_visible(false)
		if main.interaction.transform_hud != null:
			main.interaction.transform_hud.hide_dims()
			main.interaction.transform_hud.hide_move_delta()
		if main.interaction.measure_overlay != null:
			main.interaction.measure_overlay.clear_all()
	main._update_panel_visibility()

## Hide exclusive/transient Windows and PopupMenus so the outro is not a dialog.
func _close_film_popups() -> void:
	var main = host
	var main_win =  main.get_window()
	var from: Node = main.get_tree().root if main.get_tree() != null else main
	for node in from.find_children("*", "Window", true, false):
		var win =  node as Window
		if win == null or not win.visible:
			continue
		if win == main_win:
			continue
		win.hide()
	for popup in from.find_children("*", "Popup", true, false):
		if popup.visible:
			popup.hide()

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
	var main = host
	if main._clock_override_msec >= 0:
		return float(main._clock_override_msec) / 1000.0
	return Time.get_unix_time_from_system()

func _trace_hover(target: String) -> void:
	if not _input_trace_on():
		return
	var line := "[hover-trace] t=%.3f target=%s" % [_trace_seconds(), target]
	hover_trace_log.append(line)
	printerr(line)

