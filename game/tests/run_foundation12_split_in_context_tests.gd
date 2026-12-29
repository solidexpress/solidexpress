# Foundation-12 split body + in-context lip CommandBus / MCP / sx_query.
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("foundation12 split in-context")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("feature.split_body"), "feature.split_body")
	check(bus.has_command("feature.update_split_cutter"), "feature.update_split_cutter")
	check(bus.has_command("in_context.lip"), "in_context.lip")
	check(bus.has_command("in_context.status"), "in_context.status")
	check(bus.has_command("in_context.link"), "in_context.link")
	check(bus.has_command("in_context.update"), "in_context.update")
	_split_live(main, bus)
	_in_context_lip(main, bus)
	print("foundation12 done")
	finish()


func _top_face(doc, body: String) -> String:
	var best := ""
	var best_z := -INF
	for fid in doc.get_face_ids(body):
		var bb: Dictionary = doc.measure_bbox(str(fid))
		if bb.is_empty():
			continue
		var mn: Vector3 = bb["min"]
		var mx: Vector3 = bb["max"]
		if mx.z - mn.z < 1e-6 and mx.z > best_z:
			best_z = mx.z
			best = str(fid)
	return best


func _split_live(main, bus: CommandBus) -> void:
	print("- split body live cutter")
	bus.run("document.new", {"kind": "part"})
	var feat: String = main.view.doc.graph_add_primitive("box", 40, 30, 20, Vector3.ZERO)
	check(feat != "", "box feature")
	var feats: Array = main.view.doc.graph_features()
	check(feats.size() > 0, "graph features")
	var body: String = str(feats[0].get("output_body", ""))
	check(body != "", "box")
	var vol0: float = main.view.doc.body_volume(body)
	var split: Dictionary = bus.run("feature.split_body", {
		"target": body,
		"cutter": "plane",
		"plane_point": [20, 15, 10],
		"plane_normal": [0, 0, 1],
		"keep": "both",
	})
	check(bool(split.get("ok", false)), "split %s" % str(split))
	var pieces: Array = split.get("piece_ids", [])
	check(pieces.size() == 2, "two pieces")
	var sum := 0.0
	for p in pieces:
		sum += main.view.doc.body_volume(str(p))
	check(abs(sum - vol0) < 1e-4, "volume conserved %s vs %s" % [sum, vol0])
	var fid := str(split.get("feature_id", ""))
	var upd: Dictionary = bus.run("feature.update_split_cutter", {
		"feature": fid,
		"plane_point": [20, 15, 8],
	})
	check(bool(upd.get("ok", false)), "update cutter %s" % str(upd))
	var desc: Dictionary = SxQuery.describe(main)
	var model: Dictionary = desc.get("model", {})
	check(model.has("in_context"), "describe in_context")
	var miss: Dictionary = bus.run("feature.split_body", {
		"target": str(pieces[0]) if pieces.size() > 0 else body,
		"cutter": "plane",
		"plane_point": [0, 0, 100],
		"plane_normal": [0, 0, 1],
	})
	check(not bool(miss.get("ok", true)), "non-intersecting refused")
	check(str(miss.get("code", "")).begins_with("split."), "split.* code %s" % str(miss.get("code", "")))


func _in_context_lip(main, bus: CommandBus) -> void:
	print("- in-context lip")
	bus.run("document.new", {"kind": "part"})
	var feat: String = main.view.doc.graph_add_primitive("box", 40, 30, 20, Vector3.ZERO)
	var body: String = str(main.view.doc.graph_features()[0].get("output_body", ""))
	var top := _top_face(main.view.doc, body)
	check(top != "", "top face")
	var faces := PackedStringArray()
	faces.append(top)
	var sh: String = main.view.doc.graph_add_shell(feat, faces, 2.0)
	check(sh != "", "shell")
	body = str(main.view.doc.graph_features()[0].get("output_body", ""))
	var split: Dictionary = bus.run("feature.split_body", {
		"target": body,
		"cutter": "plane",
		"plane_point": [20, 15, 10],
		"plane_normal": [0, 0, 1],
	})
	check(bool(split.get("ok", false)), "split for lip %s" % str(split))
	var pieces: Array = split.get("piece_ids", [])
	var source: String = str(pieces[0]) if pieces.size() > 0 else body
	var lip: Dictionary = bus.run("in_context.lip", {"source": source, "fit": "slide", "mode": "live"})
	check(bool(lip.get("ok", false)), "lip %s" % str(lip))
	var measured := float(lip.get("measured_mm", -1.0))
	check(abs(measured - 0.20) < 0.05, "slide gap %s" % measured)
	var st: Dictionary = bus.run("in_context.status", {"id": str(lip.get("feature_id", ""))})
	check(bool(st.get("ok", false)), "status")
	var desc: Dictionary = SxQuery.describe(main)
	check((desc.get("model", {}) as Dictionary).has("in_context"), "query in_context")
	var ver: Dictionary = SxQuery.verify(main, {"watertight": true})
	check(bool(ver.get("pass", ver.get("ok", false))) or ver.has("message"), "verify ran")
	var cyc: Dictionary = bus.run("in_context.link", {
		"source": str(lip.get("body", "")),
		"consumer": feat,
		"mode": "live",
	})
	check(not bool(cyc.get("ok", true)), "cycle refused %s" % str(cyc))
	check(str(cyc.get("code", "")) != "", "cycle/link code")
