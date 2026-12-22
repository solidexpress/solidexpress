class_name MainFileDialogs
extends RefCounted
## File dialogs, recent files, insert, import, and export paths. Main keeps same-name wrappers.

var host: Node

var _export_3mf_accept_name := ""
var _export_3mf_path_dir := ""
var _insert_checks: Array = []  # CheckBox per body
var _insert_dialog: ConfirmationDialog
var _insert_list: VBoxContainer
var _insert_ox: SpinBox
var _insert_oy: SpinBox
var _insert_oz: SpinBox
var _insert_path := ""
var _last_autosaved_revision := 0
var _last_export_dir := ""
var autosave_timer: Timer

func bind(node: Node) -> void:
	host = node


func _build_autosave() -> void:
	var main = host
	autosave_timer = Timer.new()
	autosave_timer.wait_time = 60.0
	autosave_timer.autostart = true
	autosave_timer.timeout.connect(_autosave)
	main.add_child(autosave_timer)

func _autosave() -> void:
	var main = host
	var rev: int = main.view.doc.revision()
	if rev == main._last_saved_revision or rev == _last_autosaved_revision:
		return
	var path =  ProjectSettings.globalize_path("user://autosave.sxp")
	if main.view.save(path):
		_last_autosaved_revision = rev

func _load_recent() -> void:
	var main = host
	main._recent.clear()
	var cfg =  ConfigFile.new()
	if cfg.load(Main._RECENT_CFG) != OK:
		return
	var files: Variant = cfg.get_value("recent", "files", [])
	if files is Array:
		for p in files:
			if typeof(p) == TYPE_STRING and str(p) != "":
				main._recent.append(str(p))
		if main._recent.size() > 8:
			main._recent.resize(8)

func _save_recent() -> void:
	var main = host
	var cfg =  ConfigFile.new()
	cfg.set_value("recent", "files", main._recent)
	cfg.save(Main._RECENT_CFG)

func _push_recent(path: String) -> void:
	var main = host
	if path == "":
		return
	main._recent.erase(path)
	main._recent.push_front(path)
	while main._recent.size() > 8:
		main._recent.pop_back()
	_save_recent()
	_rebuild_recent_menu()

func _rebuild_recent_menu() -> void:
	var main = host
	if main._recent_menu == null:
		return
	main._recent_menu.clear()
	for i in range(main._recent.size()):
		main._recent_menu.add_item(str(main._recent[i]), i)
	if main._recent.size() > 0:
		main._recent_menu.add_separator()
	main._recent_menu.add_item("Clear Recent", Main._RECENT_CLEAR_ID)

## Insert → New Part: empty in-context component, Edit Component on, pick Front.
func _insert_new_part() -> void:
	var main = host
	if main.view == null or main.view.doc == null:
		return
	if main.edit_component != null and main.edit_component.active:
		main._on_status(Main._EditComponent.PICK_PLANE)
		return
	if main.view.doc.has_method("set_kind") and str(main.view.doc.kind()) != "assembly":
		main.view.doc.set_kind("assembly")
	if main.edit_component != null:
		main.edit_component.view = main.view
		main.edit_component.begin_new_part()
	if main.view.has_method("set_origin_planes_visible"):
		main.view.set_origin_planes_visible(true)
	if main.interaction != null:
		main.interaction.arm_pick_sketch_host()
	main._on_status(Main._EditComponent.PICK_PLANE)
	main._update_panel_visibility()

func _on_component_solid(body_id: String) -> void:
	var main = host
	if main.edit_component == null or not main.edit_component.pending:
		return
	if body_id == "":
		return
	call_deferred("_adopt_new_part_body", body_id)

func _adopt_new_part_body(body_id: String) -> void:
	var main = host
	if main.edit_component == null or not main.edit_component.pending:
		return
	if body_id == "" or main.view == null:
		return
	var iid: String = main.edit_component.adopt_body(body_id, "Part")
	if iid == "":
		main._on_status("New Part failed — revolve did not produce a body")
		return
	main._update_panel_visibility()
	main._on_status("Edit Component — part is a component")

## Insert Components (multi-doc .sxp): copy bodies + place instances; hide the
## embedded source bodies so only the placed components show (SolidWorks-like).
func insert_components_from(path: String, translation := Vector3.ZERO, body_filter: PackedStringArray = PackedStringArray()) -> bool:
	var main = host
	if path.strip_edges() == "":
		main._on_status("Insert failed: no file")
		return false
	var result: Dictionary = main.view.doc.insert_sxp(path, translation)
	if not bool(result.get("ok", false)):
		main._on_status("Insert failed: " + str(result.get("error", path)))
		return false
	var bodies: PackedStringArray = result.get("body_ids", PackedStringArray())
	# When a filter is provided, hide bodies that were not chosen (still inserted
	# by the kernel today — full selective insert is a later kernel slice).
	var filter_set =  {}
	for b in body_filter:
		filter_set[str(b)] = true
	for bid in bodies:
		main.view.set_body_hidden(str(bid), true)
	main.view.refresh()
	main.view.graph_changed()
	var n: int = result.get("instance_ids", PackedStringArray()).size()
	main._on_status("Inserted %d component(s) from %s" % [n, path.get_file()])
	return true

func insert_components_from_paths(paths: PackedStringArray, translation := Vector3.ZERO) -> int:
	var main = host
	var n =  0
	for p in paths:
		if insert_components_from(str(p), translation):
			n += 1
	if paths.is_empty():
		main._on_status("Insert failed: no file")
	return n

func _insert_sxp_selection(paths: PackedStringArray) -> void:
	var main = host
	var cleaned =  PackedStringArray()
	for p in paths:
		if str(p).strip_edges() != "":
			cleaned.append(str(p))
	if cleaned.is_empty():
		main._on_status("Insert failed: no file")
		return
	if cleaned.size() == 1:
		_show_insert_components_chooser(cleaned[0])
		return
	insert_components_from_paths(cleaned)

func _on_files_selected(paths: PackedStringArray) -> void:
	var main = host
	var action =  main._file_action
	main._file_action = Main.FileAction.NONE
	if action != Main.FileAction.INSERT_SXP:
		return
	_insert_sxp_selection(paths)

func _build_insert_components_dialog(parent: Node) -> void:
	var main = host
	_insert_dialog = ConfirmationDialog.new()
	_insert_dialog.title = "Insert Components"
	_insert_dialog.ok_button_text = "Insert"
	_insert_dialog.dialog_hide_on_ok = true
	var body =  VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_insert_dialog.add_child(body)
	var hdr =  Label.new()
	hdr.text = "Bodies to insert"
	body.add_child(hdr)
	var scroll =  ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 160)
	body.add_child(scroll)
	_insert_list = VBoxContainer.new()
	_insert_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_insert_list)
	var off =  HBoxContainer.new()
	off.add_theme_constant_override("separation", 6)
	body.add_child(off)
	_insert_ox = main._paste_spin(off, "ΔX", 0.0)
	_insert_oy = main._paste_spin(off, "ΔY", 0.0)
	_insert_oz = main._paste_spin(off, "ΔZ", 0.0)
	_insert_dialog.confirmed.connect(_on_insert_components_confirmed)
	parent.add_child(_insert_dialog)

func _show_insert_components_chooser(path: String) -> void:
	var main = host
	_insert_path = path
	for c in _insert_list.get_children():
		c.queue_free()
	_insert_checks.clear()
	if not main.view.doc.has_method("sxp_component_info"):
		insert_components_from(path)
		return
	var info: Dictionary = main.view.doc.sxp_component_info(path)
	if not bool(info.get("ok", false)):
		main._on_status("Insert failed: " + str(info.get("error", path)))
		return
	var names: PackedStringArray = info.get("body_names", PackedStringArray())
	var ids: PackedStringArray = info.get("body_ids", PackedStringArray())
	var vols: PackedFloat32Array = info.get("volumes", PackedFloat32Array())
	for i in range(names.size()):
		var cb =  CheckBox.new()
		cb.button_pressed = true
		var vol =  vols[i] if i < vols.size() else 0.0
		cb.text = "%s  (%.0f mm³)" % [names[i], vol]
		cb.set_meta("body_id", ids[i] if i < ids.size() else "")
		_insert_list.add_child(cb)
		_insert_checks.append(cb)
	if names.is_empty():
		main._on_status("Insert failed: no bodies in " + path.get_file())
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
	var main = host
	if main.current_path.strip_edges() == "":
		return ""
	return main.current_path.get_base_dir()

func _export_3mf_filename() -> String:
	var main = host
	var stem =  ""
	if main.current_path.strip_edges() != "":
		stem = main.current_path.get_file().get_basename()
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
	var main = host
	if _export_3mf_path_dir != "":
		return _export_3mf_path_dir
	if main.file_dialog == null or not is_instance_valid(main.file_dialog):
		return ""
	var dir =  str(main.file_dialog.current_dir).strip_edges()
	if dir.begins_with("user://") or dir.begins_with("res://"):
		dir = ProjectSettings.globalize_path(dir)
	return dir.trim_suffix("/").trim_suffix("\\")

## Snapshot every LineEdit that is not get_line_edit() whose text is an
## existing absolute directory. Call only while the dialog is still visible.
func _snapshot_export_3mf_path_dir() -> String:
	var main = host
	if main.file_dialog == null or not is_instance_valid(main.file_dialog):
		return ""
	var name_edit: LineEdit = null
	if main.file_dialog.has_method("get_line_edit"):
		var le: Variant = main.file_dialog.get_line_edit()
		if le is LineEdit:
			name_edit = le as LineEdit
	for c in main.file_dialog.find_children("*", "LineEdit", true, false):
		var edit =  c as LineEdit
		if edit == null or edit == name_edit:
			continue
		var t =  str(edit.text).strip_edges()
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
	var main = host
	if main.file_dialog == null or path == "":
		return
	var file =  str(main.file_dialog.current_file)
	var edit =  _file_dialog_name_edit()
	if file == "" and edit != null:
		file = str(edit.text)
	main.file_dialog.current_dir = path
	if file != "":
		main.file_dialog.current_file = file
		if edit != null and is_instance_valid(edit):
			edit.text = file
	_wire_file_name_edit()
	if main.file_dialog.visible:
		_focus_file_name_field(true)
		_restore_save_as_selection.call_deferred()

func _file_dialog_name_edit() -> LineEdit:
	var main = host
	if main.file_dialog == null:
		return null
	if main.file_dialog.has_method("get_line_edit"):
		var le: Variant = main.file_dialog.get_line_edit()
		if le is LineEdit:
			return le as LineEdit
	for c in main.file_dialog.find_children("*", "LineEdit", true, false):
		var edit =  c as LineEdit
		if edit != null:
			return edit
	return null

func _export_3mf_line_edit_live() -> LineEdit:
	var main = host
	if main.file_dialog == null or not is_instance_valid(main.file_dialog) or not main.file_dialog.visible:
		return null
	var edit =  _file_dialog_name_edit()
	if edit == null or not is_instance_valid(edit) or not edit.is_inside_tree():
		return null
	return edit

func _focus_file_name_field(select_all := true) -> void:
	var main = host
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	var edit =  _file_dialog_name_edit()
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
	var main = host
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	var edit =  _file_dialog_name_edit()
	if edit == null or not is_instance_valid(edit) or not edit.is_inside_tree():
		return
	edit.grab_focus()
	if select_all:
		edit.select_all()

func _select_file_name_next_frame(select_all := true) -> void:
	var main = host
	if not main.is_inside_tree():
		return
	await main.get_tree().process_frame
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	if not select_all:
		return
	var edit =  _file_dialog_name_edit()
	if edit == null:
		return
	edit.select_all()

func _focus_export_3mf_filename() -> void:
	var main = host
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	if main._file_action != Main.FileAction.EXPORT_3MF:
		return
	var edit =  _export_3mf_line_edit_live()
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
	var main = host
	if not (event is InputEventMouseButton):
		return
	var mb =  event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	var edit =  _export_3mf_line_edit_live()
	if edit == null:
		return
	# Deferred select after the caret click, then one more frame so the caret
	# cannot win. Same pattern as the Distance / dim blanks. Guarded so a
	# close that frees the edit cannot use-after-free.
	_deferred_focus_export_3mf_filename.call_deferred()
	_select_export_3mf_name_next_frame()

func _select_export_3mf_name_next_frame() -> void:
	var main = host
	if not main.is_inside_tree():
		return
	await main.get_tree().process_frame
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	if main._file_action != Main.FileAction.EXPORT_3MF:
		return
	var edit =  _export_3mf_line_edit_live()
	if edit == null:
		return
	edit.select_all()

func _on_export_3mf_name_changed(new_text: String) -> void:
	var main = host
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	var edit =  _export_3mf_line_edit_live()
	if edit == null:
		return
	_export_3mf_accept_name = new_text.strip_edges()

func _watch_export_3mf_path_edit() -> void:
	var main = host
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	if main._file_action != Main.FileAction.EXPORT_3MF:
		return
	var name_edit: LineEdit = null
	if main.file_dialog.has_method("get_line_edit"):
		var le: Variant = main.file_dialog.get_line_edit()
		if le is LineEdit:
			name_edit = le as LineEdit
	for c in main.file_dialog.find_children("*", "LineEdit", true, false):
		var edit =  c as LineEdit
		if edit == null or edit == name_edit:
			continue
		if not edit.text_changed.is_connected(_on_export_3mf_path_changed):
			edit.text_changed.connect(_on_export_3mf_path_changed)

func _on_export_3mf_path_changed(new_text: String) -> void:
	var main = host
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	if main._file_action != Main.FileAction.EXPORT_3MF:
		return
	var t =  new_text.strip_edges()
	if t.begins_with("user://") or t.begins_with("res://"):
		t = ProjectSettings.globalize_path(t)
	if t.is_absolute_path() and DirAccess.dir_exists_absolute(t):
		_export_3mf_path_dir = t.trim_suffix("/").trim_suffix("\\")

func _on_file_dialog_ok_pressed() -> void:
	var main = host
	if main._file_action != Main.FileAction.EXPORT_3MF:
		return
	var edit =  _file_dialog_name_edit()
	if edit != null and is_instance_valid(edit) and edit.is_inside_tree():
		_export_3mf_accept_name = edit.text.strip_edges()
	# Snapshot only while the dialog is still visible. FileDialog's own
	# pressed handler hide()s and can reset Path: to current_dir (HOME).
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	var shown =  _snapshot_export_3mf_path_dir()
	if shown != "":
		_export_3mf_path_dir = shown

func _on_file_dialog_dismissed() -> void:
	var main = host
	if main.file_dialog != null and is_instance_valid(main.file_dialog) and main.file_dialog.visible:
		main.file_dialog.hide()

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
	var main = host
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	if main._file_action != Main.FileAction.SAVE_AS:
		return
	var edit =  _file_dialog_name_edit()
	if edit == null:
		return
	edit.grab_focus()
	var suggested =  str(main.file_dialog.current_file)
	if suggested == "":
		suggested = edit.text
	if suggested == "" or (not edit.has_selection() and edit.text != suggested):
		return
	edit.text = ""
	main.file_dialog.current_file = ""
	edit.caret_column = 0

func _restore_save_as_selection() -> void:
	var main = host
	if main.file_dialog == null or not main.file_dialog.visible:
		return
	if main._file_action != Main.FileAction.SAVE_AS:
		return
	var edit =  _file_dialog_name_edit()
	if edit == null:
		return
	var file =  str(main.file_dialog.current_file)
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
	var main = host
	if not (event is InputEventKey):
		return
	var key =  event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	_on_file_dialog_dismissed()
	var vp =  main.file_dialog.get_viewport() if main.file_dialog != null else null
	if vp != null:
		vp.set_input_as_handled()

func _file_dialog_is_visible() -> bool:
	var main = host
	return main.file_dialog != null and is_instance_valid(main.file_dialog) and main.file_dialog.visible

func _sync_open_button(_unused: Variant = null) -> void:
	var main = host
	if main._file_action != Main.FileAction.OPEN:
		return
	if main.file_dialog == null or not is_instance_valid(main.file_dialog) or not main.file_dialog.visible:
		return
	_hook_open_file_lists()
	var edit =  _file_dialog_name_edit()
	if edit == null:
		return
	var text =  edit.text.strip_edges()
	if text.begins_with("user://") or text.begins_with("res://"):
		text = ProjectSettings.globalize_path(text)
	if not text.to_lower().ends_with(".sxp"):
		return
	var path =  text
	if not path.is_absolute_path():
		path = str(main.file_dialog.current_dir).path_join(text)
	if not FileAccess.file_exists(path):
		return
	main.file_dialog.current_file = path.get_file()
	var ok =  main.file_dialog.get_ok_button()
	if ok != null:
		ok.disabled = false

func _hook_open_file_lists() -> void:
	var main = host
	if main.file_dialog == null or not is_instance_valid(main.file_dialog):
		return
	for c in main.file_dialog.find_children("*", "ItemList", true, false):
		var lst =  c as ItemList
		if lst != null:
			_hook_one_open_list(lst)
	for c in main.file_dialog.find_children("*", "Tree", true, false):
		var tree =  c as Tree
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
	var main = host
	if main.file_dialog == null or not is_instance_valid(main.file_dialog):
		return
	if not main.file_dialog.visible:
		main.file_dialog.current_file = ""
		return
	_wire_file_name_edit()
	if main._file_action == Main.FileAction.SAVE_AS:
		_focus_file_name_field(true)
	if main._file_action == Main.FileAction.OPEN:
		_hook_open_file_lists()
		_hook_open_file_lists.call_deferred()
		_sync_open_button.call_deferred()

func _on_open_file_tree_selected() -> void:
	var main = host
	if main._file_action != Main.FileAction.OPEN or main.file_dialog == null:
		return
	for c in main.file_dialog.find_children("*", "Tree", true, false):
		var tree =  c as Tree
		if tree == null:
			continue
		var item =  tree.get_selected()
		if item == null:
			continue
		_apply_open_list_name(item.get_text(0))
		return

func _apply_open_list_name(raw: String) -> void:
	var main = host
	if main._file_action != Main.FileAction.OPEN:
		return
	var name =  raw.strip_edges()
	if name == "" or name.ends_with("/") or name.ends_with("\\"):
		return
	var edit =  _file_dialog_name_edit()
	if edit != null and edit.text.strip_edges() != name:
		edit.text = name
	_sync_open_button()

func _show_file_dialog(action: Main.FileAction, mode: FileDialog.FileMode, filter: String) -> void:
	var main = host
	main._file_action = action
	main.file_dialog.file_mode = mode
	main.file_dialog.filters = PackedStringArray([filter])
	if action == Main.FileAction.SAVE_AS:
		main.file_dialog.current_file = main.current_path.get_file() if main.current_path != "" else "untitled.sxp"
		if main.current_path.is_absolute_path():
			main.file_dialog.current_dir = main.current_path.get_base_dir()
	if action == Main.FileAction.OPEN:
		main.file_dialog.current_file = ""
	if action == Main.FileAction.EXPORT_3MF:
		var dir =  _export_3mf_start_dir()
		if dir != "":
			main.file_dialog.current_dir = dir
		main.file_dialog.current_file = _export_3mf_filename()
		_export_3mf_accept_name = ""
		_export_3mf_path_dir = ""
		var ok =  main.file_dialog.get_ok_button()
		if ok != null:
			# button_down runs while the dialog is still visible, before
			# FileDialog's own pressed handler hide()s and resets Path:.
			if not ok.button_down.is_connected(_on_file_dialog_ok_pressed):
				ok.button_down.connect(_on_file_dialog_ok_pressed)
			if not ok.pressed.is_connected(_on_file_dialog_ok_pressed):
				ok.pressed.connect(_on_file_dialog_ok_pressed)
	main.file_dialog.popup_centered()
	_wire_file_name_edit()
	if action == Main.FileAction.EXPORT_3MF:
		_focus_export_3mf_filename.call_deferred()
		_watch_export_3mf_path_edit.call_deferred()
	elif action == Main.FileAction.SAVE_AS or action == Main.FileAction.OPEN:
		_focus_file_name_field.call_deferred()
	if action == Main.FileAction.OPEN:
		var edit =  _file_dialog_name_edit()
		if edit != null and not edit.text_changed.is_connected(_sync_open_button):
			edit.text_changed.connect(_sync_open_button)
		if not main.file_dialog.dir_selected.is_connected(_sync_open_button):
			main.file_dialog.dir_selected.connect(_sync_open_button)
		_hook_open_file_lists()
		_sync_open_button.call_deferred()

func _save_current() -> void:
	var main = host
	if main.current_path == "":
		_show_file_dialog(Main.FileAction.SAVE_AS, FileDialog.FILE_MODE_SAVE_FILE, "*.sxp ; SolidExpress")
		return
	var reenter_fid =  ""
	var reenter_pose: Dictionary = {}
	var kept_dims: Array = []
	var fin: Dictionary = {}
	if main.sketch_mode != null and main.sketch_mode.active:
		if main.sketch_chrome != null:
			fin = main.sketch_chrome.finish_snapshot()
		reenter_pose = main.camera.capture_pose()
		kept_dims = main.sketch_mode.dimensions.duplicate(true)
		reenter_fid = main.sketch_mode.exit_sketch()
	var saved =  main.view.save(main.current_path)
	if saved:
		main._last_saved_revision = main.view.doc.revision()
		_push_recent(main.current_path)
	if reenter_fid != "" and main.sketch_mode.begin_edit(reenter_fid, false):
		# Hold restack, then restore the live zoom, then place labels. begin_edit
		# fits the view; apply_pose without the hold restacks those fit-view
		# stacks at 150 px and parks 45° on 20 (N1b).
		if main.sketch_mode.has_method("keep_current_view"):
			main.sketch_mode.keep_current_view()
		main.camera.apply_pose(reenter_pose)
		if main.sketch_mode.has_method("reapply_dimension_records"):
			main.sketch_mode.reapply_dimension_records(
					kept_dims if not kept_dims.is_empty() else main.sketch_mode.dimensions)
		# Save re-entry is not a pencil click. Do not print "Editing sketch".
		main._on_sketch_session_started("")
		if main.sketch_chrome != null and not fin.is_empty():
			main.sketch_chrome.finish_restore(fin)
		main.view.refresh_sketch_pads(main.sketch_mode.editing_fid)
		main.sketch_mode.set_tool(SketchMode.Tool.SELECT)
	if saved:
		# begin_edit re-enters the camera and may emit "Sketch view fit"
		# on a deferred frame; keep the Saved line as the last status.
		main._on_status("Saved " + main.current_path)
		call_deferred("_on_status", "Saved " + main.current_path)
	else:
		main._on_status("Save FAILED: " + main.current_path)

func _on_file_selected(path: String) -> void:
	var main = host
	var action =  main._file_action
	main._file_action = Main.FileAction.NONE
	match action:
		Main.FileAction.OPEN:
			main._open_document(path)
		Main.FileAction.SAVE_AS:
			if not path.ends_with(".sxp"):
				path += ".sxp"
			main.current_path = path
			_save_current()
		Main.FileAction.IMPORT_STEP:
			_import_step_file(path)
		Main.FileAction.IMPORT_STL:
			_import_stl_file(path)
		Main.FileAction.EXPORT_STEP:
			main._on_status("Exported STEP" if main.view.doc.export_step(path) else "STEP export failed")
		Main.FileAction.EXPORT_STL:
			main._on_status("Exported STL" if main.view.doc.export_stl(path, true) else "STL export failed")
		Main.FileAction.EXPORT_CONTEXT:
			if not path.ends_with(".md"):
				path += ".md"
			var f =  FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(main.view.doc.export_context())
				f.close()
				main._on_status("Exported AI context: " + path)
			else:
				main._on_status("Context export failed: " + path)
		Main.FileAction.EXPORT_DRAWING:
			if not path.ends_with(".svg"):
				path += ".svg"
			if main.view.doc.export_drawing_svg(path, 1.0):
				main._on_status("Exported drawing: " + path)
			else:
				main._on_status("Drawing export failed (empty document?)")
		Main.FileAction.INSERT_SXP:
			_insert_sxp_selection(PackedStringArray([path]))
		Main.FileAction.IMPORT_DXF:
			var fid: String = main.view.doc.import_dxf(path)
			if fid == "":
				main._on_status("DXF import failed")
			else:
				main.view.graph_changed()
				main._on_status("Imported DXF sketch")
		Main.FileAction.EXPORT_3MF:
			var typed =  _export_3mf_accept_name.strip_edges()
			_export_3mf_accept_name = ""
			if typed == "" and main.file_dialog != null:
				var edit =  _file_dialog_name_edit()
				if edit != null and is_instance_valid(edit) and edit.is_inside_tree():
					typed = edit.text.strip_edges()
			# Bare name: join onto the path-field snapshot from OK, or onto
			# current_dir when that snapshot is empty (ItemList browse).
			if _export_3mf_is_bare_name(typed) and main.file_dialog != null:
				var dir =  _export_3mf_dialog_dir()
				_export_3mf_path_dir = ""
				if dir != "":
					path = dir.path_join(typed)
				else:
					path = _resolve_export_3mf_path(typed, path)
			else:
				_export_3mf_path_dir = ""
				path = _resolve_export_3mf_path(typed, path)
			path = _with_3mf_extension(path)
			if main.file_dialog != null and path.is_absolute_path():
				main.file_dialog.current_dir = path.get_base_dir()
				main.file_dialog.current_file = path.get_file()
			if main.view.doc.export_3mf(path):
				_last_export_dir = path.get_base_dir()
				main._on_status("Exported 3MF → " + path)
			else:
				var detail =  ""
				if main.view.doc.has_method("last_export_error"):
					detail = str(main.view.doc.last_export_error())
				main._on_status("3MF export failed — " + detail)
		Main.FileAction.EXPORT_GLTF:
			main._on_status("Exported glTF" if main.view.doc.export_gltf(path) else "glTF export failed")
		Main.FileAction.EXPORT_IMAGE:
			_export_image_to(path)
		Main.FileAction.EXPORT_DRAWING_DXF:
			if not path.ends_with(".dxf"):
				path += ".dxf"
			main._on_status("Exported DXF" if main.view.doc.export_drawing_dxf(path) else "DXF export failed")
		Main.FileAction.EXPORT_DRAWING_PDF:
			if not path.ends_with(".pdf"):
				path += ".pdf"
			main._on_status("Exported PDF" if main.view.doc.export_drawing_pdf(path) else "PDF export failed")

func _export_image_to(path: String) -> void:
	var main = host
	var ok: bool = await export_image(path)
	main._on_status("Exported PNG → " + path if ok else "PNG export failed")

## File → Export Image. Transparent backdrop writes a real alpha channel.
func export_image(path: String) -> bool:
	var main = host
	if path.strip_edges() == "":
		return false
	if not path.is_absolute_path():
		path = ProjectSettings.globalize_path(path)
	if not path.to_lower().ends_with(".png"):
		path += ".png"
	var img =  await main.capture_viewport_image()
	if img == null:
		return false
	var err =  img.save_png(path)
	return err == OK

## OS drag-and-drop onto the window (STL / SVG / STEP / .sxp).
func _on_files_dropped(files: PackedStringArray) -> void:
	var main = host
	if files.is_empty():
		return
	# Prefer the first recognized file; multi-drop imports STL/STEP in order.
	var handled =  0
	for path in files:
		var lower =  path.to_lower()
		if lower.ends_with(".sxp"):
			main._confirm_discard(func() -> void: main._open_document(path))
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
			if main.view.doc.import_dxf(path) != "":
				main.view.graph_changed()
				handled += 1
				main._on_status("Imported DXF")
		else:
			main._on_status("Unsupported drop: " + path.get_file())
	if handled == 0 and files.size() > 0:
		pass  # status already set per-file / unsupported
	elif handled > 1:
		main._on_status("Imported %d files" % handled)

func _import_step_file(path: String) -> bool:
	var main = host
	var fid: String = main.view.doc.graph_add_import_step(path, 1.0)
	if fid == "":
		# Fallback: direct import when graph add fails.
		var ids: PackedStringArray = main.view.doc.import_step(path)
		main.view.graph_changed()
		if ids.is_empty():
			main._on_status("STEP import failed")
			return false
		main.view.select_entity(ids[0], "")
		_after_import_select(ids[0], "")
		main._on_status("Imported STEP (%d bodies)" % ids.size())
		return true
	main.view.graph_changed()
	var body =  main.view.body_of_feature(fid)
	_after_import_select(body, fid)
	main._on_status("Imported STEP — adjust Scale in the HUD / properties")
	return body != ""

func _import_stl_file(path: String) -> bool:
	var main = host
	var fid: String = main.view.doc.graph_add_import_stl(path, 1.0)
	if fid == "":
		var ids: PackedStringArray = main.view.doc.import_stl(path)
		main.view.graph_changed()
		if ids.is_empty():
			main._on_status("STL import failed")
			return false
		_after_import_select(ids[0], "")
		main._on_status("Imported STL mesh")
		return true
	main.view.graph_changed()
	var body =  main.view.body_of_feature(fid)
	_after_import_select(body, fid)
	main._on_status("Imported STL — one body selected; edit Scale to fit")
	return body != ""

## After mesh/STEP import: select the whole body (one selection) and surface scale UI.
func _after_import_select(body: String, fid: String) -> void:
	var main = host
	if body != "":
		main.view.select_entity(body, "")
		main.camera.frame_selection()
	if fid != "" and main.timeline != null and main.timeline.property_panel != null:
		main.timeline.property_panel.open(fid)

## Drop SVG onto a face under the cursor (or ground) as a sketch picture underlay.
func _import_svg_to_surface(path: String) -> bool:
	var main = host
	var tex =  _load_svg_texture(path)
	if tex == null:
		main._on_status("SVG load failed: " + path.get_file())
		return false
	var face =  ""
	var body =  ""
	if main.interaction != null:
		var hit =  main._pick_under_cursor()
		face = str(hit.get("face", ""))
		body = str(hit.get("body", ""))
	if main.sketch_mode.active:
		# Already sketching — replace underlay on the current plane.
		var sz =  _svg_size_for_current_surface(face, body, tex)
		main.sketch_mode.set_sketch_picture(tex, sz)
		main._on_status("SVG underlay on sketch (%.0f × %.0f mm) — scale via picture size" % [sz.x, sz.y])
		return true
	if face != "" and body != "":
		main._start_sketch_on_face(face, body)
	else:
		main._start_sketch_on_ground()
	var size =  _svg_size_for_current_surface(face, body, tex)
	main.sketch_mode.set_sketch_picture(tex, size)
	main._on_status("SVG on surface (%.0f × %.0f mm) — edit size to scale" % [size.x, size.y])
	return true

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
	var main = host
	var aspect =  1.0
	if tex != null and tex.get_height() > 0:
		aspect = float(tex.get_width()) / float(tex.get_height())
	var base =  100.0
	if face != "" and body != "":
		var bb: Dictionary = main.view.doc.measure_bbox(body)
		if not bb.is_empty():
			var s: Vector3 = bb["max"] - bb["min"]
			base = maxf(10.0, minf(s.x, minf(s.y, s.z)) * 0.8)
	var w =  base
	var h =  base
	if aspect >= 1.0:
		h = base / aspect
	else:
		w = base * aspect
	return Vector2(w, h)
