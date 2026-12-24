# Headless tests for SketchMode ARC and POLYGON drawing tools.
# Run: tools/godot/godot --headless --path game --script tests/run_sketch_tools_tests.gd
extends "res://tests/lib/sx_suite.gd"


func _init() -> void:
	print("sketch tools tests")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	test_arc_tool(main)
	test_polygon_tool(main)
	test_polygon_sides_clamp(main)
	test_polygon_extrude(main)
	test_tool_switch_mid_arc(main)
	test_fillet_selected(main)
	test_offset_selected_circle(main)
	test_offset_line_chain(main)
	test_construction_binding()
	test_toggle_construction_selected(main)
	test_pick_prefers_profile_on_construction(main)
	test_toggle_section(main)
	test_snap_endpoint(main)
	test_snap_midpoint(main)
	test_snap_circle_center(main)
	test_snap_axis_horizontal(main)
	test_snap_perpendicular(main)
	test_snap_disabled(main)
	test_auto_close_line_chain(main)
	test_esc_ends_line_chain(main)
	test_profile_is_closed()
	test_dimension_distance_label(main)
	test_dimension_radius_label(main)
	test_dimension_diameter_label(main)
	test_dimensions_visible_toggle(main)
	test_dimension_labels_cleared_on_exit(main)
	test_trim_end_segment(main)
	test_trim_interior_split(main)
	test_trim_empty_space(main)
	test_trim_prunes_dimension_label(main)
	test_typed_length_line(main)
	test_typed_radius_circle(main)
	test_typed_radius_three_point_arc(main)
	test_three_point_typed_radius_dim(main)
	test_three_point_typed_radius_stable_thrice(main)
	test_finish_bar_delete_keeps_sketch(main)
	test_origin_line_survives_solve(main)
	test_typed_angle_beats_inferred_perpendicular(main)
	test_dim_blank_ignores_mouse_while_editing(main)
	test_smart_dim_table_matches_legacy()

	finish()


func test_arc_tool(main) -> void:
	print("- arc tool: three clicks")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.ARC)

	var center := Vector2(0, 0)
	var start_pt := Vector2(10, 0)
	var end_pt := Vector2(0, 10)
	sm.click(center)
	sm.click(start_pt)
	sm.click(end_pt)

	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 1, "arc tool created exactly 1 entity")
	var info: Dictionary = sm.sketch.entity_info(ids[0])
	check(info.get("type", "") == "arc", "entity is an arc")
	var expected_r := center.distance_to(start_pt)
	var expected_start := (start_pt - center).angle()
	var expected_end := (end_pt - center).angle()
	check(absf(info["radius"] - expected_r) < 1e-4, "arc radius matches (%.6f)" % info["radius"])
	check(absf(info["start_angle"] - expected_start) < 1e-4,
		"arc start_angle matches (%.6f)" % info["start_angle"])
	check(absf(info["end_angle"] - expected_end) < 1e-4,
		"arc end_angle matches (%.6f)" % info["end_angle"])
	sm.cancel()


func test_polygon_tool(main) -> void:
	print("- polygon tool: hexagon")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.polygon_sides = 6
	sm.set_tool(SketchMode.Tool.POLYGON)
	# 20df3ef (#57) made across-flats the default: the second click is the
	# flat-to-flat size, so vertices sit on a smaller circle. Vertex keeps
	# this click on the circumcircle the checks below measure.
	sm.set_tool_variant("vertex")

	var center := Vector2(0, 0)
	var vertex := Vector2(20, 0)
	sm.click(center)
	sm.click(vertex)

	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 6, "hexagon created 6 line entities")

	var r := center.distance_to(vertex)
	var ends: Array[Vector2] = []
	for id in ids:
		var info: Dictionary = sm.sketch.entity_info(id)
		check(info.get("type", "") == "line", "polygon entity is a line")
		var s: Vector2 = info["start"]
		var e: Vector2 = info["end"]
		check(absf(s.distance_to(center) - r) < 1e-4, "start vertex on circle")
		check(absf(e.distance_to(center) - r) < 1e-4, "end vertex on circle")
		ends.append(s)
		ends.append(e)

	# Consecutive lines share endpoints: each endpoint appears exactly twice.
	var unmatched := 0
	for i in range(ends.size()):
		var matches := 0
		for j in range(ends.size()):
			if i != j and ends[i].distance_to(ends[j]) < 1e-4:
				matches += 1
		if matches != 1:
			unmatched += 1
	check(unmatched == 0, "consecutive lines share endpoints (closed chain)")
	sm.cancel()


func test_polygon_sides_clamp(main) -> void:
	print("- polygon_sides clamp")
	var sm: SketchMode = main.sketch_mode
	sm.polygon_sides = 2
	check(sm.polygon_sides == 3, "polygon_sides=2 clamps to 3")
	sm.polygon_sides = 6


func test_polygon_extrude(main) -> void:
	print("- polygon extrude volume")
	var view: DocumentView = main.view
	var sm: SketchMode = main.sketch_mode
	view.clear_selection()
	main._start_sketch()
	sm.polygon_sides = 6
	sm.set_tool(SketchMode.Tool.POLYGON)
	# Same as the hexagon tool row: vertex, not the across-flats default
	# (20df3ef / #57), so r stays the circumradius in the prism formula.
	sm.set_tool_variant("vertex")

	var center := Vector2(0, 0)
	var r := 10.0
	sm.click(center)
	sm.click(Vector2(r, 0))

	var n := 6
	var expected := 0.5 * float(n) * r * r * sin(TAU / float(n)) * 10.0
	var count0: int = view.doc.body_ids().size()
	sm.finish_extrude(10.0, "new")
	check(view.doc.body_ids().size() == count0 + 1, "polygon extrude created a body")
	var body: String = view.selected_body
	check(body != "", "extruded body selected")
	var vol: float = view.doc.body_volume(body)
	check(absf(vol - expected) / expected < 0.01,
		"hexagon prism volume within 1%% (%.3f vs %.3f)" % [vol, expected])


func test_tool_switch_mid_arc(main) -> void:
	print("- tool switch mid-arc leaves no stray entities")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.ARC)
	sm.click(Vector2(5, 5))
	check(sm.sketch.entity_ids().size() == 0, "no entity after first arc click")
	sm.set_tool(SketchMode.Tool.LINE)
	check(sm.sketch.entity_ids().size() == 0, "no entity after switching away")
	sm.set_tool(SketchMode.Tool.ARC)
	check(sm.sketch.entity_ids().size() == 0, "no entity after switching back to arc")
	check(sm._tool_points.is_empty(), "tool points cleared on switch")
	sm.cancel()


func test_fillet_selected(main) -> void:
	print("- fillet_selected on perpendicular L")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)

	var la: String = sm.sketch.add_line(0, 0, 10, 0)
	var lb: String = sm.sketch.add_line(10, 0, 10, 10)
	var n_before: int = sm.sketch.entity_ids().size()
	sm._ensure_click_targets()._set_selected([la, lb])

	var arc_id: String = sm.fillet_selected(2.0)
	check(arc_id != "", "fillet_selected returned non-empty arc id")
	check(sm.sketch.entity_ids().size() == n_before + 1, "fillet grew entity count by 1")
	var info: Dictionary = sm.sketch.entity_info(arc_id)
	check(info.get("type", "") == "arc", "fillet entity is an arc")
	check(absf(info["radius"] - 2.0) < 1e-4, "fillet arc radius is 2")
	sm.cancel()


func test_offset_selected_circle(main) -> void:
	print("- offset_selected on a circle")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)

	var cid: String = sm.sketch.add_circle(0, 0, 10)
	var n_before: int = sm.sketch.entity_ids().size()
	sm._ensure_click_targets()._set_selected([cid])

	var dist := 3.0
	var new_ids: Array = sm.offset_selected(dist)
	check(new_ids.size() == 1, "offset_selected returned 1 new id")
	check(sm.sketch.entity_ids().size() == n_before + 1, "offset grew entity count by 1")
	var info: Dictionary = sm.sketch.entity_info(new_ids[0])
	check(info.get("type", "") == "circle", "offset entity is a circle")
	check(absf(info["radius"] - (10.0 + dist)) < 1e-4,
		"offset circle radius differs by distance (%.6f)" % info["radius"])
	sm.cancel()


func test_offset_line_chain(main) -> void:
	print("- offset click expands a closed line loop")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.sketch.add_line(-10, -10, 10, -10)
	sm.sketch.add_line(10, -10, 10, 10)
	sm.sketch.add_line(10, 10, -10, 10)
	sm.sketch.add_line(-10, 10, -10, -10)
	var n_before: int = sm.sketch.entity_ids().size()
	check(n_before == 4, "four source lines")
	sm.offset_ui.distance = 2.0
	sm.offset_ui.reverse = false
	sm.set_tool(SketchMode.Tool.OFFSET)
	sm.click(Vector2(0, -10))
	check(sm.sketch.entity_ids().size() == n_before + 4, "offset added four parallels")
	sm.cancel()


func test_construction_binding() -> void:
	print("- SxSketch set_construction / is_construction round-trip")
	var sk := SxSketch.new()
	var lid: String = sk.add_line(0, 0, 10, 0)
	var cid: String = sk.add_circle(0, 0, 5)
	check(not sk.is_construction(lid), "line not construction by default")
	check(not sk.is_construction(cid), "circle not construction by default")
	sk.set_construction(lid, true)
	check(sk.is_construction(lid), "line is_construction after set true")
	check(not sk.is_construction(cid), "circle unchanged when sibling toggled")
	check(sk.entity_info(lid).get("construction", false) == true,
		"entity_info.construction reflects flag")
	sk.set_construction(lid, false)
	check(not sk.is_construction(lid), "line is_construction after set false")


func test_toggle_construction_selected(main) -> void:
	print("- toggle_construction_selected flips selected entities")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)
	var a: String = sm.sketch.add_line(0, 0, 5, 0)
	var b: String = sm.sketch.add_line(0, 5, 5, 5)
	sm._ensure_click_targets()._set_selected([a, b])
	check(not sm.sketch.is_construction(a), "a not construction before toggle")
	check(not sm.sketch.is_construction(b), "b not construction before toggle")
	sm.toggle_construction_selected()
	check(sm.sketch.is_construction(a), "a construction after first toggle")
	check(sm.sketch.is_construction(b), "b construction after first toggle")
	sm.toggle_construction_selected()
	check(not sm.sketch.is_construction(a), "a cleared after second toggle")
	check(not sm.sketch.is_construction(b), "b cleared after second toggle")
	sm.cancel()


func test_pick_prefers_profile_on_construction(main) -> void:
	print("- pick prefers a profile line coincident with a construction CL")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)
	var cl: String = sm.sketch.add_line(0, 0, 40, 0)
	sm.sketch.set_construction(cl, true)
	var prof: String = sm.sketch.add_line(0, 0, 40, 0)
	var hit := sm._ensure_click_targets()._nearest_entity_at(Vector2(20, 0))
	check(hit == prof, "profile wins on coincident construction (got %s)" % hit)
	sm.cancel()


func test_toggle_section(main) -> void:
	print("- toggle_section flips section_enabled")
	var view: DocumentView = main.view
	var vi: ViewportInteraction = main.interaction
	view.clear_selection()
	if view.section_enabled:
		view.clear_section_plane()
	var body: String = view.insert_primitive("box", Vector3(50, 50, 0))
	check(body != "", "box inserted for section test")
	check(not view.section_enabled, "section off before toggle")
	vi.toggle_section()
	check(view.section_enabled, "section_enabled true after first toggle")
	vi.toggle_section()
	check(not view.section_enabled, "section_enabled false after second toggle")


func test_snap_endpoint(main) -> void:
	print("- snap to existing line endpoint")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_snap(true)
	sm.set_tool(SketchMode.Tool.LINE)
	var a := Vector2(0, 0)
	var b := Vector2(40, 0)
	sm.click(a)
	sm.click(b)
	sm.end_chain()
	# Start a second line near the first line's end endpoint (within SNAP_RADIUS 1.25).
	var near_end := b + Vector2(0.8, 0.6)
	sm.click(near_end)
	sm.click(Vector2(40, 30))
	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 2, "endpoint snap: two lines created")
	var info: Dictionary = sm.sketch.entity_info(ids[1])
	check(info["start"].distance_to(b) < 1e-6,
		"second line start snaps to first line endpoint")
	# ~2 mm away must not snap (radius is 1.25).
	sm.end_chain()
	var far := b + Vector2(2.0, 0.0)
	check(sm.snap_point(far).distance_to(far) < 1e-9,
		"point 2 mm from endpoint does not snap")
	sm.cancel()


func test_snap_midpoint(main) -> void:
	print("- snap to line midpoint")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_snap(true)
	sm.set_tool(SketchMode.Tool.LINE)
	sm.sketch.add_line(0, 0, 20, 0)
	var mid := Vector2(10, 0)
	var near_mid := mid + Vector2(0.5, 0.8)
	var snapped: Vector2 = sm.snap_point(near_mid)
	check(snapped.distance_to(mid) < 1e-6, "snap_point hits exact midpoint")
	sm.click(near_mid)
	sm.click(Vector2(10, 25))
	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 2, "midpoint snap: line from midpoint created")
	var info: Dictionary = sm.sketch.entity_info(ids[1])
	check(info["start"].distance_to(mid) < 1e-6, "new line starts at midpoint")
	sm.cancel()


func test_snap_circle_center(main) -> void:
	print("- snap to circle center")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_snap(true)
	sm.set_tool(SketchMode.Tool.LINE)
	var center := Vector2(15, 15)
	sm.sketch.add_circle(center.x, center.y, 10.0)
	var near_c := center + Vector2(0.7, -0.5)
	var snapped: Vector2 = sm.snap_point(near_c)
	check(snapped.distance_to(center) < 1e-6, "snap_point hits circle center")
	sm.click(near_c)
	sm.click(Vector2(40, 15))
	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 2, "center snap: circle + line")
	var line_info: Dictionary = {}
	for id in ids:
		var info: Dictionary = sm.sketch.entity_info(id)
		if info.get("type", "") == "line":
			line_info = info
			break
	check(not line_info.is_empty(), "found line after center snap click")
	check(line_info["start"].distance_to(center) < 1e-6, "line starts at circle center")
	sm.cancel()


func test_snap_axis_horizontal(main) -> void:
	print("- snap axis: almost-horizontal second click")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_snap(true)
	sm.set_tool(SketchMode.Tool.LINE)
	var p0 := Vector2(0, 10)
	sm.click(p0)
	# y offset within SNAP_RADIUS (1.25) → should snap to same y (exact horizontal)
	sm.click(Vector2(50, 10 + 0.9))
	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 1, "axis snap created one line")
	var info: Dictionary = sm.sketch.entity_info(ids[0])
	check(absf(info["start"].y - info["end"].y) < 1e-6, "line is exactly horizontal")
	check(absf(info["end"].y - p0.y) < 1e-6, "end y matches first point y")
	check(absf(info["end"].x - 50.0) < 1e-6, "end x kept (not snapped away)")
	sm.cancel()


func test_snap_perpendicular(main) -> void:
	print("- snap perpendicular to previous diagonal segment")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_snap(true)
	sm.set_auto_close(false)
	sm.set_tool(SketchMode.Tool.LINE)
	# Diagonal first segment (45°).
	sm.click(Vector2(0, 0))
	sm.click(Vector2(30, 30))
	# Cursor nearly perpendicular to previous (perp to (1,1) is (-1,1)).
	var last := Vector2(30, 30)
	var perp_dir := Vector2(-1, 1).normalized()
	var along_err := Vector2(1, 1).normalized() * 0.8  # within SNAP_RADIUS
	var near_perp: Vector2 = last + perp_dir * 40.0 + along_err
	var snapped: Vector2 = sm.snap_point(near_perp)
	var got := snapped - last
	check(absf(Vector2(1, 1).normalized().dot(got.normalized())) < 0.05,
		"snap_point is perpendicular to previous segment")
	sm.click(near_perp)
	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 2, "perpendicular snap created second line")
	var info: Dictionary = sm.sketch.entity_info(ids[1])
	var d: Vector2 = info["end"] - info["start"]
	var prev := Vector2(30, 30)
	check(absf(prev.normalized().dot(d.normalized())) < 0.05,
		"committed second line is perpendicular")
	sm.cancel()


func test_snap_disabled(main) -> void:
	print("- set_snap(false) passes raw positions")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.sketch.add_line(0, 0, 40, 0)
	sm.set_snap(false)
	var raw := Vector2(40 + 0.8, 0.6)
	var out: Vector2 = sm.snap_point(raw)
	check(out.distance_to(raw) < 1e-9, "snap_point returns raw when disabled")
	sm.click(raw)
	sm.click(Vector2(40, 30))
	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 2, "disabled snap: two lines")
	var info: Dictionary = sm.sketch.entity_info(ids[1])
	check(info["start"].distance_to(raw) < 1e-6, "new line start stays at raw click")
	check(info["start"].distance_to(Vector2(40, 0)) > 1e-3, "did not snap to endpoint")
	sm.set_snap(true)
	sm.cancel()


func test_auto_close_line_chain(main) -> void:
	print("- auto-close adds closing segment on end_chain")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_snap(false)
	sm.set_auto_close(true)
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(20, 0))
	sm.click(Vector2(20, 15))
	# Open U — three points / two segments.
	check(sm.sketch.entity_ids().size() == 2, "two segments before close")
	sm.end_chain()
	check(sm.sketch.entity_ids().size() == 3, "auto-close added third segment")
	check(SketchMode.profile_is_closed(sm.sketch), "closed triangle profile")
	# Toggle off: leave open.
	sm.cancel()
	main._start_sketch()
	sm.set_snap(false)
	sm.set_auto_close(false)
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(10, 0))
	sm.click(Vector2(10, 8))
	sm.end_chain()
	check(sm.sketch.entity_ids().size() == 2, "auto-close off leaves chain open")
	check(not SketchMode.profile_is_closed(sm.sketch), "open chain is not closed")
	sm.set_auto_close(true)
	sm.cancel()


func test_esc_ends_line_chain(main) -> void:
	print("- Esc ends open line chain without discarding sketch")
	var sm: SketchMode = main.sketch_mode
	var ix: ViewportInteraction = main.interaction
	main.view.clear_selection()
	main._start_sketch()
	sm.set_snap(false)
	sm.set_auto_close(true)
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.click(Vector2(12, 0))
	sm.click(Vector2(12, 9))
	check(sm.has_open_chain(), "chain open before Esc")
	check(sm.sketch.entity_ids().size() == 2, "two segments before Esc")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	ix._input(esc)
	check(sm.active, "Esc ended chain, sketch still active")
	check(not sm.has_open_chain(), "chain cleared after Esc")
	check(sm.sketch.entity_ids().size() == 3, "auto-close ran on Esc end")
	check(main.sketch_chrome.done_button() != null, "Done chip exists on finish bar")
	sm.cancel()


func test_profile_is_closed() -> void:
	print("- profile_is_closed helper")
	var open_sk := SxSketch.new()
	open_sk.add_line(0, 0, 10, 0)
	open_sk.add_line(10, 0, 10, 8)
	check(not SketchMode.profile_is_closed(open_sk), "open L is not closed")
	var closed_sk := SxSketch.new()
	closed_sk.add_line(0, 0, 10, 0)
	closed_sk.add_line(10, 0, 10, 8)
	closed_sk.add_line(10, 8, 0, 0)
	check(SketchMode.profile_is_closed(closed_sk), "triangle is closed")
	var circ := SxSketch.new()
	circ.add_circle(0, 0, 5)
	check(SketchMode.profile_is_closed(circ), "circle is closed")
	var rect := SxSketch.new()
	rect.add_line(0, 0, 20, 0)
	rect.add_line(20, 0, 20, 10)
	rect.add_line(20, 10, 0, 10)
	rect.add_line(0, 10, 0, 0)
	check(SketchMode.profile_is_closed(rect), "rectangle is closed")


func _dimension_label_texts(sm: SketchMode) -> Array[String]:
	var texts: Array[String] = []
	if sm._dimension_labels == null:
		return texts
	for child in sm._dimension_labels.get_children():
		if child is Label3D:
			texts.append((child as Label3D).text)
	return texts


func test_dimension_distance_label(main) -> void:
	print("- distance dimension creates Label3D")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)
	var lid: String = sm.sketch.add_line(0, 0, 40, 0)
	sm._ensure_click_targets()._set_selected([lid])
	check(sm.constrain("distance", 50.0) == "success", "distance constraint solves")
	check(sm.dimensions.size() == 1, "dimensions array has one entry")
	check(sm.dimensions[0]["type"] == "distance", "stored type is distance")
	var texts := _dimension_label_texts(sm)
	check(texts.size() == 1, "one Label3D under dimension labels")
	var expected := sm._ensure_dimension_values()._format_dimension(50.0)
	check(texts[0] == expected, "distance label text is '%s' (got '%s')" % [expected, texts[0]])
	sm.cancel()


func test_dimension_radius_label(main) -> void:
	print("- radius dimension creates Label3D")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)
	var cid: String = sm.sketch.add_circle(0, 0, 10)
	sm._ensure_click_targets()._set_selected([cid])
	check(sm.constrain("radius", 15.0) == "success", "radius constraint solves")
	check(sm.dimensions.size() == 1, "dimensions array has one radius entry")
	var texts := _dimension_label_texts(sm)
	check(texts.size() == 1, "one Label3D for radius dimension")
	var expected := sm._ensure_dimension_values()._format_dimension(15.0)
	check(texts[0] == expected, "radius label text is '%s' (got '%s')" % [expected, texts[0]])
	sm.cancel()


func test_dimension_diameter_label(main) -> void:
	print("- diameter dimension is the callout and the stored size")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)
	var cid: String = sm.sketch.add_circle(0, 0, 10)
	sm._ensure_click_targets()._set_selected([cid])
	check(sm.constrain("diameter", 20.0) == "success", "diameter constraint solves")
	var texts := _dimension_label_texts(sm)
	check(texts.size() == 1, "one Label3D for diameter dimension")
	var expected := "Ø" + sm._ensure_dimension_values()._format_dimension(20.0)
	check(texts[0] == expected, "diameter label is '%s' (got '%s')" % [expected, texts[0]])
	var solved: Dictionary = sm.sketch.entity_info(cid)
	check(absf(float(solved.get("radius", 0.0)) - 10.0) <= 0.05,
			"diameter 20 is radius 10 (got %s)" % str(solved.get("radius", "")))
	check(sm.set_dimension_value(0, 30.0) != "failed", "diameter edit commits")
	var after: Dictionary = sm.sketch.entity_info(cid)
	check(absf(float(after.get("radius", 0.0)) - 15.0) <= 0.05,
			"typed diameter 30 stores radius 15 (got %s)" % str(after.get("radius", "")))
	sm.cancel()


func test_dimensions_visible_toggle(main) -> void:
	print("- set_dimensions_visible hides label container")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)
	var lid: String = sm.sketch.add_line(0, 0, 20, 0)
	sm._ensure_click_targets()._set_selected([lid])
	sm.constrain("distance", 25.0)
	check(sm._dimension_labels.visible, "dimension labels visible by default")
	sm.set_dimensions_visible(false)
	check(not sm.dimensions_visible, "dimensions_visible flag false")
	check(not sm._dimension_labels.visible, "label container hidden")
	sm.set_dimensions_visible(true)
	check(sm._dimension_labels.visible, "label container shown again")
	sm.cancel()


func test_dimension_labels_cleared_on_exit(main) -> void:
	print("- leaving sketch mode frees dimension labels")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.SELECT)
	var lid: String = sm.sketch.add_line(0, 0, 30, 0)
	sm._ensure_click_targets()._set_selected([lid])
	sm.constrain("distance", 30.0)
	check(_dimension_label_texts(sm).size() == 1, "label present before exit")
	check(sm.dimensions.size() == 1, "dimensions stored before exit")
	sm.cancel()
	check(sm.dimensions.is_empty(), "dimensions cleared on cancel")
	check(sm._dimension_labels.get_child_count() == 0, "label nodes freed on cancel")


func test_trim_end_segment(main) -> void:
	print("- TRIM end-segment shortens line at cross")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	var h: String = sm.sketch.add_line(0, 0, 10, 0)
	sm.sketch.add_line(5, -5, 5, 5)
	var n_before: int = sm.sketch.entity_ids().size()
	sm.set_tool(SketchMode.Tool.TRIM)
	sm.click(Vector2(8, 0))
	check(sm.sketch.entity_ids().size() == n_before, "end trim: entity count unchanged")
	check(not sm.sketch.entity_info(h).is_empty(), "end trim: original line id kept")
	var info: Dictionary = sm.sketch.entity_info(h)
	check(info["start"].distance_to(Vector2(0, 0)) < 1e-6, "end trim: start unchanged")
	check(info["end"].distance_to(Vector2(5, 0)) < 1e-6,
		"end trim: end moved to intersection")
	sm.cancel()


func test_trim_interior_split(main) -> void:
	print("- TRIM interior between two crossers splits line")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	var h: String = sm.sketch.add_line(0, 0, 10, 0)
	sm.sketch.add_line(3, -2, 3, 2)
	sm.sketch.add_line(7, -2, 7, 2)
	var n_before: int = sm.sketch.entity_ids().size()
	sm.set_tool(SketchMode.Tool.TRIM)
	sm.click(Vector2(5, 0))
	check(sm.sketch.entity_ids().size() == n_before + 1,
		"interior trim: entity count +1")
	check(sm.sketch.entity_info(h).is_empty(), "interior trim: original line removed")
	sm.cancel()


func test_trim_empty_space(main) -> void:
	print("- TRIM click on empty space fails without change")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	sm.sketch.add_line(0, 0, 10, 0)
	sm.sketch.add_line(5, -5, 5, 5)
	var n_before: int = sm.sketch.entity_ids().size()
	var ids_before: PackedStringArray = sm.sketch.entity_ids()
	sm.set_tool(SketchMode.Tool.TRIM)
	var ok: bool = sm.trim_at(Vector2(100, 100))
	check(not ok, "empty-space trim returns false")
	check(sm.sketch.entity_ids().size() == n_before, "empty-space trim: count unchanged")
	var ids_after: PackedStringArray = sm.sketch.entity_ids()
	var same := ids_before.size() == ids_after.size()
	if same:
		for i in range(ids_before.size()):
			if ids_before[i] != ids_after[i]:
				same = false
				break
	check(same, "empty-space trim: entity ids unchanged")
	sm.cancel()


func test_trim_prunes_dimension_label(main) -> void:
	print("- TRIM interior replaces line and prunes its dimension label")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	main._start_sketch()
	var h: String = sm.sketch.add_line(0, 0, 10, 0)
	sm.sketch.add_line(3, -2, 3, 2)
	sm.sketch.add_line(7, -2, 7, 2)
	# 06012ca (#154) rebuilds labels from kernel constraints. A record with
	# no cid is dropped on redraw, so the dimension has to be a real one.
	sm.set_tool(SketchMode.Tool.SELECT)
	sm._ensure_click_targets()._set_selected([h])
	check(sm.constrain("distance", 10.0) == "success", "distance constraint solves")
	check(sm.dimensions.size() == 1, "dimension stored before trim")
	check(_dimension_label_texts(sm).size() == 1, "label present before trim")
	sm.set_tool(SketchMode.Tool.TRIM)
	# Headless SceneTree viewports are 64×64. The #164 label hit pad is 8 px,
	# which covers this 10 mm line there, so the click opens the editor
	# instead of trimming. At a real window size the pad does not.
	root.size = Vector2i(1280, 800)
	sm.click(Vector2(5, 0))
	check(sm.sketch.entity_info(h).is_empty(), "replaced line gone after interior trim")
	check(sm.dimensions.is_empty(), "orphan dimension pruned from array")
	check(_dimension_label_texts(sm).size() == 0, "dimension label no longer shown")
	sm.cancel()


func test_typed_length_line(main) -> void:
	print("- typed length locks line segment distance")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	if sm.active:
		sm.cancel()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.hover(Vector2(30, 0))
	check(sm.has_single_dof_preview(), "line rubber-band is single-DOF")
	check(absf(sm.preview_distance() - 30.0) < 1e-4, "mouse sets preview distance")
	check(sm.commit_at_length(12.5), "commit_at_length succeeds")
	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 1, "typed length created one line")
	var info: Dictionary = sm.sketch.entity_info(ids[0])
	var a: Vector2 = info["start"]
	var b: Vector2 = info["end"]
	check(absf(a.distance_to(b) - 12.5) < 1e-4, "line length is typed 12.5")
	check(absf(b.y) < 1e-4, "direction followed mouse (horizontal)")
	sm.cancel()


func test_typed_radius_circle(main) -> void:
	print("- typed radius locks center-circle")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	if sm.active:
		sm.cancel()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.CIRCLE)
	sm.click(Vector2(0, 0))
	sm.hover(Vector2(8, 0))
	check(sm.has_single_dof_preview(), "circle radius step is single-DOF")
	sm.set_length_override(7.0)
	check(absf(sm.effective_hover().distance_to(Vector2(0, 0)) - 7.0) < 1e-4,
		"override locks radius while mouse steers")
	sm.hover(Vector2(0, 20))
	check(absf(sm.effective_hover().x) < 1e-4, "direction follows mouse after override")
	check(absf(sm.effective_hover().y - 7.0) < 1e-4, "radius stays at override")
	check(sm.commit_at_length(7.0), "commit typed radius")
	var ids: PackedStringArray = sm.sketch.entity_ids()
	check(ids.size() == 1, "circle created")
	var info: Dictionary = sm.sketch.entity_info(ids[0])
	check(info.get("type", "") == "circle", "entity is circle")
	check(absf(info["radius"] - 7.0) < 1e-4, "circle radius is typed 7")
	sm.cancel()


func test_typed_radius_three_point_arc(main) -> void:
	print("- typed radius locks three-point arc")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	if sm.active:
		sm.cancel()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.ARC)
	sm.set_tool_variant("three_point")
	sm.click(Vector2(0.0, 10.0))
	sm.click(Vector2(8.0, 0.0))
	sm.hover(Vector2(0.0, -10.0))
	check(sm.has_single_dof_preview(), "3-point bulge step is single-DOF")
	check(sm.commit_at_length(15.0), "commit typed 3-point radius")
	var arcs: Array[String] = []
	for id in sm.sketch.entity_ids():
		if str(sm.sketch.entity_info(id).get("type", "")) == "arc":
			arcs.append(str(id))
	check(arcs.size() == 1, "3-point created one arc")
	var info: Dictionary = sm.sketch.entity_info(arcs[0])
	check(info.get("type", "") == "arc", "entity is arc")
	check(absf(float(info["radius"]) - 15.0) < 1e-3, "typed 3-point radius 15 (got %.4f)" % float(info["radius"]))
	sm.cancel()


func test_three_point_typed_radius_dim(main) -> void:
	print("- 3-point radius dim drives R after a jittered bulge click")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	if sm.active:
		sm.cancel()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(-10.0, 12.5))
	sm.click(Vector2(10.0, 12.5))
	sm.click(Vector2(-10.0, -12.5))
	sm.click(Vector2(10.0, -12.5))
	# Rigid inners (walk 7 jaws are already defined). Typing R15 rebuilds
	# the bulge and keeps the clicked ends.
	for id in sm.sketch.entity_ids():
		if str(sm.sketch.entity_info(id).get("type", "")) == "line":
			sm.sketch.add_constraint("fix", [{"entity": id, "role": "self"}], 0.0)
	sm.set_tool(SketchMode.Tool.ARC)
	sm.set_tool_variant("three_point")
	sm.click(Vector2(10.0, 12.5))
	sm.click(Vector2(22.0, 1.0))
	sm.click(Vector2(10.0, -12.5))
	var aid := ""
	for id in sm.sketch.entity_ids():
		if str(sm.sketch.entity_info(id).get("type", "")) == "arc":
			aid = str(id)
	check(aid != "", "3-point arc exists")
	var di := -1
	for i in sm.dimensions.size():
		if str(sm.dimensions[i].get("type", "")) == "radius":
			di = i
	check(di >= 0, "3-point commit created a radius dim")
	var result := sm.set_dimension_value(di, 15.0)
	check(result != "failed", "typed radius 15 solved (got %s)" % result)
	var info: Dictionary = sm.sketch.entity_info(aid)
	check(absf(float(info["radius"]) - 15.0) <= 0.05, "driven radius 15 (got %.4f)" % float(info["radius"]))
	var a: Vector2 = info["start"]
	var b: Vector2 = info["end"]
	var on_hi := absf(a.y - 12.5) <= 0.2 or absf(b.y - 12.5) <= 0.2
	var on_lo := absf(a.y + 12.5) <= 0.2 or absf(b.y + 12.5) <= 0.2
	check(on_hi and on_lo, "ends stayed on the jaw inners (start=%s end=%s)" % [str(a), str(b)])
	var ninety := false
	for dim in sm.dimensions:
		var t := str(dim.get("text", ""))
		if "90" in t and "°" in t:
			ninety = true
	var labels: Array = []
	for dim2 in sm.dimensions:
		labels.append(dim2.get("text"))
	check(not ninety, "typed R15 did not infer 90° (labels %s)" % str(labels))
	sm.cancel()


func test_three_point_typed_radius_stable_thrice(main) -> void:
	print("- typed 3-point R15 is 15.0 in 3 of 3 commits")
	for n in 3:
		var sm: SketchMode = main.sketch_mode
		main.view.clear_selection()
		if sm.active:
			sm.cancel()
		main._start_sketch()
		sm.set_tool(SketchMode.Tool.LINE)
		sm.click(Vector2(-10.0, 12.5))
		sm.click(Vector2(10.0, 12.5))
		sm.click(Vector2(-10.0, -12.5))
		sm.click(Vector2(10.0, -12.5))
		for id in sm.sketch.entity_ids():
			if str(sm.sketch.entity_info(id).get("type", "")) == "line":
				sm.sketch.add_constraint("fix", [{"entity": id, "role": "self"}], 0.0)
		sm.set_tool(SketchMode.Tool.ARC)
		sm.set_tool_variant("three_point")
		sm.click(Vector2(10.0, 12.5))
		sm.click(Vector2(22.0, 1.0))
		sm.click(Vector2(10.0, -12.5))
		var aid := ""
		for id in sm.sketch.entity_ids():
			if str(sm.sketch.entity_info(id).get("type", "")) == "arc":
				aid = str(id)
		check(aid != "", "run %d: 3-point arc exists" % (n + 1))
		var di := -1
		for i in sm.dimensions.size():
			if str(sm.dimensions[i].get("type", "")) == "radius":
				di = i
		check(di >= 0, "run %d: radius dim" % (n + 1))
		var result := sm.set_dimension_value(di, 15.0)
		check(result != "failed", "run %d: typed 15 (got %s)" % [n + 1, result])
		var info: Dictionary = sm.sketch.entity_info(aid)
		check(absf(float(info["radius"]) - 15.0) <= 0.05,
				"run %d: r=15.0 (got %.4f)" % [n + 1, float(info["radius"])])
		sm.cancel()


func test_finish_bar_delete_keeps_sketch(main) -> void:
	print("- FinishBar Delete / Esc do not wipe or exit the sketch")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	if sm.active:
		sm.cancel()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0.0, 0.0))
	sm.click(Vector2(20.0, 0.0))
	var n0: int = sm.sketch.entity_ids().size()
	check(n0 >= 1, "line exists before FinishBar Delete")
	var thin: Control = main.find_child("ThinFeature", true, false)
	check(thin != null, "ThinFeature exists")
	thin.grab_focus()
	var ix = main.interaction
	var ke := InputEventKey.new()
	ke.keycode = KEY_DELETE
	ke.pressed = true
	ix._sketch_input(ke)
	check(sm.active, "sketch still active after FinishBar Delete")
	check(sm.sketch.entity_ids().size() >= n0, "FinishBar Delete did not wipe entities")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	ix._sketch_input(esc)
	check(sm.active, "FinishBar Esc released focus, did not exit sketch")
	sm.cancel()


func test_origin_line_survives_solve(main) -> void:
	print("- origin line stays at (0,0) after solve (DogLeg cannot slide the axis)")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	if sm.active:
		sm.cancel()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0.0, 0.0))
	sm.click(Vector2(0.0, 50.0))
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0.0, 0.0))
	sm.click(Vector2(40.0, 0.0))
	var has_fix := false
	for cid in sm.sketch.constraint_ids():
		if str(sm.sketch.constraint_info(cid).get("type", "")) == "fix":
			has_fix = true
	check(has_fix, "origin Fix exists after the first origin line")
	sm.run_solve()
	var y0 := 99.0
	for id in sm.sketch.entity_ids():
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		y0 = minf(y0, absf((info["start"] as Vector2).y))
		y0 = minf(y0, absf((info["end"] as Vector2).y))
	check(y0 <= 0.5, "a line endpoint stays on y=0 after solve (got %.3f)" % y0)
	sm.cancel()


func test_typed_angle_beats_inferred_perpendicular(main) -> void:
	print("- typed 17° is not overwritten by inferred perpendicular / H/V")
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	if sm.active:
		sm.cancel()
	main._start_sketch()
	sm.set_snap(true)
	sm.infer_enabled = true
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(-40.0, 0.0))
	sm.click(Vector2(80.0, 0.0))
	sm.end_chain()
	var x_id := str(sm.sketch.entity_ids()[0])
	sm.set_tool(SketchMode.Tool.LINE)
	var ang := deg_to_rad(17.0)
	sm.click(Vector2(-50.0 * cos(ang), -50.0 * sin(ang)))
	sm.click(Vector2(80.0 * cos(ang), 80.0 * sin(ang)))
	sm.end_chain()
	var slant_id := ""
	for id in sm.sketch.entity_ids():
		if str(id) == x_id:
			continue
		if str(sm.sketch.entity_info(id).get("type", "")) == "line":
			slant_id = str(id)
	check(slant_id != "", "17° construction line exists")
	sm.sketch.set_construction(slant_id, true)
	var cid: String = sm.sketch.add_constraint("angle", [
		{"entity": x_id, "role": "self"},
		{"entity": slant_id, "role": "self"}], ang)
	check(cid != "", "driving 17° angle")
	sm.dimensions.append({
		"type": "angle", "ids": [x_id, slant_id], "value": ang, "cid": cid,
	})
	sm.run_solve()
	# New origin line, nearly horizontal — infer H must not yank the 17°.
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0.0, 0.0))
	sm.click(Vector2(40.0, 0.3))
	sm.end_chain()
	sm.promote_propose("perpendicular")
	sm.run_solve()
	var got := float(sm.sketch.constraint_info(cid).get("value", -1.0))
	check(absf(got - ang) <= deg_to_rad(1.0) or absf(got - 17.0) <= 1.0,
		"typed 17° survived infer (got %s)" % str(got))
	var sinfo: Dictionary = sm.sketch.entity_info(slant_id)
	var d: Vector2 = (sinfo["end"] as Vector2) - (sinfo["start"] as Vector2)
	var deg := absf(rad_to_deg(atan2(d.y, d.x)))
	if deg > 90.0:
		deg = 180.0 - deg
	check(absf(deg - 17.0) <= 2.0, "slant stays ~17° (got %.2f)" % deg)
	sm.cancel()


func test_dim_blank_ignores_mouse_while_editing(main) -> void:
	print("- finish-bar dim blank ignores mouse sync while focused")
	var chrome: SketchContextChrome = main.sketch_chrome
	var sm: SketchMode = main.sketch_mode
	main.view.clear_selection()
	if sm.active:
		sm.cancel()
	main._start_sketch()
	sm.set_tool(SketchMode.Tool.LINE)
	sm.click(Vector2(0, 0))
	sm.hover(Vector2(10, 0))
	chrome.set_dim_value(10.0)
	check(absf(chrome.dim_value() - 10.0) < 1e-4, "blank tracks mouse when idle")
	chrome.focus_dim_for_typing("4")
	check(chrome.dim_is_editing(), "blank is editing after focus")
	chrome.set_dim_value(99.0)
	check(absf(chrome.dim_value() - 4.0) < 1e-4, "mouse sync skipped while typing")
	chrome.release_dim_focus()
	sm.cancel()


const _LEGACY_DIM_ROWS := {
	"single|line|": {
		"form": "line_length", "label_anchor": "mid", "also": "angle_to_horizontal",
	},
	"single|external_line|": {
		"form": "line_length", "label_anchor": "mid", "also": "angle_to_horizontal",
	},
	"single|circle|": {"form": "diameter", "label_anchor": "rim"},
	"single|arc|": {"form": "radius", "label_anchor": "rim"},
	"between|circle_center|circle_center": {"form": "centres", "label_anchor": "mid"},
	"between|circle_center|arc_center": {"form": "centres", "label_anchor": "mid"},
	"between|arc_center|circle_center": {"form": "centres", "label_anchor": "mid"},
	"between|arc_center|arc_center": {"form": "centres", "label_anchor": "mid"},
	"between|circle_center|line": {
		"form": "point_line", "point": "a", "label_anchor": "mid",
	},
	"between|circle_center|external_line": {
		"form": "point_line", "point": "a", "label_anchor": "mid",
	},
	"between|arc_center|line": {
		"form": "point_line", "point": "a", "label_anchor": "mid",
	},
	"between|arc_center|external_line": {
		"form": "point_line", "point": "a", "label_anchor": "mid",
	},
	"between|line|circle_center": {
		"form": "point_line", "point": "b", "label_anchor": "mid",
	},
	"between|external_line|circle_center": {
		"form": "point_line", "point": "b", "label_anchor": "mid",
	},
	"between|line|arc_center": {
		"form": "point_line", "point": "b", "label_anchor": "mid",
	},
	"between|external_line|arc_center": {
		"form": "point_line", "point": "b", "label_anchor": "mid",
	},
	"between|line|line": {"form": "angle", "label_anchor": "vertex"},
	"between|line|external_line": {"form": "angle", "label_anchor": "vertex"},
	"between|external_line|line": {"form": "angle", "label_anchor": "vertex"},
	"between|external_line|external_line": {"form": "angle", "label_anchor": "vertex"},
	"selection|line|line": {"form": "angle", "label_anchor": "vertex"},
	"selection|line|external_line": {"form": "angle", "label_anchor": "vertex"},
	"selection|external_line|line": {"form": "angle", "label_anchor": "vertex"},
	"selection|external_line|external_line": {"form": "angle", "label_anchor": "vertex"},
	"selection|circle|external_line": {
		"form": "point_line", "point": "a", "point_role": "center", "label_anchor": "mid",
	},
	"selection|arc|external_line": {
		"form": "point_line", "point": "a", "point_role": "center", "label_anchor": "mid",
	},
	"selection|external_line|circle": {
		"form": "point_line", "point": "b", "point_role": "center", "label_anchor": "mid",
	},
	"selection|external_line|arc": {
		"form": "point_line", "point": "b", "point_role": "center", "label_anchor": "mid",
	},
}

const _LEGACY_CHANNELS := ["single", "between", "selection"]
const _LEGACY_KINDS := ["line", "external_line", "circle", "arc", "circle_center", "arc_center", ""]


func test_smart_dim_table_matches_legacy() -> void:
	print("- smart dim table matches the legacy intent rows")
	for channel in _LEGACY_CHANNELS:
		for kind_a in _LEGACY_KINDS:
			if kind_a == "":
				continue
			for kind_b in _LEGACY_KINDS:
				_check_legacy_dim(channel, kind_a, kind_b)


func _check_legacy_dim(channel: String, kind_a: String, kind_b: String) -> void:
	var key := "%s|%s|%s" % [channel, kind_a, kind_b]
	var expected: Dictionary = _LEGACY_DIM_ROWS.get(key, {})
	var got := SmartDimTable.resolve(_legacy_channel(channel), _legacy_end(kind_a), _legacy_end(kind_b))
	check(_dim_fields(got) == _dim_fields(expected), "smart dim %s" % key)


func _legacy_channel(name: String) -> SmartDimTable.Channel:
	match name:
		"single":
			return SmartDimTable.Channel.SINGLE
		"between":
			return SmartDimTable.Channel.BETWEEN
		_:
			return SmartDimTable.Channel.SELECTION


func _legacy_end(kind: String) -> SmartDimTable.End:
	match kind:
		"line":
			return SmartDimTable.End.make(SmartDimTable.Kind.LINE, false)
		"external_line":
			return SmartDimTable.End.make(SmartDimTable.Kind.LINE, true)
		"circle":
			return SmartDimTable.End.make(SmartDimTable.Kind.CIRCLE, false)
		"arc":
			return SmartDimTable.End.make(SmartDimTable.Kind.ARC, false)
		"circle_center":
			return SmartDimTable.End.make(SmartDimTable.Kind.CIRCLE_CENTER, false)
		"arc_center":
			return SmartDimTable.End.make(SmartDimTable.Kind.ARC_CENTER, false)
		_:
			return null


func _dim_fields(row: Dictionary) -> Array:
	return [
		str(row.get("form", "")),
		str(row.get("point", "")),
		str(row.get("point_role", "")),
		str(row.get("label_anchor", "")),
		str(row.get("also", "")),
	]

