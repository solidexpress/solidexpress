extends Node
## Local stdio/file JSON-RPC host for the MCP wrapper. No TCP. Python
## tools/mcp/sx_mcp.py writes one JSON object per line to SX_MCP_IN and
## reads replies from SX_MCP_OUT. Commands go only through CommandBus.

var _in_path := ""
var _out_path := ""
var _in_off := 0
var _busy := false


func _ready() -> void:
	_in_path = OS.get_environment("SX_MCP_IN").strip_edges()
	_out_path = OS.get_environment("SX_MCP_OUT").strip_edges()
	if _in_path == "" or _out_path == "":
		printerr("mcp_stdio: set SX_MCP_IN and SX_MCP_OUT")
		return
	_reply({"ok": true, "event": "ready", "pid": OS.get_process_id()})


func _process(_delta: float) -> void:
	if _busy or _in_path == "":
		return
	if not FileAccess.file_exists(_in_path):
		return
	var f := FileAccess.open(_in_path, FileAccess.READ)
	if f == null:
		return
	var total := f.get_length()
	if total <= _in_off:
		f.close()
		return
	f.seek(_in_off)
	var buf: PackedByteArray = f.get_buffer(total - _in_off)
	_in_off = total
	f.close()
	var chunk := buf.get_string_from_utf8()
	if chunk == "":
		return
	for line in chunk.split("\n"):
		var s := str(line).strip_edges()
		if s == "":
			continue
		_busy = true
		await _dispatch(s)
		_busy = false


func _dispatch(line: String) -> void:
	var parsed: Variant = JSON.parse_string(line)
	if not (parsed is Dictionary):
		_reply({"ok": false, "error": "expected JSON object"})
		return
	var req: Dictionary = parsed
	var id: Variant = req.get("id", null)
	var res: Dictionary = await _run(req)
	res["id"] = id
	if not res.has("ok"):
		res["ok"] = not res.has("error")
	_reply(res)


func _run(req: Dictionary) -> Dictionary:
	var main := get_parent()
	if main == null or not main.has_method("_ensure_command_bus"):
		return {"ok": false, "error": "no main"}
	var bus: CommandBus = main._ensure_command_bus()
	var op := str(req.get("op", req.get("method", "")))
	match op:
		"list", "list_commands":
			return {"ok": true, "commands": _list(bus)}
		"run":
			return bus.run(str(req.get("name", "")), req.get("args", {}))
		"run_commands":
			return bus.run_commands(req.get("commands", req.get("cmds", [])))
		"describe", "snapshot":
			var mode := str(req.get("mode", ""))
			var compact := bool(req.get("compact", false)) or mode == "summary" or mode == "compact"
			return {"ok": true, "result": SxQuery.describe(main, compact)}
		"verify":
			var spec: Variant = req.get("spec", {})
			if spec is String:
				var p: Variant = JSON.parse_string(spec)
				spec = p if p is Dictionary else {}
			return {"ok": true, "result": SxQuery.verify(main, spec if spec is Dictionary else {})}
		"ping":
			return {"ok": true}
		"quit":
			get_tree().quit()
			return {"ok": true}
		_:
			if bus.has_command(op):
				return bus.run(op, req.get("args", {}))
			return {"ok": false, "error": "unknown op", "code": "unknown"}


func _list(bus: CommandBus) -> Array:
	var out: Array = []
	for spec in bus.entries():
		if not (spec is Dictionary):
			continue
		out.append({
			"name": str(spec.get("name", "")),
			"context": str(spec.get("context", "")),
			"desc": str(spec.get("desc", "")),
			"undo": str(spec.get("undo", "")),
			"args_schema": spec.get("args_schema", []),
		})
	out.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	return out


func _reply(res: Dictionary) -> void:
	if _out_path == "":
		return
	var f := FileAccess.open(_out_path, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(_out_path, FileAccess.WRITE)
	if f == null:
		printerr("mcp_stdio: cannot write %s" % _out_path)
		return
	f.seek_end()
	f.store_line(JSON.stringify(res))
	f.flush()
	f.close()
