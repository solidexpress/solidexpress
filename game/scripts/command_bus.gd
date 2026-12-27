class_name CommandBus
extends RefCounted
## Godot-side user-action layer. Every menu item, key, context verb, rail
## button, sketch finish, and edit undo/redo/clipboard goes through run().
## Kernel Command / CommandStack stay underneath SxDocument. Stage 3 MCP is
## a thin wrapper over this table — do not add a server here.

var main: Node
## command name → spec {name, context, keys, args_schema, undo, apply, can_run}
var _handlers: Dictionary = {}
var applying := false
var _run_depth := 0
var running_name := ""
var last_result: Dictionary = {}
var last_diff: Dictionary = {}
var last_status := ""
## {command, message, ids, state, code} — ids/state from F1; code from F5.
var failure_log: Array = []
## Last structured refusal produced during apply(); apply returns this instead of _ok().
var _pending_refusal: Dictionary = {}
## Sketch entity clipboard (moved off SketchMode).
var _entity_clipboard: Array = []
var _entity_clipboard_cut := false
## Viewport context menu (moved off ViewportInteraction).
var _context_menu: PopupMenu
## Selection undo stack for select_by_rule / select_by_query.
var _sel_undo: Array = []
## Last committed topo ids (next-tool pre-fill).
var last_select_ids: PackedStringArray = PackedStringArray()
var mcp
var chains: CommandChains = CommandChains.new()
var command_palette: CommandPalette


func bind(node: Node) -> void:
	main = node
	_handlers.clear()
	_register_all()
	_rebind_input_queue()
	ExactField.env_provider = Callable(self, "_exact_env")


func register(spec: Dictionary) -> void:
	var name := str(spec.get("name", ""))
	if name == "":
		return
	if not spec.has("args_schema"):
		spec["args_schema"] = []
	_handlers[name] = spec


func has_command(name: String) -> bool:
	return _handlers.has(name)


func entries() -> Array:
	return _handlers.values()


func by_context() -> Dictionary:
	var out := {}
	for spec in _handlers.values():
		var ctx := str(spec.get("context", ""))
		if not out.has(ctx):
			out[ctx] = []
		(out[ctx] as Array).append(spec)
	return out


func describe(name: String) -> String:
	var spec: Dictionary = _handlers.get(name, {})
	return str(spec.get("desc", CommandRegistry.describe(str(spec.get("keys", "")))))


func run(name: String, args: Dictionary = {}) -> Dictionary:
	if name != "select_by_rule" and name != "select_by_query" and name != "undo":
		_sel_undo.clear()
	var spec: Dictionary = _handlers.get(name, {})
	if spec.is_empty():
		return _fail(name, "unknown command", args)
	var can: Callable = spec.get("can_run", Callable())
	if can.is_valid() and not bool(can.call(_state())):
		return _fail(name, "cannot run", args)
	var before := _snapshot()
	var apply: Callable = spec.get("apply", Callable())
	if not apply.is_valid():
		return _fail(name, "no apply", args)
	var coerced := _coerce_typed_args(spec, args)
	if coerced.has("error"):
		return _fail(name, str(coerced.get("error", "bad number")), args)
	var packed: Dictionary = coerced.get("args", args.duplicate())
	packed["_command"] = name
	_run_depth += 1
	applying = true
	running_name = name
	var raw: Variant = apply.call(packed)
	_run_depth -= 1
	applying = _run_depth > 0
	if not applying:
		running_name = ""
	var after := _snapshot()
	last_diff = {"before": before, "after": after, "paths": _changed_paths(before, after)}
	var result := _normalize(name, raw)
	if not bool(result.get("ok", false)):
		_append_failure(name, result)
	var st := str(result.get("status", ""))
	if st != "":
		last_status = st
		_emit_status(st)
	last_result = result
	var undo := str(spec.get("undo", "none"))
	chains.note(name, packed if packed is Dictionary else args, undo, bool(result.get("ok", false)))
	if bool(result.get("ok", false)) and name != "command.palette" and name != "radial.flick":
		var vi := _vi()
		if vi != null and vi.marking_menu != null:
			vi.marking_menu.note_recent(name)
	if _run_depth == 0 and mcp != null:
		var rec = mcp.get("_macro")
		if rec != null and rec.has_method("note_run"):
			rec.note_run(name, packed if packed is Dictionary else args, bool(result.get("ok", false)))
	return result


func run_handled(name: String, args: Dictionary = {}) -> bool:
	var r := run(name, args)
	return bool(r.get("handled", true))


func run_batch(cmds: Array) -> Dictionary:
	var n_ok := 0
	var failed := ""
	var undo_n := 0
	for item in cmds:
		var c: Dictionary = item if item is Dictionary else {"name": str(item)}
		var name := str(c.get("name", ""))
		var r := run(name, c.get("args", {}))
		if not bool(r.get("ok", false)):
			failed = name
			break
		n_ok += 1
		var spec: Dictionary = _handlers.get(name, {})
		if str(spec.get("undo", "none")) != "none":
			undo_n += 1
	if failed == "":
		return {"ok": true, "count": n_ok, "rolled_back": false, "failed_index": -1}
	var err: Dictionary = last_result.duplicate(true)
	for _i in undo_n:
		run("undo", {})
	return {
		"ok": false,
		"count": n_ok,
		"rolled_back": true,
		"failed": failed,
		"failed_index": n_ok,
		"error": err,
		"code": str(err.get("code", "batch.failed")),
		"message": str(err.get("message", failed)),
		"state": str(err.get("state", "")),
		"ids": err.get("ids", []),
	}


func run_commands(cmds: Array) -> Dictionary:
	return run_batch(cmds)


func try_key(event: InputEventKey, context: String) -> bool:
	var name := CommandRegistry.match_event(event, context)
	if name == "":
		return false
	if not has_command(name):
		return false
	return run_handled(name, {"event": event, "context": context})


func rebind_input_queue(q: InputQueue) -> void:
	if q == null:
		return
	for entry in CommandRegistry.TABLE:
		var cmd := str(entry.get("command", ""))
		if cmd == "" or not has_command(cmd):
			continue
		var action := q.action_id(str(entry.get("context", "")), str(entry.get("keys", "")))
		var captured := cmd
		q.bind_action(action, func(item: Dictionary) -> bool:
			return run_handled(captured, {"item": item, "from_table": true}))
	q.bind_action("command.palette", func(item: Dictionary) -> bool:
		return run_handled("command.palette", {"item": item}))
	q.bind_action("command.repeat", func(item: Dictionary) -> bool:
		return run_handled("command.repeat", {"item": item}))
	q.bind_action("radial.flick", func(item: Dictionary) -> bool:
		return run_handled("radial.flick", item.get("args", item)))


func _rebind_input_queue() -> void:
	var vi := _vi()
	if vi == null:
		return
	if vi.has_method("_ensure_input_queue"):
		rebind_input_queue(vi._ensure_input_queue())


func _register(name: String, context: String, keys: String, undo: String, apply: Callable, schema: Array = [], desc: String = "") -> void:
	register({
		"name": name,
		"context": context,
		"keys": keys,
		"undo": undo,
		"apply": apply,
		"args_schema": schema,
		"desc": desc,
	})


func _arg(name: String, kind: String, unit: String = "") -> Dictionary:
	return {"name": name, "kind": kind, "unit": unit}


func _exact_env() -> Dictionary:
	if main != null and main.get("view") != null:
		return ExactField.env_from_doc(main.view.doc)
	return {}


func _coerce_typed_args(spec: Dictionary, args: Dictionary) -> Dictionary:
	var out: Dictionary = args.duplicate()
	var env := ExactField.active_env()
	for field in spec.get("args_schema", []):
		if typeof(field) != TYPE_DICTIONARY:
			continue
		var n := str(field.get("name", ""))
		var kind := str(field.get("kind", ""))
		if n == "" or not out.has(n):
			continue
		if kind != "length" and kind != "angle":
			continue
		var v: Variant = out[n]
		if typeof(v) != TYPE_STRING:
			continue
		var parse_kind := "length" if kind == "length" else "angle"
		var r: Dictionary = ExactField.parse(str(v), env, parse_kind)
		if not bool(r.get("ok", false)):
			return {"error": str(r.get("error", "bad number"))}
		var val := float(r.get("value", 0.0))
		var unit := str(field.get("unit", ""))
		if kind == "angle" and unit == "rad":
			var named := str(r.get("unit", "deg"))
			if named != "rad":
				val = deg_to_rad(val)
		out[n] = val
		out[n + "_text"] = str(r.get("text", v))
	return {"args": out}


func _register_all() -> void:
	_register("undo", "Model", "Ctrl+Z", "auto", Callable(self, "_apply_undo"))
	_register("redo", "Model", "Ctrl+Y", "auto", Callable(self, "_apply_redo"))
	_register("cut", "Model", "Ctrl+X", "auto", Callable(self, "_apply_cut"))
	_register("copy", "Model", "Ctrl+C", "none", Callable(self, "_apply_copy"))
	_register("paste", "Model", "Ctrl+V", "auto", Callable(self, "_apply_paste"))
	_register("paste_special", "Model", "Ctrl+Shift+V", "part", Callable(self, "_apply_paste_special"))
	_register("select_all", "Model", "Ctrl+A", "none", Callable(self, "_apply_select_all"))
	_register("select_by_rule", "Model", "Select by rule", "none", Callable(self, "_apply_select_by_rule"), [
		_arg("rule", "enum"),
		_arg("seeds", "ids"),
	])
	_register("select_by_query", "Model", "Select by query", "none", Callable(self, "_apply_select_by_query"), [
		_arg("query", "text"),
	])
	_register("delete", "Model", "Del / Backspace", "auto", Callable(self, "_apply_delete"))
	_register("file.save", "File", "Ctrl+S", "none", Callable(self, "_apply_file_save"))
	_register("file.open", "File", "Ctrl+O", "none", Callable(self, "_apply_file_open"))
	_register("file.menu", "File", "File menu", "none", Callable(self, "_apply_file_menu"), [_arg("id", "enum")])
	_register("file.recent", "File", "Recent", "none", Callable(self, "_apply_recent_menu"), [_arg("id", "enum")])
	_register("insert.menu", "Model", "Insert menu", "part", Callable(self, "_apply_insert_menu"), [_arg("id", "enum")])
	_register("edit.menu", "Model", "Edit menu", "auto", Callable(self, "_apply_edit_menu"), [_arg("id", "enum")])
	_register("mode.menu", "View", "Mode menu", "none", Callable(self, "_apply_mode_menu"), [_arg("id", "enum")])
	_register("print.analyze", "Model", "Print analyze", "none", Callable(self, "_apply_print_analyze"))
	_register("print.orient", "Model", "Print orient", "none", Callable(self, "_apply_print_orient"))
	_register("edit.component", "Model", "Edit component", "part", Callable(self, "_apply_edit_component"))
	_register("extrude", "Sketch", "Extrude", "part", Callable(self, "_apply_extrude"), [
		_arg("distance", "length", "mm"),
		_arg("op", "enum"),
		_arg("end", "enum"),
		_arg("thin_thickness", "length", "mm"),
		_arg("draft_deg", "angle", "deg"),
	])
	_register("revolve", "Sketch", "Revolve", "part", Callable(self, "_apply_revolve"), [
		_arg("angle", "angle", "rad"),
		_arg("op", "enum"),
	])
	_register("loft", "Sketch", "Loft", "part", Callable(self, "_apply_loft"), [_arg("ruled", "bool")])
	_register("sweep", "Sketch", "Sweep", "part", Callable(self, "_apply_sweep"), [_arg("contact", "bool")])
	_register("fillet", "Model", "Fillet", "part", Callable(self, "_apply_fillet"))
	_register("sketch.remove_constraint", "Sketch", "Remove constraint", "none", Callable(self, "_apply_remove_constraint"), [_arg("id", "id")])
	_register("chamfer", "Model", "Chamfer", "part", Callable(self, "_apply_chamfer"))
	_register("boolean", "Model", "Boolean", "part", Callable(self, "_apply_boolean"), [_arg("op", "enum")])
	_register("hole", "Model", "O", "part", Callable(self, "_apply_hole"))
	_register("hole.place", "Model", "Shift+O", "none", Callable(self, "_apply_hole_place"))
	_register("hole.wizard", "Model", "Ctrl+Shift+O", "none", Callable(self, "_apply_hole_wizard"))
	_register("shell", "Model", "Shell", "part", Callable(self, "_apply_shell"), [_arg("mm", "length", "mm")])
	_register("section", "View", "K", "none", Callable(self, "_apply_section"))
	_register("section.plane", "View", "Section plane", "none", Callable(self, "_apply_section_plane"), [_arg("plane", "enum")])
	_register("view.display", "View", "Shift+W", "none", Callable(self, "_apply_display"))
	_register("view.grid", "View", "G", "none", Callable(self, "_apply_grid"))
	_register("view.orient", "View", "Space", "none", Callable(self, "_apply_orient"))
	_register("marking", "Model", "S", "none", Callable(self, "_apply_marking"))
	_register("ctx.hole", "Model", "Hole", "part", Callable(self, "_apply_ctx_hole"))
	_register("ctx.clash", "Model", "Clash", "none", Callable(self, "_apply_ctx_clash"))
	_register("ctx.triball", "Model", "TriBall", "none", Callable(self, "_apply_ctx_triball"))
	_register("ctx.rib", "Model", "Rib", "part", Callable(self, "_apply_ctx_rib"))
	_register("ctx.in_context", "Model", "In-context", "none", Callable(self, "_apply_ctx_in_context"))
	_register("ctx.convert_sheet", "Model", "Convert sheet", "part", Callable(self, "_apply_ctx_convert_sheet"))
	_register("ctx.weld", "Model", "Weld", "part", Callable(self, "_apply_ctx_weld"))
	_register("ctx.group", "Model", "Group", "none", Callable(self, "_apply_ctx_group"))
	_register("ctx.similar", "Model", "Similar", "none", Callable(self, "_apply_ctx_similar"))
	_register("ctx.hide", "Model", "Hide", "none", Callable(self, "_apply_ctx_hide"))
	_register("ctx.isolate", "Model", "Isolate", "none", Callable(self, "_apply_ctx_isolate"))
	_register("ctx.delete", "Model", "Delete", "part", Callable(self, "_apply_ctx_delete"))
	_register("ctx.print_check", "Model", "Print check", "none", Callable(self, "_apply_ctx_print_check"))
	_register("ctx.active_plane", "Model", "Active plane", "none", Callable(self, "_apply_ctx_active_plane"))
	_register("sketch.tool.select", "Sketch", "S", "none", Callable(self, "_apply_sketch_tool"), [_arg("tool", "enum")])
	_register("sketch.tool.line", "Sketch", "L", "none", Callable(self, "_apply_sketch_tool"))
	_register("sketch.tool.rect", "Sketch", "R", "none", Callable(self, "_apply_sketch_tool"))
	_register("sketch.tool.circle", "Sketch", "C", "none", Callable(self, "_apply_sketch_tool"))
	_register("sketch.tool.trim", "Sketch", "T", "none", Callable(self, "_apply_sketch_tool"))
	_register("sketch.tool.arc", "Sketch", "A", "none", Callable(self, "_apply_sketch_tool"))
	_register("sketch.tool.smart_dim", "Sketch", "D", "none", Callable(self, "_apply_sketch_tool"))
	_register("sketch.tool.extend", "Sketch", "E", "none", Callable(self, "_apply_sketch_tool"))
	_register("sketch.construction", "Sketch", "X", "none", Callable(self, "_apply_construction"))
	_register("sketch.action", "Sketch", "Sketch action", "auto", Callable(self, "_apply_sketch_action"), [_arg("action", "enum")])
	_register("rail.extrude", "Sketch", "Rail Extrude", "part", Callable(self, "_apply_rail_extrude"))
	_register("rail.revolve", "Sketch", "Rail Revolve", "part", Callable(self, "_apply_rail_revolve"))
	_register("rail.sweep", "Sketch", "Rail Sweep", "part", Callable(self, "_apply_rail_sweep"))
	_register("rail.loft", "Sketch", "Rail Loft", "part", Callable(self, "_apply_rail_loft"))
	_register("view.backdrop", "View", "Backdrop", "none", Callable(self, "_apply_backdrop"), [_arg("id", "enum")])
	_register("view.temp_axes", "View", "Temp axes", "none", Callable(self, "_apply_temp_axes"))
	_register("run_commands", "Model", "run_commands", "part", Callable(self, "_apply_run_commands"), [
		_arg("commands", "list"),
	])
	_register("history.list", "Model", "history.list", "none", Callable(self, "_apply_history_list"))
	_register("command.search", "Model", "/", "none", Callable(self, "_apply_command_search"), [
		_arg("query", "text"),
		_arg("kind", "enum"),
	], "Fuzzy search CommandBus verbs for the current selection")
	_register("command.suggest", "Model", "Suggest", "none", Callable(self, "_apply_command_suggest"), [
		_arg("kind", "enum"),
	], "Suggested commands for this selection")
	_register("command.palette", "Model", "/", "none", Callable(self, "_apply_command_palette"), [],
			"Open the command palette")
	_register("command.repeat", "Model", "Enter", "part", Callable(self, "_apply_command_repeat"), [],
			"Repeat last command or Extrude after a finished sketch")
	_register("command.chain_line_arc", "Sketch", "A", "none", Callable(self, "_apply_chain_line_arc"), [],
			"Toggle line ↔ tangent arc while sketching")
	_register("radial.flick", "Model", "Right-drag", "none", Callable(self, "_apply_radial_flick"), [
		_arg("from", "point"),
		_arg("to", "point"),
		_arg("env", "enum"),
	], "Fire the radial-menu slot in that direction")
	if mcp == null:
		mcp = (load("res://scripts/command_mcp.gd") as Script).new()
	mcp.bind(self)
	_maybe_start_mcp_stdio()


func _sm() -> SketchMode:
	if main == null:
		return null
	return main.get("sketch_mode") as SketchMode


func _vi() -> ViewportInteraction:
	if main == null:
		return null
	return main.get("interaction") as ViewportInteraction


func _view():
	if main == null:
		return null
	return main.get("view")


func _state() -> Dictionary:
	var sm := _sm()
	return {
		"sketching": sm != null and sm.active,
		"can_undo": _can_undo(),
		"can_redo": _can_redo(),
	}


func _can_undo() -> bool:
	var sm := _sm()
	if sm != null and sm.active:
		return sm.can_undo()
	var view = _view()
	return view != null and view.doc != null and view.doc.can_undo()


func _can_redo() -> bool:
	var sm := _sm()
	if sm != null and sm.active:
		return sm.can_redo()
	var view = _view()
	return view != null and view.doc != null and view.doc.can_redo()


func _snapshot() -> Dictionary:
	if main == null:
		return {}
	return {
		"state": SxStateSnapshot.capture(main),
		"scratch": main.session_scratch() if main.has_method("session_scratch") else {},
	}


func _changed_paths(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	_diff_nested(before, after, "", out)
	return out


func _diff_nested(a: Variant, b: Variant, path: String, out: PackedStringArray) -> void:
	if typeof(a) != typeof(b):
		out.append(path if path != "" else ".")
		return
	if a is Dictionary and b is Dictionary:
		var keys := {}
		for k in (a as Dictionary).keys():
			keys[k] = true
		for k in (b as Dictionary).keys():
			keys[k] = true
		for k in keys.keys():
			var child := ("%s.%s" % [path, str(k)]) if path != "" else str(k)
			_diff_nested((a as Dictionary).get(k), (b as Dictionary).get(k), child, out)
		return
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size() or a != b:
			out.append(path if path != "" else ".")
		return
	if a != b:
		out.append(path if path != "" else ".")


func _ok(extra: Dictionary = {}) -> Dictionary:
	_pending_refusal = {}
	var out := {"ok": true, "handled": true, "ids": [], "state": "", "code": ""}
	out.merge(extra, true)
	return out


func _code_of(name: String, message: String, state: String) -> String:
	if state != "":
		return state.to_lower().replace(" ", "_").replace("'", "")
	var m := message.to_lower()
	if m.contains("50%") or m.contains("would remove"):
		return "cut.fraction"
	if m.contains("open shell"):
		return "cut.open_shell"
	if m.contains("whole body") or m.contains("removed nothing"):
		return "cut.empty"
	if m.contains("limit") and m.contains("fillet"):
		return "fillet.limit"
	if m.contains("planar face"):
		return "shell.planar"
	if m.contains("half the") and m.contains("shell"):
		return "shell.thickness"
	if m.contains("one face") or (m.contains("mate") and m.contains("two")):
		return "mate.incomplete"
	if name != "":
		return "%s.failed" % name
	return "command.failed"


func refuse(command: String, message: String, extra: Dictionary = {}) -> Dictionary:
	var args: Dictionary = extra.duplicate()
	if not args.has("code") or str(args.get("code", "")) == "":
		args["code"] = _code_of(command, message, str(args.get("state", "")))
	return _fail(command, message, args)


func take_refusal() -> Dictionary:
	if _pending_refusal.is_empty():
		return {}
	var r: Dictionary = _pending_refusal.duplicate(true)
	_pending_refusal = {}
	return r


func _finish_apply(_command: String, extra: Dictionary = {}) -> Dictionary:
	if not _pending_refusal.is_empty():
		return take_refusal()
	return _ok(extra)


func _fail(name: String, message: String, args: Dictionary = {}) -> Dictionary:
	var ids: Array = _ids_of(args.get("ids", []))
	var state := str(args.get("state", ""))
	var code := str(args.get("code", ""))
	if code == "":
		code = _code_of(name, message, state)
	var r := {
		"ok": false,
		"handled": true,
		"command": name,
		"message": message,
		"ids": ids,
		"state": state,
		"code": code,
		"args": args,
	}
	_pending_refusal = r
	_append_failure(name, r)
	last_result = r
	return r


## Copy kernel OpResult / SolveResult fields (ids, named state) into the
## failure log. F3 diagnostics UI reads this; this pass only produces data.
func note_kernel(command: String, kernel: Dictionary) -> Dictionary:
	var ids: Array = _ids_of(kernel.get("ids", []))
	var state := str(kernel.get("state", ""))
	var message := str(kernel.get("message", state))
	var extra := {"ids": ids, "state": state}
	if kernel.has("radius"):
		extra["radius"] = kernel["radius"]
	return _fail(command, message, extra)


func _append_failure(name: String, result: Dictionary) -> void:
	var rec := {
		"command": name,
		"message": str(result.get("message", "")),
		"ids": _ids_of(result.get("ids", [])),
		"state": str(result.get("state", "")),
		"code": str(result.get("code", "")),
	}
	var args: Variant = result.get("args", {})
	if args is Dictionary and (args as Dictionary).has("radius"):
		rec["radius"] = float((args as Dictionary)["radius"])
	if not failure_log.is_empty():
		var last: Dictionary = failure_log[failure_log.size() - 1]
		if str(last.get("command", "")) == rec["command"] \
				and str(last.get("message", "")) == rec["message"] \
				and str(last.get("state", "")) == rec["state"] \
				and str(last.get("ids", [])) == str(rec["ids"]):
			return
	failure_log.append(rec)


func _ids_of(raw: Variant) -> Array:
	var ids: Array = []
	if raw is PackedStringArray:
		for x in raw:
			ids.append(str(x))
	elif raw is Array:
		for x in raw:
			ids.append(str(x))
	return ids


func _normalize(name: String, raw: Variant) -> Dictionary:
	if raw is Dictionary:
		var d: Dictionary = raw
		if not d.has("ok"):
			d["ok"] = true
		if not d.has("handled"):
			d["handled"] = true
		if not d.has("ids"):
			d["ids"] = []
		if not d.has("state"):
			d["state"] = ""
		if not d.has("code"):
			d["code"] = "" if bool(d.get("ok", true)) else _code_of(name, str(d.get("message", "")), str(d.get("state", "")))
		d["command"] = name
		return d
	if raw is bool:
		return {"ok": raw, "handled": true, "command": name, "ids": [], "state": "", "code": "" if raw else "%s.failed" % name}
	return {"ok": true, "handled": true, "command": name, "value": raw, "ids": [], "state": "", "code": ""}


func _emit_status(text: String) -> void:
	if text == "" or main == null:
		return
	var sm := _sm()
	if sm != null and sm.active:
		sm.status.emit(text)
		return
	var vi := _vi()
	if vi != null:
		vi.status.emit(text)
		return
	if main.has_method("_on_status"):
		main._on_status(text)


func _capture_selection() -> Dictionary:
	var view = _view()
	if view == null:
		return {}
	return {
		"body": str(view.selected_body),
		"face": str(view.selected_face),
		"edge": str(view.selected_edge),
		"faces": view.selected_faces.duplicate(),
		"edges": view.selected_edges.duplicate(),
		"bodies": view.selected_bodies.duplicate(),
	}


func _restore_selection(snap: Dictionary) -> void:
	var view = _view()
	if view == null or snap.is_empty():
		return
	view.selected_body = str(snap.get("body", ""))
	view.selected_face = str(snap.get("face", ""))
	view.selected_edge = str(snap.get("edge", ""))
	view.selected_faces.assign(snap.get("faces", []))
	view.selected_edges.assign(snap.get("edges", []))
	view.selected_bodies.assign(snap.get("bodies", []))
	view._apply_selection_materials()
	view._highlight_edge()
	view.selection_changed.emit(view.selected_body, view.selected_face)


func _commit_select_ids(ids: PackedStringArray) -> Dictionary:
	var view = _view()
	if view == null:
		return _fail("select", "no view")
	_sel_undo.append(_capture_selection())
	view.apply_topo_ids(ids)
	last_select_ids = ids
	var ops = _vi().ops_panel if _vi() != null else null
	if ops != null and ops.has_method("_emit_armed_dressup_status"):
		ops._emit_armed_dressup_status()
	var vi := _vi()
	if vi != null:
		vi._refresh_selection_strip()
	return _ok({"status": "Selected %d" % ids.size(), "ids": ids})


func _apply_select_by_rule(args: Dictionary) -> Dictionary:
	var view = _view()
	if view == null or view.doc == null:
		return _fail("select_by_rule", "no document")
	var seeds: PackedStringArray = PackedStringArray()
	var raw: Variant = args.get("seeds", [])
	if raw is PackedStringArray:
		seeds = raw
	elif raw is Array:
		for s in raw:
			seeds.append(str(s))
	if seeds.is_empty():
		var sm := SelectMenu.new()
		seeds = sm.seeds_from_view(view)
	var rule := str(args.get("rule", ""))
	var r: Dictionary = view.doc.select_rule(seeds, rule, args.get("params", {}))
	if not bool(r.get("ok", false)):
		return _fail("select_by_rule", str(r.get("message", "select_rule failed")), r)
	return _commit_select_ids(r.get("ids", PackedStringArray()))


func _apply_select_by_query(args: Dictionary) -> Dictionary:
	var view = _view()
	if view == null or view.doc == null:
		return _fail("select_by_query", "no document")
	var q := str(args.get("query", ""))
	var r: Dictionary = view.doc.eval_selector(q)
	if not bool(r.get("ok", false)):
		return _fail("select_by_query", str(r.get("message", "selector failed")), r)
	return _commit_select_ids(r.get("ids", PackedStringArray()))


func _apply_undo(_args: Dictionary) -> Dictionary:
	if not _sel_undo.is_empty():
		_restore_selection(_sel_undo.pop_back())
		last_select_ids = PackedStringArray()
		return _ok({"status": "Undo selection"})
	var m := main
	var sm := _sm()
	if sm != null and sm.active:
		var label := sm.undo()
		if m.has_method("_sync_rail_after_sketch_history"):
			m._sync_rail_after_sketch_history()
		var msg := "Undo: " + label if label != "" else "Nothing to undo"
		return _ok({"status": msg, "value": label})
	var view = _view()
	if view == null:
		return _ok({"status": ""})
	if view.doc != null and not view.doc.can_undo():
		return _ok({"status": "Undo"})
	view.undo()
	if m.has_method("_sync_dof_after_part_history"):
		m._sync_dof_after_part_history()
	var vi := _vi()
	if vi != null:
		vi._refresh_transform_hud()
		vi._refresh_selection_strip()
	return _ok({"status": "Undo"})


func _apply_redo(_args: Dictionary) -> Dictionary:
	var m := main
	var sm := _sm()
	if sm != null and sm.active:
		var label := sm.redo()
		if m.has_method("_sync_rail_after_sketch_history"):
			m._sync_rail_after_sketch_history()
		var msg := "Redo: " + label if label != "" else "Nothing to redo"
		return _ok({"status": msg, "value": label})
	var view = _view()
	if view == null:
		return _ok({"status": ""})
	view.redo()
	if m.has_method("_sync_dof_after_part_history"):
		m._sync_dof_after_part_history()
	var vi := _vi()
	if vi != null:
		vi._refresh_transform_hud()
		vi._refresh_selection_strip()
	return _ok({"status": "Redo"})


func _apply_cut(_args: Dictionary) -> Dictionary:
	var m := main
	var sm := _sm()
	if sm != null and sm.active:
		var n := sm.cut_selected_entities()
		var msg := "Cut %d sketch entities" % n if n > 0 else "Nothing to cut"
		return _ok({"status": msg, "value": n})
	var view = _view()
	if view == null:
		return _ok()
	var n2: int = view.cut_selection()
	var msg2 := "Cut %d" % n2 if n2 > 1 else ("Cut" if n2 == 1 else "Nothing to cut")
	var vi := _vi()
	if vi != null:
		vi._refresh_transform_hud()
		vi._refresh_selection_strip()
	return _ok({"status": msg2, "value": n2})


func _apply_copy(_args: Dictionary) -> Dictionary:
	var m := main
	var sm := _sm()
	if sm != null and sm.active:
		var n := sm.copy_selected_entities()
		var msg := "Copied %d sketch entities" % n if n > 0 else "Nothing to copy"
		return _ok({"status": msg, "value": n})
	var view = _view()
	if view == null:
		return _ok()
	var n2: int = view.copy_selection()
	var msg2 := "Copied %d" % n2 if n2 > 1 else ("Copied" if n2 == 1 else "Copy needs a selection")
	return _ok({"status": msg2, "value": n2})


func _apply_paste(_args: Dictionary) -> Dictionary:
	var m := main
	var sm := _sm()
	if sm != null and sm.active:
		var made: Array = sm.paste_entities()
		var msg := "Pasted %d sketch entities" % made.size() if not made.is_empty() else "Clipboard empty"
		return _ok({"status": msg, "value": made})
	var view = _view()
	if view == null:
		return _ok()
	var created: Array = view.paste_clipboard()
	var msg2 := "Clipboard empty" if created.is_empty() else (
			"Pasted %d" % created.size() if created.size() > 1 else "Pasted")
	var vi := _vi()
	if vi != null:
		vi._refresh_transform_hud()
		vi._refresh_selection_strip()
	return _ok({"status": msg2, "value": created})


func _apply_paste_special(_args: Dictionary) -> Dictionary:
	main.edit_paste_special()
	return _ok()


func _apply_select_all(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	var sm := _sm()
	if vi != null:
		vi._select_all()
	elif sm != null and sm.active:
		var n := sm.select_all_entities()
		main._on_status("Selected %d sketch entities" % n if n > 0 else "No sketch entities")
	return _ok()


func _apply_delete(_args: Dictionary) -> Dictionary:
	var sm := _sm()
	var vi := _vi()
	if sm != null and sm.active:
		if sm.delete_selected_constraint():
			return _ok()
		var n := sm.delete_selected_entities()
		var msg := "Deleted %d" % n if n > 0 else "Nothing to delete"
		return _ok({"status": msg, "value": n})
	if vi != null:
		vi._delete_selection()
	return _ok()


func _apply_file_save(_args: Dictionary) -> Dictionary:
	main._save_current()
	return _ok()


func _apply_file_open(_args: Dictionary) -> Dictionary:
	main._confirm_discard(Callable(main, "_do_open_dialog"))
	return _ok()


func _apply_file_menu(args: Dictionary) -> Dictionary:
	main._on_file_menu(int(args.get("id", -1)))
	return _ok()


func _apply_recent_menu(args: Dictionary) -> Dictionary:
	main._on_recent_menu(int(args.get("id", -1)))
	return _ok()


func _apply_insert_menu(args: Dictionary) -> Dictionary:
	main._on_insert_menu(int(args.get("id", -1)))
	return _ok()


func _apply_edit_menu(args: Dictionary) -> Dictionary:
	match int(args.get("id", -1)):
		0: run("undo")
		1: run("redo")
		2: run("cut")
		3: run("copy")
		4: run("paste")
		5: run("paste_special")
		6: run("select_all")
		7: run("delete")
	return _ok()


func _apply_mode_menu(args: Dictionary) -> Dictionary:
	main._on_mode_menu(int(args.get("id", -1)))
	return _ok()


func _apply_print_analyze(_args: Dictionary) -> Dictionary:
	main._on_print_analyze()
	return _ok()


func _apply_print_orient(_args: Dictionary) -> Dictionary:
	main._on_print_orient()
	return _ok()


func _apply_edit_component(_args: Dictionary) -> Dictionary:
	main._toggle_edit_component()
	return _ok()


func _apply_extrude(args: Dictionary) -> Dictionary:
	var sm := _sm()
	if sm == null:
		return _fail("extrude", "no sketch")
	sm.finish_extrude(
			float(args.get("distance", 0.0)),
			str(args.get("op", "new")),
			str(args.get("end", "blind")),
			float(args.get("thin_thickness", 0.0)),
			str(args.get("thin_type", "one_side")),
			bool(args.get("flip_side", false)),
			args.get("selected_contours", []),
			float(args.get("draft_deg", 0.0)),
			bool(args.get("draft_inward", true)))
	return _finish_apply("extrude")


func _apply_revolve(args: Dictionary) -> Dictionary:
	var sm := _sm()
	if sm == null:
		return _fail("revolve", "no sketch")
	sm.finish_revolve(float(args.get("angle", TAU)), str(args.get("op", "new")))
	return _finish_apply("revolve")


func _apply_loft(args: Dictionary) -> Dictionary:
	main._loft_selected_sketches(bool(args.get("ruled", false)))
	return _ok()


func _apply_sweep(args: Dictionary) -> Dictionary:
	main._sweep_profile_along_path(bool(args.get("contact", false)))
	return _ok()


func _apply_fillet(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	if vi.ops_panel != null:
		vi.ops_panel.arm_or_apply_fillet()
		vi._sync_strip_dressup_radius()
	else:
		return refuse("fillet", "Fillet: open Modify panel")
	return _finish_apply("fillet")


func _apply_remove_constraint(args: Dictionary) -> Dictionary:
	var sm := _sm()
	var id := str(args.get("id", ""))
	if sm == null or sm.sketch == null or id == "":
		return _fail("sketch.remove_constraint", "no constraint")
	sm.selected_constraint = id
	if not sm.delete_selected_constraint():
		return _fail("sketch.remove_constraint", "could not remove", {"ids": [id]})
	return _ok()


func _apply_chamfer(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	if vi.ops_panel != null:
		vi.ops_panel.arm_or_apply_chamfer()
		vi._sync_strip_dressup_radius()
	else:
		return refuse("chamfer", "Chamfer: open Modify panel")
	return _finish_apply("chamfer")


func _apply_boolean(args: Dictionary) -> Dictionary:
	_vi()._ctx_boolean(str(args.get("op", "fuse")))
	return _finish_apply("boolean")


func _apply_hole(_args: Dictionary) -> Dictionary:
	var ops = main.get("ops_panel")
	if ops == null:
		return refuse("hole", "Hole: no panel")
	if not bool(ops._apply_hole()):
		return _finish_apply("hole") if not _pending_refusal.is_empty() else refuse("hole", "Hole failed")
	return _ok({"handled": true})


func _apply_hole_place(_args: Dictionary) -> Dictionary:
	var ops = main.get("ops_panel")
	if ops != null:
		ops._arm_hole()
	return _ok()


func _apply_hole_wizard(_args: Dictionary) -> Dictionary:
	var ops = main.get("ops_panel")
	if ops != null:
		ops._arm_hole_wizard()
	return _ok()


func _apply_shell(args: Dictionary) -> Dictionary:
	_vi().apply_shell_thickness(float(args.get("mm", 0.0)))
	return _finish_apply("shell")


func _apply_section(_args: Dictionary) -> Dictionary:
	_vi().toggle_section()
	return _ok()


func _apply_section_plane(args: Dictionary) -> Dictionary:
	_vi().apply_section_plane(str(args.get("plane", "")))
	return _ok()


func _apply_display(_args: Dictionary) -> Dictionary:
	var view = _view()
	if view == null:
		return _ok({"handled": false})
	var mode: int = view.cycle_display_mode()
	_vi().status.emit("Display: " + ["Shaded", "Shaded + Edges", "Wireframe"][mode])
	return _ok()


func _apply_grid(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	if vi == null or vi.world_gizmos == null:
		return _ok({"handled": false})
	vi.world_gizmos.set_grid_visible(not vi.world_gizmos.grid_visible)
	vi.status.emit("Grid " + ("on" if vi.world_gizmos.grid_visible else "off"))
	return _ok()


func _apply_orient(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	if vi._orient_popup == null:
		return _ok({"handled": false})
	vi._rebuild_orient_popup()
	var center := vi.get_viewport().get_visible_rect().get_center()
	vi._orient_popup.popup(Rect2i(Vector2i(center) - Vector2i(80, 120), Vector2i(180, 320)))
	return _ok()


func _apply_marking(args: Dictionary) -> Dictionary:
	var vi := _vi()
	var pos: Vector2 = args.get("pos", vi.get_global_mouse_position())
	vi._open_marking_menu(pos)
	return _ok()


func _apply_ctx_hole(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	if vi.ops_panel != null:
		vi.ops_panel._prompt_hole()
	else:
		vi.status.emit("Hole: select a body")
	return _ok()


func _apply_ctx_clash(_args: Dictionary) -> Dictionary:
	_vi()._ctx_clash()
	return _ok()


func _apply_ctx_triball(_args: Dictionary) -> Dictionary:
	_vi()._ctx_triball()
	return _ok()


func _apply_ctx_rib(_args: Dictionary) -> Dictionary:
	_vi()._ctx_rib()
	return _ok()


func _apply_ctx_in_context(_args: Dictionary) -> Dictionary:
	_vi()._ctx_in_context()
	return _ok()


func _apply_ctx_convert_sheet(_args: Dictionary) -> Dictionary:
	_vi()._ctx_convert_sheet()
	return _ok()


func _apply_ctx_weld(_args: Dictionary) -> Dictionary:
	_vi()._ctx_weld()
	return _ok()


func _apply_ctx_group(_args: Dictionary) -> Dictionary:
	_vi()._ctx_group()
	return _ok()


func _apply_ctx_similar(_args: Dictionary) -> Dictionary:
	_vi()._ctx_similar()
	return _ok()


func _apply_ctx_hide(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	var ids: Array = vi._selected_body_ids()
	if ids.is_empty():
		if vi.view != null and not vi.view.hidden_bodies.is_empty():
			vi.view.unhide_all()
			vi.status.emit("All shown")
		else:
			vi.status.emit("Hide: select a body")
		return _ok()
	var all_hidden := true
	for id in ids:
		if not vi.view.hidden_bodies.has(id):
			all_hidden = false
			break
	if all_hidden:
		for id in ids:
			vi.view.set_body_hidden(id, false)
		vi.status.emit("%d shown" % ids.size())
	else:
		for id in ids:
			vi.view.set_body_hidden(id, true)
		vi.status.emit("%d hidden — Hide again or View ▸ Unhide all to restore" % ids.size())
	return _ok()


func _apply_ctx_isolate(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	vi.view.isolate(vi._selected_body_ids())
	vi.status.emit("Isolated")
	return _ok()


func _apply_ctx_delete(_args: Dictionary) -> Dictionary:
	_vi()._delete_selection()
	return _ok()


func _apply_ctx_print_check(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	if vi.view == null or vi.view.doc == null:
		vi.status.emit("Print check: no document")
		return _ok()
	var r: Dictionary = vi.view.doc.print_analyze(vi.view.selected_body)
	vi.status.emit(str(r.get("digest", "Print check")))
	return _ok()


func _apply_ctx_active_plane(_args: Dictionary) -> Dictionary:
	_vi()._ctx_set_active_plane()
	return _ok()


func _apply_sketch_tool(args: Dictionary) -> Dictionary:
	var sm := _sm()
	if sm == null:
		return _ok({"handled": false})
	var cmd := str(args.get("_command", running_name))
	var on_tan := sm.tool == SketchMode.Tool.ARC and str(sm.tool_variant) == "tangent"
	var on_line := sm.tool == SketchMode.Tool.LINE or sm.tool == SketchMode.Tool.CENTERLINE
	var chaining := sm.has_open_chain() or sm._tool_points.size() >= 1 or on_tan
	if cmd == "sketch.tool.arc" and chaining and (on_line or on_tan):
		var which := chains.toggle_line_arc(sm)
		if which != "":
			return _ok({"tool": which, "chain": true})
	if cmd == "sketch.tool.line" and on_tan:
		var back := chains.toggle_line_arc(sm)
		if back != "":
			return _ok({"tool": back, "chain": true})
	sm.set_tool(_tool_from_command(args))
	return _ok()


func _tool_from_command(args: Dictionary) -> int:
	var explicit := str(args.get("tool", ""))
	if explicit == "":
		var cmd := str(args.get("_command", running_name))
		if cmd.begins_with("sketch.tool."):
			explicit = cmd.substr("sketch.tool.".length())
	match explicit:
		"line":
			return SketchMode.Tool.LINE
		"rect":
			return SketchMode.Tool.RECT
		"circle":
			return SketchMode.Tool.CIRCLE
		"trim":
			return SketchMode.Tool.TRIM
		"arc":
			return SketchMode.Tool.ARC
		"smart_dim":
			return SketchMode.Tool.SMART_DIM
		"extend":
			return SketchMode.Tool.EXTEND
		_:
			return SketchMode.Tool.SELECT


func _apply_construction(_args: Dictionary) -> Dictionary:
	var sm := _sm()
	if sm != null:
		sm.toggle_construction_selected()
	return _ok()


func _apply_sketch_action(args: Dictionary) -> Dictionary:
	main._on_sketch_action(str(args.get("action", "")))
	return _ok()


func _apply_rail_extrude(_args: Dictionary) -> Dictionary:
	main._rail_finish_extrude()
	return _ok()


func _apply_rail_revolve(_args: Dictionary) -> Dictionary:
	main._rail_finish_revolve()
	return _ok()


func _apply_rail_sweep(_args: Dictionary) -> Dictionary:
	main._rail_finish_sweep()
	return _ok()


func _apply_rail_loft(_args: Dictionary) -> Dictionary:
	main._rail_finish_loft()
	return _ok()


func _apply_backdrop(args: Dictionary) -> Dictionary:
	main._on_view_backdrop_menu(str(args.get("kind", "")))
	return _ok()


func _apply_temp_axes(_args: Dictionary) -> Dictionary:
	main._toggle_temp_axes()
	return _ok()


func _apply_run_commands(args: Dictionary) -> Dictionary:
	return run_batch(args.get("commands", []))


func search(query: String, kind: String = "") -> Array:
	return CommandSearch.rank(self, query, kind)


func suggest(kind: String = "") -> Array:
	if kind == "":
		kind = CommandSearch.selection_kind(self)
	var rows: Array = []
	for row in CommandSearch.rank(self, "", kind):
		if bool(row.get("suggested", false)):
			rows.append(row)
	return rows


func _apply_command_search(args: Dictionary) -> Dictionary:
	var kind := str(args.get("kind", ""))
	var rows: Array = search(str(args.get("query", "")), kind)
	return _ok({"kind": CommandSearch.selection_kind(self) if kind == "" else kind, "matches": rows})


func _apply_command_suggest(args: Dictionary) -> Dictionary:
	var kind := str(args.get("kind", ""))
	if kind == "":
		kind = CommandSearch.selection_kind(self)
	return _ok({"kind": kind, "suggested": suggest(kind)})


func _apply_command_palette(_args: Dictionary) -> Dictionary:
	var pal := _ensure_palette()
	if pal == null:
		return refuse("command.palette", "no palette")
	if pal.is_open():
		pal.close_palette()
		return _ok({"open": false})
	pal.open_palette()
	return _ok({"open": true, "kind": CommandSearch.selection_kind(self)})


func _apply_command_repeat(_args: Dictionary) -> Dictionary:
	var vi := _vi()
	if vi != null and vi.ops_panel != null and vi.ops_panel.has_method("waiting_enter") \
			and vi.ops_panel.waiting_enter():
		return _ok({"handled": false, "message": "op waiting for Enter"})
	var nxt := chains.next_chain(self)
	if nxt != "":
		chains.pending = ""
		return run(nxt, {})
	if chains.last_name == "" or chains.last_name == "command.repeat":
		return _ok({"handled": false, "message": "nothing to repeat"})
	return run(chains.last_name, chains.last_args)


func _apply_chain_line_arc(_args: Dictionary) -> Dictionary:
	var which := chains.toggle_line_arc(_sm())
	if which == "":
		return refuse("command.chain_line_arc", "not sketching a chain")
	return _ok({"tool": which})


func _apply_radial_flick(args: Dictionary) -> Dictionary:
	var from: Vector2 = args.get("from", Vector2.ZERO)
	var to: Vector2 = args.get("to", Vector2.ZERO)
	var env := str(args.get("env", ""))
	var radial := _radial()
	if radial == null:
		radial = RadialMenu.new()
	if env == "":
		env = radial.environment_of(self)
	radial.env = env
	var idx := radial.slot_at(to) if from == Vector2.ZERO else _slot_from_delta(from, to, radial)
	if idx < 0:
		idx = radial.remembered()
	var name := radial.command_at(idx)
	if name == "":
		return refuse("radial.flick", "no slot")
	radial.remember(idx)
	radial.note_recent(name)
	var menu := _vi().marking_menu if _vi() != null else null
	if menu != null:
		menu.note_recent(name)
		menu.last_dir = idx
	return run(name, {})


func _slot_from_delta(from: Vector2, to: Vector2, radial: RadialMenu) -> int:
	radial.origin = from
	return radial.slot_at(to)


func _ensure_palette() -> CommandPalette:
	if command_palette != null and is_instance_valid(command_palette):
		return command_palette
	if main == null:
		return null
	var ui := main.get_node_or_null("UI")
	if ui == null:
		return null
	var existing := ui.get_node_or_null("CommandPalette")
	if existing is CommandPalette:
		command_palette = existing
		command_palette.bind(self)
		return command_palette
	command_palette = CommandPalette.new()
	command_palette.bind(self)
	ui.add_child(command_palette)
	return command_palette


func _radial() -> RadialMenu:
	if main == null:
		return null
	var ui := main.get_node_or_null("UI")
	if ui == null:
		return null
	var n := ui.get_node_or_null("RadialMenu")
	if n is RadialMenu:
		return n
	var r := RadialMenu.new()
	ui.add_child(r)
	return r


func _apply_history_list(_args: Dictionary) -> Dictionary:
	var labels: PackedStringArray = PackedStringArray()
	var redo: PackedStringArray = PackedStringArray()
	var rev := 0
	var sm := _sm()
	var view = _view()
	if sm != null and sm.active and sm.has_method("undo_labels"):
		labels = sm.undo_labels()
	elif view != null and view.doc != null:
		if view.doc.has_method("undo_labels"):
			labels = view.doc.undo_labels()
		if view.doc.has_method("redo_labels"):
			redo = view.doc.redo_labels()
		if view.doc.has_method("revision"):
			rev = int(view.doc.revision())
	return _ok({"undo": labels, "redo": redo, "revision": rev})


func has_entity_clipboard() -> bool:
	return not _entity_clipboard.is_empty()


func copy_selected_entities() -> int:
	var sm := _sm()
	_entity_clipboard.clear()
	_entity_clipboard_cut = false
	if sm == null or sm.sketch == null:
		return 0
	for id in sm.selected:
		var info: Dictionary = sm.sketch.entity_info(id)
		if not info.is_empty():
			_entity_clipboard.append(info.duplicate(true))
	return _entity_clipboard.size()


func context_menu() -> PopupMenu:
	return _context_menu


func set_context_menu(menu: PopupMenu) -> void:
	_context_menu = menu


func extrude_distance_refusal(distance: float, end: String) -> String:
	if not SketchMode._EXTRUDE_DISTANCE_ENDS.has(end):
		return ""
	if is_zero_approx(distance):
		return "Distance must be a positive number"
	return ""


func refuse_extrude(sm: SketchMode, msg: String) -> void:
	if msg != "":
		sm.status.emit(msg)
	sm.arm_refusal_exit_ladder()
	sm._reassert_camera()
	refuse("extrude", msg, {"state": "Inconsistent"})


func body_volume(sm: SketchMode, body_id: String) -> float:
	if body_id == "" or sm.view == null or sm.view.doc == null:
		return -1.0
	return float(sm.view.doc.measure_mass(body_id).get("volume", -1.0))


func open_shell_reason(sm: SketchMode, body_id: String) -> String:
	if body_id == "" or sm.view == null or sm.view.doc == null:
		return ""
	if not sm.view.doc.has_method("export_3mf_for_body"):
		return ""
	var dir := OS.get_cache_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("sx-open-shell-probe.3mf")
	var ok: bool = sm.view.doc.export_3mf_for_body(body_id, path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if ok:
		return ""
	var err := str(sm.view.doc.last_export_error())
	return err if err.contains("mesh is open") else ""


func open_shell_refusal(op: String, reason: String) -> String:
	var counts := reason.substr(reason.find("(")) if reason.contains("(") else ""
	var verb := "cut" if op == "cut" else "fused"
	return "%s left an open shell %s. Nothing was %s — the contour overlaps or sits on the body's own edge. Fix the contour and try again." % [
			"Cut" if op == "cut" else "Fuse", counts, verb]


func cut_refusal(before: float, after: float) -> String:
	if after < 0.0:
		return "Cut removed the whole body — the sketch contour is not inside the face. Fix the contour or pick Selected Contours."
	var removed := before - after
	if removed <= SketchMode.CUT_MIN_REMOVED_MM3:
		return "Cut removed nothing — the contour does not reach the body. Check the contour and the Up To Surface face."
	if removed > before * SketchMode.CUT_MAX_REMOVED_FRACTION:
		return "Cut would remove %d%% of the body — the contour covers most of it. Nothing was cut." % int(round(100.0 * removed / before))
	return ""


func _maybe_start_mcp_stdio() -> void:
	if main == null or OS.get_environment("SX_MCP") != "1":
		return
	if main.get_node_or_null("McpStdio") != null:
		return
	var scr: Script = load("res://scripts/mcp_stdio.gd") as Script
	if scr == null:
		return
	var host: Node = scr.new()
	host.name = "McpStdio"
	main.add_child(host)
