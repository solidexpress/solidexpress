class_name PanelLayout
extends RefCounted
## One owner for floating chrome. Each panel names an anchor and a priority.
## Same-anchor panels stack with a gap; a lower-priority panel collapses to
## its header or moves to the next free corner when space runs out.
## The 3D free rect is the window minus those reserved bands so Frame,
## labels, and walk sampling never land under a panel (8-A37, 3-L7, 1-N21b).

const GAP := 8.0
const PAD := 4.0
const HEADER_H := 28.0
const FALLBACK := {
	"tl": ["tl", "bl", "tr", "br"],
	"tr": ["tr", "br", "tl", "bl"],
	"bl": ["bl", "tl", "br", "tr"],
	"br": ["br", "tr", "bl", "tl"],
	"top": ["top", "tl", "tr"],
	"bottom": ["bottom", "br", "bl"],
	"left": ["left", "tl", "bl"],
}


var _main: Node
var _reserved: Array = []
var _free := Rect2()
var _collapsed: Dictionary = {}
var _expanded: Dictionary = {}
var _busy := false


func bind(main: Node) -> void:
	_main = main


func reflow(main: Node = null) -> void:
	if _busy:
		return
	if main != null:
		_main = main
	if _main == null or not is_instance_valid(_main):
		return
	_busy = true
	var vp := _vp()
	var slots: Array = _collect()
	_reserved.clear()
	var occupied: Array = []
	var edges: Array = []
	# Edge chrome is already laid out; reserve it, do not move it.
	# Clip the left column so it never occupies the StatusBar band (1024×700).
	var status_top := vp.y
	for spec in slots:
		if str(spec.get("name", "")) == "StatusBar":
			var sr := _live_rect(spec)
			# Ignore a StatusBar that is not actually on the bottom of this
			# viewport (headless 64px window vs 1280 fallback).
			if sr.position.y > vp.y * 0.6:
				status_top = minf(status_top, sr.position.y)
	for spec in slots:
		if not bool(spec.get("edge", false)):
			continue
		var er := _live_rect(spec)
		if str(spec["name"]) == "LeftStack" and er.end.y > status_top - GAP:
			er.size.y = maxf(8.0, status_top - GAP - er.position.y)
			var c: Control = spec["control"]
			if c.size.y > er.size.y:
				c.size.y = er.size.y
		if er.size.x >= 2.0 and er.size.y >= 2.0:
			_reserve(str(spec["name"]), er)
			occupied.append(er)
			edges.append({"name": str(spec["name"]), "rect": er})
	var floating: Array = []
	for spec in slots:
		if not bool(spec.get("edge", false)):
			floating.append(spec)
	floating.sort_custom(func(a, b): return int(a["priority"]) > int(b["priority"]))
	var guarded := false
	if _main.has_method("_relayout_guarded"):
		guarded = bool(_main.call("_relayout_guarded"))
	for spec in floating:
		var ctrl: Control = spec["control"]
		if guarded and str(spec["name"]) == "Timeline":
			var stay := _live_rect(spec)
			_reserve(str(spec["name"]), stay)
			occupied.append(stay)
			continue
		var want: Vector2 = spec["size"]
		var preferred := str(spec.get("anchor", "tl"))
		var order: Array = FALLBACK.get(preferred, [preferred])
		var home: Array = [preferred]
		var rest: Array = []
		for a in order:
			if str(a) != preferred:
				rest.append(str(a))
		var placed := _place(spec, want, occupied, edges, vp, false, home)
		if placed.size == Vector2.ZERO and bool(spec.get("collapsible", false)):
			var header := Vector2(want.x, float(spec.get("header", HEADER_H)))
			placed = _place(spec, header, occupied, edges, vp, true, home)
		if placed.size == Vector2.ZERO:
			placed = _place(spec, want, occupied, edges, vp, false, rest)
		if placed.size == Vector2.ZERO and bool(spec.get("collapsible", false)):
			var header2 := Vector2(want.x, float(spec.get("header", HEADER_H)))
			placed = _place(spec, header2, occupied, edges, vp, true, rest)
		if placed.size == Vector2.ZERO:
			placed = _force(spec, want, edges, vp)
		_apply(ctrl, placed, bool(spec.get("collapsible", false)) and placed.size.y <= HEADER_H + 1.0)
		_reserve(str(spec["name"]), placed)
		occupied.append(placed)
	_free = _compute_free(vp)
	_busy = false
	if _main.has_method("_on_panel_layout_changed"):
		_main._on_panel_layout_changed(_free)


func free_rect() -> Rect2:
	if _free.size.x < 8.0 or _free.size.y < 8.0:
		var vp := _vp()
		return Rect2(Vector2.ZERO, vp)
	return _free


func report() -> Array:
	return _reserved.duplicate(true)


func overlap_pair() -> PackedStringArray:
	for i in _reserved.size():
		var a: Dictionary = _reserved[i]
		var ra: Rect2 = a["rect"]
		if ra.size.x < 2.0 or ra.size.y < 2.0:
			continue
		for j in range(i + 1, _reserved.size()):
			var b: Dictionary = _reserved[j]
			var rb: Rect2 = b["rect"]
			var hit := ra.grow(-1.0).intersection(rb.grow(-1.0))
			if hit.size.x > 1.0 and hit.size.y > 1.0:
				return PackedStringArray([str(a["name"]), str(b["name"])])
	return PackedStringArray()


func covers_point(pt: Vector2) -> PackedStringArray:
	var names := PackedStringArray()
	for rec in _reserved:
		var r: Rect2 = rec["rect"]
		if r.has_point(pt):
			names.append(str(rec["name"]))
	return names


static func apply_rect(ctrl: Control, r: Rect2) -> void:
	if ctrl == null:
		return
	ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ctrl.anchor_right = 0.0
	ctrl.anchor_bottom = 0.0
	ctrl.grow_horizontal = Control.GROW_DIRECTION_END
	ctrl.grow_vertical = Control.GROW_DIRECTION_END
	ctrl.position = r.position
	ctrl.size = r.size
	ctrl.custom_minimum_size.x = r.size.x
	ctrl.offset_left = r.position.x
	ctrl.offset_top = r.position.y
	ctrl.offset_right = r.end.x
	ctrl.offset_bottom = r.end.y


func _vp() -> Vector2:
	var vp := Vector2(1280, 800)
	if _main != null and _main.get_viewport() != null:
		vp = _main.get_viewport().get_visible_rect().size
	if vp.x < 400.0 or vp.y < 300.0:
		vp = Vector2(1280, 800)
	return vp


func _collect() -> Array:
	var out: Array = []
	var m := _main
	_add_edge(out, "TopChrome", m.get("top_chrome"), "top", 100)
	_add_edge(out, "StatusBar", _named(m, "StatusBar"), "bottom", 100)
	_add_edge(out, "LeftStack", m.get("left_stack"), "left", 90)
	# SketchTools lives inside LeftStack — do not reserve it twice.
	var ix = m.get("interaction")
	var strip: Control = null
	if ix != null:
		strip = ix.get("_selection_strip") as Control
	_add_edge(out, "SelectionStrip", strip, "tl", 75)
	# ViewHud is docked BR edge chrome (main.gd PRESET_BOTTOM_RIGHT). Moving
	# it with apply_rect dropped those anchors (visual_ux HUD 5 fails).
	_add_edge(out, "ViewHud", m.get("view_hud"), "br", 85)
	_add_float(out, "Assembly", m.get("assembly_panel"), "br", 55, true)
	_add_float(out, "Timeline", m.get("timeline"), "tl", 50, true)
	_add_float(out, "Variables", m.get("variables_panel"), "tr", 40, true)
	return out


func _add_edge(out: Array, pname: String, node, anchor: String, priority: int) -> void:
	if not (node is Control):
		return
	var c := node as Control
	if not c.visible or not c.is_visible_in_tree():
		return
	out.append({
		"name": pname, "control": c, "anchor": anchor, "priority": priority,
		"edge": true, "collapsible": false, "size": c.get_global_rect().size,
		"header": HEADER_H,
	})


func _add_float(out: Array, pname: String, node, anchor: String, priority: int, collapsible: bool) -> void:
	if not (node is Control):
		return
	var c := node as Control
	if not c.visible or not c.is_visible_in_tree():
		return
	var sz := c.get_combined_minimum_size()
	var live := c.size
	sz = Vector2(maxf(sz.x, live.x), maxf(sz.y, live.y))
	if sz.x < 8.0:
		sz.x = 160.0
	if sz.y < 8.0:
		sz.y = 80.0
	if bool(_collapsed.get(pname, false)) and _expanded.has(pname):
		sz = _expanded[pname]
	else:
		_expanded[pname] = sz
	out.append({
		"name": pname, "control": c, "anchor": anchor, "priority": priority,
		"edge": false, "collapsible": collapsible, "size": sz, "header": HEADER_H,
	})


func _named(m: Node, node_name: String) -> Control:
	var ui := m.get_node_or_null("UI")
	if ui == null:
		return null
	return ui.find_child(node_name, true, false) as Control


func _live_rect(spec: Dictionary) -> Rect2:
	var c: Control = spec["control"]
	return c.get_global_rect()


func _place(spec: Dictionary, size: Vector2, occupied: Array, edges: Array, vp: Vector2, collapsed: bool, order: Array = []) -> Rect2:
	if order.is_empty():
		var preferred := str(spec.get("anchor", "tl"))
		order = FALLBACK.get(preferred, ["tl", "tr", "bl", "br"])
	for anchor in order:
		var origin := _origin(str(anchor), size, occupied, edges, vp)
		if origin.x < -1.0:
			continue
		var sz := size
		var a := str(anchor)
		if a == "tl" or a == "bl" or a == "left":
			var budget := vp.x * 0.5 - origin.x - PAD
			if budget < 80.0:
				continue
			sz.x = minf(sz.x, budget)
		var rect := Rect2(origin, sz)
		if _fits(rect, vp) and not _hits(rect, occupied):
			_collapsed[str(spec["name"])] = collapsed
			return rect
	return Rect2()


func _force(spec: Dictionary, size: Vector2, edges: Array, vp: Vector2) -> Rect2:
	var preferred := str(spec.get("anchor", "tl"))
	var origin := _origin(preferred, size, [], edges, vp)
	if origin.x < 0.0:
		origin = Vector2(PAD, ChromeDock.top_inset)
	var sz := size
	if preferred == "tl" or preferred == "bl" or preferred == "left":
		var budget := vp.x * 0.5 - origin.x - PAD
		if budget >= 80.0:
			sz.x = minf(sz.x, budget)
	var rect := Rect2(origin, sz)
	rect.position.x = clampf(rect.position.x, PAD, maxf(PAD, vp.x - sz.x - PAD))
	rect.position.y = clampf(rect.position.y, ChromeDock.top_inset,
			maxf(ChromeDock.top_inset, vp.y - ChromeDock.bottom_inset - size.y))
	return rect


func _origin(anchor: String, size: Vector2, occupied: Array, edges: Array, vp: Vector2) -> Vector2:
	var left := _band_left(edges, vp)
	var right := _band_right(edges, vp)
	var top := _band_top(edges, vp)
	var bottom := _band_bottom(edges, vp)
	var x := left
	var y := top
	match anchor:
		"tl", "top", "left":
			x = left
			y = top
			y = _stack_down(x, y, size, occupied)
		"tr":
			x = right - size.x
			y = top
			y = _stack_down(x, y, size, occupied)
		"bl":
			x = left
			y = bottom - size.y
			y = _stack_up(x, y, size, occupied, top)
		"br", "bottom":
			x = right - size.x
			y = bottom - size.y
			y = _stack_up(x, y, size, occupied, top)
		_:
			return Vector2(-1, -1)
	if y < top - 0.5 or y + size.y > bottom + 0.5:
		return Vector2(-1, -1)
	if x < left - 0.5 or x + size.x > right + 0.5:
		return Vector2(-1, -1)
	return Vector2(x, y)


func _stack_down(x: float, y: float, size: Vector2, occupied: Array) -> float:
	var trial := y
	var guard := 0
	while guard < 12:
		var rect := Rect2(Vector2(x, trial), size)
		var blocker := _first_hit(rect, occupied)
		if blocker.size == Vector2.ZERO:
			return trial
		trial = blocker.end.y + GAP
		guard += 1
	return trial


func _stack_up(x: float, y: float, size: Vector2, occupied: Array, top: float) -> float:
	var trial := y
	var guard := 0
	while guard < 12:
		var rect := Rect2(Vector2(x, trial), size)
		var blocker := _first_hit(rect, occupied)
		if blocker.size == Vector2.ZERO:
			return trial
		trial = blocker.position.y - GAP - size.y
		if trial < top:
			return trial
		guard += 1
	return trial


func _edge_rect(item) -> Rect2:
	if item is Dictionary:
		return item["rect"]
	return item as Rect2


func _edge_name(item) -> String:
	if item is Dictionary:
		return str(item.get("name", ""))
	return ""


func _band_left(occupied: Array, vp: Vector2) -> float:
	var left := maxf(PAD, ChromeDock.rail_right)
	var min_h := maxf(80.0, vp.y * 0.18)
	for r in occupied:
		var n := _edge_name(r)
		if n == "SelectionStrip" or n == "StatusBar" or n == "TopChrome":
			continue
		var rect := _edge_rect(r)
		if rect.position.x < vp.x * 0.22 and rect.size.y > min_h:
			left = maxf(left, rect.end.x + GAP)
	return left


func _band_right(occupied: Array, vp: Vector2) -> float:
	var right := vp.x - PAD
	var min_h := maxf(80.0, vp.y * 0.18)
	for r in occupied:
		var n := _edge_name(r)
		if n == "SelectionStrip" or n == "StatusBar" or n == "TopChrome":
			continue
		var rect := _edge_rect(r)
		if rect.get_center().x > vp.x * 0.65 and rect.size.y > min_h:
			right = minf(right, rect.position.x - GAP)
	return right


func _band_top(occupied: Array, vp: Vector2) -> float:
	var top := maxf(PAD, ChromeDock.top_inset)
	for r in occupied:
		var n := _edge_name(r)
		if n == "StatusBar" or n == "LeftStack" or n == "SketchTools":
			continue
		var rect := _edge_rect(r)
		if rect.position.y < vp.y * 0.22 and rect.size.x > 40.0:
			top = maxf(top, rect.end.y + GAP)
	return top


func _band_bottom(occupied: Array, vp: Vector2) -> float:
	var bottom := vp.y - maxf(PAD, ChromeDock.bottom_inset)
	for r in occupied:
		var n := _edge_name(r)
		if n != "StatusBar" and n != "":
			var rect_skip := _edge_rect(r)
			if rect_skip.position.y < vp.y * 0.6:
				continue
		var rect := _edge_rect(r)
		if n == "StatusBar" and rect.position.y < vp.y * 0.6:
			continue
		if rect.get_center().y > vp.y * 0.78 and rect.size.x > 40.0:
			bottom = minf(bottom, rect.position.y - GAP)
	return bottom


func _fits(rect: Rect2, vp: Vector2) -> bool:
	return rect.position.x >= -1.0 and rect.position.y >= -1.0 \
			and rect.end.x <= vp.x + 1.0 and rect.end.y <= vp.y + 1.0 \
			and rect.size.x >= 8.0 and rect.size.y >= 8.0


func _hits(rect: Rect2, occupied: Array) -> bool:
	return _first_hit(rect, occupied).size != Vector2.ZERO


func _first_hit(rect: Rect2, occupied: Array) -> Rect2:
	var probe := rect.grow(-0.5)
	for r in occupied:
		var other := r as Rect2
		var hit := probe.intersection(other)
		if hit.size.x > 1.0 and hit.size.y > 1.0:
			return other
	return Rect2()


func _apply(ctrl: Control, rect: Rect2, collapsed: bool) -> void:
	apply_rect(ctrl, rect)
	if ctrl.has_method("set_layout_collapsed"):
		ctrl.set_layout_collapsed(collapsed)
	elif collapsed:
		ctrl.clip_contents = true


func _reserve(pname: String, rect: Rect2) -> void:
	_reserved.append({"name": pname, "rect": rect})


func _compute_free(vp: Vector2) -> Rect2:
	var l := PAD
	# FinishBar publishes ChromeDock.top_inset. Starting at PAD (4) left
	# Frame/picks under Done (walk 6 A4 f015, walk 7 A4 f006, walk 5 A12).
	var t := maxf(PAD, ChromeDock.top_inset)
	var rgt := vp.x - PAD
	var b := vp.y - PAD
	# Only a panel that spans most of an edge eats that whole band.
	# A corner Assembly/ViewHud with cy>0.75 used to shrink the *entire*
	# bottom, so Frame panned the sketch to y=-175 (replan13 Ø20/Ø45).
	var wide := vp.x * 0.45
	var tall := maxf(80.0, vp.y * 0.45)
	for rec in _reserved:
		var rect: Rect2 = rec["rect"]
		if rect.size.x < 2.0 or rect.size.y < 2.0:
			continue
		var n := str(rec.get("name", ""))
		var cx := rect.get_center().x
		var cy := rect.get_center().y
		# Timeline is a short tl float (3 rows on walk 3 L7). Height < tall
		# so it would not eat the left; Frame then parked the −X cap under it
		# ([29,32,41] vs 158,168,184). Named, like LeftStack — not the bottom.
		if n == "LeftStack" or n == "SketchTools" or n == "Timeline" \
				or (cx < vp.x * 0.35 and rect.size.y > tall):
			l = maxf(l, rect.end.x + GAP)
		if n == "ViewHud" or (cx > vp.x * 0.65 and rect.size.y > tall):
			rgt = minf(rgt, rect.position.x - GAP)
		if n == "TopChrome" or (cy < vp.y * 0.25 and rect.size.x > wide):
			t = maxf(t, rect.end.y + GAP)
		if n == "StatusBar" or (cy > vp.y * 0.75 and rect.size.x > wide):
			b = minf(b, rect.position.y - GAP)
	if rgt - l < 64.0 or b - t < 64.0:
		return Rect2(Vector2.ZERO, vp)
	return Rect2(Vector2(l, t), Vector2(rgt - l, b - t))
