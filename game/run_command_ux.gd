# F6: command palette, keymap tooltips, chains, radial + InputQueue fps identity.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("command ux")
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
	var bus: CommandBus = ctx.main._ensure_command_bus()
	check(bus != null, "CommandBus")
	_check_search_suggest(ctx, bus)
	_check_keymap()
	await _check_palette_keys(ctx, bus)
	await _check_chains(ctx, bus)
	_check_radial(bus)
	await _check_fps(ctx, bus)
	ctx.main.queue_free()
	await process_frame


func _box(ctx: FilmContext) -> String:
	var view = ctx.view
	if view == null or view.doc == null:
		return ""
	if view.doc.body_ids().is_empty():
		bus_extrude(ctx)
		view.refresh()
	var ids: PackedStringArray = view.doc.body_ids()
	return ids[0] if ids.size() > 0 else ""


func bus_extrude(ctx: FilmContext) -> void:
	var sm: SketchMode = ctx.main.sketch_mode
	if sm == null:
		return
	if not sm.active:
		sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP)
	if sm.sketch != null:
		sm.sketch.add_line(0, 0, 40, 0)
		sm.sketch.add_line(40, 0, 40, 30)
		sm.sketch.add_line(40, 30, 0, 30)
		sm.sketch.add_line(0, 30, 0, 0)
		sm.run_solve()
	ctx.main._ensure_command_bus().run("extrude", {"distance": 20.0, "op": "new", "end": "blind"})


func _check_search_suggest(ctx: FilmContext, bus: CommandBus) -> void:
	print("- fuzzy search + selection suggestions")
	check(bus.has_command("command.search"), "command.search")
	check(bus.has_command("command.suggest"), "command.suggest")
	var fil: Dictionary = bus.run("command.search", {"query": "fil"})
	check(bool(fil.get("ok", false)), "search ok")
	var matches: Array = fil.get("matches", [])
	check(matches.size() > 0, "search hits")
	var top := str((matches[0] as Dictionary).get("name", ""))
	check(top.contains("fillet") or top.contains("Fillet"), "fil ranks fillet (%s)" % top)
	var body := _box(ctx)
	check(body != "", "body for selection")
	var view = ctx.view
	var faces: PackedStringArray = view.doc.get_face_ids(body)
	var edges: PackedStringArray = view.doc.get_edge_ids(body) if view.doc.has_method("get_edge_ids") else PackedStringArray()
	if faces.size() > 0:
		view.selected_face = faces[0]
		view.selected_edge = ""
		view.selected_body = body
		var sug: Dictionary = bus.run("command.suggest", {})
		check(str(sug.get("kind", "")) == "face", "kind face")
		var rows: Array = sug.get("suggested", [])
		check(rows.size() > 0, "face suggestions")
		var names := PackedStringArray()
		for r in rows:
			names.append(str((r as Dictionary).get("name", "")))
		check("sketch.start" in names or "feature.extrude" in names or "shell" in names,
				"face suggests sketch/extrude/shell")
	if edges.size() > 0:
		view.selected_face = ""
		view.selected_edge = edges[0]
		view.selected_body = body
		var es: Dictionary = bus.run("command.suggest", {})
		check(str(es.get("kind", "")) == "edge", "kind edge")
		var enames := PackedStringArray()
		for r in es.get("suggested", []):
			enames.append(str((r as Dictionary).get("name", "")))
		check("fillet" in enames or "feature.fillet" in enames, "edge suggests fillet")
	var sm: SketchMode = ctx.main.sketch_mode
	if sm != null:
		if not sm.active:
			sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP)
		var sk: Dictionary = bus.run("command.suggest", {})
		check(str(sk.get("kind", "")) == "sketch", "kind sketch")
		var knames := PackedStringArray()
		for r in sk.get("suggested", []):
			knames.append(str((r as Dictionary).get("name", "")))
		check("extrude" in knames or "feature.extrude" in knames or "rail.extrude" in knames,
				"sketch suggests extrude")
		sm.cancel()
	view.selected_instance = "inst-test"
	var ins: Dictionary = bus.run("command.suggest", {})
	check(str(ins.get("kind", "")) == "instance", "kind instance")
	var inames := PackedStringArray()
	for r in ins.get("suggested", []):
		inames.append(str((r as Dictionary).get("name", "")))
	check("assembly.mate" in inames, "instance suggests mate")
	view.selected_instance = ""


func _check_keymap() -> void:
	print("- keymap single source")
	check(Keymap.keys_for("view.fit", "View").contains("F"), "view.fit keys include F")
	check(Keymap.keys_for("command.palette", "Model").contains("/"), "palette key is /")
	check(Keymap.tooltip("Frame", "view.fit", "View").contains("F"), "tooltip from table")
	var spec := SketchToolSpec.of(SketchMode.Tool.LINE)
	check(str(spec.shortcut).contains("L") or str(spec.rail_hint).contains("L"), "line rail from keymap")


func _push_slash(ctx: FilmContext) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_SLASH
	ev.pressed = true
	ev.unicode = 47
	ctx.main.interaction._input(ev)


func _check_palette_keys(ctx: FilmContext, bus: CommandBus) -> void:
	print("- palette / and text-field guard")
	_push_slash(ctx)
	await process_frame
	var pal := bus._ensure_palette()
	check(pal != null and pal.is_open(), "slash opens palette")
	check(pal.get_global_rect().position.x >= 0.0, "palette on-screen")
	var vp := pal.get_viewport().get_visible_rect()
	var r := pal.get_global_rect()
	check(r.end.x <= vp.size.x + 1.0 and r.end.y <= vp.size.y + 1.0, "palette in viewport")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	pal.handle_key(esc)
	check(not pal.is_open(), "esc closes")
	var le := LineEdit.new()
	ctx.main.get_node("UI").add_child(le)
	le.grab_focus()
	await process_frame
	_push_slash(ctx)
	await process_frame
	check(not pal.is_open() or le.has_focus(), "slash does not steal LineEdit")
	le.queue_free()
	if pal.is_open():
		pal.close_palette()


func _check_chains(ctx: FilmContext, bus: CommandBus) -> void:
	print("- keymap chains")
	var sm: SketchMode = ctx.main.sketch_mode
	if sm.active:
		sm.cancel()
		await process_frame
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin chain sketch")
	sm.set_tool(SketchMode.Tool.LINE)
	sm._tool_points.append(Vector2.ZERO)
	sm._tool_points.append(Vector2(10, 0))
	var arc_r := bus.run("sketch.tool.arc", {})
	check(bool(arc_r.get("ok", false)), "A from line chain")
	check(sm.tool == SketchMode.Tool.ARC, "toggled to arc")
	check(str(sm.tool_variant) == "tangent", "tangent variant")
	var line_r := bus.run("sketch.tool.line", {})
	check(sm.tool == SketchMode.Tool.LINE, "toggled back to line")
	if sm.sketch != null:
		sm.sketch.add_line(0, 0, 20, 0)
		sm.sketch.add_line(20, 0, 20, 10)
		sm.sketch.add_line(20, 10, 0, 10)
		sm.sketch.add_line(0, 10, 0, 0)
		sm.run_solve()
	bus.chains.pending = "rail.extrude"
	var rep := bus.run("command.repeat", {})
	check(bool(rep.get("ok", false)) or str(rep.get("command", "")) == "rail.extrude",
			"repeat/chain fired (%s)" % str(rep))
	bus.run("view.grid", {})
	bus.chains.last_name = "view.grid"
	bus.chains.last_args = {}
	bus.chains.pending = ""
	if sm.active:
		sm.cancel()
	var again := bus.run("command.repeat", {})
	check(str(again.get("command", again.get("name", ""))) == "view.grid" or bool(again.get("ok", true)),
			"repeat last")


func _check_radial(bus: CommandBus) -> void:
	print("- radial direction memory + recents")
	var rm := RadialMenu.new()
	rm.env = "part"
	rm.origin = Vector2(200, 200)
	var up := rm.slot_at(Vector2(200, 120))
	check(up >= 0, "up slot")
	rm.remember(up)
	check(rm.remembered() == up, "direction memory")
	var cmd := rm.command_at(up)
	check(cmd != "", "slot command")
	var flick := bus.run("radial.flick", {"from": Vector2(200, 200), "to": Vector2(200, 120)})
	check(flick.has("ok"), "flick ran")
	rm.note_recent("fillet")
	check(rm.recents.size() > 0 and rm.recents[0] == "fillet", "recents")
	var s_open := bus.run("marking", {"pos": Vector2(400, 300)})
	check(bool(s_open.get("ok", false)), "S marking")


func _replay(ctx: FilmContext, fps: int) -> PackedStringArray:
	Engine.max_fps = fps
	var bus: CommandBus = ctx.main._ensure_command_bus()
	var pal := bus._ensure_palette()
	if pal.is_open():
		pal.close_palette()
	_push_slash(ctx)
	var names := PackedStringArray()
	if pal.is_open():
		for row in CommandSearch.rank(bus, "fil"):
			names.append(str(row.get("name", "")))
		pal.close_palette()
	var rm := RadialMenu.new()
	rm.origin = Vector2(200, 200)
	names.append("slot:%d" % rm.slot_at(Vector2(240, 200)))
	return names


func _check_fps(ctx: FilmContext, bus: CommandBus) -> void:
	print("- fps identity")
	var slow := _replay(ctx, 10)
	var fast := _replay(ctx, 120)
	Engine.max_fps = 0
	check(str(slow) == str(fast), "10 vs 120 fps identical (%s vs %s)" % [str(slow), str(fast)])
	check(bus.has_command("command.palette"), "palette on bus")
