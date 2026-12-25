extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("interference panel + fit-check")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	await _run()
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	var bus: CommandBus = ctx.main._ensure_command_bus()
	check(bus.has_command("asm.interference"), "asm.interference")
	check(bus.has_command("asm.fit_check_view"), "asm.fit_check_view")
	check(bus.has_command("asm.clearance"), "asm.clearance")
	check(bus.has_command("asm.sweep"), "asm.sweep")
	check(bus.has_command("asm.coupler"), "asm.coupler")
	check(bus.has_command("asm.as_built_joint"), "asm.as_built_joint")
	var ui = ctx.main.get_node_or_null("UI")
	var panel = ui.find_child("InterferencePanel", true, false) if ui != null else null
	check(panel != null, "InterferencePanel")
	var empty := bus.run("asm.interference", {})
	check(bool(empty.get("ok", false)), "interference on empty doc")
	var fit := bus.run("asm.fit_check_view", {})
	check(not bool(fit.get("ok", true)), "fit empty refuses")
	var cpl := bus.run("asm.coupler", {"driver": "", "driven": ""})
	check(not bool(cpl.get("ok", true)), "coupler incomplete")
	check(str(cpl.get("code", "")) == "coupler.incomplete", "coupler.incomplete")
	ctx.main.queue_free()
	await process_frame
