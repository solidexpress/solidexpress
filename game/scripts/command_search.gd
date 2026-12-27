class_name CommandSearch
extends RefCounted
## Fuzzy rank over CommandBus.entries(). Same list as MCP.

const FACE_CMDS := [
	"sketch.start", "feature.extrude", "extrude", "feature.shell", "shell",
	"sketch.offset", "rail.extrude",
]
const EDGE_CMDS := [
	"fillet", "feature.fillet", "chamfer", "feature.chamfer", "select_by_rule",
]
const VERTEX_CMDS := ["sketch.start", "select_by_rule"]
const SKETCH_CMDS := [
	"extrude", "feature.extrude", "rail.extrude", "revolve", "feature.revolve",
	"rail.revolve", "sweep", "loft",
]
const BODY_CMDS := [
	"feature.shell", "shell", "hole", "fillet", "feature.fillet", "boolean",
]
const INSTANCE_CMDS := [
	"assembly.mate", "assembly.edit_component", "asm.interference", "asm.sweep",
	"asm.fit_check_view", "ctx.triball", "ctx.hide",
]


static func selection_kind(bus: CommandBus) -> String:
	if bus == null:
		return ""
	var sm = bus._sm()
	if sm != null and sm.active:
		return "sketch"
	var view = bus._view()
	if view == null:
		return ""
	if str(view.get("selected_instance")) != "":
		return "instance"
	if str(view.get("selected_edge")) != "":
		return "edge"
	if str(view.get("selected_face")) != "":
		return "face"
	var verts: Variant = view.get("selected_vertices")
	if verts is PackedStringArray and (verts as PackedStringArray).size() > 0:
		return "vertex"
	if str(view.get("selected_body")) != "":
		return "body"
	return ""


static func suggested_names(kind: String) -> PackedStringArray:
	var src: Array = []
	match kind:
		"face":
			src = FACE_CMDS
		"edge":
			src = EDGE_CMDS
		"vertex":
			src = VERTEX_CMDS
		"sketch":
			src = SKETCH_CMDS
		"body":
			src = BODY_CMDS
		"instance":
			src = INSTANCE_CMDS
		_:
			src = []
	var out := PackedStringArray()
	for n in src:
		out.append(str(n))
	return out


static func fuzzy_score(query: String, name: String, desc: String) -> int:
	var q := query.strip_edges().to_lower()
	if q == "":
		return 1
	var n := name.to_lower()
	var hay := ("%s %s" % [name, desc]).to_lower()
	if n == q:
		return 250
	var tail := n.get_slice(".", n.get_slice_count(".") - 1)
	if tail == q:
		return 240
	if tail.begins_with(q):
		return 220
	if n.begins_with(q) and not n.contains("."):
		return 200
	if n.contains(q):
		return 140
	if hay.contains(q):
		return 100
	if _subseq(q, n):
		return 60
	if _subseq(q, hay):
		return 30
	return 0


static func _subseq(q: String, hay: String) -> bool:
	var i := 0
	for ch in hay:
		if i >= q.length():
			return true
		if ch == q[i]:
			i += 1
	return i >= q.length()


static func rank(bus: CommandBus, query: String, kind: String = "") -> Array:
	if bus == null:
		return []
	if kind == "":
		kind = selection_kind(bus)
	var suggest := {}
	var si := 0
	for n in suggested_names(kind):
		suggest[n] = si
		si += 1
	var rows: Array = []
	for spec in bus.entries():
		if not (spec is Dictionary):
			continue
		var name := str(spec.get("name", ""))
		if name == "":
			continue
		var desc := str(spec.get("desc", bus.describe(name)))
		var sc := fuzzy_score(query, name, desc)
		if query.strip_edges() != "" and sc <= 0:
			continue
		var sug := suggest.has(name)
		if sug:
			sc += 300 - int(suggest[name])
		rows.append({
			"name": name,
			"desc": desc,
			"keys": Keymap.keys_for(name, str(spec.get("context", ""))),
			"context": str(spec.get("context", "")),
			"score": sc,
			"suggested": sug,
		})
	if bus.mcp != null:
		var lib = bus.mcp.get("_macro")
		if lib != null and lib.get("library") != null:
			for f in lib.library.list_features():
				if bool(f.get("placeholder", false)):
					continue
				var lid := "lib:%s" % str(f.get("id", ""))
				var desc := str(f.get("name", ""))
				var sc := fuzzy_score(query, lid, desc + " " + str(f.get("description", "")))
				if query.strip_edges() != "" and sc <= 0:
					continue
				rows.append({
					"name": lid,
					"desc": desc,
					"keys": "",
					"context": "Model",
					"score": sc + 20,
					"suggested": kind == "face" or kind == "body",
				})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := int(a.get("score", 0))
		var sb := int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		return str(a.get("name", "")) < str(b.get("name", "")))
	return rows
