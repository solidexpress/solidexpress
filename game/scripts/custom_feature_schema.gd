class_name CustomFeatureSchema
extends RefCounted
## sx_custom_feature_v1 helpers. Kernel validate/dump when SxDocument exists.

const SCHEMA := "sx_custom_feature_v1"
const KINDS := ["length", "angle", "count", "fit_class", "text", "bool"]
const CATEGORIES := [
	"hinges", "snap_fits", "connectors", "fastener_pockets",
	"living_hinges", "tool_catalog", "general",
]
const FIT := ["press", "snug", "slide", "free"]


static func validate(feature: Dictionary, doc = null) -> Dictionary:
	if doc != null and doc.has_method("validate_custom_feature_json"):
		return doc.validate_custom_feature_json(JSON.stringify(feature))
	return _validate_local(feature)


static func dump_json(feature: Dictionary, doc = null) -> String:
	if doc != null and doc.has_method("dump_custom_feature_json"):
		var d: String = doc.dump_custom_feature_json(JSON.stringify(feature))
		if d != "":
			return d
	return JSON.stringify(feature)


static func _validate_local(feature: Dictionary) -> Dictionary:
	if str(feature.get("schema", "")) != SCHEMA:
		return _err("feature.schema", "expected schema sx_custom_feature_v1", "schema")
	var id := str(feature.get("id", ""))
	var slug := RegEx.new()
	slug.compile("^[a-z][a-z0-9_]*$")
	if slug.search(id) == null:
		return _err("feature.schema", "id must be a slug", "id")
	if str(feature.get("name", "")) == "":
		return _err("feature.schema", "name required", "name")
	var cat := str(feature.get("category", "general"))
	if not CATEGORIES.has(cat):
		return _err("feature.schema", "unknown category", "category")
	var param_names := {}
	for p in feature.get("params", []):
		if not (p is Dictionary):
			return _err("feature.schema", "param must be an object", "params")
		var n := str(p.get("name", ""))
		if n == "" or param_names.has(n):
			return _err("feature.schema", "duplicate or empty param", n)
		param_names[n] = true
		if not KINDS.has(str(p.get("kind", ""))):
			return _err("param.invalid", "unknown param kind", n)
		if not bool(p.get("required", false)) and not p.has("default"):
			return _err("param.invalid", "param needs a default", n)
	var input_names := {}
	for inp in feature.get("inputs", []):
		if not (inp is Dictionary):
			return _err("feature.schema", "input must be an object", "inputs")
		var n := str(inp.get("name", ""))
		if n == "" or input_names.has(n):
			return _err("feature.schema", "duplicate or empty input", n)
		input_names[n] = true
	if bool(feature.get("placeholder", false)):
		return _ok()
	var steps: Variant = feature.get("steps", [])
	if not (steps is Array) or (steps as Array).is_empty():
		return _err("feature.schema", "steps required", "steps")
	var used_p: PackedStringArray = PackedStringArray()
	var used_i: PackedStringArray = PackedStringArray()
	var idx := 0
	for st in steps:
		if not (st is Dictionary) or str(st.get("cmd", "")) == "":
			var e := _err("feature.schema", "step cmd required", "cmd")
			e["failed_index"] = idx
			return e
		_collect_refs(st.get("args", {}), used_p, used_i)
		idx += 1
	for n in used_p:
		if not param_names.has(n):
			return _err("param.unknown", "unknown $param.%s" % n, n)
	for n in used_i:
		if not input_names.has(n):
			return _err("input.required", "unknown $input.%s" % n, n)
	return _ok()


static func _ok() -> Dictionary:
	return {"ok": true, "code": "", "message": "", "state": "", "arg": "", "failed_index": -1}


static func _err(code: String, message: String, arg: String = "") -> Dictionary:
	return {
		"ok": false, "code": code, "message": message, "state": "", "arg": arg,
		"failed_index": -1, "ids": [],
	}


static func _collect_refs(node: Variant, params: PackedStringArray, inputs: PackedStringArray) -> void:
	if node is String:
		var s := str(node)
		var rp := RegEx.new()
		rp.compile("\\$param\\.([A-Za-z_][A-Za-z0-9_]*)")
		for m in rp.search_all(s):
			params.append(m.get_string(1))
		var ri := RegEx.new()
		ri.compile("\\$input\\.([A-Za-z_][A-Za-z0-9_]*)")
		for m in ri.search_all(s):
			inputs.append(m.get_string(1))
		return
	if node is Array:
		for x in node:
			_collect_refs(x, params, inputs)
		return
	if node is Dictionary:
		for k in node:
			_collect_refs(node[k], params, inputs)


static func merge_params(feature: Dictionary, overrides: Dictionary) -> Dictionary:
	var out := {}
	for p in feature.get("params", []):
		if not (p is Dictionary):
			continue
		var n := str(p.get("name", ""))
		if n == "":
			continue
		if overrides.has(n):
			out[n] = overrides[n]
		elif p.has("default"):
			out[n] = p.get("default")
	for k in overrides:
		if not out.has(k):
			out[k] = overrides[k]
	return out


static func profile_env(fit: Dictionary) -> Dictionary:
	var env := {
		"press": float(fit.get("press_mm", 0.025)),
		"snug": float(fit.get("snug_mm", 0.10)),
		"slide": float(fit.get("slide_mm", 0.20)),
		"free": float(fit.get("free_mm", 0.30)),
	}
	env["clearance_slide"] = env["slide"]
	return env


static func substitute(node: Variant, params: Dictionary, inputs: Dictionary, profile: Dictionary) -> Dictionary:
	var err := _ok()
	var value: Variant = _subst(node, params, inputs, profile, err)
	return {"ok": bool(err.get("ok", true)), "value": value, "error": err}


static func _subst(node: Variant, params: Dictionary, inputs: Dictionary, profile: Dictionary, err: Dictionary) -> Variant:
	if not bool(err.get("ok", true)):
		return node
	if node is String:
		return _subst_string(str(node), params, inputs, profile, err)
	if node is Array:
		var a: Array = []
		for x in node:
			a.append(_subst(x, params, inputs, profile, err))
		return a
	if node is Dictionary:
		var d := {}
		for k in node:
			d[k] = _subst(node[k], params, inputs, profile, err)
		return d
	return node


static func _subst_string(s: String, params: Dictionary, inputs: Dictionary, profile: Dictionary, err: Dictionary) -> Variant:
	var out := s
	var rp := RegEx.new()
	rp.compile("\\$param\\.([A-Za-z_][A-Za-z0-9_]*)")
	for m in rp.search_all(s):
		var n := m.get_string(1)
		if not params.has(n):
			err.merge(_err("param.unknown", "unknown $param.%s" % n, n), true)
			return s
		out = out.replace(m.get_string(), _as_text(params[n]))
	var ri := RegEx.new()
	ri.compile("\\$input\\.([A-Za-z_][A-Za-z0-9_]*)")
	for m in ri.search_all(s):
		var n := m.get_string(1)
		if not inputs.has(n):
			err.merge(_err("input.required", "missing $input.%s" % n, n), true)
			return s
		out = out.replace(m.get_string(), _as_text(inputs[n]))
	var rf := RegEx.new()
	rf.compile("\\$profile\\.([A-Za-z_][A-Za-z0-9_]*)")
	for m in rf.search_all(s):
		var n := m.get_string(1)
		if n == "clearance_slide":
			n = "slide"
		if not profile.has(n):
			err.merge(_err("param.invalid", "unknown $profile.%s" % n, n), true)
			return s
		out = out.replace(m.get_string(), _as_text(profile[n]))
	if out.find("$param.") >= 0 or out.find("$input.") >= 0:
		err.merge(_err("expr.invalid", "unresolved reference in %s" % out, out), true)
		return s
	if out.find("+") >= 0 or out.find("*") >= 0 or out.find("/") >= 0 or out.find("(") >= 0:
		var parsed: Dictionary = ExactField.parse(out, _numeric_env(params, profile), "length")
		if not bool(parsed.get("ok", false)):
			err.merge(_err("expr.invalid", str(parsed.get("error", "bad expression")), out), true)
			return s
		return parsed.get("value")
	if out.is_valid_float():
		return float(out)
	return out


static func _numeric_env(params: Dictionary, profile: Dictionary) -> Dictionary:
	var env := {}
	for k in params:
		var v: Variant = params[k]
		if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			env[str(k)] = float(v)
	for k in profile:
		env[str(k)] = float(profile[k])
	return env


static func _as_text(v: Variant) -> String:
	if v is PackedStringArray and (v as PackedStringArray).size() > 0:
		return str(v[0])
	if v is Array and (v as Array).size() > 0:
		return str(v[0])
	return str(v)


static func resolve_inputs(feature: Dictionary, bindings: Dictionary, doc) -> Dictionary:
	var out := {}
	for inp in feature.get("inputs", []):
		if not (inp is Dictionary):
			continue
		var n := str(inp.get("name", ""))
		var required := bool(inp.get("required", true))
		var raw: Variant = bindings.get(n, inp.get("query", ""))
		var text := _as_text(raw)
		if text == "":
			if required:
				return {"ok": false, "error": _err("input.required", "missing input %s" % n, n), "inputs": out}
			continue
		if doc != null and doc.has_method("eval_selector") and not text.begins_with("F:") \
				and not text.begins_with("E:") and not text.begins_with("V:"):
			var r: Dictionary = doc.eval_selector(text)
			if not bool(r.get("ok", false)):
				return {"ok": false, "error": _err("input.unresolved", str(r.get("message", "selector failed")), n), "inputs": out}
			var ids: Variant = r.get("ids", PackedStringArray())
			out[n] = ids
		else:
			out[n] = text
	return {"ok": true, "inputs": out, "error": _ok()}
