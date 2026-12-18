# Validation of film_pipeline end state (kernel + check_rung08 final).
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const FilmHarness = preload("res://tests/lib/film_harness.gd")
const SxChecker = preload("res://tests/lib/sx_checker.gd")


func _init() -> void:
	print("film pipeline")
	FilmUI.reset_fail_count()
	var written: Dictionary = PipelineFixture.write_fixtures()
	check(not written.is_empty(), "write nut/pipe/wrench fixtures")
	if written.is_empty():
		finish()
		return
	var entry := FilmHarness.manifest_entry("pipeline")
	check(not entry.is_empty(), "pipeline is in the movie manifest")
	if entry.is_empty():
		finish()
		return
	check(bool(entry.get("enabled", false)), "pipeline is enabled")
	check(not entry.has("website") or not bool((entry.get("website", {}) as Dictionary).get("home", false)),
			"pipeline is not featured on the homepage")
	var ctx := await FilmHarness.boot(self, Vector2i(1600, 900))
	var film: Object = FilmHarness.load_film(entry)
	check(film != null, "load film_pipeline.gd")
	if film == null:
		finish()
		return
	await film.run_film(ctx)
	check(FilmUI.fail_count == 0, "FilmUI.fail_count == 0 (got %d)" % FilmUI.fail_count)
	var doc: SxDocument = ctx.view.doc
	check(str(doc.kind()) == "assembly", "kind is assembly (got %s)" % doc.kind())
	var kinds: Dictionary = PipelineFixture.classify(doc)
	check(kinds["pipe"].size() == 2 and kinds["nut"].size() == 16
			and kinds["pin"].size() == 8 and kinds["wrench"].size() == 1,
			"counts 2/16/8/1 (pipe %d nut %d pin %d wrench %d)" % [
				kinds["pipe"].size(), kinds["nut"].size(), kinds["pin"].size(),
				kinds["wrench"].size()])
	check(str(doc.last_graph_error()) == "", "last_graph_error empty (got %s)" % doc.last_graph_error())
	if kinds["pipe"].size() != 2:
		finish()
		return
	var json_path := PipelineFixture.out_dir().path_join("film-pipeline-final.json")
	PipelineFixture.write_sidecar(doc, kinds, json_path)
	var result := SxChecker.run("rung08", ["final", json_path])
	var code := int(result["code"])
	var text := str(result["text"])
	check(code == 0, "check_rung08.py final exit %d\n%s" % [code, text])
	check(text.contains("10/10 passed"), "checker output contains 10/10 passed")
	finish()
