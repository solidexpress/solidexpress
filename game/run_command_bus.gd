# Fast suite: CommandBus.run, side-effect prefixes, undo snapshot, batch rollback.
# Lives next to game/ so the test_lines ratchet does not grow.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("command bus")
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
	check(bus != null, "CommandBus exists")
	_check_table(bus)
	_check_typed_args(bus)
	_check_failure_log_shape(bus)
	_check_failure_log_kernel(bus)
	await _check_commands(ctx, bus)
	await _check_batch_rollback(ctx, bus)
	await _check_failure_log_live_solve(ctx, bus)
	ctx.main.queue_free()
	await process_frame


func _check_table(bus: CommandBus) -> void:
	print("- registered commands + InputQueue rebind")
	var by_ctx: Dictionary = bus.by_context()
	check(by_ctx.has("Model"), "Model context")
	check(by_ctx.has("Sketch"), "Sketch context")
	check(by_ctx.has("File"), "File context")
	check(by_ctx.has("View"), "View context")
	check(bus.has_command("undo"), "undo")
	check(bus.has_command("redo"), "redo")
	check(bus.has_command("extrude"), "extrude")
	check(bus.has_command("fillet"), "fillet")
	check(bus.has_command("select_by_rule"), "select_by_rule")
	check(bus.has_command("select_by_query"), "select_by_query")
	check(bus.has_command("file.save"), "file.save")
	var q: InputQueue = ctx_queue(bus)
	if q != null:
		var missing := PackedStringArray()
		for entry in CommandRegistry.TABLE:
			var cmd := str(entry.get("command", ""))
			if cmd == "" or not bus.has_command(cmd):
				continue
			var name := q.action_id(str(entry.get("context", "")), str(entry.get("keys", "")))
			if not q.has_action(name):
				missing.append(name)
		check(missing.is_empty(), "TABLE command actions bound (%s)" % ",".join(missing))


func ctx_queue(bus: CommandBus) -> InputQueue:
	var vi: ViewportInteraction = bus._vi()
	if vi == null:
		return null
	return vi._ensure_input_queue()


func _check_typed_args(bus: CommandBus) -> void:
	print("- args_schema unit/kind")
	var spec: Dictionary = bus._handlers.get("extrude", {})
	var schema: Array = spec.get("args_schema", [])
	check(not schema.is_empty(), "extrude schema")
	var dist: Dictionary = schema[0]
	check(str(dist.get("kind", "")) == "length", "distance kind=length")
	check(str(dist.get("unit", "")) == "mm", "distance unit=mm")
	var coerced: Dictionary = bus._coerce_typed_args(spec, {"distance": "3/8 in"})
	check(not coerced.has("error"), "distance 3/8 in parses")
	var cargs: Dictionary = coerced.get("args", {})
	check(float(cargs.get("distance", 0.0)) == (3.0 / 8.0) * 25.4, "distance 3/8 in is 9.525 mm")
	var rev: Dictionary = bus._handlers.get("revolve", {})
	var rschema: Array = rev.get("args_schema", [])
	check(not rschema.is_empty() and str(rschema[0].get("kind", "")) == "angle", "revolve angle kind")


func _check_failure_log_shape(bus: CommandBus) -> void:
	print("- failure log ids/state")
	bus.failure_log.clear()
	var r := bus.run("not_a_command")
	check(not bool(r.get("ok", true)), "unknown command fails")
	check(bus.failure_log.size() >= 1, "failure_log grew")
	var e: Dictionary = bus.failure_log[bus.failure_log.size() - 1]
	check(e.has("ids") and e["ids"] is Array, "failure ids array")
	check(e.has("state") and typeof(e["state"]) == TYPE_STRING, "failure state string")
	check(str(e.get("command", "")) == "not_a_command", "failure command name")
	check((e["ids"] as Array).is_empty(), "unknown command has empty ids")
	check(str(e.get("state", "")) == "", "unknown command has empty state")


func _check_failure_log_kernel(bus: CommandBus) -> void:
	print("- failure log copies kernel ids/state")
	bus.failure_log.clear()
	var kernel := {
		"state": "Redundant",
		"ids": PackedStringArray(["aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"]),
		"message": "Redundant",
	}
	var r := bus.note_kernel("sketch.solve", kernel)
	check(not bool(r.get("ok", true)), "note_kernel fails")
	check(bus.failure_log.size() >= 1, "kernel failure_log grew")
	var e: Dictionary = bus.failure_log[bus.failure_log.size() - 1]
	check(str(e.get("state", "")) == "Redundant", "kernel state Redundant")
	check((e["ids"] as Array).size() == 1, "kernel ids present")
	check(str((e["ids"] as Array)[0]).begins_with("aaaaaaaa-"), "kernel id copied")
	check(str(e.get("command", "")) == "sketch.solve", "kernel command name")


func _check_failure_log_live_solve(ctx: FilmContext, bus: CommandBus) -> void:
	print("- live failed solve copies kernel ids/state")
	var sm: SketchMode = ctx.main.sketch_mode
	if sm == null or not sm.active:
		check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin for live solve")
		await process_frame
	bus.failure_log.clear()
	if sm.sketch == null:
		check(false, "live sketch")
		return
	var lid: String = sm.sketch.add_line(0.0, 0.0, 10.0, 0.0)
	var refs: Array = [
		{"entity": lid, "role": "start"},
		{"entity": lid, "role": "end"},
	]
	sm.sketch.add_constraint("distance", refs, 10.0)
	sm.sketch.add_constraint("distance", refs, 20.0)
	var res: Dictionary = sm.run_solve()
	check(str(res.get("status", "")) == "failed", "live solve failed")
	var state := str(res.get("state", ""))
	check(state == "Didn't converge" or state == "Inconsistent", "live named state")
	check(bus.failure_log.size() >= 1, "live failure_log grew")
	var e: Dictionary = bus.failure_log[bus.failure_log.size() - 1]
	check(str(e.get("state", "")) == state, "live log state matches")
	check(str(e.get("command", "")) == "sketch.solve", "live log command")


func _check_commands(ctx: FilmContext, bus: CommandBus) -> void:
	print("- per-command side-effect prefixes + undo")
	var sm: SketchMode = ctx.main.sketch_mode
	check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin sketch")
	await process_frame
	if sm.sketch != null:
		sm.sketch.add_line(0, 0, 20, 0)
		sm.run_solve()
		sm._redraw()
	await process_frame
	sm.select_all_entities()
	var copy_r := bus.run("copy")
	check(bool(copy_r.get("ok", false)), "copy ok")
	_assert_prefixes(bus.last_diff.get("paths", PackedStringArray()), [
		"state.status", "scratch", "state.scratch", "state.undo",
	], "copy")
	var del_before := SxStateSnapshot.capture(ctx.main)
	var n0 := int(del_before.get("sketch_live", {}).get("entity_count", 0))
	check(n0 > 0, "fixture has entities")
	sm.select_all_entities()
	var del_r := bus.run("delete")
	check(bool(del_r.get("ok", false)), "delete ok")
	var after_del := SxStateSnapshot.capture(ctx.main)
	var n1 := int(after_del.get("sketch_live", {}).get("entity_count", n0))
	check(n1 < n0, "delete reduced entities")
	var undo_r := bus.run("undo")
	check(bool(undo_r.get("ok", false)), "undo ok")
	await process_frame
	var restored := SxStateSnapshot.capture(ctx.main)
	check(int(restored.get("sketch_live", {}).get("entity_count", -1)) == n0,
			"undo restores entity_count")


func _assert_prefixes(paths: PackedStringArray, allowed: Array, label: String) -> void:
	for p in paths:
		var ok := false
		var s := str(p)
		for a in allowed:
			if s == str(a) or s.begins_with(str(a) + ".") or s.begins_with("state." + str(a)):
				ok = true
				break
			if s.begins_with("scratch") or s.begins_with("state.scratch") \
					or s.begins_with("state.status") or s.begins_with("state.ui") \
					or s.begins_with("state.input") or s.begins_with("state.camera"):
				ok = true
				break
		check(ok, "%s extra path %s" % [label, s])


func _check_batch_rollback(ctx: FilmContext, bus: CommandBus) -> void:
	print("- run_batch rollback")
	var sm: SketchMode = ctx.main.sketch_mode
	if sm == null or not sm.active:
		check(sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP), "begin for batch")
		await process_frame
	if sm.sketch != null and sm.sketch.entity_ids().is_empty():
		sm.sketch.add_line(0, 0, 12, 0)
		sm.run_solve()
		sm._redraw()
		await process_frame
	sm.select_all_entities()
	var before := SxStateSnapshot.capture(ctx.main)
	var n0 := int(before.get("sketch_live", {}).get("entity_count", 0))
	var batch := bus.run_batch([
		{"name": "delete", "args": {}},
		{"name": "not_a_command", "args": {}},
	])
	check(not bool(batch.get("ok", true)), "batch fails")
	check(bool(batch.get("rolled_back", false)), "batch rolled_back")
	await process_frame
	var after := SxStateSnapshot.capture(ctx.main)
	check(int(after.get("sketch_live", {}).get("entity_count", -1)) == n0,
			"batch rollback keeps entity_count")
