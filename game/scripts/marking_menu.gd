class_name MarkingMenu
extends PopupPanel
## S-key pie around the cursor. Buttons stay clickable for films; flicks
## go through InputQueue → CommandBus without needing this popup.

signal verb_picked(verb: String)
signal pick_chosen(entity_id: String)

var _verbs: PackedStringArray = PackedStringArray()
var _picks: Array = []
var _host: Control
var last_dir := -1
var recents: PackedStringArray = PackedStringArray()


func _ready() -> void:
	name = "MarkingMenu"
	unresizable = true
	transparent_bg = true
	_host = Control.new()
	_host.name = "Pie"
	_host.custom_minimum_size = Vector2(360, 360)
	add_child(_host)


func show_for(screen_pos: Vector2, verbs: PackedStringArray, picks: Array = []) -> void:
	_verbs = verbs
	_picks = picks
	for c in _host.get_children():
		c.queue_free()
	var n := _verbs.size()
	if n < 4:
		n = maxi(n, 1)
	var nslot := mini(_verbs.size(), 8)
	var radius := 118.0
	var i := 0
	for v in _verbs:
		if i >= 8:
			break
		var b := Button.new()
		b.text = v
		b.tooltip_text = v
		b.focus_mode = Control.FOCUS_NONE
		var verb := v
		b.pressed.connect(func() -> void:
			hide()
			verb_picked.emit(verb)
		)
		var ang := TAU * float(i) / float(nslot) - PI / 2.0
		b.custom_minimum_size = Vector2(96, 26)
		b.position = Vector2(180, 180) + Vector2.from_angle(ang) * radius - Vector2(48, 13)
		_host.add_child(b)
		i += 1
	if recents.size() > 0:
		var rb := Button.new()
		rb.text = "Recent"
		rb.tooltip_text = recents[0]
		rb.focus_mode = Control.FOCUS_NONE
		var recent := recents[0]
		rb.pressed.connect(func() -> void:
			hide()
			verb_picked.emit(recent)
		)
		rb.position = Vector2(144, 168)
		_host.add_child(rb)
	if not _picks.is_empty():
		var y := 200.0
		for p in _picks:
			var id := str(p.get("id", ""))
			var label := str(p.get("label", id))
			var pb := Button.new()
			pb.text = label
			pb.tooltip_text = id
			pb.focus_mode = Control.FOCUS_NONE
			pb.pressed.connect(func() -> void:
				hide()
				pick_chosen.emit(id)
			)
			pb.position = Vector2(20, y)
			_host.add_child(pb)
			y += 26.0
	var sz := Vector2(360, maxf(360.0, 220.0 + 26.0 * _picks.size()))
	_host.custom_minimum_size = sz
	size = Vector2i(sz)
	position = Vector2i(screen_pos) - Vector2i(180, 180)
	popup()


func slot_index(from: Vector2, to: Vector2, count: int) -> int:
	if count <= 0:
		return -1
	var d := to - from
	if d.length() < 12.0:
		return -1
	var ang := atan2(d.y, d.x) + PI / 2.0
	if ang < 0.0:
		ang += TAU
	return int(floor(ang / TAU * float(count) + 0.5)) % count


func verb_for_slot(idx: int) -> String:
	if idx < 0 or idx >= _verbs.size():
		return ""
	return _verbs[idx]


func note_recent(verb: String) -> void:
	if verb == "":
		return
	var next := PackedStringArray()
	next.append(verb)
	for r in recents:
		if r != verb and next.size() < 4:
			next.append(r)
	recents = next
