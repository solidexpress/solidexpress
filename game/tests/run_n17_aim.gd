# Walk 1 N17: Top-ortho aim must hit the top face, empty deselect must
# clear the status, Esc 1–2 keep selection, Esc 3 clears it.
# docs/loop/repro/walk1-N17-esc.md
# Run: LD_LIBRARY_PATH=$HOME/.local/opt/occt-8.0.1/lib DISPLAY=:1 \
#   tools/godot/godot --headless --path game --script tests/run_n17_aim.gd
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("walk 1 N17 aim / status / Esc deltas")
	FilmUI.reset_fail_count()
	var ctx := await _boot()
	await _build_blank(ctx)
	await _case(ctx, "top-ortho", true)
	await _case(ctx, "iso-perspective", false)
	if ctx.main != null and is_instance_valid(ctx.main):
		ctx.main.queue_free()
		await process_frame
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	finish()


func _boot() -> FilmContext:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = self
	await FilmUI.ensure_test_viewport(ctx, ROOT_SIZE)
	check(root.size == ROOT_SIZE, "root is 1280×800 (got %s)" % str(root.size))
	listen_status(main)
	return ctx


func _build_blank(ctx: FilmContext) -> void:
	print("- walk-1 blank 20/45 + 10 mm extrude")
	var main = ctx.main
	main.view.new_document()
	await process_frame
	main._start_sketch_on_ground()
	await process_frame
	var sm: SketchMode = main.sketch_mode
	check(sm != null and sm.active, "ground sketch is open")
	if sm == null or not sm.active:
		return
	var sk: SxSketch = sm.sketch
	sk.add_circle(0.0, 0.0, 10.0)
	sk.add_circle(200.0, 0.0, 22.5)
	var tangent_x := 200.0 - sqrt(22.5 * 22.5 - 10.0 * 10.0)
	sk.add_line(0.0, 10.0, tangent_x, 10.0)
	sk.add_line(0.0, -10.0, tangent_x, -10.0)
	sm.finish_extrude(10.0, "new", "blind")
	await process_frame
	await process_frame
	check(not sm.active, "sketch session ended")
	check(main.view.doc.body_ids().size() == 1, "one body after Extrude")
	var cam: OrbitCamera = main.camera
	check(absf(wrapf(cam.yaw - deg_to_rad(-35.0), -PI, PI)) < 0.08
			and absf(cam.pitch - deg_to_rad(40.0)) < 0.08,
			"leaving the first sketch is isometric (yaw %.3f pitch %.3f)" % [
				cam.yaw, cam.pitch])
	var body := str(main.view.doc.body_ids()[0]) if not main.view.doc.body_ids().is_empty() else ""
	var bb: Dictionary = main.view.doc.measure_bbox(body) if body != "" else {}
	check(not bb.is_empty(), "body bbox exists")
	if not bb.is_empty():
		var ext: Vector3 = bb["max"] - bb["min"]
		check(absf(ext.x - 232.5) < 1.0 and absf(ext.z - 10.0) < 0.2,
				"blank is 232.5 mm long × 10 mm (got %.1f × %.1f × %.1f)" % [
					ext.x, ext.y, ext.z])


func _case(ctx: FilmContext, tag: String, top_ortho: bool) -> void:
	print("- %s" % tag)
	var main = ctx.main
	var view: DocumentView = ctx.view
	var vp: Viewport = main.get_viewport()
	var cam: OrbitCamera = main.camera
	if view.doc.body_ids().is_empty():
		check(false, "%s has the blank" % tag)
		return
	var body_id := str(view.doc.body_ids()[0])
	view.clear_selection()
	await process_frame
	if top_ortho:
		_top_zoom(cam, main.model_space, Vector3(80, 0, 5), 48.0)
	else:
		cam.sketch_orientation_locked = false
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.apply_standard_view_id("iso")
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam._update_transform()
	await process_frame
	await process_frame
	var bridge = load("res://addons/sx_test_bridge/automation_bridge.gd").new()
	bridge.name = "AutomationBridge"
	main.add_child(bridge)
	var rows: Array = bridge._bodies_state(view)
	check(not rows.is_empty(), "%s bodies state is non-empty" % tag)
	if rows.is_empty():
		bridge.queue_free()
		return
	var rec: Dictionary = rows[0]
	var aim_a: Array = rec.get("aim", [])
	check(aim_a.size() >= 3, "%s aim is a 3-vector" % tag)
	var aim := Vector3(float(aim_a[0]), float(aim_a[1]), float(aim_a[2]))
	if top_ortho:
		check(is_equal_approx(aim.z, 10.0),
				"%s aim.z is the top face 10, not a side wall (got %s)" % [tag, str(aim)])
	var screen_a: Array = rec.get("screen", [])
	check(screen_a.size() >= 2, "%s screen is a 2-vector" % tag)
	var screen := Vector2(float(screen_a[0]), float(screen_a[1]))
	var ray: Array = main.interaction._model_ray(screen)
	var hit: Dictionary = view.pick_info(ray[0], ray[1])
	check(str(hit.get("body", "")) == body_id,
			"%s pick along screen hits the body (got %s at %s aim %s)" % [
				tag, str(hit.get("body", "")), str(screen), str(aim)])
	await _x11_click_screen(vp, screen)
	await process_frame
	await process_frame
	var snap: Dictionary = SxStateSnapshot.capture(main)
	var sel: Dictionary = snap.get("selection", {})
	var bodies: Array = sel.get("bodies", [])
	check(bodies.size() == 1 and str(bodies[0]) == body_id,
			"%s click selects selection.bodies=[id] (got %s aim %s screen %s)" % [
				tag, str(sel), str(aim), str(screen)])
	check(str(main.status_label.text).begins_with("Selected"),
			"%s status starts Selected (got `%s`)" % [tag, main.status_label.text])
	var miss := _empty_screen(main, view)
	check(miss != Vector2.INF, "%s empty-space click exists" % tag)
	if miss != Vector2.INF:
		await _x11_click_screen(vp, miss)
		await process_frame
		await process_frame
	snap = SxStateSnapshot.capture(main)
	sel = snap.get("selection", {})
	bodies = sel.get("bodies", [])
	check(bodies.is_empty() and str(sel.get("body", "")) == "",
			"%s empty click clears selection.bodies (got %s miss %s)" % [
				tag, str(sel), str(miss)])
	check(not str(main.status_label.text).begins_with("Selected"),
			"%s empty click does not leave Selected … (got `%s`)" % [
				tag, main.status_label.text])
	await _x11_click_screen(vp, screen)
	await process_frame
	await process_frame
	check(view.selected_body == body_id, "%s reselects the body" % tag)
	var view_btn := _menu_button(main, "View")
	check(view_btn != null, "%s View menu exists" % tag)
	var popup: PopupMenu = null
	if view_btn != null:
		await _x11_click(view_btn)
		await process_frame
		popup = view_btn.get_popup()
		if popup != null and not popup.visible:
			view_btn.show_popup()
			await process_frame
		check(popup != null and popup.visible, "%s View popup is open" % tag)
		if popup != null:
			await _push_key(popup.get_viewport(), KEY_ESCAPE, 0)
			await _push_key(vp, KEY_ESCAPE, 0)
			await process_frame
			await process_frame
		check(popup == null or not popup.visible, "%s Esc 1 closed View" % tag)
	check(view.selected_body == body_id and view.selected_bodies.has(body_id),
			"%s Esc 1 keeps selection" % tag)
	var drop: Button = main.view_hud.find_child("ViewsDrop", true, false) if main.view_hud != null else null
	check(drop != null and drop.is_visible_in_tree(), "%s HudView ▼ exists" % tag)
	if drop != null:
		await _x11_click(drop)
		await process_frame
		await process_frame
	var hud_popup: PopupPanel = main.view_hud.find_child("ViewsPopup", true, false) if main.view_hud != null else null
	check(hud_popup != null and hud_popup.visible, "%s HudView is open" % tag)
	if hud_popup != null:
		await _push_key(hud_popup.get_viewport(), KEY_ESCAPE, 0)
		await _push_key(vp, KEY_ESCAPE, 0)
		await process_frame
		await process_frame
	check(hud_popup == null or not hud_popup.visible, "%s Esc 2 closed HudView" % tag)
	check(view.selected_body == body_id and view.selected_bodies.has(body_id),
			"%s Esc 2 keeps selection" % tag)
	await _push_key(vp, KEY_ESCAPE, 0)
	await process_frame
	await process_frame
	check(view.selected_body == "" and view.selected_bodies.is_empty(),
			"%s Esc 3 clears selection.bodies" % tag)
	check(str(main.status_label.text) == "Selection cleared",
			"%s Esc 3 status is Selection cleared (got `%s`)" % [
				tag, main.status_label.text])
	if is_instance_valid(bridge):
		bridge.queue_free()


func _top_zoom(cam: OrbitCamera, ms: Node3D, pivot: Vector3, size_mm: float) -> void:
	cam.sketch_orientation_locked = false
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.yaw = 0.0
	cam.pitch = deg_to_rad(90.0)
	cam.pivot = ms.to_global(pivot) if ms != null else pivot
	cam.size = size_mm
	cam.distance = size_mm / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	cam._look_at_content = false
	cam._update_transform()


func _empty_screen(main, view: DocumentView) -> Vector2:
	var vi: ViewportInteraction = main.interaction
	var sz := Vector2(ROOT_SIZE)
	var xs: Array[float] = [96.0, 160.0, 240.0, 400.0, sz.x * 0.5, sz.x - 240.0, sz.x - 160.0, sz.x - 96.0]
	var ys: Array[float] = [72.0, 120.0, 200.0, 360.0, sz.y * 0.5, sz.y - 200.0, sz.y - 120.0, sz.y - 72.0]
	for x in xs:
		for y in ys:
			var candidate := Vector2(x, y)
			if vi._over_chrome(candidate):
				continue
			var ray := vi._model_ray(candidate)
			if not view.pick_info(ray[0], ray[1]).is_empty():
				continue
			return candidate
	return Vector2.INF


func _menu_button(main, title: String) -> MenuButton:
	var bar: Node = main.get_node_or_null("UI/TopChrome/FileMenu")
	if bar == null:
		return null
	for c in bar.find_children("*", "MenuButton", true, false):
		var btn := c as MenuButton
		if btn != null and str(btn.text) == title:
			return btn
	return null
