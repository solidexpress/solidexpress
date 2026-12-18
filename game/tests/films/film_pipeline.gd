extends RefCounted
## Pipeline assembly: File New Assembly, Insert nut/pipe/wrench, in-context pin,
## copies 2/16/8/1, concentric + coincident + tangent mates.
## FilmUI, FilmSteps, PipelineFixture, SxInput. A missing control fails the film.

const FilmUI = preload("res://tests/lib/film_ui.gd")
const FilmSteps = preload("res://tests/lib/film_steps.gd")


func run_film(ctx: FilmContext) -> void:
	await FilmUI.ensure_test_viewport(ctx, Vector2i(1600, 900))
	await ctx.movie_toast("A pipeline assembly: two pipes, 16 nuts, 8 pins, one wrench", 2.0)

	await ctx.beat("File → New Assembly", 0.4)
	await PipelineFixture.new_assembly(ctx)
	if not _ok():
		return
	if str(ctx.view.doc.kind()) != "assembly":
		FilmUI._fail("New Assembly did not set kind=assembly")
		return

	await ctx.beat("Insert Components: nut, pipe, wrench", 0.4)
	var files: Dictionary = PipelineFixture.files
	if files.is_empty():
		files = PipelineFixture.write_fixtures()
	if files.is_empty():
		FilmUI._fail("pipeline fixtures missing (validation writes them first)")
		return
	await PipelineFixture.insert_sxp(ctx, str(files["nut"]), "nut")
	if not _ok():
		return
	await PipelineFixture.insert_sxp(ctx, str(files["pipe"]), "pipe")
	if not _ok():
		return
	await PipelineFixture.insert_sxp(ctx, str(files["wrench"]), "wrench")
	if not _ok():
		return

	await ctx.beat("Insert → New Part, Front, R10–Ø10×35–R10, Revolve 360", 0.4)
	await PipelineFixture.insert_new_part(ctx)
	if not _ok():
		return
	await PipelineFixture.click_front_datum(ctx)
	if not _ok():
		return
	var sm: SketchMode = ctx.main.sketch_mode
	if sm == null or not sm.active:
		FilmUI._fail("Front sketch did not start")
		return
	await PipelineFixture.draw_pin_profile(ctx)
	if not _ok():
		return
	await PipelineFixture.revolve_pin(ctx)
	if not _ok():
		return
	await PipelineFixture.end_edit_component(ctx)
	if not _ok():
		return

	var kinds: Dictionary = PipelineFixture.classify(ctx.view.doc)
	if kinds["pipe"].size() != 1 or kinds["nut"].size() != 1 \
			or kinds["pin"].size() != 1 or kinds["wrench"].size() != 1:
		FilmUI._fail("one of each after insert+pin (pipe %d nut %d pin %d wrench %d)" % [
			kinds["pipe"].size(), kinds["nut"].size(), kinds["pin"].size(),
			kinds["wrench"].size()])
		return

	await ctx.beat("Ctrl+C / Ctrl+V to 2 pipes, 16 nuts, 8 pins", 0.4)
	await PipelineFixture.copy_extra(ctx, str(kinds["pipe"][0]), 1)
	if not _ok():
		return
	await PipelineFixture.copy_extra(ctx, str(kinds["nut"][0]), 15)
	if not _ok():
		return
	await PipelineFixture.copy_extra(ctx, str(kinds["pin"][0]), 7)
	if not _ok():
		return
	kinds = PipelineFixture.classify(ctx.view.doc)
	if kinds["pipe"].size() != 2 or kinds["nut"].size() != 16 \
			or kinds["pin"].size() != 8 or kinds["wrench"].size() != 1:
		FilmUI._fail("counts 2/16/8/1 (pipe %d nut %d pin %d wrench %d)" % [
			kinds["pipe"].size(), kinds["nut"].size(), kinds["pin"].size(),
			kinds["wrench"].size()])
		return

	await ctx.beat("Concentric bores, coincident flanges, concentric +Y holes", 0.4)
	await PipelineFixture.mate_pipes(ctx, kinds)
	if not _ok():
		return

	await ctx.beat("Eight pins and sixteen nuts on the centre joint", 0.4)
	await PipelineFixture.mate_bolts(ctx, kinds)
	if not _ok():
		return

	await ctx.beat("Wrench: coincident flange, coincident jaw, tangent head", 0.4)
	await PipelineFixture.mate_wrench(ctx, kinds)
	if not _ok():
		return

	if ctx.camera != null:
		await ctx.camera.showcase_smooth(1.4, 80.0)


func _ok() -> bool:
	return FilmUI.fail_count == 0
