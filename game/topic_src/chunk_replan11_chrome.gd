# SOURCE: run_rung01_replan11_chrome.gd
# Rung 1 replan 11 WP7 — Centerline chips stack under the Contours row.
# Run: tools/godot/godot --headless --path game --script tests/run_rung01_replan11_chrome.gd
extends "res://tests/lib/topic_chunk.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)



func run_chunk() -> void:
	print("rung01 replan11 WP7 chrome stack")
	FilmUI.reset_fail_count()
	await test_centerline_clears_contours()
	pass  # topic runner finishes
func test_centerline_clears_contours() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	suite.root.add_child(main)
	await suite.process_frame
	await suite.process_frame
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = suite
	await FilmUI.ensure_test_viewport(ctx, ROOT_SIZE)
	await FilmUI.enter_sketch(ctx)
	var sm: SketchMode = main.sketch_mode
	sm.sketch.add_circle(0.0, 0.0, 10.0)
	sm.sketch.add_circle(50.0, 0.0, 10.0)
	var chrome: SketchContextChrome = main.sketch_chrome
	chrome.refresh_contours(sm.sketch)
	await FilmUI.select_sketch_tool(ctx, sm, SketchMode.Tool.LINE)
	await suite.process_frame
	await suite.process_frame
	var contour: Control = chrome._contour_bar
	var variant: Control = chrome._variant_bar
	var cr := contour.get_global_rect()
	var vr := variant.get_global_rect()
	check(suite.root.size == ROOT_SIZE, "root is 1280×800 (got %s)" % str(suite.root.size))
	check(contour.visible, "contour bar is visible")
	check(variant.visible, "variant bar is visible")
	check(cr.size.y >= 20.0 and vr.size.y >= 20.0,
			"both bars have height >= 20 (contour %.1f variant %.1f)" % [cr.size.y, vr.size.y])
	check(not cr.intersects(vr),
			"contour and variant global rects do not intersect (contour %s variant %s)" % [str(cr), str(vr)])
	check(variant.global_position.y > contour.global_position.y + contour.size.y - 1.0,
			"variant bar is strictly below the contour bar (contour y=%.1f h=%.1f variant y=%.1f)" % [
				contour.global_position.y, contour.size.y, variant.global_position.y])
	main.queue_free()
	await suite.process_frame
	await suite.process_frame
