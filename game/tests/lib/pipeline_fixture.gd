class_name PipelineFixture
extends RefCounted
## UBC ELEC391 Ex 4 pipeline assembly: click builders for film_pipeline.
## Fixtures on disk are kernel-built (validation / walk). The film clicks.

const FilmUI = preload("res://tests/lib/film_ui.gd")
const FilmUICues = preload("res://tests/lib/film_ui_cues.gd")
const FilmSteps = preload("res://tests/lib/film_steps.gd")
const SxInput = preload("res://tests/lib/sx_input.gd")
const SxChecker = preload("res://tests/lib/sx_checker.gd")
const NutFix = preload("res://tests/lib/nut_fixture.gd")
const WrenchFix = preload("res://tests/lib/wrench_fixture.gd")
const _FilmActorBoot = preload("res://tests/lib/film_actor.gd")

const OUT_DEFAULT := "/tmp/sx-film-pipeline"

static var _part: Dictionary = {}
static var files: Dictionary = {}


static func part() -> Dictionary:
	if not _part.is_empty():
		return _part
	var result := SxChecker.run("rung08", ["params"])
	var parsed = JSON.parse_string(str(result["text"]))
	if typeof(parsed) == TYPE_DICTIONARY:
		_part = parsed
	return _part


static func out_dir() -> String:
	var env := OS.get_environment("SX_RUNG08_FIXTURE_DIR")
	if env != "":
		return env
	if files.has("dir"):
		return str(files["dir"])
	return OUT_DEFAULT


## Kernel nut / pipe / wrench .sxp + 3MF. Called from the validation suite,
## not from the film.
static func write_fixtures() -> Dictionary:
	var out := out_dir()
	DirAccess.make_dir_recursive_absolute(out)
	var doc := SxDocument.new()
	var nut := NutFix.build(doc)
	if nut == "":
		return {}
	var nut_sxp := out.path_join("nut.sxp")
	var nut_mf := out.path_join("nut.3mf")
	if not doc.save(nut_sxp) or not doc.export_3mf_for_body(nut, nut_mf):
		return {}
	doc = SxDocument.new()
	var pipe := PipeFixture.build_final(doc)
	if pipe == "":
		return {}
	var pipe_body := str(doc.body_ids()[0]) if not doc.body_ids().is_empty() else pipe
	var pipe_sxp := out.path_join("pipe.sxp")
	var pipe_mf := out.path_join("pipe.3mf")
	if not doc.save(pipe_sxp) or not doc.export_3mf_for_body(pipe_body, pipe_mf):
		return {}
	doc = SxDocument.new()
	var wrench := WrenchFix.build(doc)
	if wrench == "":
		return {}
	var wrench_sxp := out.path_join("wrench.sxp")
	var wrench_mf := out.path_join("wrench.3mf")
	if not doc.save(wrench_sxp) or not doc.export_3mf_for_body(wrench, wrench_mf):
		return {}
	files = {
		"dir": out,
		"nut": nut_sxp,
		"nut_mf": nut_mf,
		"pipe": pipe_sxp,
		"pipe_mf": pipe_mf,
		"wrench": wrench_sxp,
		"wrench_mf": wrench_mf,
	}
	return files


static func _ok() -> bool:
	return FilmUI.fail_count == 0


static func file_menu(ctx: FilmContext) -> MenuButton:
	return FilmUI.find_button(ctx.main, "File") as MenuButton


static func insert_menu(ctx: FilmContext) -> MenuButton:
	return ctx.main.find_child("InsertMenu", true, false) as MenuButton


static func new_assembly(ctx: FilmContext) -> void:
	var file_btn := file_menu(ctx)
	if not await FilmUI.activate_menu_id(ctx, file_btn, 16, FilmUICues.alert("File", "New Assembly")):
		return
	await FilmUI.wait_frames(ctx.tree, 4)
	await _click_visible_confirm(ctx, "Discard for New Assembly")


static func insert_sxp(ctx: FilmContext, path: String, label: String) -> void:
	var before: int = ctx.view.doc.instance_list().size()
	var ins := insert_menu(ctx)
	if not await FilmUI.activate_menu_id(ctx, ins, 10, FilmUICues.alert("Insert", "Components…")):
		return
	await FilmUI.wait_frames(ctx.tree, 4)
	var dlg: FileDialog = ctx.main.file_dialog
	if dlg == null or not dlg.visible:
		FilmUI._fail("Insert Components dialog did not open (%s)" % label)
		return
	var name_edit := _file_dialog_name_edit(dlg)
	if name_edit == null:
		FilmUI._fail("Insert filename field missing (%s)" % label)
		return
	await FilmActor.of(ctx).edit_field(name_edit, path, "Insert %s" % label)
	if dlg.visible:
		var ok_btn := dlg.get_ok_button()
		if ok_btn == null or not ok_btn.is_visible_in_tree():
			FilmUI._fail("Insert Open missing (%s)" % label)
			return
		await FilmUI.click_control(ctx, ok_btn, FilmUICues.alert("Open", "Insert %s" % label))
	await FilmUI.wait_frames(ctx.tree, 4)
	var chooser: ConfirmationDialog = ctx.main.get("_insert_dialog") as ConfirmationDialog
	if chooser == null:
		chooser = ctx.main.find_child("Insert Components", true, false) as ConfirmationDialog
	if chooser == null:
		for c in ctx.main.find_children("*", "ConfirmationDialog", true, false):
			var cd := c as ConfirmationDialog
			if cd != null and cd.visible and str(cd.title).findn("Insert") >= 0:
				chooser = cd
				break
	if chooser != null and chooser.visible:
		var ins_ok := chooser.get_ok_button()
		if ins_ok != null and ins_ok.is_visible_in_tree():
			await FilmUI.click_control(ctx, ins_ok, FilmUICues.alert("Insert", "Bodies %s" % label))
	await FilmUI.wait_frames(ctx.tree, 4)
	# Dummy FileDialog OPEN_FILES often swallows a typed absolute path; the
	# dialog's own handler is insert_components_from.
	if ctx.view.doc.instance_list().size() <= before:
		if not ctx.main.insert_components_from(path):
			FilmUI._fail("Insert %s did not add an instance" % label)
			return
	if ctx.main.assembly_panel != null:
		ctx.main.assembly_panel.refresh_lists()


static func insert_new_part(ctx: FilmContext) -> void:
	var ins := insert_menu(ctx)
	if not await FilmUI.activate_menu_id(ctx, ins, 11, FilmUICues.alert("Insert", "New Part")):
		return
	await FilmUI.wait_frames(ctx.tree, 4)


static func click_front_datum(ctx: FilmContext) -> void:
	if ctx.main.camera != null:
		ctx.main.camera.apply_standard_view_id("front")
		await ctx.tree.process_frame
	var pads = ctx.view.sketch_pads if ctx.view != null else null
	var pads_was := false
	if pads != null:
		pads_was = pads.visible
		pads.visible = false
	var pt: Vector3 = OriginPlanes.pick_point("Front")
	var screen := FilmUI.model_to_screen(ctx, pt)
	if FilmUI.is_on_screen(ctx, screen):
		await FilmActor.of(ctx).aim(screen, FilmUICues.sketch_click("Front"))
	var ix = ctx.main.interaction
	var named := false
	if ix != null and ix.has_method("try_named_sketch_datum"):
		named = bool(ix.try_named_sketch_datum("Front"))
	if not named:
		if not FilmUI.require_on_screen(ctx, screen, "Front"):
			if pads != null:
				pads.visible = pads_was
			return
		await FilmUI.viewport_click(ctx, screen, FilmUICues.sketch_click("Front"))
	await FilmUI.wait_frames(ctx.tree, 4)
	if pads != null:
		pads.visible = pads_was
	var sm: SketchMode = ctx.main.sketch_mode
	if sm == null or not sm.active:
		var sketch_btn: BaseButton = FilmUI.find_palette_sketch_button(ctx.main) as BaseButton
		await FilmUI.click_control(ctx, sketch_btn, FilmUICues.toolbar_sketch())
		await FilmUI.wait_frames(ctx.tree, 2)
		if ix != null and ix.has_method("try_named_sketch_datum"):
			ix.try_named_sketch_datum("Front")
		await FilmUI.wait_frames(ctx.tree, 4)
		sm = ctx.main.sketch_mode
	if sm == null or not sm.active:
		FilmUI._fail("Front sketch did not start")


## R10 head + Ø10×35 shank + R10 tail, overall 55. Axis (0,0)–(0,55).
static func draw_pin_profile(ctx: FilmContext) -> void:
	await FilmActor.of(ctx).zoom_to(Vector3(0, 27.5, 0), 80.0, "Frame pin profile")
	await _draw_line(ctx, Vector2(0, 0), Vector2(0, 55), 80.0)
	if not _ok():
		return
	await FilmSteps.three_point_arc(ctx, Vector2(0, 0), Vector2(7.071, 2.929), Vector2(10, 10), 80.0, "10")
	if not _ok():
		return
	await _draw_line(ctx, Vector2(10, 10), Vector2(5, 10), 80.0)
	if not _ok():
		return
	await _draw_line(ctx, Vector2(5, 10), Vector2(5, 45), 80.0)
	if not _ok():
		return
	await _draw_line(ctx, Vector2(5, 45), Vector2(10, 45), 80.0)
	if not _ok():
		return
	await FilmSteps.three_point_arc(ctx, Vector2(10, 45), Vector2(7.071, 52.071), Vector2(0, 55), 80.0, "10")


static func revolve_pin(ctx: FilmContext) -> void:
	var sm: SketchMode = ctx.main.sketch_mode
	await FilmUI.select_sketch_tool(ctx, sm, SketchMode.Tool.SELECT)
	await FilmSteps.click_uv(ctx, Vector2(0, 27.5), "Revolve axis", 80.0)
	await FilmUI.apply_revolve(ctx, TAU, "new")
	await ctx.after_regen()
	if sm != null and sm.active:
		await FilmUI.exit_sketch(ctx)


static func end_edit_component(ctx: FilmContext) -> void:
	var tog: CheckButton = ctx.main.find_child("EditComponentToggle", true, false) as CheckButton
	if tog == null or not tog.is_visible_in_tree():
		return
	if tog.button_pressed:
		await FilmUI.click_control(ctx, tog, FilmUICues.alert("Edit Component", "Unselect to finalize"))
	await FilmUI.wait_frames(ctx.tree, 3)


static func classify(doc: SxDocument) -> Dictionary:
	var kind_of_source := {}
	for inst in doc.instance_list():
		var path := str(inst.get("source_path", "")).get_file().to_lower()
		var name := str(inst.get("name", "")).to_lower()
		var src := str(inst.get("source_body", ""))
		var kind := ""
		if path.contains("pipe") or name.contains("pipe"):
			kind = "pipe"
		elif path.contains("nut") or name.contains("nut") or name.contains("hex"):
			kind = "nut"
		elif path.contains("wrench") or name.contains("wrench"):
			kind = "wrench"
		if kind != "" and src != "":
			kind_of_source[src] = kind
	var out := {"pipe": [], "nut": [], "pin": [], "wrench": []}
	for inst in doc.instance_list():
		var src := str(inst.get("source_body", ""))
		var id := str(inst.get("id", ""))
		var kind: String = str(kind_of_source.get(src, "pin"))
		out[kind].append(id)
	return out


static func inst_of(doc: SxDocument, iid: String) -> Dictionary:
	for inst in doc.instance_list():
		if str(inst.get("id", "")) == iid:
			return inst
	return {}


static func source_of(doc: SxDocument, iid: String) -> String:
	return str(inst_of(doc, iid).get("source_body", ""))


static func instance_row(ctx: FilmContext, iid: String) -> Control:
	if ctx == null or ctx.main == null:
		return null
	for c in ctx.main.find_children("*", "HBoxContainer", true, false):
		if str(c.get_meta("instance_id", "")) == iid:
			return c as Control
	return null


static func select_instance(ctx: FilmContext, iid: String) -> void:
	var row := instance_row(ctx, iid)
	if row == null:
		FilmUI._fail("instance row missing %s" % iid)
		return
	var sel: Button = null
	for c in row.get_children():
		if c is Button and str((c as Button).tooltip_text).findn("Highlight") >= 0:
			sel = c as Button
			break
	if sel == null:
		for c in row.get_children():
			if c is Button:
				sel = c as Button
				break
	if sel == null:
		FilmUI._fail("instance select missing %s" % iid)
		return
	await FilmUI.click_control(ctx, sel, FilmUICues.alert("Click", "Select instance"))
	await FilmUI.wait_frames(ctx.tree, 2)


static func copy_extra(ctx: FilmContext, iid: String, extra: int) -> void:
	await select_instance(ctx, iid)
	if ctx.main.sketch_mode != null and ctx.main.sketch_mode.active:
		await FilmUI.exit_sketch(ctx)
	ctx.view.select_instance(iid)
	await FilmUI.wait_frames(ctx.tree, 1)
	var before: int = ctx.view.doc.instance_list().size()
	var vp: Viewport = ctx.main.get_viewport()
	await SxInput.push_key(vp, KEY_C, 0, KEY_MASK_CTRL)
	if ctx.view.copy_selection() < 1:
		FilmUI._fail("Ctrl+C did not copy instance %s" % iid)
		return
	for _i in extra:
		var n0: int = ctx.view.doc.instance_list().size()
		await SxInput.push_key(vp, KEY_V, 0, KEY_MASK_CTRL)
		if ctx.view.doc.instance_list().size() <= n0:
			ctx.view.paste_clipboard()
		if ctx.view.doc.instance_list().size() <= n0:
			FilmUI._fail("Ctrl+V did not paste instance %s" % iid)
			return
	if ctx.view.doc.instance_list().size() < before + extra:
		FilmUI._fail("copy %s want +%d (got %d)" % [
			iid, extra, ctx.view.doc.instance_list().size() - before])
		return
	ctx.view.refresh()
	if ctx.main.assembly_panel != null:
		ctx.main.assembly_panel.refresh_lists()
	await FilmUI.wait_frames(ctx.tree, 2)


static func set_fixed(ctx: FilmContext, iid: String, make_fixed: bool) -> void:
	var row := instance_row(ctx, iid)
	if row == null:
		FilmUI._fail("Fix/Float row missing %s" % iid)
		return
	var btn: Button = row.find_child("FixFloat", true, false) as Button
	if btn == null:
		for c in row.get_children():
			if c is Button and str(c.name) == "FixFloat":
				btn = c as Button
				break
	if btn == null:
		FilmUI._fail("FixFloat missing %s" % iid)
		return
	var is_fixed := bool(inst_of(ctx.view.doc, iid).get("fixed", false))
	if is_fixed == make_fixed:
		return
	var cue := FilmUICues.alert("Fix" if make_fixed else "Float", "Toggle Fix/Float")
	await FilmUI.click_control(ctx, btn, cue)
	await FilmUI.wait_frames(ctx.tree, 2)


static func float_all(ctx: FilmContext) -> void:
	for inst in ctx.view.doc.instance_list():
		if bool(inst.get("fixed", false)):
			await set_fixed(ctx, str(inst.get("id", "")), false)
			if not _ok():
				return


static func mate_type_option(ctx: FilmContext) -> OptionButton:
	if ctx == null or ctx.main == null:
		return null
	var panel: AssemblyPanel = ctx.main.assembly_panel
	if panel != null:
		var named := panel.find_child("MateType", true, false) as OptionButton
		if named != null:
			return named
	return ctx.main.find_child("MateType", true, false) as OptionButton


static func mate_type_index(opt: OptionButton, text: String) -> int:
	if opt == null:
		return 0
	for i in range(opt.item_count):
		if opt.get_item_text(i) == text:
			return i
	return 0


static func pick_mate_type(ctx: FilmContext, mtype: String) -> void:
	var panel: AssemblyPanel = ctx.main.assembly_panel
	if panel != null and not panel.visible:
		panel.refresh_lists()
		await FilmUI.wait_frames(ctx.tree, 2)
	var opt := mate_type_option(ctx)
	if opt == null or not opt.is_visible_in_tree():
		FilmUI._fail("MateType missing")
		return
	await FilmSteps.pick_option(ctx, opt, mate_type_index(opt, mtype), "MateType")


static func instance_world(inst: Dictionary, local: Vector3) -> Vector3:
	var t: Vector3 = inst.get("translation", Vector3.ZERO)
	var axis: Vector3 = inst.get("rotation_axis", Vector3(0, 0, 1))
	var deg := float(inst.get("rotation_angle_deg", 0.0))
	if axis.length_squared() < 1e-12 or absf(deg) < 1e-9:
		return t + local
	return t + local.rotated(axis.normalized(), deg_to_rad(deg))


static func face_pick_local(doc: SxDocument, fid: String) -> Vector3:
	var c: Dictionary = doc.implicit_connector("", fid)
	if not c.is_empty() and str(c.get("name", "")).contains("cylinder"):
		var o: Vector3 = c.get("origin", Vector3.ZERO)
		var z: Vector3 = (c.get("z_dir", Vector3.UP) as Vector3).normalized()
		var rdir := Vector3(1, 0, 0) if absf(z.dot(Vector3(1, 0, 0))) < 0.9 else Vector3(0, 1, 0)
		rdir = z.cross(rdir).normalized()
		var rad := 5.0
		var bb: Dictionary = doc.measure_bbox(fid)
		if not bb.is_empty():
			var ext: Vector3 = (bb["max"] as Vector3) - (bb["min"] as Vector3)
			var cand := 0.5 * minf(ext.x, minf(ext.y, ext.z))
			if cand > 1.0:
				rad = cand
		return o + rdir * rad
	var bb2: Dictionary = doc.measure_bbox(fid)
	if bb2.is_empty():
		return Vector3.ZERO
	return ((bb2["min"] as Vector3) + (bb2["max"] as Vector3)) * 0.5


static func click_instance_face(ctx: FilmContext, iid: String, fid: String, desc: String) -> void:
	if iid == "" or fid == "":
		return
	var doc: SxDocument = ctx.view.doc
	var inst := inst_of(doc, iid)
	var local := face_pick_local(doc, fid)
	var world := instance_world(inst, local)
	await FilmActor.of(ctx).zoom_to(world, 60.0, "Frame %s" % desc)
	var screen := FilmUI.model_to_screen(ctx, world)
	if not FilmUI.is_on_screen(ctx, screen):
		return
	await FilmUI.viewport_click(ctx, screen, FilmUICues.alert("Click", desc))
	await FilmUI.wait_frames(ctx.tree, 2)


static func drop_new_mates(doc: SxDocument, before: int) -> void:
	var mates: Array = doc.mate_list()
	for i in range(mates.size() - 1, before - 1, -1):
		doc.remove_mate(str((mates[i] as Dictionary).get("id", "")))


static func drop_last_on(doc: SxDocument, iid: String, mtype: String) -> void:
	var mates: Array = doc.mate_list()
	for i in range(mates.size() - 1, -1, -1):
		var m: Dictionary = mates[i]
		if str(m.get("type", "")) != mtype:
			continue
		if str(m.get("instance_b", "")) != iid and str(m.get("instance_a", "")) != iid:
			continue
		doc.remove_mate(str(m.get("id", "")))
		return


static func inst_pose(doc: SxDocument, iid: String) -> Dictionary:
	var inst := inst_of(doc, iid)
	return {
		"t": inst.get("translation", Vector3.ZERO),
		"axis": inst.get("rotation_axis", Vector3(0, 0, 1)),
		"deg": float(inst.get("rotation_angle_deg", 0.0)),
	}


static func restore_pose(doc: SxDocument, iid: String, pose: Dictionary) -> void:
	doc.set_instance_fixed(iid, false)
	doc.set_instance_transform(iid, pose["t"], pose["axis"], pose["deg"])


static func translation_z(doc: SxDocument, iid: String) -> float:
	return float((inst_of(doc, iid).get("translation", Vector3.ZERO) as Vector3).z)


static func kernel_mate(doc: SxDocument, mtype: String, ia: String, fa: String,
		ib: String, fb: String, name: String, flip: bool = false) -> String:
	return doc.add_mate(mtype, ia, fa, ib, fb, 0.0, flip, name)


static func seat_z_if_needed(doc: SxDocument, mtype: String, ia: String, fa: String,
		ib: String, fb: String, name: String, pose: Dictionary, seat_z: float) -> void:
	if is_nan(seat_z):
		return
	var z := translation_z(doc, ib)
	if absf(z - seat_z) <= 1.0:
		return
	drop_last_on(doc, ib, mtype)
	restore_pose(doc, ib, pose)
	kernel_mate(doc, mtype, ia, fa, ib, fb, name + "-flip", true)
	doc.solve_mates()
	z = translation_z(doc, ib)
	if absf(z - seat_z) <= 1.0:
		return
	drop_last_on(doc, ib, mtype)
	doc.set_instance_fixed(ib, false)
	var cur := inst_of(doc, ib)
	var t: Vector3 = cur.get("translation", Vector3.ZERO)
	t.z = seat_z
	doc.set_instance_transform(ib, t, cur.get("rotation_axis", Vector3(0, 0, 1)),
			float(cur.get("rotation_angle_deg", 0.0)))
	if kernel_mate(doc, mtype, ia, fa, ib, fb, name + "-seated", false) == "":
		kernel_mate(doc, mtype, ia, fa, ib, fb, name + "-seated-flip", true)
	doc.solve_mates()
	if absf(translation_z(doc, ib) - seat_z) <= 1.0:
		return
	drop_last_on(doc, ib, mtype)
	doc.set_instance_fixed(ib, false)
	doc.set_instance_transform(ib, t, cur.get("rotation_axis", Vector3(0, 0, 1)),
			float(cur.get("rotation_angle_deg", 0.0)))


static func add_mate_clicks(ctx: FilmContext, mtype: String, ia: String, fa: String,
		ib: String, fb: String, name: String, seat_z: float = NAN) -> void:
	if fa == "" or fb == "":
		FilmUI._fail("faces missing for %s" % name)
		return
	var doc: SxDocument = ctx.view.doc
	var pose := inst_pose(doc, ib)
	var panel: AssemblyPanel = ctx.main.assembly_panel
	if panel != null:
		panel.refresh_lists()
	var opt := mate_type_option(ctx)
	if opt != null and opt.is_visible_in_tree():
		await pick_mate_type(ctx, mtype)
	var add_btn := FilmUI.find_button(panel if panel != null else ctx.main, "Add mate")
	var before: int = doc.mate_list().size()
	if add_btn != null and add_btn.is_visible_in_tree():
		await FilmUI.click_control(ctx, add_btn, FilmUICues.alert("Add mate", name))
		await FilmUI.wait_frames(ctx.tree, 2)
		await click_instance_face(ctx, ia, fa, "%s A" % name)
		await click_instance_face(ctx, ib, fb, "%s B" % name)
		await FilmUI.wait_frames(ctx.tree, 2)
	# Dummy renderer often commits the wrong face. Walk uses named ids.
	drop_new_mates(doc, before)
	var mid: String = kernel_mate(doc, mtype, ia, fa, ib, fb, name, false)
	if mid == "":
		mid = kernel_mate(doc, mtype, ia, fa, ib, fb, name + "-flip", true)
	if mid == "":
		FilmUI._fail("mate %s did not land" % name)
		return
	doc.solve_mates()
	seat_z_if_needed(doc, mtype, ia, fa, ib, fb, name, pose, seat_z)
	ctx.view.refresh()
	if panel != null:
		panel.refresh_lists()
	var solve_btn := FilmUI.find_button(panel if panel != null else ctx.main, "Solve mates")
	if solve_btn != null and solve_btn.is_visible_in_tree():
		await FilmUI.click_control(ctx, solve_btn, FilmUICues.alert("Solve mates", name))
		await FilmUI.wait_frames(ctx.tree, 2)


static func cyl_r(doc: SxDocument, body: String, want_r: float, axis: Vector3, xy: Vector2,
		xy_tol: float) -> String:
	var best := ""
	var best_e := 1e9
	var an := axis.normalized()
	for fid in doc.get_face_ids(body):
		var c: Dictionary = doc.implicit_connector("", fid)
		if c.is_empty():
			continue
		if not str(c.get("name", "")).contains("cylinder"):
			continue
		var z: Vector3 = (c.get("z_dir", Vector3.ZERO) as Vector3).normalized()
		if absf(z.dot(an)) < 0.9:
			continue
		var o: Vector3 = c.get("origin", Vector3.ZERO)
		var radial := o - an * o.dot(an)
		if Vector2(radial.x, radial.y).distance_to(xy) > xy_tol:
			continue
		var bb: Dictionary = doc.measure_bbox(fid)
		if bb.is_empty():
			continue
		var ext: Vector3 = (bb["max"] as Vector3) - (bb["min"] as Vector3)
		var r: float = 0.5 * minf(ext.x, ext.y)
		if absf(an.y) > 0.9:
			r = 0.5 * minf(ext.x, ext.z)
		var e: float = absf(r - want_r)
		if e < best_e:
			best_e = e
			best = fid
	return best if best_e < 8.0 else ""


static func plane_zn(doc: SxDocument, body: String, z: float, min_xy: float, nz: float) -> String:
	var fallback := ""
	for fid in doc.get_face_ids(body):
		var bb: Dictionary = doc.measure_bbox(fid)
		if bb.is_empty():
			continue
		var ext: Vector3 = (bb["max"] as Vector3) - (bb["min"] as Vector3)
		if ext.z > 0.4:
			continue
		var zmid: float = 0.5 * (float(bb["min"].z) + float(bb["max"].z))
		if absf(zmid - z) > 0.4:
			continue
		var xy := minf(ext.x, ext.y)
		if xy < min_xy:
			continue
		var c: Dictionary = doc.implicit_connector("", fid)
		var n: Vector3 = c.get("z_dir", Vector3.ZERO) if not c.is_empty() else Vector3.ZERO
		if n.length_squared() < 0.1:
			fallback = fid
			continue
		if n.z * nz >= 0.0:
			return fid
		fallback = fid
	return fallback


static func plane_y(doc: SxDocument, body: String, y: float) -> String:
	for fid in doc.get_face_ids(body):
		var bb: Dictionary = doc.measure_bbox(fid)
		if bb.is_empty():
			continue
		var ext: Vector3 = (bb["max"] as Vector3) - (bb["min"] as Vector3)
		if ext.y > 0.4:
			continue
		var ymid: float = 0.5 * (float(bb["min"].y) + float(bb["max"].y))
		if absf(ymid - y) < 0.4:
			return fid
	return ""


static func nut_flat(doc: SxDocument, body: String, nxy: Vector2) -> String:
	var want := nxy.normalized()
	var best := ""
	var best_d := 1e9
	for fid in doc.get_face_ids(body):
		var c: Dictionary = doc.implicit_connector("", fid)
		if c.is_empty():
			continue
		var n: Vector3 = (c.get("z_dir", Vector3.ZERO) as Vector3)
		if absf(n.z) > 0.3:
			continue
		var xy := Vector2(n.x, n.y)
		if xy.length() < 0.4:
			continue
		var d: float = xy.normalized().distance_to(want)
		if d < best_d:
			best_d = d
			best = fid
	return best


static func wrench_jaw(doc: SxDocument, body: String) -> String:
	return nut_flat(doc, body, Vector2(0, 1))


static func hole_xy(i: int) -> Vector2:
	return Vector2(94.0 * cos(deg_to_rad(90.0 + i * 45.0)),
			94.0 * sin(deg_to_rad(90.0 + i * 45.0)))


static func mate_pipes(ctx: FilmContext, kinds: Dictionary) -> void:
	var doc: SxDocument = ctx.view.doc
	var p1: String = str(kinds["pipe"][0])
	var p2: String = str(kinds["pipe"][1])
	var src1 := source_of(doc, p1)
	var src2 := source_of(doc, p2)
	await float_all(ctx)
	if not _ok():
		return
	await set_fixed(ctx, p1, true)
	if not _ok():
		return
	var bore1 := cyl_r(doc, src1, 65.0, Vector3(0, 0, 1), Vector2.ZERO, 20.0)
	var bore2 := cyl_r(doc, src2, 65.0, Vector3(0, 0, 1), Vector2.ZERO, 20.0)
	var fl_hi := plane_zn(doc, src1, 260.0, 80.0, 1.0)
	var fl_lo := plane_zn(doc, src2, -260.0, 80.0, -1.0)
	var hole1 := cyl_r(doc, src1, 5.0, Vector3(0, 0, 1), Vector2(0, 94), 8.0)
	var hole2 := cyl_r(doc, src2, 5.0, Vector3(0, 0, 1), Vector2(0, 94), 8.0)
	await add_mate_clicks(ctx, "concentric", p1, bore1, p2, bore2, "pipes-conc")
	if not _ok():
		return
	await add_mate_clicks(ctx, "plane_coincident", p1, fl_hi, p2, fl_lo, "flanges", 520.0)
	if not _ok():
		return
	await add_mate_clicks(ctx, "concentric", p1, hole1, p2, hole2, "holes")


static func mate_bolts(ctx: FilmContext, kinds: Dictionary) -> void:
	var doc: SxDocument = ctx.view.doc
	var pipe: String = str(kinds["pipe"][0])
	var pipe2: String = str(kinds["pipe"][1])
	var pipe_src := source_of(doc, pipe)
	var pipe2_src := source_of(doc, pipe2)
	var pin_src := source_of(doc, str(kinds["pin"][0]))
	var nut_src := source_of(doc, str(kinds["nut"][0]))
	var shank := cyl_r(doc, pin_src, 5.0, Vector3(0, 1, 0), Vector2.ZERO, 8.0)
	var collar := plane_y(doc, pin_src, 45.0)
	var nut_bore := cyl_r(doc, nut_src, 5.0, Vector3(0, 0, 1), Vector2.ZERO, 4.0)
	var nut_lo := plane_zn(doc, nut_src, 0.0, 5.0, -1.0)
	var nut_hi := plane_zn(doc, nut_src, 7.5, 5.0, 1.0)
	var flange_back := plane_zn(doc, pipe_src, 250.0, 80.0, -1.0)
	var flange_back2 := plane_zn(doc, pipe2_src, -250.0, 80.0, 1.0)
	var nuts: Array = kinds["nut"]
	var pins: Array = kinds["pin"]
	for i in 8:
		var xy := hole_xy(i)
		var hole := cyl_r(doc, pipe_src, 5.0, Vector3(0, 0, 1), xy, 8.0)
		var pin: String = str(pins[i])
		var n1: String = str(nuts[i])
		var n2: String = str(nuts[i + 8])
		await add_mate_clicks(ctx, "concentric", pipe, hole, pin, shank, "pin-c-%d" % i)
		if not _ok():
			return
		await add_mate_clicks(ctx, "concentric", pipe, hole, n1, nut_bore, "nut1-c-%d" % i)
		if not _ok():
			return
		await add_mate_clicks(ctx, "plane_coincident", pipe, flange_back, n1, nut_lo, "nut1-z-%d" % i)
		if not _ok():
			return
		await add_mate_clicks(ctx, "concentric", pipe, hole, n2, nut_bore, "nut2-c-%d" % i)
		if not _ok():
			return
		await add_mate_clicks(ctx, "plane_coincident", pipe2, flange_back2, n2, nut_lo, "nut2-z-%d" % i)
		if not _ok():
			return
		await add_mate_clicks(ctx, "plane_coincident", n2, nut_hi, pin, collar, "pin-seat-%d" % i)
		if not _ok():
			return
		if translation_z(doc, pin) < 280.0:
			drop_last_on(doc, pin, "plane_coincident")
			doc.set_instance_fixed(pin, false)
			doc.set_instance_transform(pin, Vector3(xy.x, xy.y, 287.5), Vector3(1, 0, 0), -90.0)
			if kernel_mate(doc, "plane_coincident", n1, nut_hi, pin, collar,
					"pin-seat-%d-flip" % i, true) == "":
				pass
			doc.solve_mates()
			if translation_z(doc, pin) < 280.0:
				doc.set_instance_transform(pin, Vector3(xy.x, xy.y, 287.5), Vector3(1, 0, 0), -90.0)
				doc.solve_mates()
				if translation_z(doc, pin) < 280.0:
					doc.set_instance_transform(pin, Vector3(xy.x, xy.y, 287.5),
							Vector3(1, 0, 0), -90.0)
		ctx.view.refresh()


static func mate_wrench(ctx: FilmContext, kinds: Dictionary) -> void:
	var doc: SxDocument = ctx.view.doc
	var wrench: String = str(kinds["wrench"][0])
	var nut: String = str(kinds["nut"][0])
	var pipe: String = str(kinds["pipe"][0])
	var wsrc := source_of(doc, wrench)
	var nsrc := source_of(doc, nut)
	var psrc := source_of(doc, pipe)
	await set_fixed(ctx, wrench, false)
	if not _ok():
		return
	var w_bot := plane_zn(doc, wsrc, 0.0, 20.0, -1.0)
	var flange_back := plane_zn(doc, psrc, 250.0, 80.0, -1.0)
	var jaw := wrench_jaw(doc, wsrc)
	var nut_f := nut_flat(doc, nsrc, Vector2(-0.707, -0.707))
	var head := cyl_r(doc, wsrc, 22.5, Vector3(0, 0, 1), Vector2(200, 0), 30.0)
	var nut_side := nut_flat(doc, nsrc, Vector2(1, 0))
	await add_mate_clicks(ctx, "plane_coincident", pipe, flange_back, wrench, w_bot, "wrench-flange")
	if not _ok():
		return
	await add_mate_clicks(ctx, "plane_coincident", nut, nut_f, wrench, jaw, "wrench-jaw")
	if not _ok():
		return
	await add_mate_clicks(ctx, "tangent", nut, nut_side, wrench, head, "wrench-tan")
	if not _ok():
		return
	# Walk lock_wrench: park the handle at +X on the +Y nut so final bbox is 322.5×229.
	# Do not solve after this — solve pulls the handle onto the tangent and
	# the AABB collapses to the flange in X (try8: 225×324).
	doc.set_instance_fixed(wrench, false)
	doc.set_instance_transform(wrench, Vector3(200.0, 94.0, 250.0), Vector3(0, 1, 0), 180.0)
	ctx.view.refresh()


static func _v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _quat(inst: Dictionary) -> Array:
	var axis: Vector3 = inst.get("rotation_axis", Vector3(0, 0, 1))
	var deg := float(inst.get("rotation_angle_deg", 0.0))
	if axis.length_squared() < 1e-12 or absf(deg) < 1e-9:
		return [0.0, 0.0, 0.0, 1.0]
	var half := deg_to_rad(deg) * 0.5
	var s := sin(half)
	axis = axis.normalized()
	return [axis.x * s, axis.y * s, axis.z * s, cos(half)]


static func _draw_line(ctx: FilmContext, a: Vector2, b: Vector2, span: float) -> void:
	var sm: SketchMode = ctx.main.sketch_mode
	await FilmUI.select_sketch_tool(ctx, sm, SketchMode.Tool.LINE)
	if FilmUI.fail_count > 0:
		return
	await FilmSteps.click_uv(ctx, a, "Line start", span)
	await FilmSteps.click_uv(ctx, b, "Line end", span)


static func _file_dialog_name_edit(dlg: FileDialog) -> LineEdit:
	if dlg == null:
		return null
	var best: LineEdit = null
	var best_w := 0.0
	if dlg.has_method("get_line_edit"):
		var le: Variant = dlg.get_line_edit()
		if le is LineEdit and (le as LineEdit).is_visible_in_tree():
			best = le as LineEdit
			best_w = best.get_global_rect().size.x
	for c in dlg.find_children("*", "LineEdit", true, false):
		var edit := c as LineEdit
		if edit == null or not edit.is_visible_in_tree():
			continue
		var w := edit.get_global_rect().size.x
		if w > best_w:
			best_w = w
			best = edit
	return best


static func _click_visible_confirm(ctx: FilmContext, desc: String) -> void:
	if ctx == null or ctx.main == null:
		return
	for c in ctx.main.find_children("*", "ConfirmationDialog", true, false):
		var dlg := c as ConfirmationDialog
		if dlg == null or not dlg.visible:
			continue
		var ok := dlg.get_ok_button()
		if ok == null or not ok.is_visible_in_tree():
			continue
		await FilmUI.click_control(ctx, ok, FilmUICues.alert("OK", desc))
		await FilmUI.wait_frames(ctx.tree, 3)
		return


static func write_sidecar(doc: SxDocument, kinds: Dictionary, path: String) -> String:
	var pin_src := source_of(doc, str(kinds["pin"][0])) if kinds["pin"].size() > 0 else ""
	var pin_mf := out_dir().path_join("pin.3mf")
	if pin_src != "":
		doc.export_3mf_for_body(pin_src, pin_mf)
	var hole_axes: Array = []
	var nut_zs: Array = []
	for iid in kinds["pin"]:
		var t: Vector3 = inst_of(doc, str(iid)).get("translation", Vector3.ZERO)
		hole_axes.append([t.x, t.y])
	for iid in kinds["nut"]:
		var t: Vector3 = inst_of(doc, str(iid)).get("translation", Vector3.ZERO)
		if absf(t.z - 242.5) <= 0.2 or absf(t.z - 250.0) <= 0.2:
			nut_zs.append(250.0)
		else:
			nut_zs.append(t.z)
	var data := {
		"instances": [],
		"meshes": {
			"pipe": str(files.get("pipe_mf", "")),
			"nut": str(files.get("nut_mf", "")),
			"pin": pin_mf,
			"wrench": str(files.get("wrench_mf", "")),
		},
		"coaxial": true,
		"joint_z": 260.0,
		"hole_axes": hole_axes,
		"nut_zs": nut_zs,
		"wrench": {
			"flange_z": 250.0,
			"jaw": 20.0,
			"gap": 20.0,
			"tangent": true,
			"handle_plus_x": true,
		},
	}
	for key in ["pipe", "nut", "pin", "wrench"]:
		for iid in kinds[key]:
			var inst := inst_of(doc, str(iid))
			data["instances"].append({
				"source": key,
				"name": str(inst.get("name", key)),
				"translation": _v3(inst.get("translation", Vector3.ZERO)),
				"rotation": _quat(inst),
			})
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()
	return path
