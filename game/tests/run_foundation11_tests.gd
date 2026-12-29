# F11 custom features, macros, Feature Library.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("foundation 11 custom features")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	FeatureLibrary.user_dir_override = OS.get_cache_dir().path_join("sx_f11_lib")
	DirAccess.make_dir_recursive_absolute(FeatureLibrary.user_dir_override)
	await _run()
	check(FilmUI.fail_count == 0, "FilmUI click path (%d)" % FilmUI.fail_count)
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	var bus: CommandBus = ctx.main._ensure_command_bus()
	check(bus.has_command("macro.record_start"), "macro.record_start")
	check(bus.has_command("feature_lib.instantiate"), "feature_lib.instantiate")
	_check_schema(ctx, bus)
	_check_library(bus)
	await _check_record_replay(ctx, bus)
	await _check_builtins(ctx, bus)
	await _check_rollback(ctx, bus)
	await _check_f2_f10(ctx, bus)
	_check_panel(ctx, bus)
	_check_describe(ctx, bus)
	ctx.main.queue_free()
	await process_frame


func _check_schema(ctx: FilmContext, bus: CommandBus) -> void:
	print("- schema validation")
	var bad := {
		"schema": "sx_custom_feature_v1", "id": "x", "name": "X", "category": "general",
		"version": "1", "description": "", "tags": [], "params": [], "inputs": [],
		"steps": [{"cmd": "feature.chamfer", "args": {"distance": "$param.nope"}}],
	}
	var v: Dictionary = ctx.view.doc.validate_custom_feature_json(JSON.stringify(bad))
	check(not bool(v.get("ok", true)), "unknown param refused")
	check(str(v.get("code", "")) == "param.unknown", "param.unknown code")
	var dump1: String = ctx.view.doc.dump_custom_feature_json(JSON.stringify(FeatureLibrary._boss()))
	var dump2: String = ctx.view.doc.dump_custom_feature_json(dump1)
	check(dump1 != "" and dump1 == dump2, "[determinism] dump round-trip")


func _check_library(bus: CommandBus) -> void:
	print("- library list")
	var listed: Dictionary = bus.run("feature_lib.list")
	check(bool(listed.get("ok", false)), "feature_lib.list")
	check(int(listed.get("count", 0)) >= 2, "builtin features present")
	var got: Dictionary = bus.run("feature_lib.get", {"id": "chamfered_mounting_boss"})
	check(bool(got.get("ok", false)), "get boss")
	var ph: Dictionary = bus.run("feature_lib.instantiate", {"id": "print_in_place_hinge"})
	check(str(ph.get("code", "")) != "macro.placeholder", "hinge is not a placeholder slot")
	check(bool(ph.get("ok", false)), "instantiate print-in-place hinge %s" % str(ph))


func _parent(ctx: FilmContext, bus: CommandBus) -> String:
	bus.run("document.new", {"kind": "part"})
	var batch: Dictionary = bus.run("run_commands", {"commands": [
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.rectangle", "args": {"p1": [-20, -20], "p2": [20, 20]}},
		{"name": "feature.press_pull", "args": {"distance": 20.0, "op": "new"}},
	]})
	check(bool(batch.get("ok", false)), "parent block")
	ctx.view.refresh()
	var ids: PackedStringArray = ctx.view.doc.body_ids()
	check(ids.size() > 0, "parent body")
	if ids.size() > 0:
		ctx.view.selected_body = ids[0]
	return ids[0] if ids.size() > 0 else ""


func _watertight(ctx: FilmContext, body: String) -> bool:
	var ver: Dictionary = SxQuery.verify(ctx.main, {"watertight": true, "bodies": 1})
	return bool(ver.get("pass", ver.get("ok", false)))


func _prim_fid(doc) -> String:
	for f in doc.graph_features():
		if str(f.get("type", "")) == "primitive" or str(f.get("type", "")) == "extrude":
			return str(f.get("id", ""))
	if doc.graph_features().size() > 0:
		return str(doc.graph_features()[0].get("id", ""))
	return ""


func _check_record_replay(ctx: FilmContext, bus: CommandBus) -> void:
	print("- record / save / instantiate / parent dim replay")
	var body := _parent(ctx, bus)
	var vol0: float = ctx.view.doc.body_volume(body)
	bus.run("macro.record_start")
	bus.run("select_by_query", {"query": "top edges"})
	var ch: Dictionary = bus.run("feature.chamfer", {"distance": 1.0, "selector": "top edges"})
	check(bool(ch.get("ok", false)), "recorded chamfer (%s)" % str(ch.get("message", "")))
	bus.run("macro.record_stop")
	var saved: Dictionary = bus.run("macro.save", {
		"id": "test_top_chamfer",
		"name": "Top chamfer",
		"category": "general",
		"params": [{"name": "chamfer", "kind": "length", "unit": "mm", "default": 1.0, "bind": "0.distance"}],
	})
	check(bool(saved.get("ok", false)), "macro.save (%s)" % str(saved.get("message", "")))
	bus.run("undo")
	ctx.view.refresh()
	await ctx.after_regen()
	var inst: Dictionary = bus.run("feature_lib.instantiate", {
		"id": "test_top_chamfer",
		"params": {"chamfer": 1.0},
	})
	check(bool(inst.get("ok", false)), "instantiate recorded (%s)" % str(inst.get("message", "")))
	ctx.view.refresh()
	await ctx.after_regen()
	var vol1: float = ctx.view.doc.body_volume(body)
	check(vol1 > 0.0 and vol1 < vol0, "chamfer reduced volume")
	check(_watertight(ctx, body), "watertight after instantiate")
	var fid := _prim_fid(ctx.view.doc)
	var params := {}
	for feat in ctx.view.doc.graph_features():
		if str(feat.get("id", "")) == fid:
			var raw: Variant = feat.get("params", "{}")
			var parsed: Variant = JSON.parse_string(str(raw)) if typeof(raw) == TYPE_STRING else raw
			if parsed is Dictionary:
				params = parsed
	if params is Dictionary and params.has("c"):
		params["c"] = 30.0
	elif params is Dictionary and params.has("distance"):
		params["distance"] = 30.0
	if fid != "":
		var ed: Dictionary = bus.run("feature.edit_params", {"feature": fid, "params": JSON.stringify(params)})
		check(bool(ed.get("ok", false)), "edit parent dim")
	ctx.view.refresh()
	await ctx.after_regen()
	var vol2: float = ctx.view.doc.body_volume(body)
	check(_watertight(ctx, body), "watertight after parent dim")
	check(vol2 > vol1, "taller parent grew volume")
	var bbox: Dictionary = ctx.view.doc.measure_bbox(body)
	check(not bbox.is_empty(), "bbox after replay")
	var inst2: Dictionary = bus.run("macro.run", {"id": "test_top_chamfer", "params": {"chamfer": 1.0}})
	# Second run may fail (already chamfered) or succeed; document must stay valid.
	ctx.view.refresh()
	check(_watertight(ctx, body) or not bool(inst2.get("ok", true)), "replay stays valid")


func _check_builtins(ctx: FilmContext, bus: CommandBus) -> void:
	print("- builtin instantiate")
	var body := _parent(ctx, bus)
	var vol0: float = ctx.view.doc.body_volume(body)
	var boss: Dictionary = bus.run("feature_lib.instantiate", {
		"id": "chamfered_mounting_boss",
		"params": {"diameter": 12.0, "height": 8.0, "chamfer": 0.5},
	})
	check(bool(boss.get("ok", false)), "boss instantiate (%s)" % str(boss.get("message", "")))
	ctx.view.refresh()
	await ctx.after_regen()
	var vol1: float = ctx.view.doc.body_volume(body)
	check(vol1 > vol0, "boss added volume")
	check(_watertight(ctx, body), "boss watertight")
	var marker := false
	for feat in ctx.view.doc.graph_features():
		if str(feat.get("type", "")) == "user_feature":
			marker = true
	check(marker, "custom feature on timeline")
	body = _parent(ctx, bus)
	var nut: Dictionary = bus.run("feature_lib.instantiate", {"id": "captive_nut_pocket_basic"})
	check(bool(nut.get("ok", false)), "nut pocket (%s)" % str(nut.get("message", "")))
	ctx.view.refresh()
	await ctx.after_regen()
	check(_watertight(ctx, body), "nut pocket watertight")


func _check_rollback(ctx: FilmContext, bus: CommandBus) -> void:
	print("- atomic rollback")
	var body := _parent(ctx, bus)
	var vol0: float = ctx.view.doc.body_volume(body)
	var nfeat := ctx.view.doc.graph_features().size()
	var feat := {
		"schema": "sx_custom_feature_v1",
		"id": "failing_fillet",
		"name": "Failing fillet",
		"category": "general",
		"version": "1",
		"description": "",
		"tags": [],
		"params": [{"name": "radius", "kind": "length", "unit": "mm", "default": 999.0}],
		"inputs": [],
		"steps": [
			{"cmd": "feature.fillet", "args": {"radius": "$param.radius", "selector": "top edges"}},
		],
	}
	var run: Dictionary = bus.run("macro.run", {"feature": JSON.stringify(feat)})
	check(not bool(run.get("ok", true)), "failing step ok:false")
	check(int(run.get("failed_index", -1)) >= 0, "failed_index")
	check(bool(run.get("rolled_back", false)) or ctx.view.doc.graph_features().size() <= nfeat + 1,
			"rolled back")
	check(absf(ctx.view.doc.body_volume(body) - vol0) < 1e-3, "volume unchanged after rollback")


func _check_f2_f10(ctx: FilmContext, bus: CommandBus) -> void:
	print("- F2 units / F10 fit")
	_parent(ctx, bus)
	var boss: Dictionary = bus.run("feature_lib.instantiate", {
		"id": "chamfered_mounting_boss",
		"params": {"diameter": "3/8 in", "height": "8", "chamfer": 0.4},
	})
	check(bool(boss.get("ok", false)), "F2 3/8 in (%s)" % str(boss.get("message", "")))
	var expr: Dictionary = CustomFeatureSchema.substitute(
			"$param.width / 2", {"width": 10.0}, {}, {"slide": 0.2})
	check(bool(expr.get("ok", false)), "width/2 parse ok")
	var fit: Dictionary = bus.run("print.get_fit_profile")
	check(bool(fit.get("ok", false)), "fit profile")
	_parent(ctx, bus)
	var nut: Dictionary = bus.run("feature_lib.instantiate", {
		"id": "captive_nut_pocket_basic",
		"params": {"af": 8.0, "depth": 3.0, "clearance": "slide"},
	})
	check(bool(nut.get("ok", false)), "fit_class slide pocket (%s)" % str(nut.get("message", "")))


func _check_panel(ctx: FilmContext, bus: CommandBus) -> void:
	print("- panel layout")
	var panel = ctx.main.find_child("FeatureLibraryPanel", true, false)
	check(panel != null, "FeatureLibraryPanel")
	if panel != null:
		panel.visible = true
		if panel.has_method("refresh"):
			panel.refresh()
	if ctx.main.timeline != null:
		ctx.main.timeline.visible = false
	if ctx.main.has_method("_apply_chrome_docks"):
		ctx.main._apply_chrome_docks()
	ctx.main.panel_layout.reflow(ctx.main)
	var pair: PackedStringArray = ctx.main.panel_layout.overlap_pair()
	check(pair.is_empty(), "overlap_pair empty (%s)" % ",".join(pair))
	var pal: Dictionary = bus.run("command.search", {"query": "chamfered"})
	check(bool(pal.get("ok", false)), "palette search library")
	if panel != null:
		panel.visible = false


func _check_describe(ctx: FilmContext, bus: CommandBus) -> void:
	var d: Dictionary = SxQuery.describe(ctx.main)
	check(d.has("feature_library") or d.has("model"), "sx_query describe")
	var st: Dictionary = bus.run("macro.status")
	check(bool(st.get("ok", false)), "macro.status")
	check(not bool(st.get("recording", true)), "not recording")
