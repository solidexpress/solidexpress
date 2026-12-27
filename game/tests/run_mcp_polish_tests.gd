# MCP polish: sketch planes, thread history, describe metadata, joints, mass.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("mcp polish")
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
	_planes(bus)
	_thread_survives(bus)
	_describe_compact(bus)
	_mass_default(bus)
	_revolve_degrees(bus)
	_hole_diagnostics(bus)
	_capture_code(bus)
	ctx.main.queue_free()
	await process_frame


func _planes(bus: CommandBus) -> void:
	print("- sketch.start planes")
	bus.run("document.new", {"kind": "part"})
	var xy: Dictionary = bus.run("sketch.start", {"plane": "XY"})
	check(bool(xy.get("ok", false)), "XY alias")
	check(str(xy.get("plane", "")) == "Front", "XY maps to Front")
	if bool(xy.get("ok", false)):
		bus.run("sketch.exit")
	var bad: Dictionary = bus.run("sketch.start", {"plane": "not-a-plane"})
	check(not bool(bad.get("ok", true)), "unknown plane refuses")
	check(str(bad.get("code", "")) == "sketch.plane", "sketch.plane code")


func _thread_survives(bus: CommandBus) -> void:
	print("- printable thread on timeline")
	bus.run("document.new", {"kind": "part"})
	var batch: Dictionary = bus.run("run_commands", {"commands": [
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.circle", "args": {"center": [0, 0], "diameter": 16.0}},
		{"name": "feature.extrude", "args": {"distance": 24.0, "op": "new"}},
	]})
	check(bool(batch.get("ok", false)), "cylinder batch")
	var desc: Dictionary = bus.run("describe")
	var model: Dictionary = desc.get("model", {}) if desc.get("model") is Dictionary else {}
	var bodies: Array = model.get("bodies", [])
	check(bodies.size() >= 1, "has body")
	if bodies.is_empty():
		return
	var body := str(bodies[0].get("id", ""))
	var thr: Dictionary = bus.run("feature.thread", {
		"target": body,
		"designation": "Tr12x3",
		"internal": false,
		"turns": 4.0,
	})
	check(bool(thr.get("ok", false)), "feature.thread ok (%s)" % str(thr.get("message", "")))
	var before := _feature_types(bus)
	check(before.has("thread"), "thread on timeline")
	var feats: Array = _features(bus)
	var extrude_id := ""
	for f in feats:
		if str(f.get("type", "")) == "extrude":
			extrude_id = str(f.get("id", ""))
	if extrude_id != "":
		var edited: Dictionary = bus.run("feature.edit_params", {
			"feature": extrude_id,
			"params": {"distance": 26.0, "op": "new"},
		})
		check(bool(edited.get("ok", false)) or str(edited.get("message", "")) != "", "edit attempted")
	var after := _feature_types(bus)
	check(after.has("thread"), "thread survives edit")


func _describe_compact(bus: CommandBus) -> void:
	print("- describe compact + face metadata")
	bus.run("document.new", {"kind": "part"})
	bus.run("run_commands", {"commands": [
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.rectangle", "args": {"p1": [-10, -10], "p2": [10, 10]}},
		{"name": "feature.extrude", "args": {"distance": 10.0, "op": "new"}},
	]})
	var full: Dictionary = bus.run("describe")
	var compact: Dictionary = bus.run("describe", {"mode": "summary"})
	var fm: Dictionary = full.get("model", {}) if full.get("model") is Dictionary else {}
	var cm: Dictionary = compact.get("model", {}) if compact.get("model") is Dictionary else {}
	var fb: Array = fm.get("bodies", [])
	var cb: Array = cm.get("bodies", [])
	check(fb.size() >= 1 and cb.size() >= 1, "describe bodies")
	if fb.size() >= 1 and fb[0] is Dictionary:
		var faces: Array = fb[0].get("faces", [])
		if faces.size() >= 1 and faces[0] is Dictionary:
			check(faces[0].has("normal"), "face normal")
			check(faces[0].has("centroid"), "face centroid")
			check(faces[0].has("bbox"), "face bbox")
	if cb.size() >= 1 and cb[0] is Dictionary:
		check((cb[0].get("faces", []) as Array).is_empty(), "compact omits faces")
	var sel: Dictionary = bus.run("select.preview", {"selector": "front faces"})
	check(bool(sel.get("ok", false)), "front faces selector")


func _mass_default(bus: CommandBus) -> void:
	print("- measure.mass default")
	var m: Dictionary = bus.run("measure.mass", {})
	check(bool(m.get("ok", false)), "mass without body")
	check(float(m.get("volume", 0.0)) > 0.0, "mass volume")


func _revolve_degrees(bus: CommandBus) -> void:
	print("- revolve 360 deg")
	bus.run("document.new", {"kind": "part"})
	var r: Dictionary = bus.run("run_commands", {"commands": [
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.rectangle", "args": {"p1": [4, 0], "p2": [8, 16]}},
		{"name": "feature.revolve", "args": {"angle": 360, "op": "new"}},
	]})
	check(bool(r.get("ok", false)), "revolve 360 (%s)" % str(r.get("message", "")))
	check(_volume(bus) > 0.0, "revolve volume")


func _hole_diagnostics(bus: CommandBus) -> void:
	print("- hole diagnostics")
	bus.run("document.new", {"kind": "part"})
	var miss: Dictionary = bus.run("feature.hole", {"diameter": 4.0})
	check(not bool(miss.get("ok", true)), "hole without face fails")
	check(str(miss.get("code", "")).begins_with("hole."), "hole.* code not bare")


func _capture_code(bus: CommandBus) -> void:
	print("- view.capture")
	var cap: Dictionary = bus.run("view.capture", {})
	check(bool(cap.get("ok", false)) or str(cap.get("code", "")) == "headless_no_renderer",
		"capture png/svg or headless_no_renderer")


func _features(bus: CommandBus) -> Array:
	var d: Dictionary = bus.run("describe")
	var model: Dictionary = d.get("model", {}) if d.get("model") is Dictionary else {}
	var feats: Array = model.get("features", [])
	return feats if feats is Array else []


func _feature_types(bus: CommandBus) -> Dictionary:
	var out := {}
	for f in _features(bus):
		if f is Dictionary:
			out[str(f.get("type", ""))] = true
	return out


func _volume(bus: CommandBus) -> float:
	var d: Dictionary = bus.run("describe")
	var model: Variant = d.get("model", {})
	if not (model is Dictionary):
		return 0.0
	var bodies: Array = model.get("bodies", [])
	var v := 0.0
	for b in bodies:
		if b is Dictionary:
			v += float(b.get("volume", 0.0))
	return v
