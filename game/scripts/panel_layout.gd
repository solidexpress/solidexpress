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

## Cluster-only relayout pin (moved from Main).
var _pinned_timeline_y := -1.0
var _relayout_pending := false
var _relayout_press_msec := -1

## Match Main.WorkMode (main.gd has no class_name).
const WORK_MODEL := 0
const WORK_DRAW := 1
const WORK_SHEET := 2
const WORK_FORM := 3
const WORK_CAM := 4
const WORK_SIM := 5
const WORK_PRINT := 6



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
	_add_float(out, "Interference", _named(m, "InterferencePanel"), "tr", 45, true)
	_add_float(out, "PrintChecks", _named(m, "PrintChecksPanel"), "tr", 44, false)
	_add_float(out, "PrintFit", _named(m, "PrintFitPanel"), "tr", 43, false)
	_add_float(out, "FeatureLibrary", _named(m, "FeatureLibraryPanel"), "tl", 41, true)
	_add_float(out, "Timeline", m.get("timeline"), "tl", 50, true)
	_add_float(out, "Variables", m.get("variables_panel"), "tr", 40, true)
	var pal: Control = _named(m, "CommandPalette")
	_add_float(out, "CommandPalette", pal, "top", 95, false)
	_add_float(out, "SimBadge", m.get("sim_badge"), "br", 42, false)
	# Diagnostics is docked by Diagnostics._dock_panel so showing it cannot
	# shove Variables/Timeline onto sketch wall-press samples (topic_labels).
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
	# Print checks can list O(n²) body pairs; never let that height occupy
	# TopChrome / StatusBar at 1280×800.
	if pname == "PrintChecks":
		var band := maxf(120.0, _vp().y - ChromeDock.top_inset - ChromeDock.bottom_inset - GAP)
		sz.y = minf(sz.y, minf(480.0, band))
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
	var band_h := maxf(HEADER_H, vp.y - ChromeDock.top_inset - ChromeDock.bottom_inset - PAD)
	sz.y = minf(sz.y, band_h)
	if preferred == "tl" or preferred == "bl" or preferred == "left":
		var budget := vp.x * 0.5 - origin.x - PAD
		if budget >= 80.0:
			sz.x = minf(sz.x, budget)
	var rect := Rect2(origin, sz)
	rect.position.x = clampf(rect.position.x, PAD, maxf(PAD, vp.x - sz.x - PAD))
	rect.position.y = clampf(rect.position.y, ChromeDock.top_inset,
			maxf(ChromeDock.top_inset, vp.y - ChromeDock.bottom_inset - sz.y))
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

static func window_fit_rect(usable: Rect2i, win_size: Vector2i, decor: Vector2i) -> Rect2i:
	var want := usable.size - decor
	if win_size.x >= want.x - 8 and win_size.y >= want.y - 8:
		return Rect2i()
	return Rect2i(usable.position, want)


func _fit_window_to_screen() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("SX_TEST_WINDOW") != "":
		return
	var win := _main.get_window()
	if win == null or win.mode == Window.MODE_FULLSCREEN or win.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
		return
	win.mode = Window.MODE_MAXIMIZED
	for _i in 3:
		await _main.get_tree().process_frame
	var id := win.get_window_id()
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen(id))
	var decor := DisplayServer.window_get_size_with_decorations(id) - DisplayServer.window_get_size(id)
	var r := window_fit_rect(usable, win.size, decor)
	if r.size != Vector2i.ZERO:
		win.mode = Window.MODE_WINDOWED
		win.position = r.position
		win.size = r.size


func _on_viewport_resized() -> void:
	if _main.left_stack == null:
		return
	_update_left_rail()
	_reflow_left_stack()
	_apply_chrome_docks()


func _sync_sketch_rail_highlight(tool: int) -> void:
	var jaw_armed: bool = _main.sketch_mode != null and _main.sketch_mode.is_jaw_armed()
	# Centerline is a Line variant. The rail has no button for tool 15,
	# so the Line button stays lit while it is armed.
	var shown := tool
	if shown == int(SketchMode.Tool.CENTERLINE):
		shown = int(SketchMode.Tool.LINE)
	var armed: Button = null
	var buttons: Array[Button] = []
	for b in _main._sketch_rail_buttons:
		if b == null or not is_instance_valid(b):
			continue
		buttons.append(b)
		var id := int(b.get_meta("sx_tool", -1))
		var want := id == shown
		if jaw_armed and id == int(SketchMode.Tool.RECT):
			want = false
		if want:
			armed = b
	var jaw: Button = null
	if _main.sketch_toolbar != null:
		jaw = _main.sketch_toolbar.find_child("JawTool", true, false) as Button
	if jaw != null and is_instance_valid(jaw):
		buttons.append(jaw)
		if jaw_armed:
			armed = jaw
	# set_pressed_no_signal does not unpress the rest of the group. Clear every
	# button first, then press the armed one, so a rail click and a key (L/D/T/C/S)
	# cannot leave the previous button's pressed flag set.
	for b in buttons:
		if b.button_pressed:
			b.set_pressed_no_signal(false)
	if armed != null:
		armed.set_pressed_no_signal(true)
	for b in buttons:
		if b != armed:
			_relax_stuck_rail_press(b)
			_split_rail_hover_from_armed(b)
	_sync_rail_accent_bars()


func _reset_sketch_rail_scroll() -> void:
	if _main._sketch_rail_scroll != null:
		_main._sketch_rail_scroll.scroll_vertical = 0


func _update_panel_visibility() -> void:
	var sketching: bool = _main.sketch_mode != null and _main.sketch_mode.active
	_main.card_box.visible = _main._selected_entity() != "" and not sketching
	var has_feats: bool = _main.view.doc.graph_features().size() > 0
	# Hard gate: Timeline only when the user asked (View ▸ Timeline).
	_main.timeline.visible = _main.show_timeline and has_feats and not sketching
	if not _main.timeline.visible and _main.timeline.property_panel != null:
		_main.timeline.property_panel.visible = false
	if _main.customize_mode:
		_main.variables_panel.visible = true
		_main.timeline.visible = false
		if _main.top_chrome != null:
			_main.top_chrome.visible = false
		if _main.left_stack != null:
			_main.left_stack.visible = false
	else:
		_main.variables_panel.visible = _main.show_variables and not sketching
	_apply_chrome_docks()
	_update_left_rail()
	_schedule_card_dock()


func _apply_chrome_docks() -> void:
	if _main.timeline == null or _main.variables_panel == null:
		return
	if _relayout_guarded():
		_relayout_pending = true
		return
	var rail_right: float = _main._CHROME_PAD + _main._RAIL_ICON_W + 8.0
	if _main.left_stack != null:
		var stack_w := maxf(_main.left_stack.size.x, _main.left_stack.get_combined_minimum_size().x)
		stack_w = maxf(stack_w, _main._RAIL_ICON_W)
		rail_right = maxf(rail_right, _main.left_stack.position.x + stack_w + 8.0)
	ChromeDock.rail_right = rail_right
	var vp := _main.get_viewport().get_visible_rect().size if _main.get_viewport() != null \
			else Vector2(1280, 720)
	if vp.x < 400.0:
		vp = Vector2(1280, 720)
	# Right of the icon rail, and right of the Modify column when that stack
	# is on screen, so Timeline never covers the Radius field.
	var dock_left: float = _main._CHROME_PAD + _main._RAIL_ICON_W + 8.0
	if _main.left_stack != null and _main.left_stack.visible:
		var stack_right: float = _main.left_stack.position.x + maxf(
				_main.left_stack.size.x, _main.left_stack.get_combined_minimum_size().x)
		for child in _main.left_stack.get_children():
			if not (child is Control):
				continue
			var column := child as Control
			if not column.visible:
				continue
			stack_right = maxf(stack_right, column.get_global_rect().end.x)
		dock_left = maxf(dock_left, stack_right + 8.0)
	var max_w := minf(220.0, vp.x * 0.28)
	var top := ChromeDock.top_inset
	# Part chip row keeps its fixed x (N3). When it overlaps this column,
	# drop the Timeline under the row's real bottom (wrap included) plus a
	# fixed physical gap, instead of covering the left chips.
	var timeline_top := top
	var strip: Rect2 = _main.interaction.selection_strip_global_rect() if _main.interaction != null else Rect2()
	var chip_bottom := -1.0
	if _main.interaction != null and _main.interaction.has_method("selection_strip_content_bottom"):
		chip_bottom = _main.interaction.selection_strip_content_bottom()
	if chip_bottom >= 0.0 and strip.size != Vector2.ZERO \
			and strip.end.x > dock_left and strip.position.x < dock_left + max_w:
		timeline_top = maxf(top, chip_bottom + ChromeDock.TIMELINE_CHIP_GAP)
	ChromeDock.timeline_min_top = timeline_top
	var max_h := maxf(120.0, vp.y - timeline_top - ChromeDock.bottom_inset - 8.0)
	if _main.timeline.visible:
		_main.timeline.custom_minimum_size = Vector2(max_w, 120)
		_main.timeline.size = Vector2(max_w, minf(200.0, max_h * 0.45))
	if _main.variables_panel.visible:
		var vh := minf(220.0, maxf(120.0, vp.y - top - ChromeDock.bottom_inset))
		_main.variables_panel.custom_minimum_size = Vector2(max_w, 120)
		_main.variables_panel.size = Vector2(max_w, vh)
	# Assembly: only with real assembly content.
	if _main.assembly_panel != null:
		var has_inst: bool = false
		if _main.view != null and _main.view.doc != null:
			has_inst = _main.view.doc.instance_list().size() > 0
		var sketching_now: bool = _main.sketch_mode != null and _main.sketch_mode.active
		# Own visibility here so _main.assembly_panel.refresh cannot park a wide panel
		# on the plate (connectors alone must not open it).
		var editing_part: bool = _main.edit_component != null and bool(_main.edit_component.active)
		var want_asm: bool = (has_inst or editing_part) and not sketching_now
		_main.assembly_panel.visible = want_asm
	reflow(_main)


func _dock_assembly_right(_vp: Vector2 = Vector2.ZERO) -> void:
	reflow(_main)


func _sync_bottom_docks() -> void:
	_apply_chrome_docks()


func _update_mode_overlays() -> void:
	if _main.drawing_sheet != null:
		if _main._work_mode == WORK_DRAW and _main.view != null and _main.view.doc != null:
			_main.view.doc.ensure_drawing_sheet()
			_main.view.doc.refresh_drawing_dims()
			_main.drawing_sheet.set_preview(_main.view.doc.drawing_preview())
		_main.drawing_sheet.show_sheet(_main._work_mode == WORK_DRAW)
	if _main.sheet_metal_view != null:
		var flat := 0.0
		if _main.view != null and _main.view.doc != null:
			flat = _main.view.doc.sheet_flat_length(30.0, 30.0, 1.5, 0.44, 1.5)
		_main.sheet_metal_view.show_split(_main._work_mode == WORK_SHEET, flat, 0.44)
	var print_ws: bool = _main._work_mode == WORK_FORM or _main._work_mode == WORK_PRINT
	if _main.print_strip != null:
		_main.print_strip.visible = print_ws
		if print_ws and _main.print_strip.has_method("sync_from_doc"):
			_main.print_strip.sync_from_doc()
		var checks = _named(_main, "PrintChecksPanel")
		var fitp = _named(_main, "PrintFitPanel")
		var clp = _named(_main, "PrintChecklistPanel")
		if not print_ws:
			if checks is Control:
				(checks as Control).visible = false
			if fitp is Control:
				(fitp as Control).visible = false
			if clp is Control:
				(clp as Control).visible = false
	if _main.view != null and _main.view.has_method("set_print_preview"):
		_main.view.call("set_print_preview", print_ws)
	if _main.cam_rail != null:
		_main.cam_rail.visible = _main._work_mode == WORK_CAM
		if _main._work_mode != WORK_CAM:
			_main.cam_rail.clear_path()
	if _main.sim_rail != null:
		_main.sim_rail.visible = _main._work_mode == WORK_SIM
	# Bed ghost visible in Form only (gate the toggle).
	if _main.bed_ghost != null:
		var on := false
		if _main.print_strip != null and is_instance_valid(_main.print_strip._bed_toggle):
			on = _main.print_strip._bed_toggle.button_pressed
		_main.bed_ghost.visible = print_ws and on


func _update_left_rail() -> void:
	if _main.palette == null or _main.ops_panel == null:
		return
	var sketching: bool = _main.sketch_mode != null and _main.sketch_mode.active
	if _main.sketch_toolbar != null:
		_main.sketch_toolbar.visible = sketching
	if sketching:
		_main.palette.visible = false
		_main.ops_panel.visible = false
		if _main.cam_rail: _main.cam_rail.visible = false
		if _main.sim_rail: _main.sim_rail.visible = false
		# A Timeline pencil press guards chrome docks so the panel cannot jump
		# under the pointer. That same guard used to skip the left-stack fit,
		# leaving SketchTools at height 0 for the next 600 ms so Exit / Select
		# were not clickable. Size the rail now; the pending reflow still runs
		# when the guard ends, and the timeline pin is unchanged.
		if _relayout_guarded():
			_relayout_pending = true
			_fit_sketch_rail(_left_stack_top())
			if _main.left_stack != null:
				_main.left_stack.reset_size()
		else:
			_reflow_left_stack()
		return
	var placing: bool = _main.interaction != null and _main.interaction.is_placing()
	var has_body: bool = _main.view.selected_body != ""
	_main.ops_panel.visible = has_body and _main._work_mode == WORK_MODEL
	if _main._work_mode == WORK_CAM or _main._work_mode == WORK_SIM or _main._work_mode == WORK_DRAW \
			or _main._work_mode == WORK_SHEET or _main._work_mode == WORK_FORM \
			or _main._work_mode == WORK_PRINT:
		_main.palette.visible = false
		_main.ops_panel.visible = false
		return
	if has_body and not placing:
		_main.palette.visible = false
	else:
		_main.palette.visible = true
	_reflow_left_stack()


func _schedule_card_dock() -> void:
	# OpsPanel clamps height one frame after dock; wait so we measure TopChrome.
	await _main.get_tree().process_frame
	await _main.get_tree().process_frame
	_reflow_left_stack()


func _attach_move_delta_to_stack() -> void:
	if _main.interaction == null or _main.interaction.transform_hud == null or _main.left_stack == null:
		return
	var panel: Control = _main.interaction.transform_hud.move_delta_panel()
	if panel == null:
		return
	var parent := panel.get_parent()
	if parent == _main.left_stack:
		return
	if parent != null:
		parent.remove_child(panel)
	_main.left_stack.add_child(panel)


func _order_left_stack() -> void:
	if _main.left_stack == null:
		return
	var order: Array = [_main.palette, _main.ops_panel, _main.sketch_toolbar, _main.cam_rail, _main.sim_rail]
	if _main.interaction != null and _main.interaction.transform_hud != null:
		order.append(_main.interaction.transform_hud.move_delta_panel())
	order.append(_main.card_box)
	var idx := 0
	for node in order:
		if node == null or node.get_parent() != _main.left_stack:
			continue
		_main.left_stack.move_child(node, idx)
		idx += 1


func _left_stack_top() -> float:
	if _main.top_chrome == null:
		return _main._CHROME_PAD + 36.0
	_main.top_chrome.reset_size()
	var h := maxf(_main.top_chrome.size.y, _main.top_chrome.get_combined_minimum_size().y)
	# Before the first layout pass the File row can still report 0.
	if h < 24.0:
		h = 32.0
	return _main._CHROME_PAD + h + _main._STACK_GAP


func _compact_sketch_rail_button(b: Button) -> void:
	b.custom_minimum_size.y = _main._SKETCH_RAIL_ROW_H
	b.add_theme_font_size_override("font_size", UiScale.body())
	# Glyphs rasterize at 2× (36 px for an 18 px icon) and otherwise force a
	# ~38 px row. Cap the drawn icon so the label row can sit at 30 px.
	b.add_theme_constant_override("icon_max_width", 16)
	for state_name in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		if not b.has_theme_stylebox(state_name):
			continue
		var src := b.get_theme_stylebox(state_name)
		if src == null:
			continue
		# duplicate(true) so border widths are not shared with the theme style
		# the next state (or the next button) still reads.
		var dup := src.duplicate(true) as StyleBox
		if dup == null:
			continue
		# Style margin (border / expand) is what makes the default button ~38 px.
		# Content margin alone cannot shrink below that, so zero the vertical
		# expand and keep a 1 px content pad. custom_minimum_size then holds 30.
		if dup is StyleBoxFlat:
			var flat := dup as StyleBoxFlat
			# Expand draws outside the control. The rail ScrollContainer clips
			# that, which is how a left border disappears. Keep every edge
			# inside the button rect.
			flat.set_expand_margin_all(0.0)
			flat.set_border_width(SIDE_TOP, 0)
			flat.set_border_width(SIDE_BOTTOM, 0)
			# The focus ring is drawn after the pressed style. A 2 px left
			# border there would cover the accent bar, so the ring stays empty.
			if state_name == "focus":
				flat.set_border_width_all(0)
			# Armed tool: darker accent fill plus a pure-accent left bar the
			# hover style lacks. Same colour for both reads as a flat fill.
			if state_name == "pressed" or state_name == "hover_pressed":
				var accent := Color.html(UIIcons.ACCENT)
				var fill := accent.lerp(Color(0.08, 0.11, 0.16, 1.0), _main._RAIL_ARMED_FILL_MIX)
				fill.a = 1.0
				flat.bg_color = fill
				flat.border_color = accent
				flat.border_blend = false
				flat.anti_aliasing = false
				flat.set_corner_radius_all(0)
				flat.set_border_width(SIDE_LEFT, _main._RAIL_ACCENT_BAR_PX)
				flat.set_border_width(SIDE_RIGHT, 0)
		dup.set_content_margin(SIDE_TOP, 1.0)
		dup.set_content_margin(SIDE_BOTTOM, 1.0)
		# Deep copy. A shallow duplicate can alias the theme style, so painting
		# the armed fill onto "pressed" also paints "hover" and the previous
		# tool stays lit after the pointer moves on.
		b.add_theme_stylebox_override(state_name, dup)
	# Theme types often omit hover_pressed; the armed bar has to exist on
	# that state too, not only on pressed.
	var armed_box := b.get_theme_stylebox("pressed")
	if armed_box is StyleBoxFlat:
		var hover_armed := armed_box.duplicate(true) as StyleBoxFlat
		hover_armed.set_border_width(SIDE_LEFT, _main._RAIL_ACCENT_BAR_PX)
		hover_armed.border_color = Color.html(UIIcons.ACCENT)
		b.add_theme_stylebox_override("hover_pressed", hover_armed)
	# Button draws the focus ring after the stylebox. A child rect is painted
	# later, so the 3 px bar stays on top of the fill and of that ring, and
	# it stays inside the clip rect (no expand margin).
	_ensure_rail_accent_bar(b)
	_split_rail_hover_from_armed(b)


func _ensure_rail_accent_bar(b: Button) -> void:
	var bar := b.get_node_or_null("RailAccentBar") as ColorRect
	if bar == null:
		bar = ColorRect.new()
		bar.name = "RailAccentBar"
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_left = 0.0
		bar.anchor_top = 0.0
		bar.anchor_right = 0.0
		bar.anchor_bottom = 1.0
		bar.offset_left = 0.0
		bar.offset_top = 0.0
		bar.offset_right = float(_main._RAIL_ACCENT_BAR_PX)
		bar.offset_bottom = 0.0
		bar.grow_horizontal = Control.GROW_DIRECTION_END
		bar.grow_vertical = Control.GROW_DIRECTION_BOTH
		bar.z_index = 1
		b.clip_contents = false
		b.add_child(bar)
		if not b.toggled.is_connected(_on_rail_accent_toggled):
			b.toggled.connect(_on_rail_accent_toggled.bind(b))
	bar.color = Color.html(UIIcons.ACCENT)
	bar.visible = b.button_pressed


func _on_rail_accent_toggled(_on: bool, b: Button) -> void:
	var bar := b.get_node_or_null("RailAccentBar") as ColorRect
	if bar != null:
		bar.visible = b.button_pressed
		bar.color = Color.html(UIIcons.ACCENT)
	if not b.button_pressed:
		_relax_stuck_rail_press(b)


func _relax_stuck_rail_press(b: Button) -> void:
	if b == null or not is_instance_valid(b) or not b.toggle_mode:
		return
	if b.button_pressed:
		return
	var mode := b.get_draw_mode()
	if mode != BaseButton.DRAW_PRESSED and mode != BaseButton.DRAW_HOVER_PRESSED:
		return
	b.disabled = true
	b.disabled = false
	b.set_pressed_no_signal(false)
	b.queue_redraw()


func _rail_style_is_armed(box: StyleBox) -> bool:
	if not (box is StyleBoxFlat):
		return false
	var flat := box as StyleBoxFlat
	if flat.get_border_width(SIDE_LEFT) < _main._RAIL_ACCENT_BAR_PX:
		return false
	var accent := Color.html(UIIcons.ACCENT)
	var c := flat.border_color
	return absf(c.r - accent.r) <= 0.05 and absf(c.g - accent.g) <= 0.05 \
			and absf(c.b - accent.b) <= 0.05 and c.a >= 0.85


func _split_rail_hover_from_armed(b: Button) -> void:
	if b == null or not is_instance_valid(b):
		return
	var hover := b.get_theme_stylebox("hover")
	var pressed := b.get_theme_stylebox("pressed")
	if hover != pressed and not _rail_style_is_armed(hover):
		return
	var normal := b.get_theme_stylebox("normal")
	if normal == null:
		return
	var clean := normal.duplicate(true) as StyleBox
	if clean == null:
		return
	if clean is StyleBoxFlat:
		var flat := clean as StyleBoxFlat
		flat.set_border_width(SIDE_LEFT, 0)
		flat.set_border_width(SIDE_RIGHT, 0)
		flat.set_expand_margin_all(0.0)
	b.add_theme_stylebox_override("hover", clean)


func _sync_rail_accent_bars() -> void:
	if _main.sketch_toolbar == null:
		return
	for c in _main.sketch_toolbar.find_children("*", "Button", true, false):
		var b := c as Button
		if b == null:
			continue
		var bar := b.get_node_or_null("RailAccentBar") as ColorRect
		if bar == null:
			continue
		bar.color = Color.html(UIIcons.ACCENT)
		bar.visible = b.button_pressed


func _fit_sketch_rail(stack_top: float) -> void:
	if _main.sketch_toolbar == null:
		return
	if not _main.sketch_toolbar.visible:
		if _main.sketch_toolbar.custom_minimum_size.y != 0.0:
			_main.sketch_toolbar.custom_minimum_size.y = 0.0
		_publish_sketch_rail_right()
		return
	var vp_h := 800.0
	if _main.get_viewport() != null:
		vp_h = _main.get_viewport().get_visible_rect().size.y
	var avail := maxf(_main._SKETCH_RAIL_ROW_H * 8.0, vp_h - stack_top - _main._STATUS_BAR_H - _main._STACK_GAP)
	_main.sketch_toolbar.custom_minimum_size = Vector2(_main._SKETCH_RAIL_MIN_W, avail)
	if _main._sketch_rail_scroll != null:
		_main._sketch_rail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_publish_sketch_rail_right()


func _publish_sketch_rail_right() -> void:
	if _main.sketch_toolbar == null or not _main.sketch_toolbar.visible \
			or _main.sketch_mode == null or not _main.sketch_mode.active:
		ChromeDock.sketch_rail_right = 0.0
		return
	var box: Control = _main._sketch_rail_scroll if _main._sketch_rail_scroll != null else _main.sketch_toolbar
	var rect := box.get_global_rect()
	var end_x := rect.end.x
	if rect.size.x < 8.0:
		end_x = box.global_position.x + maxf(box.get_combined_minimum_size().x, 120.0)
	ChromeDock.sketch_rail_right = end_x + 4.0


func _reflow_left_stack() -> void:
	if _main.left_stack == null or not is_instance_valid(_main.left_stack):
		return
	if _relayout_guarded():
		_relayout_pending = true
		return
	var top := _left_stack_top()
	_main.left_stack.position = Vector2(_main._CHROME_PAD, top)
	_fit_sketch_rail(top)
	var limit: float = _main._LEFT_STACK_LIMIT
	if _main.timeline != null and _main.timeline.visible:
		limit = minf(limit, _main.timeline.get_global_rect().position.y - _main._STACK_GAP)
	else:
		var vp_h := _main.get_viewport().get_visible_rect().size.y if _main.get_viewport() else 900.0
		limit = minf(limit, vp_h - 42.0)
	var max_h := maxf(80.0, limit - top)
	if _main.card_box != null and _main.card_box.get_parent() == _main.left_stack:
		var used := 0.0
		for c in _main.left_stack.get_children():
			if c == _main.card_box or not (c is Control) or not (c as Control).visible:
				continue
			var cc := c as Control
			used += maxf(cc.size.y, cc.get_combined_minimum_size().y) + _main._STACK_GAP
		var card_h := minf(_main._CARD_H, maxf(80.0, max_h - used))
		_main.card_box.custom_minimum_size = Vector2(_main._CARD_W, card_h)
	_main.left_stack.reset_size()
	_main.left_stack.clip_contents = true
	_main.call_deferred("_clamp_left_stack_above_status")
	# Rail width may have changed (Modify ↔ Palette ↔ Sketch): re-dock the
	# floating panels so they never land on top of the icons.
	_sync_bottom_docks()


func _clamp_left_stack_above_status() -> void:
	if _main.left_stack == null or not is_instance_valid(_main.left_stack):
		return
	var vp_h := _main.get_viewport().get_visible_rect().size.y if _main.get_viewport() else 900.0
	var status_top := vp_h - ChromeDock.bottom_inset
	var ui_root := _main.get_node_or_null("UI")
	var sb: Control = null
	if ui_root != null:
		sb = ui_root.find_child("StatusBar", true, false) as Control
	if sb != null and sb.visible:
		status_top = minf(status_top, sb.get_global_rect().position.y)
	var want := maxf(40.0, status_top - 8.0 - _main.left_stack.position.y)
	if _main.left_stack.size.y > want:
		_main.left_stack.size.y = want


func _reset_panel_layout() -> void:
	if FileAccess.file_exists(ChromeDock.CFG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ChromeDock.CFG_PATH))
	_apply_chrome_docks()
	_main._on_status("Panel layout reset")


func note_relayout_press(at_msec: int) -> void:
	_relayout_press_msec = at_msec
	_main._relayout_button_down = true


func pin_timeline_top(y: float) -> void:
	_pinned_timeline_y = y


func pinned_timeline_top() -> float:
	return _pinned_timeline_y


func _pin_guarded_timeline() -> void:
	if not _relayout_guarded():
		_pinned_timeline_y = -1.0
		return
	if _main.timeline == null or _pinned_timeline_y < 0.0 or not _main.timeline.visible:
		return
	var gy: float = _main.timeline.get_global_rect().position.y
	if absf(gy - _pinned_timeline_y) <= 0.5:
		return
	var dy := _pinned_timeline_y - gy
	_main.timeline.position.y += dy
	_main.timeline.offset_top += dy
	_main.timeline.offset_bottom += dy


func note_relayout_release() -> void:
	_main._relayout_button_down = false
	_flush_relayout_guard()


func _relayout_guarded() -> bool:
	if _main._relayout_button_down:
		return true
	if _relayout_press_msec < 0:
		return false
	return _main._now_msec() < _relayout_press_msec + _main.TIMELINE_RELAYOUT_GUARD_MSEC


func _flush_relayout_guard() -> void:
	if _relayout_guarded() or not _relayout_pending:
		return
	_relayout_pending = false
	_apply_chrome_docks()
	_update_left_rail()


func _hide_visible_owned_windows() -> bool:
	var hid := false
	if _main._file_dialog_is_visible():
		_main.file_dialog.hide()
		hid = true
	if _main.confirm_dialog != null and is_instance_valid(_main.confirm_dialog) and _main.confirm_dialog.visible:
		_main.confirm_dialog.hide()
		_main._pending_discard = Callable()
		hid = true
	if not _main.is_inside_tree():
		return hid
	for node in _main.find_children("*", "Window", true, false):
		var win := node as Window
		if win == null or not is_instance_valid(win) or not win.visible:
			continue
		if win == _main.file_dialog or win == _main.confirm_dialog:
			continue
		win.hide()
		hid = true
	return hid


# --- ViewportInteraction chrome metrics (same bodies; host is the viewport) ---

var _cached_top_chrome: Control
var _left_stack_wired: Control


func chrome_area_cap(vp: Viewport) -> float:
	var vp_area := 1.0
	if vp != null:
		var s := vp.get_visible_rect().size
		vp_area = maxf(s.x * s.y, 1.0)
	return vp_area * 0.25


func control_visual_end_y(ctrl: Control) -> float:
	var end_y := ctrl.get_global_rect().end.y
	var sb := ctrl.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		end_y += (sb as StyleBoxFlat).expand_margin_bottom
	return end_y


func left_stack_column_width(left_stack: Control) -> float:
	var widest := 230.0
	for child in left_stack.get_children():
		var c := child as Control
		if c == null:
			continue
		var n := String(c.name)
		if not c.visible and n != "CardPanel" and n != "OpsPanel" and n != "Palette":
			continue
		widest = maxf(widest, control_column_width(c, 0))
	var stack_w := maxf(left_stack.size.x, widest)
	if widest > left_stack.size.x + 0.5:
		stack_w = maxf(stack_w, widest + 8.0)
	return stack_w


func control_column_width(c: Control, depth: int) -> float:
	if c == null or depth > 10:
		return 0.0
	var w := maxf(c.custom_minimum_size.x, c.get_combined_minimum_size().x)
	if c is HBoxContainer:
		var box := c as HBoxContainer
		var sep := float(box.get_theme_constant("separation"))
		var sum := 0.0
		var n := 0
		for child in box.get_children():
			var g := child as Control
			if g == null:
				continue
			if n > 0:
				sum += sep
			sum += control_column_width(g, depth + 1)
			n += 1
		w = maxf(w, sum)
	else:
		for child in c.get_children():
			var g := child as Control
			if g == null:
				continue
			w = maxf(w, control_column_width(g, depth + 1))
	return w


func ensure_left_stack_layout_wire(host: Control, on_layout: Callable) -> void:
	var left_stack := named_chrome_control(host, "LeftStack")
	if left_stack == null:
		return
	if left_stack != _left_stack_wired:
		if _left_stack_wired != null:
			if _left_stack_wired.resized.is_connected(on_layout):
				_left_stack_wired.resized.disconnect(on_layout)
			if _left_stack_wired.minimum_size_changed.is_connected(on_layout):
				_left_stack_wired.minimum_size_changed.disconnect(on_layout)
		_left_stack_wired = left_stack
		if not left_stack.resized.is_connected(on_layout):
			left_stack.resized.connect(on_layout)
		if not left_stack.minimum_size_changed.is_connected(on_layout):
			left_stack.minimum_size_changed.connect(on_layout)
	for child in left_stack.get_children():
		var c := child as Control
		if c == null:
			continue
		if not c.resized.is_connected(on_layout):
			c.resized.connect(on_layout)
		if not c.minimum_size_changed.is_connected(on_layout):
			c.minimum_size_changed.connect(on_layout)


func cached_top_chrome_node(host: Node) -> Control:
	if _cached_top_chrome != null and is_instance_valid(_cached_top_chrome):
		return _cached_top_chrome
	_cached_top_chrome = named_chrome_control(host, "TopChrome")
	return _cached_top_chrome


func named_chrome_control(host: Node, n: String) -> Control:
	if host == null or not host.is_inside_tree():
		return null
	return host.get_tree().root.find_child(n, true, false) as Control


func rect_in_host(ctrl: Control, host: Control) -> Rect2:
	var g := ctrl.get_global_rect()
	return Rect2(g.position - host.get_global_rect().position, g.size)


func chrome_named_covers(pos: Vector2, names: PackedStringArray) -> bool:
	for n in names:
		if live_named_covers(_main, pos, n):
			return true
	return false


## Live global rect of a named chrome node — same test as find_child + has_point.
func live_named_covers(host: Node, pos: Vector2, panel_name: String) -> bool:
	if host == null:
		return false
	var panel := named_chrome_control(host, panel_name)
	if panel == null:
		panel = host.find_child(panel_name, true, false) as Control
	if panel == null or not panel.visible or not panel.is_visible_in_tree():
		return false
	var r := panel.get_global_rect()
	return r.size.x >= 2.0 and r.size.y >= 2.0 and r.has_point(pos)

