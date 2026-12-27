class_name FeatureLibrary
extends RefCounted
## Built-in + user-writable Feature Library. JSON is sx_custom_feature_v1.

const BUILTIN_DIR := "res://feature_library"
static var user_dir_override := ""


static func user_dir() -> String:
	if user_dir_override != "":
		return user_dir_override
	return OS.get_user_data_dir().path_join("feature_library")


static func categories() -> PackedStringArray:
	return PackedStringArray(CustomFeatureSchema.CATEGORIES)


func list_features() -> Array:
	var by_id := {}
	for f in _load_dir(ProjectSettings.globalize_path(BUILTIN_DIR) if ProjectSettings.has_method("globalize_path") else BUILTIN_DIR, true):
		by_id[str(f.get("id", ""))] = f
	for f in builtins():
		var id := str(f.get("id", ""))
		if id != "" and not by_id.has(id):
			by_id[id] = f
	for f in _load_dir(user_dir(), false):
		by_id[str(f.get("id", ""))] = f
	var out: Array = []
	var ids: Array = by_id.keys()
	ids.sort()
	for id in ids:
		if str(id) == "":
			continue
		out.append(by_id[id])
	return out


func get_feature(id: String) -> Dictionary:
	for f in list_features():
		if str(f.get("id", "")) == id:
			return f
	return {}


func save_feature(feature: Dictionary, doc = null) -> Dictionary:
	var v: Dictionary = CustomFeatureSchema.validate(feature, doc)
	if not bool(v.get("ok", false)):
		return v
	var dir := user_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var id := str(feature.get("id", ""))
	var path := dir.path_join("%s.json" % id)
	var dumped := CustomFeatureSchema.dump_json(feature, doc)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return CustomFeatureSchema._err("library.unknown", "could not write %s" % path, id)
	f.store_string(dumped)
	return {"ok": true, "id": id, "path": path, "code": "", "message": "", "state": ""}


func delete_feature(id: String) -> Dictionary:
	var path := user_dir().path_join("%s.json" % id)
	if not FileAccess.file_exists(path):
		return CustomFeatureSchema._err("library.unknown", "user feature not found", id)
	DirAccess.remove_absolute(path)
	return {"ok": true, "id": id, "code": "", "message": "", "state": ""}


func _load_dir(path: String, builtin: bool) -> Array:
	var out: Array = []
	var da := DirAccess.open(path)
	if da == null:
		return out
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		if not da.current_is_dir() and name.ends_with(".json"):
			var raw := FileAccess.get_file_as_string(path.path_join(name))
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				var d: Dictionary = parsed
				d["builtin"] = builtin
				out.append(d)
		name = da.get_next()
	da.list_dir_end()
	return out


static func builtins() -> Array:
	return [
		_boss(),
		_nut_pocket(),
		_slot("hinges", "print_in_place_hinge", "Print-in-place hinge", "R13 slot"),
		_slot("snap_fits", "snap_tab", "Snap tab", "R14 slot"),
		_slot("connectors", "dovetail_connector", "Dovetail connector", "R15 slot"),
		_slot("connectors", "peg_connector", "Peg connector", "R15 slot"),
		_slot("connectors", "dowel_connector", "Dowel connector", "R15 slot"),
		_slot("connectors", "snap_connector", "Snap connector", "R15 slot"),
		_slot("connectors", "thread_connector", "Thread connector", "R15 slot"),
		_slot("fastener_pockets", "heat_set_insert_pocket", "Heat-set insert pocket", "R17 slot"),
		_slot("living_hinges", "living_hinge", "Living hinge", "slot"),
		_slot("tool_catalog", "open_end_wrench", "Open-end wrench", "slot"),
		_slot("tool_catalog", "hex_socket", "Hex socket", "slot"),
		_slot("tool_catalog", "driver_bit", "Driver bit", "slot"),
	]


static func _slot(category: String, id: String, name: String, desc: String) -> Dictionary:
	return {
		"schema": CustomFeatureSchema.SCHEMA,
		"id": id,
		"name": name,
		"category": category,
		"version": "1",
		"description": desc,
		"tags": [],
		"params": [],
		"inputs": [],
		"steps": [],
		"placeholder": true,
		"builtin": true,
	}


static func _boss() -> Dictionary:
	return {
		"schema": CustomFeatureSchema.SCHEMA,
		"id": "chamfered_mounting_boss",
		"name": "Chamfered mounting boss",
		"category": "general",
		"version": "1",
		"description": "Fuse a circular boss on Top and chamfer its top edges.",
		"tags": ["boss", "chamfer", "mount"],
		"params": [
			{"name": "diameter", "kind": "length", "unit": "mm", "default": 12.0},
			{"name": "height", "kind": "length", "unit": "mm", "default": 8.0},
			{"name": "chamfer", "kind": "length", "unit": "mm", "default": 0.5},
		],
		"inputs": [],
		"steps": [
			{"cmd": "sketch.start", "args": {"plane": "Top"}},
			{"cmd": "sketch.circle", "args": {"center": [0, 0], "diameter": "$param.diameter"}},
			{"cmd": "feature.press_pull", "args": {"distance": "$param.height", "op": "fuse"}},
			{"cmd": "feature.chamfer", "args": {"distance": "$param.chamfer", "selector": "top edges"}},
		],
		"builtin": true,
	}


static func _nut_pocket() -> Dictionary:
	return {
		"schema": CustomFeatureSchema.SCHEMA,
		"id": "captive_nut_pocket_basic",
		"name": "Captive nut pocket",
		"category": "fastener_pockets",
		"version": "1",
		"description": "Hex pocket cut from Top. Depth and AF are F2 lengths.",
		"tags": ["nut", "pocket", "fastener"],
		"params": [
			{"name": "af", "kind": "length", "unit": "mm", "default": 8.0},
			{"name": "depth", "kind": "length", "unit": "mm", "default": 4.0},
			{"name": "clearance", "kind": "fit_class", "unit": "", "default": "slide"},
		],
		"inputs": [],
		"steps": [
			{"cmd": "sketch.start", "args": {"plane": "Top"}},
			{"cmd": "sketch.polygon", "args": {"center": [0, 0], "sides": 6, "radius": "$param.af + $profile.slide"}},
			{"cmd": "feature.press_pull", "args": {"distance": "$param.depth", "op": "cut"}},
		],
		"builtin": true,
	}
