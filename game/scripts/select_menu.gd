class_name SelectMenu
extends RefCounted
## Right-click Select… submenu: valid_select_rules only, live preview, CommandBus commit.

const RULE_ID0 := 100
const RULE_LABELS := {
	"tangent_connected": "Tangent connected",
	"loop": "Loop",
	"chain": "Chain",
	"equal_radius": "Equal radius",
	"equal_length": "Equal length",
	"parallel_faces": "Parallel faces",
	"same_size_fillet": "Same size fillet",
	"hole_faces": "Hole faces",
	"bounded_faces": "Bounded faces",
	"connected_to_end_face": "Connected to end face",
}

var _host: Node
var _submenu: PopupMenu
var _rules: PackedStringArray = PackedStringArray()
var _seeds: PackedStringArray = PackedStringArray()
var _preview_on := false


func bind(host: Node) -> void:
	_host = host


func seeds_from_view(view) -> PackedStringArray:
	var out := PackedStringArray()
	if view == null:
		return out
	for e in view.selected_edges:
		out.append(str(e))
	if out.is_empty() and str(view.selected_edge) != "":
		out.append(str(view.selected_edge))
	for f in view.selected_faces:
		out.append(str(f))
	if out.is_empty() and str(view.selected_face) != "":
		out.append(str(view.selected_face))
	return out


func open_context(vi: Node, screen_pos: Vector2) -> void:
	if vi == null:
		return
	_host = vi
	var menu: PopupMenu = vi.get("_context_menu")
	if menu == null:
		return
	menu.clear()
	var view = vi.get("view")
	var has: bool = view != null and str(view.selected_body) != ""
	if has:
		menu.add_item("Fillet", 1)
		menu.add_item("Chamfer", 16)
		if view.selected_face != "":
			menu.add_item("Sketch on face…", 2)
			menu.add_item("Set as active plane", 8)
			menu.add_item("Look at face", 6)
			menu.add_item("Push/Pull (drag orange arrow)", 7)
		populate(menu, view)
		menu.add_item("Hide", 3)
		menu.add_item("Isolate", 4)
		menu.add_separator()
		menu.add_item("Cut", 20)
		menu.add_item("Copy", 21)
		menu.add_item("Paste", 22)
		menu.add_item("Paste Special…", 23)
		menu.add_separator()
		menu.add_item("Delete", 5)
		menu.add_item("Fit selection", 12)
	else:
		menu.add_item("Set Active Plane… (click face)", 14)
		if bool(vi.get("_active_plane_custom")):
			menu.add_item("Reset Active Plane (ground)", 15)
		if view != null and view.has_clipboard():
			menu.add_item("Paste", 22)
			menu.add_item("Paste Special…", 23)
			menu.add_separator()
		menu.add_item("Fit all", 10)
		menu.add_item("Unhide all", 11)
		menu.add_item("Orientation… (Space)", 13)
	var global_pos: Vector2 = vi.get_global_transform_with_canvas() * screen_pos
	menu.position = Vector2i(global_pos)
	menu.popup()


func on_context_id(vi: Node, id: int) -> void:
	if id >= RULE_ID0:
		_on_rule_pressed(id)
		return
	vi._on_context_id_core(id)


func populate(menu: PopupMenu, view) -> void:
	_rules = PackedStringArray()
	_seeds = seeds_from_view(view)
	if _submenu != null and is_instance_valid(_submenu):
		_submenu.queue_free()
	_submenu = null
	if _seeds.is_empty() or view == null or view.doc == null:
		return
	if not view.doc.has_method("valid_select_rules"):
		return
	_rules = view.doc.valid_select_rules(_seeds)
	if _rules.is_empty():
		return
	_submenu = PopupMenu.new()
	_submenu.name = "SelectByRule"
	_submenu.visible = false
	menu.add_child(_submenu)
	for i in _rules.size():
		var rule := str(_rules[i])
		_submenu.add_item(str(RULE_LABELS.get(rule, rule)), RULE_ID0 + i)
	_submenu.id_focused.connect(_on_rule_focused)
	_submenu.id_pressed.connect(_on_rule_pressed)
	_submenu.popup_hide.connect(_on_hide)
	menu.add_submenu_node_item("Select…", _submenu)


func _on_rule_focused(id: int) -> void:
	var idx := id - RULE_ID0
	if idx < 0 or idx >= _rules.size():
		return
	var view = _host.get("view") if _host != null else null
	if view == null or view.doc == null:
		return
	var r: Dictionary = view.doc.select_rule(_seeds, str(_rules[idx]), {})
	var faces: Array = []
	var edges: Array = []
	for item in r.get("refs", []):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var kind := str(item.get("kind", ""))
		var eid := str(item.get("id", ""))
		if kind == "face":
			faces.append(eid)
		elif kind == "edge":
			edges.append(eid)
	view.set_preview_refs(faces, edges)
	_preview_on = true


func _on_rule_pressed(id: int) -> void:
	var idx := id - RULE_ID0
	if idx < 0 or idx >= _rules.size():
		return
	_clear_preview()
	var bus: CommandBus = _host.call("_ensure_command_bus") if _host != null else null
	if bus == null:
		return
	bus.run("select_by_rule", {"rule": str(_rules[idx]), "seeds": _seeds})


func _on_hide() -> void:
	_clear_preview()


func _clear_preview() -> void:
	if not _preview_on:
		return
	_preview_on = false
	var view = _host.get("view") if _host != null else null
	if view != null:
		view.clear_preview_refs()
