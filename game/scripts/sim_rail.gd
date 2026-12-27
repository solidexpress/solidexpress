class_name SimRail
extends PanelContainer
## Sim mode rail: stability, motion over AKI, drop preview, collapsed beam check.

signal status(text: String)

var view: DocumentView
var overlay: Node
var physics: Node

var _force: SpinBox
var _e_mpa: SpinBox
var _width: SpinBox
var _thickness: SpinBox
var _result: Label
var _beam_box: VBoxContainer

var _frame: OptionButton
var _verdict: Label
var _poses: ItemList
var _joint: OptionButton
var _from: SpinBox
var _to: SpinBox
var _steps: SpinBox
var _scrub: HSlider
var _height: SpinBox
var last_report: Dictionary = {}
var last_motion: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = Vector2(230, 0)
	var vbox := VBoxContainer.new()
	add_child(vbox)
	var title := Label.new()
	title.text = "Sim"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title)

	vbox.add_child(_section("Stability"))
	_frame = OptionButton.new()
	_frame.name = "SimFrame"
	_frame.add_item("As placed", 0)
	_frame.add_item("Print", 1)
	vbox.add_child(_frame)
	var check := UIIcons.button("solve", "Check", "COM, support polygon, tip-over")
	check.name = "SimCheck"
	check.set_meta("sx_auto", "SimCheck")
	check.pressed.connect(_check_stability)
	vbox.add_child(check)
	var find := UIIcons.button("box", "Find stable orientations", "Rest poses from convex hull faces")
	find.name = "SimFindPoses"
	find.set_meta("sx_auto", "SimFindPoses")
	find.pressed.connect(_find_poses)
	vbox.add_child(find)
	_verdict = Label.new()
	_verdict.name = "SimVerdict"
	_verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_verdict.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_verdict.text = "—"
	vbox.add_child(_verdict)
	_poses = ItemList.new()
	_poses.name = "SimPoses"
	_poses.custom_minimum_size = Vector2(0, 72)
	_poses.visible = false
	vbox.add_child(_poses)

	vbox.add_child(_section("Motion"))
	_joint = OptionButton.new()
	_joint.name = "SimJoint"
	_joint.tooltip_text = "Drive this joint (AKI). Empty until the part has a joint."
	vbox.add_child(_joint)
	_from = SxUi.labeled_spin(vbox, "From", -1e6, 1e6, 0.1, 0.0)
	_to = SxUi.labeled_spin(vbox, "To", -1e6, 1e6, 0.1, 1.57)
	_steps = SxUi.labeled_spin(vbox, "Steps", 2, 240, 1, 24)
	var run := UIIcons.button("solve", "Run", "Drive the joint through AKI")
	run.name = "SimMotionRun"
	run.pressed.connect(_run_motion)
	vbox.add_child(run)
	_scrub = HSlider.new()
	_scrub.name = "SimScrubber"
	_scrub.min_value = 0
	_scrub.max_value = 24
	_scrub.step = 1
	_scrub.value_changed.connect(_scrub_motion)
	vbox.add_child(_scrub)

	vbox.add_child(_section("Drop"))
	_height = SxUi.labeled_spin(vbox, "Height mm", 0.0, 500.0, 1.0, 50.0)
	var drop := UIIcons.button("extrude", "Drop", "Jolt settle preview")
	drop.name = "SimDrop"
	drop.set_meta("sx_auto", "SimDrop")
	drop.pressed.connect(_drop)
	vbox.add_child(drop)
	var push := UIIcons.button("extend", "Push", "Sideways impulse = critical_accel × 1.1")
	push.name = "SimPush"
	push.pressed.connect(_push)
	vbox.add_child(push)

	var beam_toggle := Button.new()
	beam_toggle.name = "SimBeamToggle"
	beam_toggle.toggle_mode = true
	beam_toggle.text = "Quick beam check"
	beam_toggle.tooltip_text = "Closed-form cantilever δ = F L³ / (3 E I)"
	beam_toggle.pressed.connect(func() -> void: _beam_box.visible = beam_toggle.button_pressed)
	vbox.add_child(beam_toggle)
	_beam_box = VBoxContainer.new()
	_beam_box.visible = false
	vbox.add_child(_beam_box)
	_force = SxUi.labeled_spin(_beam_box, "Force N", 0.1, 1e6, 1.0, 100.0)
	_e_mpa = SxUi.labeled_spin(_beam_box, "E MPa", 100.0, 5e5, 100.0, 200000.0)
	_width = SxUi.labeled_spin(_beam_box, "Width", 0.1, 500.0, 0.5, 10.0)
	_thickness = SxUi.labeled_spin(_beam_box, "Thick", 0.1, 500.0, 0.5, 5.0)
	var solve := UIIcons.button("solve", "Solve", "Tip deflection δ = F L³ / (3 E I)")
	solve.pressed.connect(_solve)
	_beam_box.add_child(solve)
	_result = Label.new()
	_result.name = "SimResult"
	_result.text = "δ = —"
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result.add_theme_font_size_override("font_size", UiScale.body())
	_beam_box.add_child(_result)


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func refresh_joints() -> void:
	_joint.clear()
	if view == null or view.doc == null:
		return
	for j in view.doc.joint_list():
		_joint.add_item(str(j.get("name", j.get("id", "joint"))))
		_joint.set_item_metadata(_joint.item_count - 1, str(j.get("id", "")))


func _bodies() -> PackedStringArray:
	if view == null or view.doc == null:
		return PackedStringArray()
	if view.selected_body != "":
		return PackedStringArray([view.selected_body])
	return view.doc.body_ids()


func _frame_name() -> String:
	return "print" if _frame.selected == 1 else "as_placed"


func _check_stability() -> void:
	if view == null or view.doc == null:
		status.emit("Sim: no document")
		return
	var r: Dictionary = view.doc.sim_stability(_bodies(), _frame_name(), PackedFloat64Array(), 0.05, "")
	last_report = r
	_verdict.text = _verdict_line(r)
	if overlay != null and overlay.has_method("show_stability"):
		overlay.show_stability(r)
	status.emit(_verdict.text)


func _find_poses() -> void:
	_check_stability()
	_poses.clear()
	_poses.visible = true
	var poses: Array = last_report.get("rest_poses", [])
	for p in poses:
		if p is Dictionary:
			_poses.add_item("face %.0f mm²  margin %.2f mm  tip %.1f°" % [
					float(p.get("area_mm2", 0.0)), float(p.get("margin_mm", 0.0)),
					float(p.get("tip_angle_deg", 0.0))])
	status.emit("Stable orientations: %d" % poses.size())


func _verdict_line(r: Dictionary) -> String:
	var v := str(r.get("verdict", ""))
	if str(r.get("tall_part_heuristic", "")) != "":
		v += "  [heuristic] " + str(r.get("tall_part_heuristic"))
	if str(r.get("verdict", "")) == "balanced/rolls":
		return "Balanced / rolls — line or point contact"
	if bool(r.get("stable", false)):
		return "Stable — tips at %.0f° toward the front edge (margin %.1f mm)" % [
				float(r.get("tip_angle_deg", 0.0)), float(r.get("margin_mm", 0.0))]
	return "Unstable — tips at %.0f° (margin %.1f mm)" % [
			float(r.get("tip_angle_deg", 0.0)), float(r.get("margin_mm", 0.0))]


func _run_motion() -> void:
	if view == null or view.doc == null:
		return
	refresh_joints()
	if _joint.item_count == 0:
		status.emit("Sim: pick a joint")
		return
	var jid := str(_joint.get_item_metadata(_joint.selected))
	var r: Dictionary = view.doc.sim_motion(jid, _from.value, _to.value, int(_steps.value))
	last_motion = r
	_scrub.max_value = float(int(r.get("steps", 24)))
	if overlay != null and overlay.has_method("show_motion"):
		overlay.show_motion(r)
	var msg := str(r.get("message", "ok"))
	if r.has("first_clash_frame"):
		msg = "First clash frame %s" % str(r.get("first_clash_frame"))
	status.emit(msg)


func _scrub_motion(v: float) -> void:
	if last_motion.is_empty():
		return
	var kfs: Array = last_motion.get("keyframes", [])
	var i := clampi(int(v), 0, maxi(0, kfs.size() - 1))
	if i < kfs.size() and kfs[i] is Dictionary and overlay != null and overlay.has_method("set_clearance"):
		overlay.set_clearance(float(kfs[i].get("min_clearance_mm", 0.0)), bool(kfs[i].get("clash", false)))


func _drop() -> void:
	if view == null or view.doc == null:
		return
	var r: Dictionary = view.doc.sim_drop(_bodies(), _frame_name(), _height.value)
	if physics != null and physics.has_method("run_drop"):
		physics.run_drop(r)
	status.emit("Drop from %.0f mm" % _height.value)


func _push() -> void:
	if physics != null and physics.has_method("run_push"):
		physics.run_push(1.1)
	status.emit("Push")


func _solve() -> void:
	if view == null or view.doc == null:
		return
	var body := view.selected_body
	if body == "":
		var ids: PackedStringArray = view.doc.body_ids()
		if ids.is_empty():
			status.emit("Sim: select a body")
			return
		body = ids[0]
	var bb: Dictionary = view.doc.measure_bbox(body)
	if bb.is_empty():
		status.emit("Sim: no bbox")
		return
	var size: Vector3 = bb["max"] - bb["min"]
	var length := maxf(size.x, maxf(size.y, size.z))
	var mat_name: String = view.doc.body_material(body) if view.doc.has_method("body_material") else ""
	if mat_name != "":
		for m in view.doc.material_list():
			if str(m.get("name", "")) == mat_name and m.has("young_mpa"):
				_e_mpa.value = float(m["young_mpa"])
				break
	var r: Dictionary = view.doc.sim_quick_cantilever(_force.value, length, _e_mpa.value, _width.value, _thickness.value)
	var delta: float = float(r.get("oracle", view.doc.fea_cantilever(
			_force.value, length, _e_mpa.value, _width.value, _thickness.value)))
	_result.text = "δ = %.3f mm  (L=%.1f)" % [delta, length]
	status.emit("Sim cantilever tip deflection %.3f mm" % delta)
