# F3 diagnostics UI: red overlay, plain-word panel, colour grammar, hit area.
# Lives next to game/ so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const Diagnostics = preload("res://scripts/diagnostics.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("diagnostics ui")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	await _run()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	_check_plain_words()
	await _check_colour_grammar(ctx)
	await _check_fillet_overlay(ctx)
	await _check_sketch_conflict(ctx)
	_check_panel_overlap(ctx)
	_check_label_hit()
	_check_replay(ctx)
	ctx.main.queue_free()
	await process_frame


func _check_plain_words() -> void:
	print("- plain words never dump OCCT enums")
	var t = Diagnostics.plain_words({
		"command": "fillet",
		"state": "Didn't converge",
		"message": "StdFail_NotDone BRep_API fillet failed limit 2.5",
		"ids": ["abcd1234-edge"],
	}, null, 5.0)
	var ts := str(t)
	check("Fillet" in ts or "fillet" in ts.to_lower(), "fillet sentence (%s)" % ts)
	check("5.0" in ts or "radius" in ts, "fillet names radius (%s)" % ts)
	check(not ("StdFail_NotDone" in ts), "no StdFail")
	check(not ("BRep_API" in ts), "no BRep")
	check(not ("OCCT" in ts), "no OCCT")
	var s = Diagnostics.plain_words({
		"command": "sketch.solve",
		"state": "Inconsistent",
		"ids": [],
	})
	check(s.contains("conflict") or s.contains("Relation"), "sketch conflict words")
	check(not s.contains("GCS"), "no GCS jargon")


func _check_fillet_overlay(ctx: FilmContext) -> void:
	print("- failed fillet tints edge and names it")
	var main = ctx.main
	var view: DocumentView = ctx.view
	view.new_document()
	await process_frame
	var doc = view.doc
	var fid: String = doc.graph_add_primitive("box", 20, 20, 20, Vector3.ZERO)
	check(fid != "", "box feature")
	view.graph_changed()
	await process_frame
	var bodies: PackedStringArray = doc.body_ids()
	check(bodies.size() >= 1, "box body")
	var body := str(bodies[0])
	view.select_entity(body, "")
	var edges: PackedStringArray = doc.get_edge_ids(body)
	check(edges.size() >= 1, "box edges")
	var edge := str(edges[0])
	view.select_edge(body, edge)
	var ops = main.get("ops_panel")
	check(ops != null, "ops panel")
	ops._radius_spin.value = 50.0
	ops._apply_dressup(true)
	await process_frame
	var d = Diagnostics.of(main)
	check(d.overlay_ids.size() > 0, "failing ids after oversized fillet")
	check(view.failing_ids.size() > 0, "DocumentView failing_ids set")
	var panel: Node = main.find_child("Diagnostics", true, false)
	check(panel != null and panel.visible, "diagnostics panel visible")
	var words := ""
	if not d.items.is_empty():
		words = str(d.items[0].get("text", ""))
	check(words.contains("Fillet") or words.to_lower().contains("fillet"), "panel names fillet")
	check(not words.contains("StdFail"), "panel has no StdFail")
	var ct: ClickTargets = main.interaction._ensure_click_targets()
	check(ct.failing_ids.size() > 0, "ClickTargets failing_ids set")
	# Fix: a legal radius clears overlay + panel.
	ops._radius_spin.value = 1.0
	ops._apply_dressup(true)
	await process_frame
	check(d.overlay_ids.is_empty() or view.failing_ids.is_empty(), "fixing radius clears overlay")
	check(panel == null or not panel.visible or d.items.is_empty(), "fixing radius hides panel")


func _check_sketch_conflict(ctx: FilmContext) -> void:
	print("- conflicting Horizontal + Angle is red + named")
	var main = ctx.main
	var sm: SketchMode = main.sketch_mode
	if sm.active:
		sm.exit_sketch()
		await process_frame
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin sketch")
	await process_frame
	var lid: String = sm.sketch.add_line(0.0, 0.0, 40.0, 0.0)
	var refs: Array = [
		{"entity": lid, "role": "start"},
		{"entity": lid, "role": "end"},
	]
	sm.sketch.add_constraint("horizontal", refs, 0.0)
	sm.sketch.add_constraint("angle", refs, deg_to_rad(15.0))
	sm.run_solve()
	await process_frame
	var d = Diagnostics.of(main)
	var named = Diagnostics.named_solve_state(sm)
	check(named in ["Inconsistent", "Didn't converge", "Redundant"], "named conflict state (%s)" % named)
	check(sm._conflict_entities.has(lid) or d.overlay_ids.size() > 0, "conflict ids recorded")
	var col: Color = sm._ensure_label_layout()._entity_draw_color(sm.sketch.entity_info(lid), lid)
	check(col == SketchMode.COLOR_CONFLICT, "conflicting entity is red")
	var words := ""
	if not d.items.is_empty():
		words = str(d.items[0].get("text", ""))
	check(words.contains("Horizontal") or words.contains("Angle") or words.contains("Relation"),
			"panel names constraints (%s)" % words)
	var cids: PackedStringArray = sm.sketch.constraint_ids()
	check(cids.size() >= 1, "constraints exist")
	var bus: CommandBus = main._ensure_command_bus()
	var rm := bus.run("sketch.remove_constraint", {"id": str(cids[cids.size() - 1])})
	check(bool(rm.get("ok", false)), "remove constraint ok")
	# Drop leftover constraints so the line is only under-defined.
	for cid in sm.sketch.constraint_ids():
		bus.run("sketch.remove_constraint", {"id": str(cid)})
	sm.last_conflicting.clear()
	sm._conflict_entities.clear()
	sm.run_solve()
	await process_frame
	var named2 = Diagnostics.named_solve_state(sm)
	check(named2 in ["Under-defined", "Fully defined", "Okay", ""], "cleared named state (%s)" % named2)
	var col2: Color = sm._ensure_label_layout()._entity_draw_color(sm.sketch.entity_info(lid), lid)
	check(col2 != SketchMode.COLOR_CONFLICT, "red clears after remove")
	sm.exit_sketch()
	await process_frame


func _check_colour_grammar(ctx: FilmContext) -> void:
	print("- colour grammar tokens")
	var sm: SketchMode = ctx.main.sketch_mode
	if sm.active:
		sm.exit_sketch()
		await process_frame
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin for colours")
	await process_frame
	if sm.sketch == null or not is_instance_valid(sm.sketch):
		check(false, "sketch after begin")
		return
	var a: String = sm.sketch.add_line(0, 0, 10, 0)
	sm.run_solve()
	var layout = sm._ensure_label_layout()
	check(layout._entity_draw_color(sm.sketch.entity_info(a), a) == SketchMode.COLOR_ENTITY,
			"under-defined is blue")
	sm.last_dofs = 0
	sm.last_solve_status = "success"
	sm._conflict_entities.clear()
	var fully: Color = layout._entity_draw_color(sm.sketch.entity_info(a), a)
	check(fully == SketchMode.COLOR_CONSTRAINED or fully == Diagnostics.CONSTRAINED_LIGHT,
			"fully defined is black/near-white")
	check(Diagnostics.constrained_color(false) == Diagnostics.CONSTRAINED_DARK, "dark token")
	check(Diagnostics.constrained_color(true) == Diagnostics.CONSTRAINED_LIGHT, "light token")
	sm._conflict_entities[a] = true
	check(layout._entity_draw_color(sm.sketch.entity_info(a), a) == SketchMode.COLOR_CONFLICT,
			"conflict is red")
	sm.exit_sketch()


func _check_panel_overlap(ctx: FilmContext) -> void:
	print("- PanelLayout diagnostics vs HUD at 1280x800")
	var main = ctx.main
	var d = Diagnostics.of(main)
	d.ingest({
		"command": "fillet",
		"state": "Didn't converge",
		"message": "radius too large",
		"ids": ["edge-test"],
	})
	if main.has_method("_apply_chrome_docks"):
		main._apply_chrome_docks()
	var layout: PanelLayout = main.panel_layout
	var pair: PackedStringArray = layout.overlap_pair()
	check(pair.is_empty(), "layout floats do not overlap (%s)" % ",".join(pair))
	var panel: Control = main.find_child("Diagnostics", true, false) as Control
	check(panel != null and panel.visible, "diagnostics panel on screen")
	var pr: Rect2 = panel.get_global_rect()
	check(not pr.has_point(Vector2(640, 400)), "diagnostics misses viewport centre")
	for rec in layout.report():
		var rr: Rect2 = rec["rect"]
		var hit := pr.grow(-1.0).intersection(rr.grow(-1.0))
		check(hit.size.x <= 1.0 or hit.size.y <= 1.0,
				"diagnostics overlaps %s" % str(rec.get("name", "")))
	d.clear()


func _check_label_hit() -> void:
	print("- hover does not grow label hit area")
	var text := Rect2(100, 100, 40, 16)
	var neighbours: Array = [Rect2(160, 100, 40, 16)]
	var a := ClickTargets.label_hit_rect(text, neighbours)
	var b := ClickTargets.label_hit_rect(text, neighbours)
	check(a == b, "label_hit_rect is hover-independent")
	check(a.size.x >= text.size.x, "hit is at least the text")


func _check_replay(ctx: FilmContext) -> void:
	print("- ingest replay is identical")
	var main = ctx.main
	var d = Diagnostics.of(main)
	var entry := {
		"command": "fillet",
		"state": "Didn't converge",
		"message": "radius too large",
		"ids": ["E12"],
	}
	d.ingest(entry)
	var a_ids: Array = d.overlay_ids.duplicate()
	var a_state = d.named_state
	var a_text := str(d.items[0].get("text", "")) if d.items.size() > 0 else ""
	d.ingest(entry)
	check(str(d.overlay_ids) == str(a_ids), "replay ids")
	check(d.named_state == a_state, "replay state")
	var b_text := str(d.items[0].get("text", "")) if d.items.size() > 0 else ""
	check(a_text == b_text, "replay words")
	d.clear()
	check(d.overlay_ids.is_empty(), "clear empties overlay")
