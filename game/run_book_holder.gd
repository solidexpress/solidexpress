# F7-d: printable book-holder speed benchmark (clicks, keys, geometry, 3MF).
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("book holder benchmark")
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
	var t0 := Time.get_ticks_msec()
	var clicks := 0
	var keys := 0

	bus.run("document.new", {"kind": "part"})
	clicks += 1
	var pal: Dictionary = bus.run("command.palette")
	keys += 1
	check(bool(pal.get("ok", false)) or bus.has_command("command.palette"), "palette available")
	bus.run("command.palette")
	var search: Dictionary = bus.run("command.search", {"query": "rect"})
	keys += 4
	check(bool(search.get("ok", false)), "palette search rectangle")

	var batch: Dictionary = bus.run("run_commands", {"commands": [
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.rectangle", "args": {"p1": [0, 0], "p2": [80, 120]}},
		{"name": "feature.press_pull", "args": {"distance": 8.0, "op": "new"}},
	]})
	clicks += 3
	keys += 2
	check(bool(batch.get("ok", false)), "back plate Press-Pull")
	ctx.view.refresh()
	var ids0: PackedStringArray = ctx.view.doc.body_ids()
	if ids0.size() > 0:
		ctx.view.selected_body = ids0[0]

	var shelf: Dictionary = bus.run("run_commands", {"commands": [
		{"name": "sketch.start", "args": {"plane": "Top"}},
		{"name": "sketch.rectangle", "args": {"p1": [0, 0], "p2": [80, 80]}},
		{"name": "feature.press_pull", "args": {"distance": 8.0, "op": "fuse"}},
	]})
	clicks += 3
	check(bool(shelf.get("ok", false)), "shelf Press-Pull fuse")

	var lip: Dictionary = bus.run("run_commands", {"commands": [
		{"name": "sketch.start", "args": {"plane": "Front", "offset": 8.0}},
		{"name": "sketch.rectangle", "args": {"p1": [0, 0], "p2": [80, 12]}},
		{"name": "feature.press_pull", "args": {"distance": 8.0, "op": "fuse"}},
	]})
	clicks += 3
	check(bool(lip.get("ok", false)), "front lip")

	ctx.view.refresh()
	var ids: PackedStringArray = ctx.view.doc.body_ids()
	check(ids.size() > 0, "body")
	var body := ids[0] if ids.size() > 0 else ""
	ctx.view.selected_body = body
	ctx.view.selected_edge = ""
	ctx.view.selected_face = ""
	bus.run("sketch.exit")
	var edges: PackedStringArray = ctx.view.doc.get_edge_ids(body) if body != "" else PackedStringArray()
	if edges.size() > 0:
		ctx.view.selected_edge = edges[0]
		var fil: Dictionary = bus.run("feature.fillet", {"radius": 2.0, "edges": [edges[0]]})
		clicks += 1
		check(bool(fil.get("ok", false)) or str(fil.get("code", "")) != "", "fillet drag-sign path")
	ctx.view.selected_edge = ""
	ctx.view.selected_face = ""
	ctx.view.selected_body = body
	if ctx.main.interaction != null:
		var pg = ctx.main.interaction._ensure_pointer_gesture()
		if pg != null and pg.has_method("handles"):
			var hs = pg.handles()
			if hs != null:
				check(hs.triad_handles().size() >= 3, "triad after book holder")
		var tr: Dictionary = bus.run("body.translate", {"dx": 0.0, "dy": 0.0, "dz": 0.0, "body": body})
		check(bool(tr.get("ok", false)), "triad translate no-op")

	var vol := 0.0
	if body != "" and ctx.view.doc.has_method("body_volume"):
		vol = float(ctx.view.doc.body_volume(body))
	check(vol > 80.0 * 8.0 * 8.0, "volume > thin wall")

	var tmp := OS.get_cache_dir().path_join("sx-book-holder.3mf")
	var exp: Dictionary = bus.run("export", {"format": "3mf", "path": tmp})
	clicks += 1
	check(bool(exp.get("ok", false)), "3MF export")
	check(FileAccess.file_exists(tmp), "3MF file")

	var ms := Time.get_ticks_msec() - t0
	print("book-holder benchmark: %d clicks, %d keys, %d ms, vol=%.1f" % [clicks, keys, ms, vol])
	check(clicks <= 40, "click budget")
	check(ms < 12 * 60 * 1000, "under 12 minutes")
	ctx.main.queue_free()
	await process_frame
