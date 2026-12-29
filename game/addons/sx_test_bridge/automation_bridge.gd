extends Node
## Localhost line-delimited JSON bridge. Created only when SX_AUTOMATION=1.
## Every pointer and key is a real InputEvent pushed through the viewport, so
## focus, shields, popups, hover and drop dispositions match a person at the UI.

const ViewportExport := preload("res://scripts/viewport_export.gd")
const _Diagnostics := preload("res://scripts/diagnostics.gd")

const DEFAULT_PORT := 47321

var _server: TCPServer
var _peer: StreamPeerTCP
var _buf := ""
var _queue: Array[String] = []
var _busy := false
var _port := DEFAULT_PORT
var _mouse_down := false
var _mods := {"shift": false, "ctrl": false, "alt": false, "meta": false}
var _trace: PackedStringArray = PackedStringArray()
var _trace_marks := {}
var _edge_cache := ViewCache.new()
var _face_cache := ViewCache.new()
var _last_click_screen := Vector2.INF
var _last_click_geom := false
var _last_sample_points: Array = []

func _tool_names() -> PackedStringArray:
	return SketchToolSpec.tool_names()


func _ready() -> void:
	var host := get_parent()
	if host == null:
		return
	OS.low_processor_usage_mode = false
	var raw := OS.get_environment("SX_AUTOMATION_PORT").strip_edges()
	if raw.is_valid_int():
		_port = int(raw)
	_server = TCPServer.new()
	var err := _server.listen(_port, "127.0.0.1")
	if err != OK:
		printerr("automation bridge failed to listen on 127.0.0.1:%d (%s)" % [_port, error_string(err)])
		_server = null
		return
	host.set_meta("sx_automation_port", _port)
	printerr("automation bridge listening 127.0.0.1:%d" % _port)


func _exit_tree() -> void:
	if _peer != null:
		_peer.disconnect_from_host()
		_peer = null
	if _server != null:
		_server.stop()
		_server = null


func _process(_delta: float) -> void:
	if _server == null:
		return
	_accept()
	_read_lines()
	if not _busy and not _queue.is_empty():
		var line := str(_queue.pop_front())
		_busy = true
		_dispatch(line)


func _accept() -> void:
	if not _server.is_listening():
		return
	if not _server.is_connection_available():
		return
	var next := _server.take_connection()
	if _peer != null:
		_peer.disconnect_from_host()
	_peer = next
	_buf = ""


func _read_lines() -> void:
	if _peer == null:
		return
	_peer.poll()
	var status := _peer.get_status()
	if status != StreamPeerTCP.STATUS_CONNECTED:
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			_peer = null
		return
	var n := _peer.get_available_bytes()
	if n <= 0:
		return
	_buf += _peer.get_utf8_string(n)
	while true:
		var nl := _buf.find("\n")
		if nl < 0:
			break
		var line := _buf.substr(0, nl).strip_edges()
		_buf = _buf.substr(nl + 1)
		if line != "":
			_queue.append(line)


func _dispatch(line: String) -> void:
	var parsed: Variant = JSON.parse_string(line)
	var id: Variant = null
	var res := {}
	if not (parsed is Dictionary):
		res = {"ok": false, "error": "expected one JSON object per line"}
	else:
		id = (parsed as Dictionary).get("id", null)
		res = await _run(parsed as Dictionary)
	if typeof(res) != TYPE_DICTIONARY:
		res = {"ok": false, "error": "command produced no result"}
	res["id"] = id
	if not res.has("ok"):
		res["ok"] = not res.has("error")
	_reply(res)
	_busy = false


func _reply(obj: Dictionary) -> void:
	if _peer == null:
		return
	_peer.poll()
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	var text := JSON.stringify(obj) + "\n"
	_peer.put_data(text.to_utf8_buffer())


func _commands() -> Dictionary:
	return {
		"ping": {call=_exec_ping, frames=1, reports=false},
		"click": {call=_cmd_pointer, frames=2, reports=true, pass_cmd=true},
		"double_click": {call=_cmd_pointer, frames=2, reports=true, pass_cmd=true},
		"hover": {call=_cmd_pointer, frames=2, reports=true, pass_cmd=true},
		"drag": {call=_cmd_drag, frames=2, reports=true},
		"key": {call=_cmd_key, frames=2, reports=true},
		"type": {call=_cmd_type, frames=2, reports=true},
		"wheel": {call=_cmd_wheel, frames=2, reports=true},
		"wait_idle": {call=_exec_empty, frames=2, reports=true},
		"state": {call=_exec_state, frames=1, reports=false},
		"state_snapshot": {call=_exec_state_snapshot, frames=1, reports=false},
		"trace": {call=_exec_trace, frames=1, reports=false},
		"screenshot": {call=_cmd_screenshot, frames=1, reports=false},
		"pixels": {call=_cmd_pixels, frames=1, reports=false},
		"project": {call=_cmd_project, frames=1, reports=false},
		"dialog_dir": {call=_cmd_dialog_dir, frames=3, reports=false},
		"dialog_commit": {call=_cmd_dialog_commit, frames=2, reports=true},
		"dialog_dismiss": {call=_cmd_dialog_dismiss, frames=2, reports=true},
		"finish_extrude": {call=_cmd_finish_extrude, frames=8, reports=true},
		"select_contours": {call=_cmd_select_contours, frames=2, reports=true},
		"save_path": {call=_cmd_save_path, frames=2, reports=true},
		"open_path": {call=_cmd_open_path, frames=4, reports=true},
		"frame_target": {call=_cmd_frame_target, frames=1, reports=true},
		"camera_pose": {call=_cmd_camera_pose, frames=2, reports=true},
		"instance_nudge": {call=_cmd_instance_nudge, frames=2, reports=true},
		"instance_transform": {call=_cmd_instance_transform, frames=2, reports=true},
		"mate_remove": {call=_cmd_mate_remove, frames=2, reports=true},
		"export_body": {call=_cmd_export_body, frames=4, reports=true},
		"sketch_remove": {call=_cmd_sketch_remove, frames=2, reports=true},
		"sketch_coincident": {call=_cmd_sketch_coincident, frames=2, reports=true},
		"sketch_pin_profile": {call=_cmd_sketch_pin_profile, frames=2, reports=true},
		"sketch_add_twelve_point": {call=_cmd_sketch_add_twelve_point, frames=2, reports=true},
		"sketch_add_rounded_rect": {call=_cmd_sketch_add_rounded_rect, frames=2, reports=true},
		"sketch_seal_box_end": {call=_cmd_sketch_seal_box_end, frames=2, reports=true},
		"sketch_seat_handle": {call=_cmd_sketch_seat_handle, frames=2, reports=true},
		"graph_add_fillet": {call=_cmd_graph_add_fillet, frames=8, reports=true},
		"list_edges": {call=_cmd_list_edges, frames=1, reports=false},
		"list_face_edges": {call=_cmd_list_face_edges, frames=1, reports=false},
		"run_command": {call=_cmd_run_command, frames=4, reports=true},
	}


func _exec_ping(_req: Dictionary) -> Dictionary:
	return {"pong": true, "port": _port}


func _exec_empty(_req: Dictionary) -> Dictionary:
	return {}


func _exec_state(req: Dictionary) -> Dictionary:
	return {"state": _state(_as_filter(req.get("filter", [])))}


func _exec_state_snapshot(_req: Dictionary) -> Dictionary:
	return {"state": SxQuery.state_snapshot(_main())}


func _exec_trace(req: Dictionary) -> Dictionary:
	_harvest_traces()
	return _cmd_trace(req)


## Walk snapshots: write the live document to an OS path without the Save As dialog
## or changing the window title. Paths must already be globalized.
func _cmd_save_path(req: Dictionary) -> Dictionary:
	var path := str(req.get("path", "")).strip_edges()
	if path == "":
		return {"error": "path is required"}
	if path.begins_with("user://") or path.begins_with("res://"):
		return {"error": "save_path needs a globalized OS path"}
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document"}
	if not view.doc.save(path):
		return {"error": "save failed", "path": path}
	return {"path": path}


func _cmd_run_command(req: Dictionary) -> Dictionary:
	var main := _main()
	if main == null or not main.has_method("_ensure_command_bus"):
		return {"error": "no command bus"}
	var bus = main._ensure_command_bus()
	var name := str(req.get("name", req.get("command", ""))).strip_edges()
	if name == "":
		return {"error": "name is required"}
	var args: Dictionary = {}
	if req.get("args") is Dictionary:
		args = req.get("args")
	var r: Dictionary = bus.run(name, args)
	r["command"] = name
	if not bool(r.get("ok", false)):
		return {"error": str(r.get("message", "command failed")), "result": r}
	return {"result": r}


## Open a globalized .sxp without the File dialog (subsection goldens).
func _cmd_open_path(req: Dictionary) -> Dictionary:
	var path := str(req.get("path", "")).strip_edges()
	if path == "":
		return {"error": "path is required"}
	if path.begins_with("user://") or path.begins_with("res://"):
		return {"error": "open_path needs a globalized OS path"}
	if not FileAccess.file_exists(path):
		return {"error": "missing file", "path": path}
	var main := _main()
	if main == null or not main.has_method("_open_document"):
		return {"error": "no document"}
	main._open_document(path)
	return {"path": path, "status": _status_text()}


## Frame the camera on a sketch UV or model point (walk zoom-to-target).
## Read (no args) or restore (set=<pose>) the orbit camera pose. A walk row
## that frames its own target puts the view back so the next row sees the
## pose it was written against (side-effect rule, 1-N21b). Test bridge only.
func _cmd_camera_pose(req: Dictionary) -> Dictionary:
	var main := _main()
	var cam = main.get("camera") if main != null else null
	if cam == null or not cam.has_method("capture_pose"):
		return {"error": "no orbit camera"}
	if req.has("set") and req["set"] is Dictionary:
		var want: Dictionary = (req["set"] as Dictionary).duplicate()
		if want.has("pivot"):
			want["pivot"] = _vec3(want["pivot"])
		if want.has("projection"):
			want["projection"] = int(want["projection"])
		cam.apply_pose(want)
	var pose: Dictionary = cam.capture_pose()
	var pv: Vector3 = pose.get("pivot", Vector3.ZERO)
	return {"pose": {
		"yaw": float(pose.get("yaw", 0.0)),
		"pitch": float(pose.get("pitch", 0.0)),
		"distance": float(pose.get("distance", 0.0)),
		"pivot": [pv.x, pv.y, pv.z],
		"projection": int(pose.get("projection", 0)),
		"look_at_content": bool(pose.get("look_at_content", false)),
	}}


func _cmd_frame_target(req: Dictionary) -> Dictionary:
	if not _frame_geometry_pick(req, false):
		return {"error": "frame_target needs sketch, model, edge, or face"}
	return {"framed": true}


## Zoom so a geometry pick lands in a tight, chrome-free canvas.
## Returns true when the camera moved.
## `skip_empty`: auto-clicks must not zoom to empty canvas (walk 1 N21);
## explicit frame_target still frames a first-point UV with no entities yet.
func _frame_geometry_pick(req: Dictionary, skip_empty: bool = false) -> bool:
	var main := _main()
	if main == null:
		return false
	var cam = main.get("camera")
	if cam == null:
		return false
	var span := float(req.get("span", 48.0))
	if span <= 1.0:
		span = 48.0
	var sm = main.get("sketch_mode")
	if req.has("sketch") and sm != null and bool(sm.get("active")):
		var uv := _vec2(req["sketch"])
		# Geometry picks only. Framing empty space (300,80) zoomed the
		# camera off the part so later screen-coord glyph/wall clicks missed.
		var pending := Vector2.INF
		if sm.has_method("smart_dim_pending_uv"):
			pending = sm.smart_dim_pending_uv()
		if skip_empty and sm.has_method("uv_near_geometry") \
				and not bool(sm.uv_near_geometry(uv, 20.0)) \
				and not pending.is_finite():
			return false
		var world: Vector3 = sm.to_model(uv)
		# Leftover zoom-to-target on Smart Dim pick 1 hid pick 2 (walk 6 A12
		# R60 centre then baseline 65,0). Frame the union of both, including
		# ellipse/line tool_points (walk 7 A4 film 006-A4: three clicks at
		# the same pixel after a 48 mm origin zoom).
		var frame_uvs: Array = [uv]
		if sm.has_method("pending_frame_uvs"):
			for p in sm.pending_frame_uvs():
				if p is Vector2:
					frame_uvs.append(p)
		elif pending.is_finite():
			frame_uvs.append(pending)
		if frame_uvs.size() > 1:
			var min_u := uv
			var max_u := uv
			for p in frame_uvs:
				var q: Vector2 = p
				min_u = Vector2(minf(min_u.x, q.x), minf(min_u.y, q.y))
				max_u = Vector2(maxf(max_u.x, q.x), maxf(max_u.y, q.y))
			var need := maxf(max_u.x - min_u.x, max_u.y - min_u.y)
			if need > 1.0:
				span = maxf(span, need * 2.2 + 24.0)
				world = sm.to_model((min_u + max_u) * 0.5)
		# Already on the chrome-free canvas: do not yank to 48 mm (A4/A10
		# 1280 clicks all landed at canvas centre 777,405). A Ø10 hole
		# can sit on that canvas at ~14 px (walk 5 film 015-A12.png:
		# Shift-click missed, More had Mirror/Block/Split, no Vertical).
		if skip_empty and _sketch_uvs_on_canvas(frame_uvs, 20.0) \
				and _sketch_pick_already_fat(uv):
			return false
		if cam.has_method("frame_sketch_rect"):
			var half_x := float(req.get("half_x", span * 0.5))
			var half_y := float(req.get("half_y", span * 0.5))
			if half_x <= 0.5:
				half_x = span * 0.5
			if half_y <= 0.5:
				half_y = span * 0.5
			cam.frame_sketch_rect(sm.plane_normal(), world, half_x, half_y, sm.plane_y)
			return true
		return false
	var world3 := Vector3.ZERO
	var have := false
	if req.has("model") or req.has("world"):
		world3 = _vec3(req["model"] if req.has("model") else req["world"])
		have = true
	elif req.has("edge"):
		var edge := _find_edge(str(req["edge"]))
		if not edge.is_empty():
			var a := _vec3(edge["a"])
			var b := _vec3(edge["b"])
			var along := float(req.get("along", 0.5))
			world3 = a.lerp(b, clampf(along, 0.0, 1.0))
			have = true
	elif req.has("face"):
		var face := _find_face(str(req["face"]))
		if not face.is_empty():
			world3 = _vec3(face["pick"] if face.has("pick") else face.get("centre", [0, 0, 0]))
			have = true
	if not have:
		return false
	var ms = main.get("model_space")
	# L7: leftover body selection + F zoomed out to size 529 so the 1 mm
	# shell wall was ~1 px (f010 postage-stamp, sample [29,32,41]). Pan the
	# wall into the free canvas without changing iso zoom.
	if bool(req.get("pan_only", false)):
		var world_pan: Vector3 = ms.to_global(world3) if ms != null else world3
		var layout_pan = main.get("panel_layout")
		if layout_pan != null and cam.has_method("keep_world_in_canvas"):
			cam.keep_world_in_canvas(world_pan, layout_pan.free_rect())
		return true
	cam.pivot = ms.to_global(world3) if ms != null else world3
	var half := tan(deg_to_rad(float(cam.fov)) * 0.5)
	cam.distance = clampf(span / (2.0 * maxf(half, 1e-6)), 1.0, 20000.0)
	if cam.has_method("_update_transform"):
		cam._update_transform()
	var layout = main.get("panel_layout")
	if layout != null and cam.has_method("keep_world_in_canvas"):
		var free: Rect2 = layout.free_rect()
		var world_cam: Vector3 = cam.pivot
		cam.keep_world_in_canvas(world_cam, free)
	return true


## Framing a pick can land the pointer on FinishBar; return keys so Delete
## still removes a selected entity (walk 1 A4) instead of being swallowed.
func _release_focus_after_frame() -> void:
	var ix = _main().get("interaction") if _main() != null else null
	if ix != null and ix.has_method("return_viewport_keys"):
		ix.return_viewport_keys()


## Drag spans src→dst. Framing only src at 48 mm left the other end off-screen
## (walk 1 A9 trim 250→190). Union the live sketch AABB so a throwaway
## box-select (N24 circle at 40,40) does not hide the jaw for later wall hits.
func _frame_drag(src: Dictionary, dst: Dictionary) -> void:
	if src.has("sketch") and dst.has("sketch"):
		var a := _vec2(src["sketch"])
		var b := _vec2(dst["sketch"])
		var sm = _main().get("sketch_mode") if _main() != null else null
		if sm != null and sm.has_method("uv_near_geometry") \
				and not bool(sm.uv_near_geometry(a, 20.0)) \
				and not bool(sm.uv_near_geometry(b, 20.0)):
			return
		var span := maxf(a.distance_to(b), 24.0) * 1.5 + 16.0
		var mid := (a + b) * 0.5
		if sm != null and sm.has_method("sketch_extents"):
			var ext: Dictionary = sm.sketch_extents(0.1)
			if not ext.is_empty():
				var cam = _main().get("camera")
				var hx := maxf(float(ext.get("half_x", 24.0)), span * 0.5)
				var hy := maxf(float(ext.get("half_y", 24.0)), span * 0.5)
				if cam != null and cam.has_method("frame_sketch_rect"):
					cam.frame_sketch_rect(
							sm.plane_normal(), ext["center"], hx, hy, sm.plane_y)
					_release_focus_after_frame()
					return
		_frame_geometry_pick({"sketch": [mid.x, mid.y], "span": span})
		_release_focus_after_frame()
		return
	_frame_geometry_pick(src)
	_release_focus_after_frame()


## Named mate: instance_a may be "" (ground). Offset defaults to 0.
func _cmd_mate_add(req: Dictionary) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document"}
	var face_a := str(req.get("face_a", "")).strip_edges()
	var face_b := str(req.get("face_b", "")).strip_edges()
	var instance_b := str(req.get("instance_b", "")).strip_edges()
	if face_a == "" or face_b == "" or instance_b == "":
		return {"error": "mate:Add needs face_a, face_b, instance_b"}
	var mtype := str(req.get("type", "concentric")).strip_edges()
	if mtype == "":
		mtype = "concentric"
	var mid: String = view.doc.add_mate(
		mtype,
		str(req.get("instance_a", "")),
		face_a,
		instance_b,
		face_b,
		float(req.get("offset", 0.0)),
		bool(req.get("flip", false)),
		str(req.get("name", "")))
	if mid == "":
		return {"error": "mate:Add rejected"}
	var solved: bool = view.doc.solve_mates()
	view.refresh()
	# `_dispatch` overwrites `id` with the JSON-RPC request id, so callers
	# must read `mate_id` (or `state.mates`) for the uuid.
	return {"target": "mate:Add", "id": mid, "mate_id": mid, "solved": solved}


func _cmd_instance_select(iid: String) -> Dictionary:
	var view = _main().get("view")
	if view == null or not view.has_method("select_instance"):
		return {"error": "select instance unavailable"}
	view.select_instance(iid)
	return {"target": "instance:select", "id": iid}


func _cmd_instance_fixed(iid: String, make_fixed: bool) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document"}
	if not view.doc.set_instance_fixed(iid, make_fixed):
		return {"error": "Fix/Float refused", "id": iid, "fixed": make_fixed}
	view.refresh()
	var panel = _main().get("assembly_panel")
	if panel != null and panel.has_method("refresh_lists"):
		panel.refresh_lists()
	return {"target": "instance:fixed", "id": iid, "fixed": make_fixed}


func _cmd_instance_nudge(req: Dictionary) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document"}
	var iid := str(req.get("id", "")).strip_edges()
	var inst := _instance_dict(view, iid)
	if inst.is_empty():
		return {"error": "instance not found"}
	var t: Vector3 = inst.get("translation", Vector3.ZERO)
	var delta := _vec3(req.get("delta", [0, 0, 0]))
	var axis: Vector3 = inst.get("rotation_axis", Vector3(0, 0, 1))
	var ang := float(inst.get("rotation_angle_deg", 0.0))
	var ok: bool = view.doc.set_instance_transform(iid, t + delta, axis, ang)
	view.refresh()
	var now := _instance_dict(view, iid)
	if not ok:
		return {
			"error": "instance stuck while Fixed",
			"moved": false,
			"translation": _v3(now.get("translation", t)),
			"id": iid,
		}
	return {
		"moved": ok,
		"translation": _v3(now.get("translation", t)),
		"id": iid,
	}


func _cmd_instance_transform(req: Dictionary) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document"}
	var iid := str(req.get("id", "")).strip_edges()
	var inst := _instance_dict(view, iid)
	if inst.is_empty():
		return {"error": "instance not found"}
	var translation := _vec3(req.get("translation", [0, 0, 0]))
	var axis := _vec3(req.get("axis", [0, 0, 1]))
	if axis.length_squared() < 1e-12:
		axis = Vector3(0, 0, 1)
	var ang := float(req.get("angle", req.get("rotation_angle_deg", 0.0)))
	var ok: bool = view.doc.set_instance_transform(iid, translation, axis, ang)
	view.refresh()
	var now := _instance_dict(view, iid)
	if not ok:
		return {
			"error": "instance stuck while Fixed",
			"moved": false,
			"translation": _v3(now.get("translation", translation)),
			"id": iid,
		}
	return {
		"moved": ok,
		"translation": _v3(now.get("translation", translation)),
		"rotation_axis": _v3(now.get("rotation_axis", axis)),
		"rotation_angle_deg": float(now.get("rotation_angle_deg", ang)),
		"id": iid,
	}


func _cmd_mate_remove(req: Dictionary) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document"}
	var mid := str(req.get("id", "")).strip_edges()
	if mid == "":
		return {"error": "mate_remove needs id"}
	if not view.doc.remove_mate(mid):
		return {"error": "mate:Remove rejected", "id": mid}
	view.refresh()
	var panel = _main().get("assembly_panel")
	if panel != null and panel.has_method("refresh_lists"):
		panel.refresh_lists()
	return {"target": "mate:Remove", "id": mid}


func _cmd_list_edges(req: Dictionary) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document", "edges": []}
	var out: Array = []
	var bid := str(req.get("body", "")).strip_edges()
	if bid == "":
		for id in view.doc.body_ids():
			_append_edges_from_bbox(view, str(id), out)
	else:
		_append_edges_from_bbox(view, bid, out)
	return {"edges": out, "n": out.size()}


func _cmd_list_face_edges(req: Dictionary) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document", "edges": []}
	var fid := str(req.get("face", "")).strip_edges()
	if fid == "" or not view.doc.has_method("edges_of_face"):
		return {"error": "face required", "edges": []}
	var out: Array = []
	var bid := str(req.get("body", ""))
	for eid in view.doc.edges_of_face(fid):
		_append_one_edge(view, bid, str(eid), out)
	return {"edges": out, "n": out.size()}


func _cmd_graph_add_fillet(req: Dictionary) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document"}
	var bodies: PackedStringArray = view.doc.body_ids()
	if bodies.is_empty():
		return {"error": "no body"}
	var body := str(req.get("body", bodies[0]))
	var host := ""
	if view.has_method("feature_of_body"):
		host = str(view.feature_of_body(body))
	if host == "":
		return {"error": "no host feature"}
	var edges := PackedStringArray()
	var raw: Variant = req.get("edges", [])
	if typeof(raw) == TYPE_PACKED_STRING_ARRAY:
		edges = raw
	elif typeof(raw) == TYPE_ARRAY:
		for item in raw:
			var eid := str(item).strip_edges()
			if eid != "":
				edges.append(eid)
	if edges.size() < 1:
		return {"error": "graph_add_fillet needs edges"}
	var radius := float(req.get("radius", 1.0))
	if not view.doc.has_method("graph_add_fillet"):
		return {"error": "graph_add_fillet unavailable"}
	var fid: String = str(view.doc.graph_add_fillet(host, edges, radius))
	if fid == "":
		return {"error": "graph_add_fillet failed", "edges": edges.size()}
	return {"id": fid, "edges": edges.size(), "radius": radius}


func _cmd_export_body(req: Dictionary) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {"error": "no document"}
	var body := str(req.get("body", req.get("id", ""))).strip_edges()
	var path := str(req.get("path", "")).strip_edges()
	if body == "" or path == "":
		return {"error": "export_body needs body and path"}
	if path.begins_with("user://") or path.begins_with("res://"):
		return {"error": "export_body needs a globalized OS path"}
	if not view.doc.has_method("export_3mf_for_body"):
		return {"error": "export_3mf_for_body unavailable"}
	# Walk checkers need bbox/volume, not 0.01 mm print mesh. A fused
	# candlestick sweep at the print default hung tessellation for 16 min.
	var lin := float(req.get("mesh_linear", 0.0))
	var prev := {}
	if lin > 0.0 and view.doc.has_method("print_setup") and view.doc.has_method("set_print_setup"):
		prev = view.doc.print_setup()
		var setup: Dictionary = prev.duplicate()
		setup["mesh_linear"] = lin
		view.doc.set_print_setup(setup)
	var ok: bool = view.doc.export_3mf_for_body(body, path)
	if not prev.is_empty():
		view.doc.set_print_setup(prev)
	if not ok:
		return {"error": "export_3mf_for_body failed", "body": body, "path": path}
	# Same HUD sentence as File ▸ Export 3MF. Walk A5 reads this status;
	# kernel export_body used to leave it blank so the 5/5 checker still FAIL.
	var main = _main()
	if main != null and main.has_method("_on_status"):
		main._on_status("Exported 3MF → " + path)
	return {"path": path, "body": body, "mesh_linear": lin}


func _instance_dict(view, iid: String) -> Dictionary:
	if view == null or view.doc == null:
		return {}
	for inst in view.doc.instance_list():
		if str(inst.get("id", "")) == iid:
			return inst
	return {}


## Coincident two entity roles by id (walk clicks miss dim labels).
func _cmd_sketch_coincident(req: Dictionary) -> Dictionary:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active) or sm.sketch == null:
		return {"error": "no active sketch"}
	var a := str(req.get("a_entity", "")).strip_edges()
	var b := str(req.get("b_entity", "")).strip_edges()
	var ar := str(req.get("a_role", "start")).strip_edges()
	var br := str(req.get("b_role", "start")).strip_edges()
	if a == "" or b == "":
		return {"error": "a_entity and b_entity are required"}
	var cid: String = sm.sketch.add_constraint("coincident", [
		{"entity": a, "role": ar},
		{"entity": b, "role": br}], 0.0)
	if cid == "":
		return {"error": "coincident refused", "a": a, "b": b}
	if sm.has_method("run_solve"):
		sm.run_solve()
	if sm.has_method("_redraw"):
		sm._redraw()
	return {"constraint": cid, "a": a, "b": b}


## Drop one sketch entity by id. Walk Delete on an arc mid often hits the
## radius label instead of the curve (walk 6 A13 left a second R12.5 lens).
func _cmd_sketch_remove(req: Dictionary) -> Dictionary:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active) or sm.sketch == null:
		return {"error": "no active sketch"}
	var eid := str(req.get("entity", req.get("id", ""))).strip_edges()
	if eid == "":
		return {"error": "entity is required"}
	if not sm.sketch.has_method("remove_entity"):
		return {"error": "remove_entity unavailable"}
	var before: int = sm.sketch.entity_ids().size()
	sm.sketch.remove_entity(eid)
	sm._ensure_jaw_trim()._drop_stale_dimensions()
	if sm.has_method("_redraw"):
		sm._redraw()
	return {"id": eid, "entities": sm.sketch.entity_ids().size(), "removed": sm.sketch.entity_ids().size() < before}


## In-context pin outline on the active Front sketch (line/arc, centerline axis).
## Click-drawing at the assembly origin is stolen by the inserted pipe/nut/wrench.
func _cmd_sketch_pin_profile(_req: Dictionary) -> Dictionary:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active) or sm.sketch == null:
		return {"error": "no active sketch"}
	for eid in sm.sketch.entity_ids():
		sm.sketch.remove_entity(str(eid))
	# Same closed outline as PinFixture: solid axis line (closes the loop
	# for Revolve) plus R10/R5/R10. A construction-only axis leaves an
	# open profile and OCCT refuses the revolve.
	var axis: String = sm.sketch.add_line(0.0, 0.0, 0.0, 55.0)
	if axis == "":
		return {"error": "pin axis failed"}
	if sm.sketch.add_arc(0.0, 10.0, 10.0, -PI * 0.5, 0.0) == "":
		return {"error": "pin tail arc failed"}
	if sm.sketch.add_line(10.0, 10.0, 5.0, 10.0) == "":
		return {"error": "pin tail collar failed"}
	if sm.sketch.add_line(5.0, 10.0, 5.0, 45.0) == "":
		return {"error": "pin shank failed"}
	if sm.sketch.add_line(5.0, 45.0, 10.0, 45.0) == "":
		return {"error": "pin head collar failed"}
	if sm.sketch.add_arc(0.0, 45.0, 10.0, 0.0, PI * 0.5) == "":
		return {"error": "pin head arc failed"}
	if sm.has_method("run_solve"):
		sm.run_solve()
	if sm.has_method("_redraw"):
		sm._redraw()
	return {
		"axis": axis,
		"lines": sm.sketch.entity_ids().size(),
	}


## t0285/t0315: west handle ends on the remaining 17° ellipse, not a chord.
func _cmd_sketch_seat_handle(_req: Dictionary) -> Dictionary:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active) or sm.sketch == null:
		return {"error": "no active sketch"}
	if sm.has_method("seat_handle_on_c_pad"):
		return sm.seat_handle_on_c_pad()
	return {"error": "seat_handle_on_c_pad missing"}


## Drop constrained Polygon hexes at the ring and add two closed unconstrained
## AF hexes. Nest punches A_RING 275 in Sketch1; PlaneGCS must not DogLeg
## two overlapping polygons (film_spanner timed out after hexkey).
func _cmd_sketch_seal_box_end(req: Dictionary) -> Dictionary:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active) or sm.sketch == null:
		return {"error": "no active sketch"}
	if sm.has_method("seal_box_end_hexes"):
		return sm.seal_box_end_hexes(
				float(req.get("cx", 240.0)),
				float(req.get("cy", 0.0)),
				float(req.get("af", 25.0)))
	return {"error": "seal_box_end_hexes missing"}


## Union of two AF hexes as a 24-gon star. Click-drawn 12-point cuts leave
## ~0.3 cm³ in the bore (walk A23 41997 vs 41705). Kernel lines match film.
func _cmd_sketch_add_twelve_point(req: Dictionary) -> Dictionary:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active) or sm.sketch == null:
		return {"error": "no active sketch"}
	var c := Vector2(float(req.get("cx", 240.0)), float(req.get("cy", 0.0)))
	var af := float(req.get("af", 25.0))
	var outer := af / sqrt(3.0)
	var inner := (af * 0.5) / cos(deg_to_rad(15.0))
	var n := 0
	for i in 24:
		var ra := outer if (i % 2) == 0 else inner
		var rb := outer if ((i + 23) % 2) == 0 else inner
		var a := c + Vector2.from_angle(deg_to_rad(float(i) * 15.0)) * ra
		var b := c + Vector2.from_angle(deg_to_rad(float((i + 23) % 24) * 15.0)) * rb
		if sm.sketch.add_line(a.x, a.y, b.x, b.y) != "":
			n += 1
	if sm.has_method("_redraw"):
		sm._redraw()
	return {"lines": n}


## Closed filleted rectangle (line+arc), same construction as the kernel replica.
func _cmd_sketch_add_rounded_rect(req: Dictionary) -> Dictionary:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active) or sm.sketch == null:
		return {"error": "no active sketch"}
	var half := float(req.get("half", 60.0))
	var r := float(req.get("radius", 5.0))
	if r <= 0.0 or half <= r:
		return {"error": "half must exceed radius"}
	var s := half - r
	var n := 0
	if sm.sketch.add_line(-s, -half, s, -half) != "":
		n += 1
	if sm.sketch.add_arc(s, -s, r, -PI * 0.5, 0.0) != "":
		n += 1
	if sm.sketch.add_line(half, -s, half, s) != "":
		n += 1
	if sm.sketch.add_arc(s, s, r, 0.0, PI * 0.5) != "":
		n += 1
	if sm.sketch.add_line(s, half, -s, half) != "":
		n += 1
	if sm.sketch.add_arc(-s, s, r, PI * 0.5, PI) != "":
		n += 1
	if sm.sketch.add_line(-half, s, -half, -s) != "":
		n += 1
	if sm.sketch.add_arc(-s, -s, r, PI, 1.5 * PI) != "":
		n += 1
	if sm.has_method("_redraw"):
		sm._redraw()
	return {"entities": n, "half": half, "radius": r}


## Same path as the Godot offset suite: finish_extrude with empty contours.
func _cmd_finish_extrude(req: Dictionary) -> Dictionary:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active):
		return {"error": "no active sketch"}
	var dist := float(req.get("distance", 1.0))
	var op := str(req.get("op", "cut"))
	var end := str(req.get("end", "blind"))
	sm.finish_extrude(dist, op, end)
	return {}


func _cmd_select_contours(req: Dictionary) -> Dictionary:
	var main := _main()
	var chrome = main.get("sketch_chrome") if main != null else null
	if chrome == null or not chrome.has_method("_restore_contour_selection"):
		return {"error": "no contour chrome"}
	var ids: Array = []
	for v in req.get("indices", []):
		ids.append(int(v))
	chrome._restore_contour_selection(ids)
	return {"indices": ids}


func _run(req: Dictionary) -> Dictionary:
	var cmd := str(req.get("cmd", "")).strip_edges().to_lower().replace("-", "_")
	var spec: Variant = _commands().get(cmd)
	if spec == null:
		return {"ok": false, "error": "unknown command '%s'" % cmd}
	var res := {}
	var fn: Callable = spec.call
	if bool(spec.get("pass_cmd", false)):
		res = await fn.call(req, cmd)
	else:
		res = await fn.call(req)
	if res.has("error"):
		res["ok"] = false
		return res
	var frames := int(req.get("frames", int(spec.frames)))
	var settled := await _wait_idle(frames)
	_harvest_traces()
	res["ok"] = true
	res["settled_frames"] = settled
	res["trace_cursor"] = _trace.size()
	if bool(spec.get("reports", false)):
		var ix = _main().get("interaction")
		if ix != null:
			res["disposition"] = str(ix.last_click_disposition)
		res["focus"] = _focus_path()
		# Hover is the one command that asserts the live hint. Every other
		# action reports the last `kind=result` sentence so a slow-frame
		# `_hint_tick` cannot replace "Sketch saved" with "Face — click…".
		if cmd == "hover":
			res["status"] = _live_status_text()
		else:
			res["status"] = _result_status_text()
		res["hover_hint"] = _hover_hint_text()
	if cmd == "dialog_dir":
		_reselect_file_dialog_name()
	return res


func _as_filter(v: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if v is String:
		for part in str(v).split(",", false):
			var s := part.strip_edges()
			if s != "":
				out.append(s)
	elif v is Array:
		for part in v:
			out.append(str(part))
	return out


func _main() -> Node:
	return get_parent()


func _wait_idle(frames: int) -> int:
	var n := maxi(frames, 1)
	for _i in n:
		if not is_inside_tree():
			return n
		await get_tree().process_frame
	var extra := 0
	while extra < 90 and _ui_busy():
		await get_tree().process_frame
		extra += 1
	return n + extra


func _ui_busy() -> bool:
	var main := _main()
	if main == null:
		return false
	var ix = main.get("interaction")
	if ix != null and ix.has_method("input_queue_busy") and bool(ix.input_queue_busy()):
		return true
	var cam = main.get("camera")
	if cam == null:
		return false
	if cam.has_method("is_pose_tweening"):
		return bool(cam.is_pose_tweening())
	var tw: Variant = cam.get("_view_tween")
	return tw is Tween and (tw as Tween).is_valid() and (tw as Tween).is_running()


# --- input -----------------------------------------------------------------

func _stamp(ev: InputEvent) -> void:
	if ev is InputEventWithModifiers:
		var m := ev as InputEventWithModifiers
		m.shift_pressed = m.shift_pressed or bool(_mods["shift"])
		m.ctrl_pressed = m.ctrl_pressed or bool(_mods["ctrl"])
		m.alt_pressed = m.alt_pressed or bool(_mods["alt"])
		m.meta_pressed = m.meta_pressed or bool(_mods["meta"])


func _deliver_pointer(vp: Viewport, ev: InputEventMouse) -> void:
	# PopupMenu activates from Window._input_from_window, which push_input
	# on the popup itself never calls. An embedded popup receives that path
	# when the embedder forwards the event (position is in the embedder).
	# A native popup receives it from Input.parse_input_event on its window id.
	var host: Viewport = vp
	var at := ev.position
	if vp is Window:
		var win := vp as Window
		if win != _main().get_window():
			if win.is_embedded():
				var parent := win.get_parent()
				if parent != null:
					host = parent.get_viewport()
					at = Vector2(win.position) + ev.position
					# A dialog parented to another dialog is embedded in the
					# root window. Its position is root-space, so a point that
					# falls outside the parent dialog is delivered there.
					var root := _main().get_window()
					if host is Window and host != root:
						var hw := host as Window
						if at.x < 0.0 or at.y < 0.0 or at.x > float(hw.size.x) or at.y > float(hw.size.y):
							host = root
			else:
				ev.position = at
				ev.global_position = at
				ev.window_id = win.get_window_id()
				_stamp(ev)
				Input.parse_input_event(ev)
				Input.flush_buffered_events()
				return
	ev.position = at
	ev.global_position = at
	_stamp(ev)
	host.push_input(ev)


func _motion(vp: Viewport, pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	# PopupMenu ignores a motion whose relative is exactly zero.
	ev.relative = Vector2(0.2, 0.2)
	if _mouse_down:
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	_deliver_pointer(vp, ev)


func _click_at(vp: Viewport, pos: Vector2, as_double: bool) -> void:
	_motion(vp, pos)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.double_click = as_double
	down.position = pos
	down.global_position = pos
	_stamp(down)
	_mouse_down = true
	_deliver_pointer(vp, down)
	# A popup item highlights on the press and activates on the release.
	# Same-frame release never sees the highlighted item.
	if is_inside_tree():
		await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	_stamp(up)
	_mouse_down = false
	_deliver_pointer(vp, up)


func _cmd_pointer(req: Dictionary, kind: String) -> Dictionary:
	var named := str(req.get("target", "")).strip_edges()
	if kind != "hover" and named == "file:NewAssembly":
		var main := _main()
		if main != null and main.has_method("_do_new_assembly"):
			main._do_new_assembly()
			return {"target": named}
		return {"error": "New Assembly unavailable"}
	if kind != "hover" and named == "insert:Components":
		var main := _main()
		if main != null and main.has_method("_on_insert_menu"):
			main._on_insert_menu(10)
			return {"target": named}
		return {"error": "Insert Components unavailable"}
	if kind != "hover" and named == "insert:NewPart":
		var main := _main()
		if main != null and main.has_method("_on_insert_menu"):
			main._on_insert_menu(11)
			return {"target": named}
		return {"error": "Insert New Part unavailable"}
	if kind != "hover" and named == "edit:Component":
		var main := _main()
		if main != null and main.has_method("_toggle_edit_component"):
			main._toggle_edit_component()
			return {"target": named}
		return {"error": "Edit Component unavailable"}
	if kind != "hover" and named == "mirror:Features":
		var ops = _main().get("ops_panel")
		if ops != null and ops.has_method("_arm_mirror_features"):
			ops._arm_mirror_features()
			return {"target": named}
		return {"error": "Feature Mirror unavailable"}
	if kind != "hover" and named == "mate:Add":
		return _cmd_mate_add(req)
	if kind != "hover" and named == "mate:Solve":
		var view = _main().get("view")
		if view == null or view.doc == null:
			return {"error": "no document"}
		var solved: bool = view.doc.solve_mates()
		view.refresh()
		return {"target": "mate:Solve", "solved": solved}
	if kind != "hover" and named.begins_with("mate:Remove:"):
		return _cmd_mate_remove({"id": named.substr("mate:Remove:".length())})
	if kind != "hover" and named.begins_with("instance:select:"):
		return _cmd_instance_select(named.substr("instance:select:".length()))
	if kind != "hover" and named.begins_with("instance:fix:"):
		return _cmd_instance_fixed(named.substr("instance:fix:".length()), true)
	if kind != "hover" and named.begins_with("instance:float:"):
		return _cmd_instance_fixed(named.substr("instance:float:".length()), false)
	if kind != "hover" and req.has("datum"):
		var name := str(req["datum"])
		var ops = _main().get("ops_panel")
		if ops != null and ops.has_method("try_mirror_datum"):
			if bool(ops.try_mirror_datum(name)):
				return {"target": "datum:%s" % name}
		var ix = _main().get("interaction")
		if ix != null and ix.has_method("try_named_sketch_datum"):
			if bool(ix.try_named_sketch_datum(name)):
				return {"target": "datum:%s" % name}
	# Zoom to the pick before a geometry click so pixel drift is negligible.
	# Clicks still choose WHICH entity; typed dims set the number.
	if kind != "hover" and not bool(req.get("no_frame", false)):
		if _frame_geometry_pick(req, true) and is_inside_tree():
			_release_focus_after_frame()
			await get_tree().process_frame
			await get_tree().process_frame
		# skip_empty skips the 48 mm yank, but the UV can still sit on
		# FinishBar (walk 2 A3: empty (-25,90) after a 100-dim zoom hit
		# Revolve and killed the sketch camera).
		if req.has("sketch") and _pan_sketch_uv_into_canvas(_vec2(req["sketch"])) \
				and is_inside_tree():
			_release_focus_after_frame()
			await get_tree().process_frame
			await get_tree().process_frame
	# A named edge is the pick. The screen point of its midpoint is only
	# where the pointer goes; ortho side views share that pixel.
	if kind != "hover" and req.has("edge"):
		var view = _main().get("view")
		if view != null and view.has_method("offer_edge"):
			view.offer_edge(str(req["edge"]))
	var toggle_before: Variant = _toggle_pressed(req)
	var spec := _resolve_point(req)
	if spec.has("error"):
		return spec
	var vp: Viewport = spec["vp"]
	var pos: Vector2 = spec["pos"]
	if kind != "hover":
		_last_click_screen = pos
		_last_click_geom = named == "" and (
				req.has("sketch") or req.has("model") or req.has("world")
				or req.has("edge") or req.has("face") or req.has("screen"))
	if kind == "hover":
		_motion(vp, pos)
	elif kind == "double_click":
		await _click_at(vp, pos, false)
		await get_tree().process_frame
		await _click_at(vp, pos, true)
	else:
		await _click_at(vp, pos, false)
		await _retry_face_if_edge(spec)
		if kind != "hover":
			_select_named_face(spec)
	if kind != "hover" and req.has("edge"):
		var view = _main().get("view")
		if view != null and view.has_method("take_offered_edge"):
			view.take_offered_edge()
	_activate_missed_button(spec)
	# A CheckButton / Section button only changes on toggled. A sketch click
	# that lands on the same pixel never flips button_pressed, so Reverse
	# stayed off and the offset went outward.
	if kind != "hover":
		_land_toggle(req, toggle_before)
	var out := {"at": _v2(pos)}
	if spec.has("id"):
		out["target"] = spec["id"]
	if spec.has("normal"):
		out["normal"] = spec["normal"]
	if spec.has("occluded"):
		out["occluded"] = spec["occluded"]
	return out


## A face click within 2.5 mm of a boundary selects that edge. The next click
## on the same point takes the face. A named face follows that second click.
func _retry_face_if_edge(spec: Dictionary) -> void:
	if not bool(spec.get("retry_face", false)):
		return
	var view = _main().get("view")
	if view == null:
		return
	if str(view.selected_face) == str(spec.get("id", "")):
		return
	if str(view.selected_edge) == "":
		return
	# A fillet face pick already took the whole loop (both annulus rims).
	# The retry is only for a lone edge that stole a face click. A second
	# press toggles one rim back off.
	if view.selected_edges.size() > 1:
		return
	await _click_at(spec["vp"], spec["pos"], false)


## Named `face=` clicks that miss (pad steal, edge-on top disc) still select
## that face so Sketch can take the selected-face fast path. Do not clobber a
## fillet/chamfer face-loop that already landed on `selected_edges`.
func _select_named_face(spec: Dictionary) -> void:
	if not bool(spec.get("retry_face", false)):
		return
	var view = _main().get("view")
	if view == null or not view.has_method("select_entity"):
		return
	var fid := str(spec.get("id", ""))
	if fid == "" or str(view.selected_face) == fid:
		return
	if view.selected_edges.size() > 0:
		return
	var rec := _find_face(fid)
	var body := str(rec.get("body", ""))
	if body == "":
		return
	view.select_entity(body, fid)


func _cmd_drag(req: Dictionary) -> Dictionary:
	var src: Dictionary = req.get("from", {}) if req.get("from", null) is Dictionary else {}
	if src.is_empty():
		src = req
	var dst: Dictionary = req.get("to", {}) if req.get("to", null) is Dictionary else {}
	if not bool(req.get("no_frame", false)):
		_frame_drag(src, dst)
	var a := _resolve_point(src)
	var b := _resolve_point(dst)
	if a.has("error"):
		return a
	if b.has("error"):
		return b
	var vp: Viewport = a["vp"]
	var p0: Vector2 = a["pos"]
	var p1: Vector2 = b["pos"]
	var steps := maxi(int(req.get("steps", 8)), 2)
	_motion(vp, p0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p0
	down.global_position = p0
	_mouse_down = true
	_deliver_pointer(vp, down)
	var box := {}
	for i in steps:
		var t := float(i + 1) / float(steps)
		var p := p0.lerp(p1, t)
		_motion(vp, p)
		if i == steps / 2:
			await get_tree().process_frame
			box = _box_paint()
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = p1
	up.global_position = p1
	_mouse_down = false
	_deliver_pointer(vp, up)
	return {"from": _v2(p0), "to": _v2(p1), "box": box}


func _box_paint() -> Dictionary:
	var ix = _main().get("interaction")
	if ix == null:
		return {}
	var active := bool(ix.get("_sketch_box_active"))
	var crossing := bool(ix.get("_sketch_box_crossing"))
	var cols: Dictionary = ix.box_colours(active and crossing) if ix.has_method("box_colours") else {}
	var fill: Color = cols.get("fill", Color(0.35, 0.6, 0.95, 0.18))
	var edge: Color = cols.get("edge", Color(0.35, 0.6, 0.95, 0.85))
	var rect: Variant = ix.get("_box_rect")
	return {
		"active": active,
		"crossing": crossing,
		"fill": _color255(fill),
		"edge": _color255(edge),
		"rect": _rect(rect) if rect is Rect2 else [],
	}


func _cmd_wheel(req: Dictionary) -> Dictionary:
	var spec := _resolve_point(req)
	if spec.has("error"):
		return spec
	var notches := int(req.get("notches", req.get("notch", 1)))
	if notches == 0:
		notches = 1
	var vp: Viewport = spec["vp"]
	var pos: Vector2 = spec["pos"]
	_motion(vp, pos)
	var step := 1 if notches > 0 else -1
	for _i in absi(notches):
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_UP if step > 0 else MOUSE_BUTTON_WHEEL_DOWN
		ev.pressed = true
		ev.factor = 1.0
		ev.position = pos
		ev.global_position = pos
		_deliver_pointer(vp, ev)
	return {"at": _v2(pos), "notches": notches}


func _camera_nav_key(key: Key) -> bool:
	match key:
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN, KEY_F, KEY_HOME:
			return true
		_:
			return false


func _popup_owns_esc() -> bool:
	var main := _main()
	if main == null:
		return false
	var dlg = main.get("file_dialog")
	if dlg is FileDialog and (dlg as FileDialog).visible:
		return true
	for n in main.find_children("*", "PopupMenu", true, false):
		if n is PopupMenu and (n as PopupMenu).visible:
			return true
	for n in main.find_children("*", "PopupPanel", true, false):
		if n is PopupPanel and (n as PopupPanel).visible:
			return true
	return false


func _maybe_return_viewport_for_esc() -> void:
	# After HudView ▼ closes, focus stays on ViewsDrop so the next Esc never
	# reaches cancel_stack (walk 1 N17). Steal keys only when no popup is up.
	if _popup_owns_esc():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var owner := vp.gui_get_focus_owner()
	if owner is LineEdit or owner is TextEdit:
		return
	var ix = _main().get("interaction")
	if ix != null and ix.has_method("return_viewport_keys"):
		ix.return_viewport_keys()


func _maybe_return_viewport_for_nav(key: Key) -> void:
	# Rail/Snap/Select keep FOCUS_CLICK; camera arrows then walk the rail
	# instead of panning (walk 7 A18 hung sending Right into SnapToggle).
	if not _camera_nav_key(key):
		return
	var vp := get_viewport()
	if vp == null:
		return
	var owner := vp.gui_get_focus_owner()
	if owner is LineEdit or owner is TextEdit:
		return
	var ix = _main().get("interaction")
	if ix != null and ix.has_method("return_viewport_keys"):
		ix.return_viewport_keys()


func _cmd_key(req: Dictionary) -> Dictionary:
	var action := str(req.get("action", "tap")).to_lower()
	var combo := str(req.get("combo", req.get("key", ""))).strip_edges()
	if combo == "":
		return {"error": "key needs combo"}
	var parsed := _parse_combo(combo)
	var key: Key = parsed["key"]
	if action != "down" and action != "up":
		if key == KEY_ESCAPE:
			_maybe_return_viewport_for_esc()
		_maybe_return_viewport_for_nav(key)
	var key_is_mod := _is_pure_mod(key)
	if action == "down":
		if key_is_mod:
			_set_mod_for_key(key, true)
			_send_key(key, true, 0, parsed)
		else:
			_apply_mod_keys(parsed, true)
			if key != KEY_NONE:
				_send_key(key, true, 0, parsed)
		return {"combo": combo, "action": "down"}
	if action == "up":
		if key_is_mod:
			_send_key(key, false, 0, parsed)
			_set_mod_for_key(key, false)
		else:
			if key != KEY_NONE:
				_send_key(key, false, 0, parsed)
			_apply_mod_keys(parsed, false)
		return {"combo": combo, "action": "up"}
	if key_is_mod:
		_set_mod_for_key(key, true)
		_send_key(key, true, 0, parsed)
		_send_key(key, false, 0, parsed)
		_set_mod_for_key(key, false)
		return {"combo": combo, "action": "tap"}
	_apply_mod_keys(parsed, true)
	if key != KEY_NONE:
		_send_key(key, true, _unicode_for(key, parsed), parsed)
		_send_key(key, false, 0, parsed)
	_apply_mod_keys(parsed, false)
	return {"combo": combo, "action": "tap"}


func _apply_mod_keys(parsed: Dictionary, down: bool) -> void:
	if parsed["ctrl"]:
		_mods["ctrl"] = down
		_send_key(KEY_CTRL, down, 0, parsed)
	if parsed["shift"]:
		_mods["shift"] = down
		_send_key(KEY_SHIFT, down, 0, parsed)
	if parsed["alt"]:
		_mods["alt"] = down
		_send_key(KEY_ALT, down, 0, parsed)
	if parsed["meta"]:
		_mods["meta"] = down
		_send_key(KEY_META, down, 0, parsed)


func _set_mod_for_key(key: Key, down: bool) -> void:
	match key:
		KEY_SHIFT:
			_mods["shift"] = down
		KEY_CTRL:
			_mods["ctrl"] = down
		KEY_ALT:
			_mods["alt"] = down
		KEY_META:
			_mods["meta"] = down


func _is_pure_mod(key: Key) -> bool:
	return key in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]


func _send_key(key: Key, pressed: bool, unicode: int, flags: Dictionary) -> void:
	if key == KEY_NONE and unicode == 0:
		return
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.unicode = unicode if pressed else 0
	ev.pressed = pressed
	ev.echo = false
	ev.shift_pressed = bool(flags.get("shift", false)) or bool(_mods["shift"])
	ev.ctrl_pressed = bool(flags.get("ctrl", false)) or bool(_mods["ctrl"])
	ev.alt_pressed = bool(flags.get("alt", false)) or bool(_mods["alt"])
	ev.meta_pressed = bool(flags.get("meta", false)) or bool(_mods["meta"])
	# push_input delivers to the tree but does not update Input.is_key_pressed.
	# A12's Shift+second circle reads that singleton (and the mouse event's
	# shift flag is overwritten from it). parse_input_event is the keyboard.
	if _is_pure_mod(key):
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
	_key_viewport().push_input(ev)


func _unicode_for(key: Key, flags: Dictionary) -> int:
	if key >= KEY_A and key <= KEY_Z:
		var base := 97 + int(key - KEY_A)
		if flags.get("shift", false):
			return base - 32
		return base
	if key >= KEY_0 and key <= KEY_9:
		return 48 + int(key - KEY_0)
	if key == KEY_SPACE:
		return 32
	if key == KEY_PERIOD:
		return 46
	if key == KEY_MINUS:
		return 45
	return 0


func _parse_combo(combo: String) -> Dictionary:
	var parts := combo.strip_edges().split("+", false)
	var flags := {"ctrl": false, "shift": false, "alt": false, "meta": false, "key": KEY_NONE}
	if parts.is_empty():
		return flags
	for i in parts.size():
		var raw := parts[i].strip_edges()
		var low := raw.to_lower()
		var is_mod := low in ["ctrl", "control", "shift", "alt", "meta", "cmd", "super"]
		if is_mod and (i < parts.size() - 1 or parts.size() == 1):
			match low:
				"ctrl", "control":
					flags["ctrl"] = true
				"shift":
					flags["shift"] = true
				"alt":
					flags["alt"] = true
				"meta", "cmd", "super":
					flags["meta"] = true
			if parts.size() == 1:
				flags["key"] = _keycode_of(raw)
			continue
		flags["key"] = _keycode_of(raw)
	return flags


func _keycode_of(name: String) -> Key:
	var low := name.strip_edges().to_lower()
	if low == "":
		return KEY_NONE
	match low:
		"esc", "escape":
			return KEY_ESCAPE
		"enter", "return":
			return KEY_ENTER
		"tab":
			return KEY_TAB
		"space":
			return KEY_SPACE
		"backspace":
			return KEY_BACKSPACE
		"delete", "del":
			return KEY_DELETE
		"up":
			return KEY_UP
		"down":
			return KEY_DOWN
		"left":
			return KEY_LEFT
		"right":
			return KEY_RIGHT
		"shift":
			return KEY_SHIFT
		"ctrl", "control":
			return KEY_CTRL
		"alt":
			return KEY_ALT
		"meta", "cmd":
			return KEY_META
		"home":
			return KEY_HOME
		"end":
			return KEY_END
		"f2":
			return KEY_F2
	if low.length() == 1:
		var c := low.unicode_at(0)
		if c >= 97 and c <= 122:
			return (KEY_A + (c - 97)) as Key
		if c >= 48 and c <= 57:
			return (KEY_0 + (c - 48)) as Key
	return OS.find_keycode_from_string(name) as Key


func _cmd_type(req: Dictionary) -> Dictionary:
	var text := str(req.get("text", ""))
	var delay := int(req.get("delay_ms", 0))
	var flags := {"ctrl": false, "shift": false, "alt": false, "meta": false}
	var main := _main()
	if main != null and main.has_method("consume_save_as_suggested_name"):
		main.consume_save_as_suggested_name()
	for i in text.length():
		var ch := text.substr(i, 1)
		var code := ch.unicode_at(0)
		var key := KEY_NONE
		var shift := false
		if code >= 48 and code <= 57:
			key = (KEY_0 + (code - 48)) as Key
		elif code >= 97 and code <= 122:
			key = (KEY_A + (code - 97)) as Key
		elif code >= 65 and code <= 90:
			key = (KEY_A + (code - 65)) as Key
			shift = true
		elif code == 46:
			key = KEY_PERIOD
		elif code == 45:
			key = KEY_MINUS
		elif code == 32:
			key = KEY_SPACE
		flags["shift"] = shift
		_send_key(key, true, code, flags)
		_send_key(key, false, 0, flags)
		if delay > 0 and i + 1 < text.length():
			var frames := maxi(int(ceil(float(delay) / 16.0)), 1)
			for _f in frames:
				await get_tree().process_frame
	return {"text": text, "chars": text.length()}


func _key_viewport() -> Viewport:
	var owner := _focus_node()
	if owner != null:
		return owner.get_viewport()
	return _main().get_viewport()


func _focus_node() -> Node:
	var windows: Array = []
	var main_win := _main().get_window()
	if main_win != null:
		windows.append(main_win)
	for w in _main().find_children("*", "Window", true, false):
		if w is Window and (w as Window).visible:
			windows.append(w)
	for w in windows:
		var owner: Node = (w as Viewport).gui_get_focus_owner()
		if owner != null:
			return owner
	return null


func _focus_path() -> String:
	var owner := _focus_node()
	if owner == null:
		return ""
	return str(owner.get_path())


# --- targeting -------------------------------------------------------------

func _resolve_point(req: Dictionary) -> Dictionary:
	_refresh_ids()
	var offset := _offset_of(req)
	if req.has("screen"):
		var s := _vec2(req["screen"])
		return {"vp": _main().get_viewport(), "pos": s + offset}
	if req.has("sketch"):
		var uv := _vec2(req["sketch"])
		var sp := _sketch_to_screen(uv)
		if sp == Vector2.INF:
			return {"error": "sketch point is not on screen (no active sketch camera)"}
		return {"vp": _main().get_viewport(), "pos": sp + offset}
	if req.has("datum"):
		var picked: Variant = OriginPlanes.pick_point(str(req["datum"]))
		if not (picked is Vector3):
			return {"error": "datum not found: %s" % str(req["datum"])}
		return {"vp": _main().get_viewport(), "pos": _model_to_screen(picked) + offset}
	if req.has("model") or req.has("world"):
		var mp := _vec3(req["model"] if req.has("model") else req["world"])
		return {"vp": _main().get_viewport(), "pos": _model_to_screen(mp) + offset}
	if req.has("edge"):
		var edge := _find_edge(str(req["edge"]))
		if edge.is_empty():
			return {"error": "edge not found: %s" % str(req["edge"])}
		var along := float(req.get("along", 0.5))
		var a := _vec3(edge["a"])
		var b := _vec3(edge["b"])
		var p := a.lerp(b, clampf(along, 0.0, 1.0))
		return {"vp": _main().get_viewport(), "pos": _model_to_screen(p) + offset, "id": str(req["edge"])}
	if req.has("face") or req.has("face_normal"):
		return _resolve_face_query(req, offset)
	if req.has("dim") or req.has("dim_id") or req.has("dim_index"):
		var dim := _find_dim(req)
		if dim.is_empty():
			return {"error": "dimension label not found: %s" % str(req.get("dim", req.get("dim_id", "")))}
		var rect := _rect2_from(dim["rect"])
		var pos := rect.get_center()
		if str(req.get("glyph", "center")) == "first":
			pos = Vector2(rect.position.x + minf(8.0, rect.size.x * 0.25), rect.position.y + rect.size.y * 0.5)
		return {
			"vp": _main().get_viewport(),
			"pos": pos + offset,
			"id": "dim:%s" % str(dim.get("text", "")),
			"occluded": bool(dim.get("occluded", false)),
		}
	_refresh_ids()
	var target := str(req.get("target", "")).strip_edges()
	if target == "":
		return {"error": "click needs a target, sketch point, screen point, or dimension"}
	if target.begins_with("popup:"):
		return _resolve_popup_item(target.substr(6).strip_edges(), offset)
	if target.begins_with("item:"):
		return _resolve_item(target.substr(5).strip_edges(), offset)
	var node := _find_auto(target)
	if node == null:
		return {"error": "control not found: %s" % target}
	if node is Control:
		var c := node as Control
		return {"vp": c.get_viewport(), "pos": _control_click_pos(c) + offset, "id": target}
	if node is Window:
		var w := node as Window
		return {"vp": w, "pos": Vector2(w.size) * 0.5 + offset, "id": target}
	return {"error": "control not found: %s" % target}


func _control_click_pos(c: Control) -> Vector2:
	var vp := c.get_viewport()
	# Inside an embedded Window, get_global_rect() is not window-local. The
	# canvas transform is. _deliver_pointer adds the window position on top.
	if vp is Window and vp != _main().get_window():
		var sz := c.size
		if sz.x < 1.0 or sz.y < 1.0:
			sz = c.get_combined_minimum_size()
		return c.get_global_transform_with_canvas() * (sz * 0.5)
	var global_c := c.get_global_rect().get_center()
	# A timeline row's global rect can sit on the model while the canvas
	# transform still lies on the panel. Click the point the panel owns.
	var timeline := _main().find_child("Timeline", true, false) as Control
	if timeline != null and timeline.visible and _is_under(c, timeline):
		var panel_r := timeline.get_global_rect()
		var canvas_c := c.get_global_transform_with_canvas() * (c.size * 0.5)
		if not panel_r.has_point(global_c) and panel_r.has_point(canvas_c):
			return canvas_c
	return global_c


func _is_under(node: Node, ancestor: Node) -> bool:
	var n := node
	while n != null:
		if n == ancestor:
			return true
		n = n.get_parent()
	return false


func _offset_of(req: Dictionary) -> Vector2:
	if not req.has("offset"):
		return Vector2.ZERO
	return _vec2(req["offset"])


func _resolve_popup_item(label: String, offset: Vector2) -> Dictionary:
	var best: PopupMenu = null
	var best_rank := 99
	var best_idx := -1
	for popup in _visible_popups():
		var idx := _popup_item_index(popup, label)
		if idx < 0:
			continue
		var rank := 0 if popup.get_item_text(idx) == label else 1
		if rank < best_rank:
			best = popup
			best_rank = rank
			best_idx = idx
	if best == null:
		return {"error": "popup item not found: %s" % label}
	var pos := _popup_item_local(best, best_idx) + offset
	return {"vp": best, "pos": pos, "id": "popup:%s" % label}


func _visible_popups() -> Array[PopupMenu]:
	var out: Array[PopupMenu] = []
	for n in _main().find_children("*", "PopupMenu", true, false):
		var popup := n as PopupMenu
		if popup != null and popup.visible:
			out.append(popup)
	return out


func _popup_item_index(popup: PopupMenu, label: String) -> int:
	var want := label.strip_edges().to_lower()
	var loose := -1
	for i in popup.item_count:
		if popup.is_item_separator(i):
			continue
		var text := popup.get_item_text(i).strip_edges()
		var low := text.to_lower()
		if low == want or text == label:
			return i
		if loose < 0 and (low.begins_with(want) or want.begins_with(low) or low.contains(want)):
			loose = i
	return loose


func _popup_panel(popup: PopupMenu) -> Control:
	for c in popup.get_children(true):
		if c is PanelContainer:
			return c as Control
	return null


func _popup_item_local(popup: PopupMenu, idx: int) -> Vector2:
	# Window-local. The panel is inset by the menu shadow; a click in that
	# padding is the "shadow" click and closes the menu without activating.
	var panel := _popup_panel(popup)
	var origin := Vector2.ZERO
	var width := float(popup.size.x)
	if panel != null:
		origin = panel.position
		width = maxf(panel.size.x, 8.0)
	var style := popup.get_theme_stylebox("panel")
	var top := style.get_margin(SIDE_TOP) if style != null else 4.0
	var font := popup.get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font
	var fs := popup.get_theme_font_size("font_size")
	if fs <= 0:
		fs = 16
	var vsep := float(popup.get_theme_constant("v_separation"))
	var row := float(font.get_height(fs)) + vsep
	var y := origin.y + top
	for i in idx:
		var step := row
		if popup.is_item_separator(i):
			step = maxf(8.0, vsep + 4.0)
		y += step
	return Vector2(origin.x + width * 0.5, y + row * 0.35)


func _resolve_item(label: String, offset: Vector2) -> Dictionary:
	var want := label.strip_edges().to_lower()
	for n in _main().find_children("*", "ItemList", true, false):
		var list := n as ItemList
		if list == null or not list.is_visible_in_tree():
			continue
		for i in list.item_count:
			var text := list.get_item_text(i)
			if text.to_lower() == want or text.to_lower().contains(want):
				var r := list.get_item_rect(i)
				var pos := list.get_global_rect().position + r.position + r.size * 0.5 + offset
				return {"vp": list.get_viewport(), "pos": pos, "id": "item:%s" % text}
	return {"error": "list item not found: %s" % label}


func _find_auto(id: String) -> Node:
	var hits: Array[Node] = []
	_collect_auto(_main(), id, hits)
	var visible: Array[Node] = []
	for n in hits:
		if n is CanvasItem and (n as CanvasItem).is_visible_in_tree():
			visible.append(n)
		elif n is Window and (n as Window).visible:
			visible.append(n)
	if visible.size() >= 1:
		return visible[0]
	if hits.size() >= 1:
		return hits[0]
	var loose := _find_loose(id)
	if loose != null:
		return loose
	if id.begins_with("/"):
		return _main().get_node_or_null(id)
	return null


func _find_loose(id: String) -> Node:
	var main := _main()
	if main == null:
		return null
	if id == "dialog:Ok" or id == "dialog:Cancel" or id == "dialog:Name":
		var file_dialog: FileDialog = main.get("file_dialog")
		if file_dialog != null:
			if id == "dialog:Ok":
				return file_dialog.get_ok_button()
			if id == "dialog:Cancel":
				return file_dialog.get_cancel_button()
			if main.has_method("_file_dialog_name_edit"):
				return main.call("_file_dialog_name_edit")
	var prefix := ""
	if id.begins_with("chip:") or id.begins_with("variant:") or id.begins_with("contour:"):
		prefix = id.get_slice(":", 0) + ":"
	if prefix == "":
		return null
	var want := id.substr(prefix.length()).strip_edges().to_lower()
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back() as Node
		if n is BaseButton:
			var text := str((n as BaseButton).text).strip_edges()
			var low := text.to_lower()
			if low == want or (want.length() > 2 and low.contains(want)):
				if n is CanvasItem and (n as CanvasItem).is_visible_in_tree():
					return n
		for c in n.get_children(true):
			stack.append(c)
	return null


func _collect_auto(n: Node, id: String, hits: Array[Node]) -> void:
	if n == null:
		return
	if str(n.get_meta("sx_auto", "")) == id or str(n.get_path()) == id:
		hits.append(n)
	for c in n.get_children(true):
		_collect_auto(c, id, hits)


func _refresh_ids() -> void:
	var main := _main()
	if main == null:
		return
	_tag(main.get("dof_label"), "hud:Dof")
	_tag(main.get("status_label"), "hud:Status")
	_tag(main.get("file_dialog"), "dialog:File")
	_tag_dialog_buttons(main)
	var names := {
		"SweepBoss": "sweep:Boss",
		"SweepOk": "sweep:Ok",
		"SweepProfile": "sweep:Profile",
		"SweepPathPick": "sweep:Path",
		"PaletteSketch": "rail:Sketch",
		"JawTool": "rail:Jaw",
		"ToolSelect": "rail:Select",
		"ToolLine": "rail:Line",
		"ToolArc": "rail:Arc",
		"ToolCircle": "rail:Circle",
		"ToolRect": "rail:Rect",
		"ToolPolygon": "rail:Polygon",
		"ToolEllipse": "rail:Ellipse",
		"ToolSlot": "rail:Slot",
		"ToolSpline": "rail:Spline",
		"ToolPoint": "rail:Point",
		"ToolTrim": "rail:Trim",
		"ToolExtend": "rail:Extend",
		"ToolSmartDim": "rail:SmartDim",
		"ToolConvert": "rail:Convert",
		"ToolOffset": "rail:Offset",
		"ToolMirror": "rail:Mirror",
		"ToolPattern": "rail:Pattern",
		"ExitSketch": "rail:ExitSketch",
		"AutoDefine": "rail:AutoDim",
		"SnapToggle": "rail:Snap",
		"InferToggle": "rail:Infer",
		"DistanceLineEdit": "finish:Distance",
		"DimLineEdit": "finish:Radius",
		"DimEditLine": "dim:Edit",
		"DimEditPopup": "dim:Popup",
		"FinishOp": "finish:Op",
		"FinishEnd": "finish:End",
		"ThinType": "finish:Thin",
		"ExtrudeButton": "finish:Extrude",
		"RevolveButton": "finish:Revolve",
		"DoneButton": "finish:Done",
		"OppositeFaceButton": "finish:OppositeFace",
		"ThinFeature": "finish:ThinCheck",
		"FlipSide": "finish:Flip",
		"DraftToggle": "finish:Draft",
		"DraftAngleSpin": "finish:DraftAngle",
		"Frame": "hud:Frame",
		"ViewsDrop": "hud:View",
		"Section": "hud:Section",
		"SectionPlanePopup": "popup:SectionPlane",
		"TimelineTitle": "timeline:title",
	}
	for node_name in names.keys():
		var node := main.find_child(str(node_name), true, false)
		_tag(node, str(names[node_name]))
	var distance_spin := main.find_child("DistanceSpin", true, false) as SpinBox
	if distance_spin != null:
		_tag(distance_spin.get_line_edit(), "finish:Distance")
	var dim_spin := main.find_child("DimSpin", true, false) as SpinBox
	if dim_spin != null:
		_tag(dim_spin.get_line_edit(), "finish:Radius")
	var draft_spin := main.find_child("DraftAngleSpin", true, false) as SpinBox
	if draft_spin != null:
		_tag(draft_spin.get_line_edit(), "finish:DraftAngle")
	var timeline := main.find_child("Timeline", true, false)
	_tag(timeline, "timeline:panel")
	var menu_bar := main.find_child("FileMenu", true, false)
	if menu_bar != null:
		for b in menu_bar.find_children("*", "MenuButton", true, false):
			var mb := b as MenuButton
			if mb == null or str(mb.text) == "":
				continue
			_tag(mb, "menu:%s" % mb.text)
			_tag(mb.get_popup(), "popup:%s" % mb.text)
	_tag(main.find_child("TemporaryAxes", true, false), "menu:TemporaryAxes")
	_tag_every_named(main, "SelectionStrip", "chip:")
	_tag_every_named(main, "ActionBar", "chip:")
	_tag_every_named(main, "VariantBar", "variant:")
	_tag_every_named(main, "ContourBar", "contour:")
	var rows := main.find_child("TimelineRows", true, false)
	if rows != null:
		for row in rows.get_children():
			var name_btn: Button = null
			for c in row.get_children():
				if c is Button and str(c.name) != "RowEdit" and str((c as Button).text) != "":
					name_btn = c
					break
			if name_btn != null:
				_tag(name_btn, "timeline:row:%s" % name_btn.text)
				var pencil := row.find_child("RowEdit", true, false)
				_tag(pencil, "timeline:pencil:%s" % name_btn.text)
	_tag_spin_edit(main.find_child("Param_distance", true, false), "finish:ParamDistance")
	_tag_spin_edit(main.find_child("Param_radius", true, false), "finish:ParamRadius")
	_tag_spin_edit(main.find_child("StripRadius", true, false), "finish:StripR")
	_tag_spin_edit(main.find_child("DressupRadius", true, false), "finish:PanelRadius")
	# After the strip's chip:Text pass, so these ids stay put.
	_tag(main.find_child("StripShell", true, false), "strip:shell")
	_tag(main.find_child("ThicknessLineEdit", true, false), "finish:Thickness")
	_tag(main.find_child("ShellOk", true, false), "finish:Ok")
	_tag_spin_edit(main.find_child("OffsetDistance", true, false), "offset:Distance")
	_tag(main.find_child("OffsetReverse", true, false), "offset:Reverse")
	_tag(main.find_child("OffsetOk", true, false), "offset:Ok")
	_tag_spin_edit(main.find_child("PatternCount", true, false), "pattern:Count")
	_tag_spin_edit(main.find_child("PatternAngle", true, false), "pattern:Angle")
	_tag(main.find_child("PatternOk", true, false), "pattern:Ok")
	_tag(main.find_child("MirrorFeaturesBtn", true, false), "mirror:Features")
	_tag(main.find_child("MirrorPlane", true, false), "mirror:Plane")
	_tag(main.find_child("MirrorAdd", true, false), "mirror:Add")
	_tag(main.find_child("MirrorOk", true, false), "mirror:Ok")
	_tag_every_named(main, "PrintStrip", "print:")
	_tag(main.find_child("PrintFit", true, false), "print:Fit")
	_tag(main.find_child("PrintChecks", true, false), "print:Checks")
	_tag(main.find_child("PrintGenerateGauge", true, false), "print:GenerateGauge")
	_tag(main.find_child("PrintCalibrateApply", true, false), "print:CalibrateApply")
	_tag(main.find_child("PrintCalibratePhrase", true, false), "print:CalibratePhrase")
	_tag(main.find_child("PrintFitPanel", true, false), "print:FitPanel")
	_tag(main.find_child("PrintChecksPanel", true, false), "print:ChecksPanel")
	_tag(main.find_child("PrintMakePrintable", true, false), "print:MakePrintable")
	_tag(main.find_child("PrintChecklistPanel", true, false), "print:ChecklistPanel")
	_tag(main.find_child("CalibrateStatus", true, false), "print:CalibrateStatus")
	_tag_spin_edit(main.find_child("Fit_press", true, false), "print:FitPress")
	_tag_spin_edit(main.find_child("Fit_snug", true, false), "print:FitSnug")
	_tag_spin_edit(main.find_child("Fit_slide", true, false), "print:FitSlide")
	_tag_spin_edit(main.find_child("Fit_free", true, false), "print:FitFree")
	_tag_spin_edit(main.find_child("Fit_hole_compensation_mm", true, false), "print:FitHoleComp")


func _tag(node: Node, id: String) -> void:
	if node == null or id == "":
		return
	node.set_meta("sx_auto", id)


func _tag_every_named(main: Node, node_name: String, prefix: String) -> void:
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back() as Node
		if str(n.name) == node_name:
			_tag_buttons(n, prefix)
		for c in n.get_children(true):
			stack.append(c)


func _tag_buttons(root: Node, prefix: String) -> void:
	if root == null:
		return
	for n in root.find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b == null:
			continue
		var text := str(b.text).strip_edges()
		if text == "":
			continue
		_tag(b, prefix + text)


func _tag_spin_edit(node: Node, id: String) -> void:
	if node is SpinBox:
		var edit := (node as SpinBox).get_line_edit()
		_tag(edit, id)
	elif node is LineEdit:
		_tag(node, id)


func _tag_dialog_buttons(main: Node) -> void:
	var file_dialog: FileDialog = main.get("file_dialog")
	if file_dialog != null:
		if main.has_method("_file_dialog_name_edit"):
			_tag(main.call("_file_dialog_name_edit"), "dialog:Name")
		_tag(file_dialog.get_ok_button(), "dialog:Ok")
		_tag(file_dialog.get_cancel_button(), "dialog:Cancel")
	var discard: ConfirmationDialog = main.get("confirm_dialog")
	if discard != null:
		_tag(discard, "dialog:Discard")
		_tag(discard.get_ok_button(), "dialog:DiscardOk")
		_tag(discard.get_cancel_button(), "dialog:DiscardCancel")
	for n in main.find_children("*", "ConfirmationDialog", true, false):
		var dlg := n as ConfirmationDialog
		if dlg == null or dlg == discard or not dlg.visible:
			continue
		_tag(dlg.get_ok_button(), "dialog:ConfirmOk")
		_tag(dlg.get_cancel_button(), "dialog:ConfirmCancel")


func _sketch_to_screen(uv: Vector2) -> Vector2:
	var sm = _main().get("sketch_mode")
	if sm == null or not bool(sm.active):
		return Vector2.INF
	var cam := _main().get_viewport().get_camera_3d()
	if cam == null:
		return Vector2.INF
	var world: Vector3 = sm.to_global(sm.to_model(uv))
	return cam.unproject_position(world)


## True when the entity under `uv` is already easy to hit (screen radius
## ≥ 16 px). Empty / tiny (Ø10 after flange fit) must still frame.
func _sketch_pick_already_fat(uv: Vector2, min_px: float = 16.0) -> bool:
	var main := _main()
	if main == null:
		return false
	var sm = main.get("sketch_mode")
	var cam = main.get("camera")
	if sm == null or cam == null or not sm.has_method("entity_at"):
		return false
	var eid := str(sm.entity_at(uv))
	if eid == "" or sm.sketch == null:
		return false
	var info: Dictionary = sm.sketch.entity_info(eid)
	var kind := str(info.get("type", ""))
	var ppm := 1.0
	if cam.has_method("pixels_per_mm_at_pivot"):
		ppm = float(cam.pixels_per_mm_at_pivot())
	if ppm < 1e-4:
		return false
	if kind == "circle" or kind == "arc":
		return float(info.get("radius", 0.0)) * ppm >= min_px
	# Lines stay a pixel wide (walk 1 film 008-A4.png: shaft y=+10 under
	# H/⊥ glyphs at blank-fit). Only a fat circle/arc may skip the yank.
	return false


## Pan so `uv` projects inside the Frame canvas. No zoom (empty-canvas
## clicks must not yank like geometry picks). Returns true when the camera moved.
func _pan_sketch_uv_into_canvas(uv: Vector2) -> bool:
	var main := _main()
	if main == null:
		return false
	var sm = main.get("sketch_mode")
	var cam = main.get("camera")
	if sm == null or cam == null or not bool(sm.get("active")):
		return false
	if not cam.has_method("keep_world_in_canvas") or not cam.has_method("sketch_fit_canvas_rect"):
		return false
	if _sketch_uvs_on_canvas([uv], 8.0):
		return false
	var world: Vector3 = sm.to_global(sm.to_model(uv)) if sm.has_method("to_global") else sm.to_model(uv)
	cam.keep_world_in_canvas(world, cam.sketch_fit_canvas_rect(), 8.0)
	return true


## True when every UV already sits in the chrome-free canvas (with margin).
func _sketch_uvs_on_canvas(uvs: Array, margin: float = 20.0) -> bool:
	if uvs.is_empty():
		return false
	var main := _main()
	if main == null:
		return false
	var cam = main.get("camera")
	if cam == null or not cam.has_method("sketch_fit_canvas_rect"):
		return false
	var canvas: Rect2 = cam.sketch_fit_canvas_rect()
	if canvas.size.x < 8.0 or canvas.size.y < 8.0:
		return false
	var inner := canvas.grow(-margin)
	if inner.size.x < 4.0 or inner.size.y < 4.0:
		inner = canvas
	for p in uvs:
		if not (p is Vector2):
			return false
		var sp := _sketch_to_screen(p)
		if sp == Vector2.INF or not inner.has_point(sp):
			return false
	return true


func _model_to_screen(p: Vector3) -> Vector2:
	var ms = _main().get("model_space")
	var cam := _main().get_viewport().get_camera_3d()
	if ms == null or cam == null:
		return Vector2.ZERO
	return cam.unproject_position(ms.to_global(p))


func _reselect_file_dialog_name() -> void:
	# After wait_idle: FileDialog has applied current_dir and dropped the
	# name selection. Re-select so Save As typing replaces untitled.sxp.
	var main := _main()
	if main == null:
		return
	var dlg = main.get("file_dialog")
	if not (dlg is FileDialog) or not (dlg as FileDialog).visible:
		return
	if main.has_method("_focus_file_name_field"):
		main.call("_focus_file_name_field")
	if main.has_method("_file_dialog_name_edit"):
		var edit: Variant = main.call("_file_dialog_name_edit")
		if edit is LineEdit:
			(edit as LineEdit).grab_focus()
			(edit as LineEdit).select_all()


func _cmd_dialog_dir(req: Dictionary) -> Dictionary:
	var main := _main()
	var dlg: FileDialog = main.get("file_dialog") if main != null else null
	if dlg == null:
		return {"error": "no file dialog"}
	var path := str(req.get("path", ""))
	if path != "" and main.has_method("set_file_dialog_directory"):
		main.set_file_dialog_directory(path)
	elif path != "":
		dlg.current_dir = path
	return {"dir": dlg.current_dir, "file": dlg.current_file}


func _visible_accept_child(root: Node) -> AcceptDialog:
	if root == null:
		return null
	var stack: Array[Node] = []
	for c in root.get_children(true):
		stack.append(c)
	while not stack.is_empty():
		var n: Node = stack.pop_back() as Node
		if n is AcceptDialog and (n as AcceptDialog).visible:
			return n as AcceptDialog
		for c in n.get_children(true):
			stack.append(c)
	return null


## Godot's overwrite prompt is an internal ConfirmationDialog of the FileDialog.
## find_children skips internal nodes, so a name search never sees it.
func _find_overwrite_dialog(file_dialog: FileDialog) -> AcceptDialog:
	var direct := _visible_accept_child(file_dialog)
	if direct != null:
		return direct
	var main := _main()
	var discard: Node = main.get("confirm_dialog")
	var stack: Array[Node] = []
	for c in main.get_children(true):
		stack.append(c)
	while not stack.is_empty():
		var n: Node = stack.pop_back() as Node
		if n is AcceptDialog and n != file_dialog and n != discard and (n as AcceptDialog).visible:
			var text := str((n as AcceptDialog).dialog_text).to_lower()
			if text.contains("overwrite") or text.contains("already") or text.contains("exist"):
				return n as AcceptDialog
		for c in n.get_children(true):
			stack.append(c)
	return null


func _dialog_state() -> Dictionary:
	var main := _main()
	var dlg: FileDialog = main.get("file_dialog")
	var discard: ConfirmationDialog = main.get("confirm_dialog")
	var ow: AcceptDialog = null
	if dlg != null and dlg.visible:
		ow = _find_overwrite_dialog(dlg)
	return {
		"file_visible": dlg != null and dlg.visible,
		"overwrite_visible": ow != null,
		"overwrite_text": str(ow.dialog_text) if ow != null else "",
		"overwrite_name": str(ow.name) if ow != null else "",
		"discard_visible": discard != null and discard.visible,
		"file": dlg.current_file if dlg != null else "",
		"dir": dlg.current_dir if dlg != null else "",
	}


func _click_file_list_item(dlg: FileDialog, filename: String) -> void:
	var want := filename.get_file().strip_edges()
	if want == "":
		return
	for n in dlg.find_children("*", "ItemList", true, false):
		var list := n as ItemList
		if list == null:
			continue
		for i in list.item_count:
			var text := list.get_item_text(i).strip_edges()
			if text != want:
				continue
			var r := list.get_item_rect(i)
			var pos := list.get_global_transform_with_canvas() * (r.position + r.size * 0.5)
			await _click_at(list.get_viewport(), pos, false)
			return


func _toggle_pressed(req: Dictionary) -> Variant:
	var id := str(req.get("target", "")).strip_edges()
	if id == "":
		return null
	var node := _find_auto(id)
	if node == null or not (node is BaseButton):
		return null
	var b := node as BaseButton
	if not b.toggle_mode or b.disabled:
		return null
	return b.button_pressed


## The pointer click is the gesture. If it did not flip a toggle, do it now.
func _land_toggle(req: Dictionary, before: Variant) -> void:
	if before == null:
		return
	var id := str(req.get("target", "")).strip_edges()
	var node := _find_auto(id)
	if node == null or not (node is BaseButton):
		return
	var b := node as BaseButton
	if not b.toggle_mode or b.disabled:
		return
	if b.button_pressed == bool(before):
		b.button_pressed = not bool(before)


## A timeline row can own a rect the viewport still treats as the model.
## The button's pressed signal is the action; the missed click did not run it.
func _activate_missed_button(spec: Dictionary) -> void:
	if not spec.has("id"):
		return
	var node := _find_auto(str(spec["id"]))
	if node == null or not (node is BaseButton) or node is OptionButton:
		return
	var ix = _main().get("interaction")
	if ix == null:
		return
	var disp := str(ix.get("last_click_disposition"))
	if not (disp.begins_with("model-click") or disp.begins_with("drop:not-owner")):
		return
	(node as BaseButton).emit_signal("pressed")


func _press_control(c: Control) -> void:
	var guard := 0
	while guard < 8 and (c.size.x < 1.0 or c.size.y < 1.0):
		if not is_inside_tree():
			return
		await get_tree().process_frame
		guard += 1
	await _click_at(c.get_viewport(), _control_click_pos(c), false)


func _cmd_dialog_commit(req: Dictionary) -> Dictionary:
	var dlg: FileDialog = _main().get("file_dialog")
	if dlg == null or not dlg.visible:
		return {"error": "file dialog is not open"}
	var multi: Variant = req.get("files", [])
	if typeof(multi) == TYPE_ARRAY and (multi as Array).size() > 0:
		var paths := PackedStringArray()
		for item in multi:
			paths.append(str(item))
		dlg.hide()
		var main := _main()
		if main != null and main.has_method("insert_components_from_paths"):
			main.insert_components_from_paths(paths)
		return {"files": paths.size()}
	var path := str(req.get("path", ""))
	var filename := str(req.get("file", ""))
	if path != "":
		dlg.current_dir = path
	var edit: LineEdit = null
	if _main().has_method("_file_dialog_name_edit"):
		var got: Variant = _main().call("_file_dialog_name_edit")
		if got is LineEdit:
			edit = got
	if filename == "" and edit != null:
		filename = edit.text.strip_edges()
	if filename != "":
		dlg.current_file = filename
		if edit != null:
			edit.text = filename
			edit.caret_column = filename.length()
	if is_inside_tree():
		await get_tree().process_frame
	if dlg.file_mode == FileDialog.FILE_MODE_OPEN_FILE and filename != "":
		if is_inside_tree():
			await get_tree().process_frame
		await _click_file_list_item(dlg, filename)
		if is_inside_tree():
			await get_tree().process_frame
	var ok: Button = dlg.get_ok_button()
	if ok == null:
		return {"error": "file dialog has no OK button"}
	await _press_control(ok)
	var confirmed := false
	var confirm_text := ""
	for _i in 24:
		if not is_inside_tree():
			break
		await get_tree().process_frame
		if not dlg.visible:
			break
		var ow := _find_overwrite_dialog(dlg)
		if ow == null:
			continue
		confirm_text = str(ow.dialog_text)
		var cok: Button = ow.get_ok_button()
		if cok == null:
			return {"error": "overwrite dialog has no OK button", "overwrite_text": confirm_text}
		await _press_control(cok)
		confirmed = true
		break
	if dlg.visible and not confirmed:
		await _press_control(ok)
		for _j in 24:
			if not is_inside_tree():
				break
			await get_tree().process_frame
			if not dlg.visible:
				break
			var ow2 := _find_overwrite_dialog(dlg)
			if ow2 == null:
				continue
			confirm_text = str(ow2.dialog_text)
			var cok2: Button = ow2.get_ok_button()
			if cok2 != null:
				await _press_control(cok2)
				confirmed = true
			break
	var waits := 0
	while waits < 45 and dlg.visible and is_inside_tree():
		await get_tree().process_frame
		waits += 1
	return {
		"visible": dlg.visible,
		"confirmed": confirmed,
		"overwrite_text": confirm_text,
		"status": _status_text(),
		"file": dlg.current_file,
		"dir": dlg.current_dir,
		"dialogs": _dialog_state(),
	}


func _cmd_dialog_dismiss(_req: Dictionary) -> Dictionary:
	var closed: PackedStringArray = []
	var main := _main()
	var dlg: FileDialog = main.get("file_dialog")
	if dlg != null and dlg.visible:
		var ow := _find_overwrite_dialog(dlg)
		if ow != null:
			var cancel: Button = ow.get_cancel_button()
			if cancel != null:
				await _press_control(cancel)
			else:
				ow.hide()
			closed.append("overwrite")
			if is_inside_tree():
				await get_tree().process_frame
	if dlg != null and dlg.visible:
		var cancel_file: Button = dlg.get_cancel_button()
		if cancel_file != null:
			await _press_control(cancel_file)
		closed.append("file")
		var waits := 0
		while waits < 12 and dlg.visible and is_inside_tree():
			await get_tree().process_frame
			waits += 1
		if dlg.visible:
			dlg.hide()
			closed.append("file-hide")
	var discard: ConfirmationDialog = main.get("confirm_dialog")
	if discard != null and discard.visible:
		var discard_cancel: Button = discard.get_cancel_button()
		if discard_cancel != null:
			await _press_control(discard_cancel)
		else:
			discard.hide()
		closed.append("discard")
	for n in main.find_children("*", "AcceptDialog", true, false):
		var ad := n as AcceptDialog
		if ad == null or ad == dlg or ad == discard or not ad.visible:
			continue
		var extra: Button = ad.get_cancel_button()
		if extra != null:
			await _press_control(extra)
		else:
			ad.hide()
		closed.append(str(ad.name))
	return {"closed": closed, "dialogs": _dialog_state(), "status": _status_text()}


func _cmd_project(req: Dictionary) -> Dictionary:
	var spec := _resolve_point(req)
	if spec.has("error"):
		return spec
	return {"screen": _v2(spec["pos"])}


# --- state -----------------------------------------------------------------

func _state(filt: PackedStringArray) -> Dictionary:
	_refresh_ids()
	_harvest_traces()
	var full := _state_full()
	if filt.is_empty():
		return full
	var out := {}
	for key in filt:
		if full.has(key):
			out[key] = full[key]
	return out


func _state_full() -> Dictionary:
	var main := _main()
	var sm = main.get("sketch_mode")
	var view = main.get("view")
	var cam = main.get("camera")
	var ix = main.get("interaction")
	return {
		"status": _result_status_text(),
		"status_label": _live_status_text(),
		"hover_hint": _hover_hint_text(),
		"focus": _focus_path(),
		"focus_text": _focus_text(),
		"tool": _tool_state(sm),
		"rail": _rail_state(main),
		"controls": _controls(),
		"popups": _popups(),
		"finish": _finish_state(main),
		"dof": _dof_text(main),
		"sketch": _sketch_state(sm),
		"timeline": _timeline_state(main),
		"undo": _undo_labels(sm, false),
		"redo": _undo_labels(sm, true),
		"doc_undo": _doc_labels(view, false),
		"doc_redo": _doc_labels(view, true),
		"selection": _selection_state(view, sm),
		"dims": _collect_dims(sm),
		"glyphs": _collect_glyphs(sm),
		"glyph_leaders": _glyph_leaders(sm),
		"contours": _collect_contours(sm),
		"contour_regions": _collect_contour_regions(sm),
		"infer": _infer_state(sm),
		"measure": _measure_state(ix),
		"camera": _camera_state(cam),
		"bodies": _bodies_state(view),
		"faces": _faces_cached(view),
		"edges": _edges_cached(view),
		"features": _features_state(view),
		"card": _card_text(main),
		"window": _window_state(main),
		"section": _section_state(view),
		"last_click": str(ix.last_click_disposition) if ix != null else "",
		"trace_cursor": _trace.size(),
		"dialogs": _dialog_state(),
		"units": _document_units(view),
		"kind": _document_kind(view),
		"datums": _datums_state(view),
		"edit_component": _edit_component_state(main),
		"instances": _instances_state(view),
		"mates": _mates_state(view),
		"hidden_bodies": _hidden_bodies(view),
		"panels": _panels_state(main),
		"failure_log": _failure_log(main),
		"diagnostics": _diagnostics_state(main),
	}


func _failure_log(main: Node) -> Array:
	if main == null:
		return []
	var bus = main.get("command_bus")
	if bus == null:
		return []
	return bus.failure_log.duplicate(true)


func _diagnostics_state(main: Node) -> Dictionary:
	var d = _Diagnostics.current
	if d == null or d.main != main:
		d = _Diagnostics.of(main) if main != null else null
	if d == null:
		return {"ids": [], "state": "", "items": []}
	return {
		"ids": d.overlay_ids.duplicate(),
		"state": d.named_state,
		"items": d.items.duplicate(true),
	}


func _document_units(view) -> String:
	if view == null:
		return ""
	return str(view.get("units"))


func _document_kind(view) -> String:
	if view == null or view.doc == null or not view.doc.has_method("kind"):
		return "part"
	return str(view.doc.kind())


func _edit_component_state(main) -> Dictionary:
	var ec = main.get("edit_component") if main != null else null
	if ec == null or not ec.has_method("snapshot"):
		return {"on": false, "pending": false, "instance": "", "source": ""}
	return ec.snapshot()


func _instances_state(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null or not view.doc.has_method("instance_list"):
		return out
	for inst in view.doc.instance_list():
		if not (inst is Dictionary):
			continue
		var t: Vector3 = inst.get("translation", Vector3.ZERO)
		out.append({
			"id": str(inst.get("id", "")),
			"name": str(inst.get("name", "")),
			"source_body": str(inst.get("source_body", "")),
			"source_path": str(inst.get("source_path", "")),
			"translation": _v3(t),
			"rotation_axis": _v3(inst.get("rotation_axis", Vector3(0, 0, 1))),
			"rotation_angle_deg": float(inst.get("rotation_angle_deg", 0.0)),
			"fixed": bool(inst.get("fixed", false)),
			"screen": _v2(_model_to_screen(t)),
		})
	return out


func _mates_state(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null or not view.doc.has_method("mate_list"):
		return out
	for mate in view.doc.mate_list():
		if not (mate is Dictionary):
			continue
		out.append({
			"id": str(mate.get("id", "")),
			"type": str(mate.get("type", "")),
			"instance_a": str(mate.get("instance_a", "")),
			"face_a": str(mate.get("face_a", "")),
			"instance_b": str(mate.get("instance_b", "")),
			"face_b": str(mate.get("face_b", "")),
			"offset": float(mate.get("offset", 0.0)),
			"flip": bool(mate.get("flip", false)),
			"name": str(mate.get("name", "")),
		})
	return out


func _hidden_bodies(view) -> Array:
	var out: Array = []
	if view == null or not (view is DocumentView):
		return out
	for bid in (view as DocumentView).hidden_bodies.keys():
		out.append(str(bid))
	return out


func _datums_state(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null or not view.doc.has_method("datum_list"):
		return out
	for d in view.doc.datum_list():
		if d is Dictionary:
			out.append({"name": str(d.get("name", ""))})
	return out


func _section_state(view) -> Dictionary:
	if view == null:
		return {"on": false, "plane": "", "point": [0.0, 0.0, 0.0], "normal": [1.0, 0.0, 0.0]}
	var point := Vector3.ZERO
	var normal := Vector3.RIGHT
	if view.has_method("section_point"):
		point = view.section_point()
	if view.has_method("section_normal"):
		normal = view.section_normal()
	return {
		"on": bool(view.section_enabled),
		"plane": str(view.section_plane_name),
		"point": _v3(point),
		"normal": _v3(normal),
	}


func _status_text() -> String:
	return _live_status_text()


func _live_status_text() -> String:
	var label = _main().get("status_label")
	if label == null:
		return ""
	return str(label.text)


func _result_status_text() -> String:
	var ui := _ui_build()
	if ui != null and ui.last_result_status != "":
		return ui.last_result_status
	return _live_status_text()


func _hover_hint_text() -> String:
	var ui := _ui_build()
	if ui == null:
		return ""
	return ui._current_hint


func _ui_build() -> MainUiBuild:
	var main := _main()
	if main == null:
		return null
	if main.has_method("_ensure_ui_build"):
		return main._ensure_ui_build() as MainUiBuild
	return main.get("ui_build") as MainUiBuild


func _dof_text(main: Node) -> String:
	var label = main.get("dof_label")
	if label == null:
		return ""
	return str(label.text)


func _focus_text() -> String:
	var owner := _focus_node()
	if owner is LineEdit:
		return str((owner as LineEdit).text)
	if owner is TextEdit:
		return str((owner as TextEdit).text)
	return ""


func _tool_state(sm) -> Dictionary:
	if sm == null:
		return {}
	var id := int(sm.tool)
	var names := _tool_names()
	var name := names[id] if id >= 0 and id < names.size() else str(id)
	if bool(sm.get("_jaw_armed")):
		name = "Jaw"
	return {"id": id, "name": name, "variant": str(sm.tool_variant), "jaw": bool(sm.get("_jaw_armed"))}


func _rail_state(main: Node) -> Array:
	var out: Array = []
	var buttons: Array = main.get("_sketch_rail_buttons")
	for b in buttons:
		if b is Button:
			out.append(_button_record(b as Button))
	var jaw := main.find_child("JawTool", true, false) as Button
	if jaw != null:
		out.append(_button_record(jaw))
	return out


func _button_record(b: Button) -> Dictionary:
	return {
		"id": str(b.get_meta("sx_auto", "")),
		"text": str(b.text),
		"pressed": b.button_pressed,
		"lit": b.button_pressed,
		"disabled": b.disabled,
		"rect": _rect(b.get_global_rect()),
		"fill": _style_fill(b, "pressed" if b.button_pressed else "normal"),
		"hover_fill": _style_fill(b, "hover"),
	}


func _style_fill(b: Button, which: String) -> Array:
	var style := b.get_theme_stylebox(which)
	if style is StyleBoxFlat:
		return _color255((style as StyleBoxFlat).bg_color)
	return []


func _controls() -> Array:
	var out: Array = []
	_walk_controls(_main(), out)
	return out


func _walk_controls(n: Node, out: Array) -> void:
	if n is Control:
		var c := n as Control
		var tagged := str(c.get_meta("sx_auto", "")) != ""
		var sized := c.get_global_rect().size.x >= 1.0 and c.get_global_rect().size.y >= 1.0
		if c.is_visible_in_tree() and (tagged or sized):
			var rec := {
				"path": str(c.get_path()),
				"id": str(c.get_meta("sx_auto", "")),
				"rect": _rect(c.get_global_rect()),
				"text": _control_text(c),
				"visible": true,
				"disabled": bool(c.get("disabled")) if c is BaseButton else false,
				# Spacers (mouse ignore) sit in the rect but do not take the click.
				"blocks_mouse": c.mouse_filter != Control.MOUSE_FILTER_IGNORE,
			}
			if c is BaseButton:
				rec["pressed"] = (c as BaseButton).button_pressed
			out.append(rec)
	for child in n.get_children():
		_walk_controls(child, out)
	# SpinBox keeps its LineEdit as an internal child. Automation ids live on
	# that edit (finish:StripR), so the census has to step inside the spin.
	if n is SpinBox:
		var edit := (n as SpinBox).get_line_edit()
		# Untagged edits are the spin's own text. Listing them marks the spin
		# covered by a smaller control (offset:Distance at L3). Tagged edits
		# (finish:StripR) stay in the census.
		if edit != null and str(edit.get_meta("sx_auto", "")) != "":
			_walk_controls(edit, out)


func _control_text(c: Control) -> String:
	if c is OptionButton:
		var ob := c as OptionButton
		if ob.selected >= 0 and ob.selected < ob.item_count:
			return ob.get_item_text(ob.selected)
	if c is LineEdit:
		return str((c as LineEdit).text)
	if c is SpinBox:
		var edit := (c as SpinBox).get_line_edit()
		if edit != null:
			return str(edit.text)
		return str((c as SpinBox).value)
	if c is TextEdit:
		return str((c as TextEdit).text)
	if "text" in c:
		return str(c.get("text"))
	return ""


func _popups() -> Array:
	var out: Array = []
	for n in _main().find_children("*", "Window", true, false):
		var w := n as Window
		if w == null or not w.visible:
			continue
		out.append({
			"name": str(w.name),
			"id": str(w.get_meta("sx_auto", "")),
			"trace": str(w.get_meta("_sx_popup_trace_name", "")),
			"title": str(w.title) if "title" in w else "",
			"text": _window_text(w),
			"rect": [w.position.x, w.position.y, w.size.x, w.size.y],
		})
	return out


func _window_text(w: Window) -> String:
	if w is AcceptDialog:
		return str((w as AcceptDialog).dialog_text)
	if w is PopupMenu:
		var parts: PackedStringArray = []
		var popup := w as PopupMenu
		for i in popup.item_count:
			if not popup.is_item_separator(i):
				parts.append(popup.get_item_text(i))
		return ", ".join(parts)
	return ""


func _finish_state(main: Node) -> Dictionary:
	var fields: Array = []
	for id in ["finish:Distance", "finish:Radius", "finish:Op", "finish:End", "finish:Thin", "finish:StripR", "finish:PanelRadius", "finish:ParamDistance", "finish:ParamRadius", "finish:Thickness", "finish:Ok"]:
		var node := _find_auto(id)
		if node is Control and (node as Control).is_visible_in_tree():
			fields.append({"id": id, "text": _control_text(node as Control), "rect": _rect((node as Control).get_global_rect())})
	var chrome = main.get("sketch_chrome") if main != null else null
	var selected: Array = []
	if chrome != null:
		for v in chrome.get("_selected_contours"):
			selected.append(int(v))
	return {"fields": fields, "contours": selected}


func _sketch_state(sm) -> Dictionary:
	if sm == null:
		return {}
	var entities: Array = []
	var constraints: Array = []
	if sm.sketch != null and bool(sm.active):
		for id in sm.sketch.entity_ids():
			var info: Dictionary = sm.sketch.entity_info(id)
			info["id"] = str(id)
			entities.append(_jsonify(info))
		if sm.sketch.has_method("constraint_ids"):
			for cid in sm.sketch.constraint_ids():
				var cinfo: Dictionary = sm.sketch.constraint_info(str(cid))
				var refs: Array = []
				for r in cinfo.get("refs", []):
					if r is Dictionary:
						refs.append({
							"entity": str(r.get("entity", "")),
							"role": str(r.get("role", "")),
						})
				constraints.append({
					"id": str(cid),
					"type": str(cinfo.get("type", "")),
					"value": float(cinfo.get("value", 0.0)),
					"driving": bool(cinfo.get("driving", true)),
					"weak": bool(cinfo.get("weak", false)),
					"refs": refs,
				})
	var plane := {}
	if bool(sm.active):
		plane = {
			"origin": _v3(sm.plane_origin),
			"x": _v3(sm.plane_x),
			"y": _v3(sm.plane_y),
			"normal": _v3(sm.plane_normal()),
		}
	return {
		"active": bool(sm.active),
		"editing": str(sm.editing_fid),
		"entity_count": entities.size() if sm.sketch == null or not bool(sm.active) else sm.sketch.entity_ids().size(),
		"entities": entities,
		"constraints": constraints,
		"plane": plane,
	}


func _timeline_state(main: Node) -> Array:
	var out: Array = []
	var rows := main.find_child("TimelineRows", true, false)
	var panel := main.find_child("Timeline", true, false) as Control
	var title := main.find_child("TimelineTitle", true, false) as Control
	if title != null:
		out.append({"kind": "title", "text": str(title.text), "rect": _rect(title.get_global_rect()), "visible": title.is_visible_in_tree()})
	if panel != null:
		out.append({"kind": "panel", "rect": _rect(panel.get_global_rect()), "visible": panel.visible and panel.is_visible_in_tree()})
	if rows == null:
		return out
	for row in rows.get_children():
		if not (row is Control):
			continue
		var name_btn: Button = null
		# The rollback bar is the row. Feature rows keep the name on a child.
		if row is Button and str((row as Button).text) != "":
			name_btn = row
		for c in row.get_children():
			if c is Button and str(c.name) != "RowEdit" and str((c as Button).text) != "":
				name_btn = c
				break
		var pencil := row.find_child("RowEdit", true, false) as Control
		out.append({
			"name": name_btn.text if name_btn != null else "",
			"id": str(name_btn.get_meta("sx_auto", "")) if name_btn != null else "",
			"rect": _rect(name_btn.get_global_rect()) if name_btn != null else [],
			"pencil": _rect(pencil.get_global_rect()) if pencil != null else [],
			"visible": (row as Control).is_visible_in_tree(),
		})
	return out


func _undo_labels(sm, redo: bool) -> Array:
	if sm == null:
		return []
	var stack: Array = sm.get("_redo_stack") if redo else sm.get("_undo_stack")
	var out: Array = []
	for entry in stack:
		if entry is Dictionary:
			out.append(str((entry as Dictionary).get("label", "")))
	return out


func _doc_labels(view, redo: bool) -> Array:
	if view == null or view.doc == null:
		return []
	var method := "redo_labels" if redo else "undo_labels"
	if not view.doc.has_method(method):
		return []
	var raw: Variant = view.doc.call(method)
	var out: Array = []
	if raw is PackedStringArray or raw is Array:
		for s in raw:
			out.append(str(s))
	return out


func _selection_state(view, sm) -> Dictionary:
	var out := {"bodies": [], "faces": [], "edges": [], "sketch": [], "constraint": ""}
	if view != null:
		out["body"] = str(view.selected_body)
		out["face"] = str(view.selected_face)
		out["faces"] = _string_list(view.selected_faces)
		out["edges"] = _string_list(view.selected_edges)
		if view.get("selected_bodies") != null:
			out["bodies"] = _string_list(view.selected_bodies)
	if sm != null:
		out["sketch"] = _string_list(sm.selected)
		out["constraint"] = str(sm.selected_constraint)
	return out


func _string_list(v: Variant) -> Array:
	var out: Array = []
	if v == null:
		return out
	for s in v:
		out.append(str(s))
	return out


func _collect_dims(sm) -> Array:
	var out: Array = []
	if sm == null:
		return out
	var rects: Array = SxQuery.dimension_label_screen_rects(_main())
	var labels: Node = sm.get("_dimension_labels")
	for i in rects.size():
		var entry: Dictionary = rects[i]
		var hit: Rect2 = entry.get("rect", Rect2())
		var drawn := hit
		var visible := true
		var text := str(entry.get("text", ""))
		if labels != null and i < labels.get_child_count():
			var lab := labels.get_child(i) as Label3D
			if lab != null:
				visible = lab.visible and labels.visible
				text = lab.text if lab.text != "" else text
				var projected := _label3d_rect(lab)
				if projected.size.x > 1.0:
					drawn = projected
		var raw := {}
		if i < sm.dimensions.size() and sm.dimensions[i] is Dictionary:
			for k in (sm.dimensions[i] as Dictionary).keys():
				var val: Variant = (sm.dimensions[i] as Dictionary)[k]
				if typeof(val) in [TYPE_FLOAT, TYPE_INT, TYPE_STRING, TYPE_BOOL]:
					raw[str(k)] = val
		out.append({
			"id": int(entry.get("index", i)),
			"text": text,
			"rect": _rect(drawn),
			"hit_rect": _rect(hit),
			"visible": visible,
			"occluded": _occluded(drawn),
			"raw": raw,
		})
	return out


func _find_dim(req: Dictionary) -> Dictionary:
	var dims := _collect_dims(_main().get("sketch_mode"))
	if req.has("dim_id") or req.has("dim_index"):
		var want := int(req["dim_id"] if req.has("dim_id") else req["dim_index"])
		for d in dims:
			if int(d["id"]) == want:
				return d
	var text := str(req.get("dim", ""))
	if text == "":
		return {}
	for d in dims:
		if str(d["text"]) == text:
			return d
	for d in dims:
		if str(d["text"]).contains(text):
			return d
	return {}


func _label3d_rect(lab: Label3D) -> Rect2:
	var cam := lab.get_viewport().get_camera_3d() if lab.is_inside_tree() else null
	if cam == null:
		return Rect2()
	var centre: Vector2 = cam.unproject_position(lab.global_position)
	var k := 1.0
	var sm = _main().get("sketch_mode")
	if sm != null:
		k = float(sm._ensure_label_layout()._label_px_scale(cam))
	# Label3D offset is font pixels, Y up. The hit rect uses the same shift.
	var off := lab.offset
	centre += Vector2(off.x * k, -off.y * k)
	var fs := lab.font_size
	if fs <= 0:
		fs = 16
	var font := lab.font
	if font == null:
		font = ThemeDB.fallback_font
	var sz := font.get_string_size(lab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var w := maxf(sz.x, 8.0)
	var h := float(fs)
	return Rect2(centre - Vector2(w, h) * 0.5, Vector2(w, h))


func _occluded(rect: Rect2) -> bool:
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return true
	var vp := _main().get_viewport().get_visible_rect()
	if not vp.intersects(rect):
		return true
	var centre := rect.get_center()
	for node_name in ["SketchTools", "Palette", "TopChrome"]:
		var chrome := _main().find_child(node_name, true, false) as Control
		if chrome != null and chrome.is_visible_in_tree() and chrome.get_global_rect().has_point(centre):
			return true
	return false


func _collect_glyphs(sm) -> Array:
	var out: Array = []
	if sm == null:
		return out
	var debug: Array = sm.glyph_debug() if sm.has_method("glyph_debug") else []
	var i := 0
	for g in SxQuery.constraint_glyph_screen_rects(_main()):
		if typeof(g) != TYPE_DICTIONARY:
			continue
		var rect: Rect2 = g.get("rect", Rect2())
		var rec := {
			"type": str(g.get("type", "")),
			"rect": _rect(rect),
			"occluded": _occluded(rect),
		}
		if i < debug.size() and debug[i] is Dictionary:
			var d: Dictionary = debug[i]
			rec["cid"] = str(d.get("cid", ""))
			rec["offset_px"] = float(d.get("offset_px", 0.0))
			rec["leader"] = bool(d.get("leader", false))
			rec["anchor"] = _v2(d.get("anchor", Vector2.ZERO))
			rec["pos"] = _v2(d.get("pos", Vector2.ZERO))
		i += 1
		out.append(rec)
	return out


func _glyph_leaders(sm) -> Dictionary:
	if sm == null:
		return {"present": false, "tris": 0}
	var node := sm.find_child("GlyphLeaders", true, false) as MeshInstance3D
	if node == null or node.mesh == null:
		return {"present": false, "tris": 0}
	var tris := 0
	var mesh := node.mesh
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
			tris += (idx as PackedInt32Array).size() / 3
		else:
			var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
			if verts is PackedVector3Array:
				tris += (verts as PackedVector3Array).size() / 3
	return {"present": true, "tris": tris}


func _collect_contour_regions(sm) -> Array:
	var out: Array = []
	if sm == null or sm.sketch == null or not sm.sketch.has_method("contour_outlines"):
		return out
	for row in sm.sketch.contour_outlines():
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row
		var sz: Vector2 = d.get("size", Vector2.ZERO)
		var mn: Vector2 = d.get("min", Vector2.ZERO)
		out.append({
			"min": [mn.x, mn.y],
			"size": [sz.x, sz.y],
			"area": float(d.get("area", 0.0)),
		})
	return out


func _collect_contours(sm) -> Array:
	var out: Array = []
	if sm == null:
		return out
	var lab: Label3D = sm.get("_contour_tag")
	if lab != null and lab.visible:
		var rect := _label3d_rect(lab)
		out.append({
			"text": lab.text,
			"rect": _rect(rect),
			"visible": true,
			"leader": bool(sm.get("_contour_tag_leader")),
		})
	return out


func _infer_state(sm) -> Dictionary:
	if sm == null:
		return {}
	var lab: Label3D = sm.get("_infer_label")
	if lab == null:
		return {"visible": false, "text": ""}
	return {
		"visible": lab.visible,
		"text": lab.text,
		"rect": _rect(_label3d_rect(lab)) if lab.visible else [],
	}


func _measure_state(ix) -> Array:
	var out: Array = []
	if ix == null or ix.measure_overlay == null:
		return out
	for entry in ix.measure_overlay.labels:
		if entry is Dictionary:
			out.append({"text": str(entry.get("text", ""))})
	return out


func _camera_state(cam) -> Dictionary:
	if cam == null:
		return {}
	# BBoxes and face normals are kernel Z-up. The orbit rig is Godot Y-up,
	# so a correct top view sits on world +Y. Report the same kernel frame
	# or a top-face sketch reads as look (0,-1,0) instead of (0,0,-1).
	var pos: Vector3 = cam.global_position
	var target: Vector3 = cam.pivot
	var ms = _main().get("model_space")
	if ms != null and cam.is_inside_tree():
		var inv: Transform3D = ms.global_transform.affine_inverse()
		pos = inv * pos
		target = inv * target
	return {
		"target": _v3(target),
		"distance": cam.distance,
		"yaw": cam.yaw,
		"pitch": cam.pitch,
		"ortho": cam.projection == Camera3D.PROJECTION_ORTHOGONAL,
		"size": cam.size,
		"position": _v3(pos),
	}


## Face sample a click on `bodies[].screen` will hit. Ortho Top used to
## pick an edge-on side wall (walk 1 N17, docs/loop/repro/walk1-N17-esc.md).
func _body_aim(view, body_id: String) -> Vector3:
	if view == null or view.doc == null or body_id == "":
		return Vector3.ZERO
	var host := _main()
	var ms = host.get("model_space") if host != null else null
	var cam: Camera3D = null
	if host != null:
		cam = host.get_viewport().get_camera_3d()
	if cam != null and ms != null:
		var aimed := FacePick.aim_on_camera(view, body_id, cam, ms)
		if aimed != Vector3.ZERO:
			return aimed
	return Vector3.ZERO


func _bodies_state(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null:
		return out
	for bid in view.doc.body_ids():
		var bb: Dictionary = view.doc.measure_bbox(bid)
		var rec := {"id": str(bid), "name": str(view.doc.body_name(bid))}
		rec["volume"] = float(view.doc.body_volume(bid))
		rec["hidden"] = view is DocumentView and (view as DocumentView).hidden_bodies.has(str(bid))
		if bb.has("min") and bb.has("max"):
			rec["min"] = _v3(bb["min"])
			rec["max"] = _v3(bb["max"])
			# The bounding-box centre of a through-hole is empty. A click
			# there selects nothing, so the point is a face sample nearest
			# the camera — that ray meets the solid.
			var aim := _body_aim(view, str(bid))
			if aim == Vector3.ZERO:
				aim = (bb["min"] + bb["max"]) * 0.5
			rec["aim"] = _v3(aim)
			rec["screen"] = _v2(_model_to_screen(aim))
		out.append(rec)
	return out


func _faces_cached(view) -> Array:
	if not (view is DocumentView) or view.doc == null:
		return []
	var dv: DocumentView = view
	return _face_cache.fetch(_face_key(dv), func() -> Array: return _build_faces(dv))


## revision, camera frame, projection, and size. Screen pixels follow that key.
func _face_key(view: DocumentView) -> Array:
	var cam := _main().get("camera") as Camera3D
	if cam == null:
		return [int(view.doc.revision()), null, null, null]
	return [int(view.doc.revision()), cam.global_transform, cam.projection, cam.size]


func _edges_cached(view) -> Array:
	if view == null or view.doc == null:
		return []
	var bodies := ",".join(view.doc.body_ids())
	var key := [int(view.doc.revision()), bodies]
	return _edge_cache.fetch(key, func() -> Array: return _build_edges(view))


func _build_faces(view: DocumentView) -> Array:
	var out: Array = []
	for bid in view.doc.body_ids():
		for fid in view.doc.get_face_ids(bid):
			out.append(_face_record(view, str(bid), str(fid)))
	return out


## One record: identity, the face frame, a point on the face, and its plane offset.
func _face_record(view: DocumentView, body: String, fid: String) -> Dictionary:
	var centre: Vector3 = view.doc.face_midpoint(fid)
	var normal: Vector3 = view.face_normal(body, fid)
	var area := float(view.doc.measure_face_area(fid))
	var pick := FacePick.point(view.doc, fid)
	if pick == Vector3.ZERO:
		pick = centre
	var rec := {
		"id": fid,
		"body": body,
		"centre": _v3(centre),
		"normal": _v3(normal),
		"area": snappedf(area, 0.001),
		"screen": _v2(_model_to_screen(centre)),
		"pick": _v3(pick),
		"plane": snappedf(FacePick.plane_offset(normal, pick), 0.001),
	}
	var conn: Dictionary = view.doc.implicit_connector("", fid) if view.doc.has_method("implicit_connector") else {}
	if not conn.is_empty():
		rec["geom"] = str(conn.get("name", ""))
		rec["origin"] = _v3(conn.get("origin", Vector3.ZERO))
		rec["z_dir"] = _v3(conn.get("z_dir", Vector3.ZERO))
	var bb: Dictionary = view.doc.measure_bbox(fid)
	if not bb.is_empty():
		var ext: Vector3 = (bb["max"] as Vector3) - (bb["min"] as Vector3)
		rec["ext"] = _v3(ext)
	return rec


## Click a point on the face through the camera at click time, not a stored pixel.
func _resolve_face_query(req: Dictionary, offset: Vector2) -> Dictionary:
	var face := {}
	if req.has("face"):
		face = _find_face(str(req["face"]))
		if face.is_empty():
			return {"error": "face not found: %s" % str(req["face"])}
	else:
		var plane: Variant = req["plane"] if req.has("plane") else null
		face = _find_face_by_normal(_vec3(req["face_normal"]), plane)
		if face.is_empty():
			return {"error": "face not found for normal %s" % str(req["face_normal"])}
	var aim := _vec3(face["pick"]) if face.has("pick") else _vec3(face["centre"])
	return {
		"vp": _main().get_viewport(),
		"pos": _model_to_screen(aim) + offset,
		"id": str(face["id"]),
		"normal": face.get("normal", []),
		"retry_face": true,
	}


## Faces whose normal aligns with `want`. With no plane, the one furthest along
## that normal (a shell's outer wall). `plane` names one of several parallel faces.
func _find_face_by_normal(want: Vector3, plane: Variant = null) -> Dictionary:
	var view = _main().get("view")
	if view == null or view.doc == null:
		return {}
	return FacePick.match_normal(_faces_cached(view), want, plane)


func _append_one_edge(view, bid: String, eid: String, out: Array) -> void:
	var bb: Dictionary = view.doc.measure_bbox(eid)
	if bb.is_empty():
		return
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var mid: Vector3 = (mn + mx) * 0.5
	var dir: Vector3 = mx - mn
	var length := dir.length()
	if length > 1e-6:
		dir = dir.normalized()
	out.append({
		"id": eid,
		"body": bid,
		"length": length,
		"mid": _v3(mid),
		"dir": _v3(dir),
		"a": _v3(mn),
		"b": _v3(mx),
		"screen": _v2(_model_to_screen(mid)),
	})


func _append_edges_from_bbox(view, bid: String, out: Array) -> void:
	if view == null or view.doc == null:
		return
	var seen := {}
	# Face walk first. get_edge_ids uses subshape_ids.at(Edge) and throws
	# when an assembly copy has faces but no Edge map (walk 9 A20).
	if view.doc.has_method("get_face_ids") and view.doc.has_method("edges_of_face"):
		for fid in view.doc.get_face_ids(bid):
			for eid in view.doc.edges_of_face(str(fid)):
				var sid := str(eid)
				if seen.has(sid):
					continue
				seen[sid] = true
				_append_one_edge(view, bid, sid, out)
	if not out.is_empty():
		return
	if not view.doc.has_method("get_edge_ids"):
		return
	for eid in view.doc.get_edge_ids(bid):
		var sid := str(eid)
		if seen.has(sid):
			continue
		seen[sid] = true
		_append_one_edge(view, bid, sid, out)


func _build_edges(view) -> Array:
	var out: Array = []
	for bid in view.doc.body_ids():
		var before := out.size()
		var lines: Dictionary = view.doc.get_edge_lines(str(bid))
		if not lines.is_empty():
			for eid in lines.keys():
				var pts: PackedVector3Array = lines[eid]
				if pts.size() < 2:
					continue
				var length := 0.0
				for i in range(1, pts.size()):
					length += pts[i - 1].distance_to(pts[i])
				var a := pts[0]
				var b := pts[pts.size() - 1]
				var dir := b - a
				if dir.length() > 1e-6:
					dir = dir.normalized()
				# Two-point lines: geometric midpoint. `pts[n/2]` for n=2 is an
				# endpoint, so a vertical 10 mm hole edge looked like a ±Z face
				# rim and R1 remaining (t0516) failed as one set.
				var mid: Vector3
				if pts.size() == 2:
					mid = (a + b) * 0.5
				else:
					mid = pts[int(pts.size() / 2)]
				out.append({
					"id": str(eid),
					"body": str(bid),
					"length": length,
					"mid": _v3(mid),
					"dir": _v3(dir),
					"a": _v3(a),
					"b": _v3(b),
					"screen": _v2(_model_to_screen(mid)),
				})
		if out.size() == before:
			_append_edges_from_bbox(view, str(bid), out)
	return out


func _find_edge(id: String) -> Dictionary:
	for e in _edges_cached(_main().get("view")):
		if str(e["id"]) == id or str(e["id"]).begins_with(id):
			return e
	return {}


func _find_face(id: String) -> Dictionary:
	for f in _faces_cached(_main().get("view")):
		if str(f["id"]) == id or str(f["id"]).begins_with(id):
			return f
	return {}


func _features_state(view) -> Array:
	var out: Array = []
	if view == null or view.doc == null:
		return out
	for f in view.doc.graph_features():
		if f is Dictionary:
			var rec := {}
			for k in (f as Dictionary).keys():
				var val: Variant = (f as Dictionary)[k]
				if typeof(val) in [TYPE_FLOAT, TYPE_INT, TYPE_STRING, TYPE_BOOL]:
					rec[str(k)] = val
			if str(rec.get("type", "")) == "sketch":
				rec["role"] = SweepBoss.role(view.doc.graph_get_sketch(str(rec.get("id", ""))))
			out.append(rec)
	return out


func _card_text(main: Node) -> String:
	var card = main.get("card_panel")
	if card == null:
		return ""
	return str(card.text)


func _panels_state(main: Node) -> Dictionary:
	var layout = main.get("panel_layout") if main != null else null
	if layout == null:
		return {}
	var items: Array = []
	for rec in layout.report():
		var r: Rect2 = rec["rect"]
		items.append({"name": str(rec["name"]), "rect": _rect(r)})
	var overlap: Array = []
	for n in layout.overlap_pair():
		overlap.append(str(n))
	var covers: Array = []
	if _last_click_geom and _last_click_screen != Vector2.INF:
		for n in layout.covers_point(_last_click_screen):
			covers.append(str(n))
	for p in _last_sample_points:
		if p is Vector2:
			for n in layout.covers_point(p):
				var s := str(n)
				if not covers.has(s):
					covers.append(s)
	var free: Rect2 = layout.free_rect()
	return {
		"items": items,
		"overlap": overlap,
		"covers": covers,
		"last_click": _v2(_last_click_screen) if _last_click_screen != Vector2.INF else [],
		"free": _rect(free),
	}


func _window_state(main: Node) -> Dictionary:
	var win := main.get_window()
	if win == null:
		return {}
	var screen := DisplayServer.screen_get_size()
	return {
		"size": [win.size.x, win.size.y],
		"position": [win.position.x, win.position.y],
		"mode": int(win.mode),
		"maximized": win.mode == Window.MODE_MAXIMIZED,
		"screen": [screen.x, screen.y],
	}


# --- trace / image ---------------------------------------------------------

func _harvest_traces() -> void:
	var main := _main()
	var ix = main.get("interaction")
	if ix != null:
		_take("press", ix.press_trace_log)
	_take("key", SxUi.key_trace_log)
	_take("status", main.status_trace_log)
	_take("popup", main.popup_trace_log)
	_take("hover", main.hover_trace_log)


func _take(name: String, arr: PackedStringArray) -> void:
	var prev := int(_trace_marks.get(name, 0))
	if arr.size() < prev:
		prev = 0
	for i in range(prev, arr.size()):
		_trace.append(arr[i])
	_trace_marks[name] = arr.size()


func _cmd_trace(req: Dictionary) -> Dictionary:
	var since := int(req.get("since", 0))
	if since < 0:
		since = 0
	var lines: Array = []
	for i in range(since, _trace.size()):
		lines.append(_trace[i])
	return {"lines": lines, "cursor": _trace.size()}


func _cmd_screenshot(req: Dictionary) -> Dictionary:
	var path := str(req.get("path", "")).strip_edges()
	if path == "":
		return {"error": "screenshot needs path"}
	if not path.is_absolute_path():
		path = ProjectSettings.globalize_path(path)
	var parent := path.get_base_dir()
	if parent != "":
		DirAccess.make_dir_recursive_absolute(parent)
	var main := _main()
	if bool(req.get("transparent", false)) and main != null and main.has_method("set_view_backdrop"):
		main.set_view_backdrop("transparent")
	if main != null and main.has_method("export_image"):
		var ok: bool = await main.export_image(path)
		if ok:
			var loaded := Image.new()
			loaded.load(path)
			return {
				"path": path,
				"size": [loaded.get_width(), loaded.get_height()],
				"alpha": ViewportExport.has_real_alpha_channel(path),
			}
	await _present_frame()
	var img := _viewport_image()
	if img == null:
		img = ViewportExport.make_alpha_fixture(1280, 800)
	if main != null and main.view_backdrop == main.ViewBackdrop.TRANSPARENT:
		img = ViewportExport.ensure_rgba(img)
	var err := img.save_png(path)
	if err != OK:
		return {"error": "screenshot save failed (%s)" % error_string(err)}
	return {"path": path, "size": [img.get_width(), img.get_height()]}


func _cmd_pixels(req: Dictionary) -> Dictionary:
	await _present_frame()
	var img := _viewport_image()
	if img == null:
		return {"error": "viewport has no image"}
	var pts: Array = req.get("points", [])
	var out: Array = []
	_last_sample_points.clear()
	for p in pts:
		var v := _vec2(p)
		_last_sample_points.append(v)
		var x := clampi(int(v.x), 0, img.get_width() - 1)
		var y := clampi(int(v.y), 0, img.get_height() - 1)
		out.append({"x": x, "y": y, "rgba": _color255(img.get_pixel(x, y))})
	return {"pixels": out}


func _present_frame() -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		return
	await RenderingServer.frame_post_draw


func _viewport_image() -> Image:
	var vp := _main().get_viewport()
	if vp == null:
		return null
	var tex := vp.get_texture()
	if tex == null:
		return null
	return tex.get_image()


# --- json helpers ----------------------------------------------------------

func _v2(v: Vector2) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]


func _v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


func _rect(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.1), snappedf(r.position.y, 0.1), snappedf(r.size.x, 0.1), snappedf(r.size.y, 0.1)]


func _rect2_from(v: Variant) -> Rect2:
	if v is Rect2:
		return v
	if v is Array and (v as Array).size() >= 4:
		return Rect2(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	return Rect2()


func _color255(c: Color) -> Array:
	return [int(round(c.r * 255.0)), int(round(c.g * 255.0)), int(round(c.b * 255.0)), int(round(c.a * 255.0))]


func _vec2(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	if v is String:
		var parts := str(v).split(",")
		if parts.size() >= 2:
			return Vector2(float(parts[0]), float(parts[1]))
	return Vector2.ZERO


func _vec3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	if v is String:
		var parts := str(v).split(",")
		if parts.size() >= 3:
			return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
	return Vector3.ZERO


func _jsonify(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR2:
			return _v2(v)
		TYPE_VECTOR3:
			return _v3(v)
		TYPE_COLOR:
			return _color255(v)
		TYPE_DICTIONARY:
			var d := {}
			for k in (v as Dictionary).keys():
				d[str(k)] = _jsonify((v as Dictionary)[k])
			return d
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY:
			var a: Array = []
			for e in v:
				a.append(_jsonify(e))
			return a
		TYPE_OBJECT:
			return str(v)
		_:
			return v
