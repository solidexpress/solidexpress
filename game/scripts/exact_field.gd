class_name ExactField
extends RefCounted
## One number field: parse through SxExact, commit the typed text, show errors
## on the existing SpinBox (no restyle).

## Optional Callable() -> Dictionary of variable name → float.
static var env_provider: Callable = Callable()


static func active_env() -> Dictionary:
	if env_provider.is_valid():
		var got: Variant = env_provider.call()
		if got is Dictionary:
			return got
	return {}


static func env_from_doc(doc) -> Dictionary:
	var env := {}
	if doc == null or not doc.has_method("list_variables"):
		return env
	for entry in doc.list_variables():
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var name := str(entry.get("name", ""))
		if name == "":
			continue
		var vv = entry.get("value", null)
		if typeof(vv) == TYPE_FLOAT or typeof(vv) == TYPE_INT:
			env[name] = float(vv)
	return env


static func parse(text: String, vars: Dictionary = {}, kind: String = "length") -> Dictionary:
	var raw := text.strip_edges()
	var env := vars if not vars.is_empty() else active_env()
	if ClassDB.class_exists("SxExact"):
		return SxExact.parse(raw, env, kind)
	if raw.is_valid_float():
		return {"ok": true, "value": float(raw), "unit": "", "text": raw, "error": ""}
	return {"ok": false, "value": 0.0, "unit": "", "text": raw, "error": "parser missing"}


static func parse_spin(spin: SpinBox, vars: Dictionary = {}, kind: String = "length") -> Dictionary:
	if spin == null:
		return {"ok": false, "value": 0.0, "unit": "", "text": "", "error": "no field"}
	var raw := ""
	var edit := spin.get_line_edit()
	if edit != null:
		raw = str(edit.text)
	return parse(strip_chrome(spin, raw), vars, kind)


static func strip_chrome(spin: SpinBox, raw: String) -> String:
	var text := raw.strip_edges()
	if spin == null:
		return text
	var prefix := str(spin.prefix)
	var suffix := str(spin.suffix)
	if prefix != "":
		var spaced := prefix + " "
		if text.begins_with(spaced):
			text = text.substr(spaced.length())
		elif text.begins_with(prefix):
			text = text.substr(prefix.length())
	if suffix != "":
		var spaced := " " + suffix
		if text.ends_with(spaced):
			text = text.substr(0, text.length() - spaced.length())
		elif text.ends_with(suffix):
			text = text.substr(0, text.length() - suffix.length())
	return text.strip_edges().replace(",", ".")


## Commit typed text. Does not Range-snap. Out-of-range or bad input leaves
## the previous value and reports the error on the line.
static func commit(spin: SpinBox, vars: Dictionary = {}, kind: String = "length") -> Dictionary:
	var r := parse_spin(spin, vars, kind)
	if spin == null:
		return r
	if not bool(r.get("ok", false)):
		show_error(spin, str(r.get("error", "bad number")))
		return r
	var v := float(r.get("value", 0.0))
	if v < spin.min_value - 1e-12 or v > spin.max_value + 1e-12:
		r = r.duplicate()
		r["ok"] = false
		r["error"] = "out of range"
		show_error(spin, r["error"])
		return r
	clear_error(spin)
	var keep_step := spin.step
	spin.step = 0.0
	spin.set_value_no_signal(v)
	spin.step = keep_step
	spin.set_meta("_sx_exact_text", str(r.get("text", "")))
	return r


static func show_error(spin: SpinBox, message: String) -> void:
	if spin == null:
		return
	spin.set_meta("_sx_exact_error", message)
	var edit := spin.get_line_edit()
	if edit != null:
		edit.tooltip_text = message
		edit.modulate = Color(1.0, 0.45, 0.45)


static func clear_error(spin: SpinBox) -> void:
	if spin == null:
		return
	spin.set_meta("_sx_exact_error", "")
	var edit := spin.get_line_edit()
	if edit != null:
		edit.modulate = Color(1, 1, 1)
		if str(spin.tooltip_text) != "":
			edit.tooltip_text = spin.tooltip_text
		else:
			edit.tooltip_text = ""
