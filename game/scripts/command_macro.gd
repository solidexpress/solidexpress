class_name CommandMacro
extends RefCounted
## Macro recorder, F2/F4 parameterizer, atomic CommandBus replay, library verbs.

var bus: CommandBus
var library: FeatureLibrary = FeatureLibrary.new()
var recording := false
var draft_steps: Array = []
var _replaying := false
var last_loaded: Dictionary = {}
var last_instance_ids: PackedStringArray = PackedStringArray()


func bind(owner: CommandBus) -> void:
	bus = owner
	bus._register("macro.record_start", "Model", "macro.record_start", "none",
			Callable(self, "_record_start"), [], "Start recording CommandBus steps")
	bus._register("macro.record_stop", "Model", "macro.record_stop", "none",
			Callable(self, "_record_stop"), [], "Stop recording")
	bus._register("macro.status", "Model", "macro.status", "none",
			Callable(self, "_status"), [], "Recorder status")
	bus._register("macro.save", "Model", "macro.save", "none",
			Callable(self, "_macro_save"), [
				bus._arg("id", "text"), bus._arg("name", "text"), bus._arg("category", "enum"),
				bus._arg("description", "text"), bus._arg("tags", "list"),
				bus._arg("params", "list"), bus._arg("inputs", "list"),
				bus._arg("feature", "text"),
			], "Save the draft or a feature JSON to the user library")
	bus._register("macro.load", "Model", "macro.load", "none",
			Callable(self, "_macro_load"), [bus._arg("id", "text"), bus._arg("path", "text")],
			"Load a custom feature JSON")
	bus._register("macro.run", "Model", "macro.run", "part",
			Callable(self, "_macro_run"), [
				bus._arg("id", "text"), bus._arg("feature", "text"),
				bus._arg("params", "text"), bus._arg("inputs", "text"),
			], "Replay a custom feature through CommandBus")
	bus._register("feature_lib.list", "Model", "feature_lib.list", "none",
			Callable(self, "_lib_list"), [bus._arg("category", "enum"), bus._arg("query", "text")],
			"List Feature Library templates")
	bus._register("feature_lib.get", "Model", "feature_lib.get", "none",
			Callable(self, "_lib_get"), [bus._arg("id", "text")], "Get one library feature")
	bus._register("feature_lib.save", "Model", "feature_lib.save", "none",
			Callable(self, "_lib_save"), [
				bus._arg("id", "text"), bus._arg("feature", "text"), bus._arg("name", "text"),
				bus._arg("category", "enum"),
			], "Save JSON into the user library")
	bus._register("feature_lib.delete", "Model", "feature_lib.delete", "none",
			Callable(self, "_lib_delete"), [bus._arg("id", "text")], "Delete a user library feature")
	bus._register("feature_lib.instantiate", "Model", "feature_lib.instantiate", "part",
			Callable(self, "_lib_instantiate"), [
				bus._arg("id", "text"), bus._arg("params", "text"), bus._arg("inputs", "text"),
			], "Instantiate a library feature")


func note_run(name: String, args: Dictionary, ok: bool) -> void:
	if not recording or _replaying or not ok:
		return
	if _skip_record(name):
		return
	var clean := args.duplicate(true)
	clean.erase("_command")
	clean.erase("event")
	clean.erase("item")
	clean.erase("from_table")
	draft_steps.append({"cmd": name, "args": clean})


func _skip_record(name: String) -> bool:
	if name.begins_with("macro.") or name.begins_with("feature_lib."):
		return true
	if name.begins_with("command.") or name.begins_with("view."):
		return true
	match name:
		"undo", "redo", "describe", "snapshot", "verify", "history.list", "run_commands":
			return true
	return false


func _record_start(_args: Dictionary) -> Dictionary:
	recording = true
	draft_steps.clear()
	return bus._ok({"recording": true, "count": 0})


func _record_stop(_args: Dictionary) -> Dictionary:
	recording = false
	return bus._ok({"recording": false, "count": draft_steps.size(), "steps": draft_steps.duplicate(true)})


func _status(_args: Dictionary) -> Dictionary:
	return bus._ok({
		"recording": recording,
		"count": draft_steps.size(),
		"replaying": _replaying,
		"categories": FeatureLibrary.categories(),
	})


func _macro_save(args: Dictionary) -> Dictionary:
	var feature := _feature_from_args(args)
	if feature.is_empty():
		return bus.refuse("macro.save", "nothing to save", {"code": "feature.schema"})
	var saved: Dictionary = library.save_feature(feature, _doc())
	if not bool(saved.get("ok", false)):
		return bus.refuse("macro.save", str(saved.get("message", "save failed")), saved)
	last_loaded = feature
	return bus._ok(saved)


func _macro_load(args: Dictionary) -> Dictionary:
	var path := str(args.get("path", ""))
	if path != "":
		var global := path
		if path.begins_with("user://") or path.begins_with("res://"):
			global = ProjectSettings.globalize_path(path)
		var raw := FileAccess.get_file_as_string(global)
		var parsed: Variant = JSON.parse_string(raw)
		if not (parsed is Dictionary):
			return bus.refuse("macro.load", "invalid JSON", {"code": "feature.schema"})
		var v: Dictionary = CustomFeatureSchema.validate(parsed, _doc())
		if not bool(v.get("ok", false)):
			return bus.refuse("macro.load", str(v.get("message", "invalid")), v)
		last_loaded = parsed
		return bus._ok({"feature": parsed, "id": str(parsed.get("id", ""))})
	var id := str(args.get("id", ""))
	var f: Dictionary = library.get_feature(id)
	if f.is_empty():
		return bus.refuse("macro.load", "unknown feature", {"code": "library.unknown", "ids": [id]})
	last_loaded = f
	return bus._ok({"feature": f, "id": id})


func _macro_run(args: Dictionary) -> Dictionary:
	var feature := _feature_from_args(args)
	if feature.is_empty():
		feature = last_loaded
	if feature.is_empty():
		return bus.refuse("macro.run", "no feature loaded", {"code": "library.unknown"})
	return _instantiate(feature, _dict_arg(args, "params"), _dict_arg(args, "inputs"), "macro.run")


func _lib_list(args: Dictionary) -> Dictionary:
	var cat := str(args.get("category", ""))
	var q := str(args.get("query", "")).strip_edges().to_lower()
	var rows: Array = []
	for f in library.list_features():
		if cat != "" and str(f.get("category", "")) != cat:
			continue
		if q != "":
			var hay := ("%s %s %s" % [f.get("id", ""), f.get("name", ""), f.get("description", "")]).to_lower()
			if hay.find(q) < 0:
				continue
		rows.append(_summary(f))
	return bus._ok({"features": rows, "count": rows.size()})


func _lib_get(args: Dictionary) -> Dictionary:
	var id := str(args.get("id", ""))
	var f: Dictionary = library.get_feature(id)
	if f.is_empty():
		return bus.refuse("feature_lib.get", "unknown feature", {"code": "library.unknown", "ids": [id]})
	return bus._ok({"feature": f, "id": id})


func _lib_save(args: Dictionary) -> Dictionary:
	return _macro_save(args)


func _lib_delete(args: Dictionary) -> Dictionary:
	var id := str(args.get("id", ""))
	var r: Dictionary = library.delete_feature(id)
	if not bool(r.get("ok", false)):
		return bus.refuse("feature_lib.delete", str(r.get("message", "delete failed")), r)
	return bus._ok(r)


func _lib_instantiate(args: Dictionary) -> Dictionary:
	var id := str(args.get("id", ""))
	var f: Dictionary = library.get_feature(id)
	if f.is_empty():
		return bus.refuse("feature_lib.instantiate", "unknown feature", {"code": "library.unknown", "ids": [id]})
	return _instantiate(f, _dict_arg(args, "params"), _dict_arg(args, "inputs"), "feature_lib.instantiate")


func _instantiate(feature: Dictionary, param_over: Dictionary, input_over: Dictionary, cmd: String) -> Dictionary:
	if bool(feature.get("placeholder", false)):
		return bus.refuse(cmd, "placeholder slot — not yet implemented", {
			"code": "macro.placeholder", "ids": [str(feature.get("id", ""))],
		})
	var v: Dictionary = CustomFeatureSchema.validate(feature, _doc())
	if not bool(v.get("ok", false)):
		return bus.refuse(cmd, str(v.get("message", "invalid feature")), v)
	var params: Dictionary = CustomFeatureSchema.merge_params(feature, param_over)
	for p in feature.get("params", []):
		if not (p is Dictionary):
			continue
		var n := str(p.get("name", ""))
		if bool(p.get("required", false)) and not params.has(n):
			return bus.refuse(cmd, "missing param %s" % n, {"code": "param.invalid", "arg": n})
		params[n] = _coerce_param(p, params.get(n))
		if params[n] is Dictionary and bool(params[n].get("error", false)):
			return bus.refuse(cmd, str(params[n].get("message", "bad param")), params[n])
	var resolved_in: Dictionary = CustomFeatureSchema.resolve_inputs(feature, input_over, _doc())
	if not bool(resolved_in.get("ok", false)):
		var e: Dictionary = resolved_in.get("error", {})
		return bus.refuse(cmd, str(e.get("message", "input failed")), e)
	var inputs: Dictionary = resolved_in.get("inputs", {})
	var fit: Dictionary = {}
	if bus.has_command("print.get_fit_profile"):
		var pr: Dictionary = bus.run("print.get_fit_profile", {})
		if bool(pr.get("ok", false)):
			fit = pr
	var profile: Dictionary = CustomFeatureSchema.profile_env(fit)
	var sub: Dictionary = CustomFeatureSchema.substitute(feature.get("steps", []), params, inputs, profile)
	if not bool(sub.get("ok", false)):
		return bus.refuse(cmd, str(sub.get("error", {}).get("message", "substitute failed")), sub.get("error", {}))
	var steps: Array = sub.get("value", [])
	var batch: Array = []
	for st in steps:
		if not (st is Dictionary):
			continue
		batch.append({"name": str(st.get("cmd", "")), "args": st.get("args", {})})
	_replaying = true
	var sm := bus._sm()
	if sm != null and bool(sm.active) and sm.has_method("exit_sketch"):
		sm.exit_sketch()
	var view = bus._view()
	if view != null and str(view.selected_body) == "" and _doc() != null:
		var bids: PackedStringArray = _doc().body_ids()
		if bids.size() > 0:
			view.selected_body = bids[0]
	var before := _feature_id_set()
	var result: Dictionary = bus.run_batch(batch)
	_replaying = false
	if not bool(result.get("ok", false)):
		result["code"] = str(result.get("code", "macro.step"))
		if not result.has("message"):
			result["message"] = "step failed"
		return result
	var children := _new_feature_ids(before)
	var marker := ""
	var doc = _doc()
	if doc != null and doc.has_method("graph_add_custom_feature"):
		var inst := {"params": params, "inputs": input_over, "child_feature_ids": children}
		marker = str(doc.graph_add_custom_feature(JSON.stringify(feature), JSON.stringify(inst)))
		if view != null:
			view.graph_changed()
	last_instance_ids = children
	var extra := result.duplicate(true)
	extra["id"] = marker
	extra["library_id"] = str(feature.get("id", ""))
	extra["child_ids"] = children
	extra["params"] = params
	return bus._ok(extra)


func _coerce_param(spec: Dictionary, value: Variant) -> Variant:
	var kind := str(spec.get("kind", "length"))
	if kind == "bool":
		return bool(value)
	if kind == "text" or kind == "fit_class":
		return str(value)
	if kind == "count":
		return int(float(str(value)))
	if typeof(value) == TYPE_STRING:
		var parse_kind := "angle" if kind == "angle" else "length"
		var r: Dictionary = ExactField.parse(str(value), ExactField.active_env(), parse_kind)
		if not bool(r.get("ok", false)):
			return {"error": true, "ok": false, "code": "param.invalid", "message": str(r.get("error", "bad number")), "arg": spec.get("name", "")}
		return r.get("value")
	return value


func _feature_from_args(args: Dictionary) -> Dictionary:
	if args.has("feature"):
		var raw: Variant = args.get("feature")
		if raw is Dictionary:
			return raw
		var parsed: Variant = JSON.parse_string(str(raw))
		if parsed is Dictionary:
			return parsed
	var id := str(args.get("id", ""))
	if id != "":
		var existing: Dictionary = library.get_feature(id)
		if not existing.is_empty():
			return existing
	if not draft_steps.is_empty():
		return _draft_to_feature(args)
	if not last_loaded.is_empty():
		return last_loaded
	return {}


func _draft_to_feature(args: Dictionary) -> Dictionary:
	var steps: Array = draft_steps.duplicate(true)
	var params: Variant = args.get("params", [])
	var inputs: Variant = args.get("inputs", [])
	if not (params is Array):
		params = []
	if not (inputs is Array):
		inputs = []
	if params is Array:
		for p in params:
			if p is Dictionary and str(p.get("bind", "")) != "":
				_bind_path(steps, str(p.get("bind")), "$param.%s" % str(p.get("name", "")))
	if inputs is Array:
		for inp in inputs:
			if inp is Dictionary and str(inp.get("bind", "")) != "":
				_bind_path(steps, str(inp.get("bind")), "$input.%s" % str(inp.get("name", "")))
	var id := str(args.get("id", "recorded_macro"))
	if id == "":
		id = "recorded_macro"
	return {
		"schema": CustomFeatureSchema.SCHEMA,
		"id": id,
		"name": str(args.get("name", id)),
		"category": str(args.get("category", "general")),
		"version": "1",
		"description": str(args.get("description", "")),
		"tags": args.get("tags", []),
		"params": params if params is Array else [],
		"inputs": inputs if inputs is Array else [],
		"steps": steps,
	}


func _bind_path(steps: Array, bind: String, token: String) -> void:
	var parts := bind.split(".")
	if parts.size() < 2:
		return
	var idx := int(parts[0])
	if idx < 0 or idx >= steps.size():
		return
	var key := str(parts[1])
	var st: Dictionary = steps[idx]
	var a: Dictionary = st.get("args", {})
	a[key] = token
	st["args"] = a
	steps[idx] = st


func _dict_arg(args: Dictionary, key: String) -> Dictionary:
	var raw: Variant = args.get(key, {})
	if raw is Dictionary:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw))
	return parsed if parsed is Dictionary else {}


func _summary(f: Dictionary) -> Dictionary:
	return {
		"id": str(f.get("id", "")),
		"name": str(f.get("name", "")),
		"category": str(f.get("category", "")),
		"description": str(f.get("description", "")),
		"placeholder": bool(f.get("placeholder", false)),
		"builtin": bool(f.get("builtin", false)),
		"version": str(f.get("version", "1")),
		"tags": f.get("tags", []),
	}


func _doc():
	var view = bus._view()
	if view == null:
		return null
	return view.doc


func _feature_id_set() -> Dictionary:
	var ids := {}
	var doc = _doc()
	if doc == null or not doc.has_method("graph_features"):
		return ids
	for f in doc.graph_features():
		ids[str(f.get("id", ""))] = true
	return ids


func _new_feature_ids(before: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var doc = _doc()
	if doc == null:
		return out
	for f in doc.graph_features():
		var id := str(f.get("id", ""))
		if id != "" and not before.has(id):
			out.append(id)
	return out
