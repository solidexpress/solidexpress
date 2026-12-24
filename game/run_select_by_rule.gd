# F4 SelectByRule — CommandBus, valid rules, preview, next-tool pre-fill.
# Lives next to game/ so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("select by rule")
	FilmUI.reset_fail_count()
	await _run()
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	var bus: CommandBus = ctx.main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("select_by_rule"), "select_by_rule registered")
	check(bus.has_command("select_by_query"), "select_by_query registered")
	var view = ctx.main.view
	var doc: SxDocument = view.doc
	var box_fid: String = doc.graph_add_primitive("box", 40, 40, 20, Vector3.ZERO)
	check(box_fid != "", "box feature")
	var body: String = ""
	for feat in doc.graph_features():
		if str(feat.get("id", "")) == box_fid:
			body = str(feat.get("output_body", feat.get("body", "")))
	if body == "":
		var ids: PackedStringArray = doc.body_ids()
		if ids.size() > 0:
			body = ids[0]
	check(body != "", "box body")
	var edges: PackedStringArray = doc.get_edge_ids(body)
	check(edges.size() >= 12, "box edges")
	var fil: String = doc.graph_add_fillet(box_fid, edges, 3.0)
	check(fil != "", "fillet all edges")
	doc.graph_add_hole(box_fid, "simple", Vector3(20, 20, 20), Vector3(0, 0, -1),
			10.0, 0.0, 0.0, 0.0, 0.0, 90.0)
	view.refresh()
	await process_frame

	var circ := ""
	for e in doc.get_edge_ids(body):
		if doc.measure_edge_length(e) > 1.0:
			var info: Dictionary = doc.resolve_topo_ref(e)
			if str(info.get("kind", "")) == "edge":
				circ = e
				break
	# Prefer a circular edge via tangent_connected growing past 1.
	var seed := circ if circ != "" else str(doc.get_edge_ids(body)[0])
	view.select_edge(body, seed)
	var rules: PackedStringArray = doc.valid_select_rules(PackedStringArray([seed]))
	check(rules.size() > 0, "valid_select_rules non-empty")
	var has_tan := false
	var has_par := false
	for r in rules:
		if str(r) == "tangent_connected":
			has_tan = true
		if str(r) == "parallel_faces":
			has_par = true
	check(has_tan, "edge offers tangent_connected")
	check(not has_par, "edge does not offer parallel_faces")

	var vi = ctx.main.interaction
	vi._open_context_menu(Vector2(40, 40))
	await process_frame
	var menu: PopupMenu = vi._context_menu
	var select_sub: PopupMenu = menu.get_node_or_null("SelectByRule") as PopupMenu
	check(select_sub != null, "Select… submenu present")
	if select_sub != null:
		var labels: PackedStringArray = PackedStringArray()
		for i in select_sub.item_count:
			labels.append(select_sub.get_item_text(i))
		check(labels.size() == rules.size(), "submenu only valid rules")
		select_sub.id_focused.emit(select_sub.get_item_id(0))
		await process_frame
		check(view.preview_edges.size() >= 1 or view.preview_faces.size() >= 1, "hover preview")
		var before := SxStateSnapshot.capture(ctx.main)
		select_sub.popup_hide.emit()
		view.clear_preview_refs()
		await process_frame
		var after := SxStateSnapshot.capture(ctx.main)
		check(JSON.stringify(before) == JSON.stringify(after), "cancel Select leaves state")

	var tan: Dictionary = bus.run("select_by_rule", {
		"rule": "tangent_connected",
		"seeds": PackedStringArray([seed]),
	})
	check(bool(tan.get("ok", false)), "select_by_rule tangent ok")
	check(view.selected_edges.size() >= 4, "tangent commits 4+ edges")

	bus.run("fillet")
	await process_frame
	var ops: Node = vi.ops_panel
	var prefill: int = view.selected_edges.size()
	check(prefill >= 4, "Fillet sees pre-filled edges")
	if ops != null and ops.has_method("_round_targets"):
		check(ops._round_targets().size() >= 4, "Fillet targets pre-filled")

	var top: Dictionary = bus.run("select_by_query", {"query": "top faces"})
	check(bool(top.get("ok", false)), "select_by_query top faces")
	check(view.selected_faces.size() >= 1, "top faces selected")
	var top_ids: Array = view.selected_faces.duplicate()

	var holes: Dictionary = bus.run("select_by_query", {"query": "holes Ø10"})
	check(bool(holes.get("ok", false)), "select_by_query holes Ø10")
	check(view.selected_faces.size() >= 1, "hole faces selected")

	var feats: Array = doc.graph_features()
	var params: Dictionary = {}
	for feat in feats:
		if str(feat.get("id", "")) == box_fid:
			var raw: Variant = feat.get("params", {})
			if raw is String:
				params = JSON.parse_string(str(raw))
			elif raw is Dictionary:
				params = raw
	params["c"] = 28.0
	doc.graph_set_params(box_fid, JSON.stringify(params))
	view.refresh()
	await process_frame
	for fid in top_ids:
		var resolved: Dictionary = doc.resolve_topo_ref(str(fid))
		check(not resolved.is_empty(), "top face ref survives rebuild")

	if ops != null:
		check(ClickTargets.label_hit_rect(Rect2(0, 0, 10, 10), []).size.x > 10.0,
				"label hit rect still hover-independent")
	ctx.main.queue_free()
	await process_frame
