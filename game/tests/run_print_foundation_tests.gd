# F10 print foundation: CommandBus fit/material/checks + chrome.
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")


func _init() -> void:
	print("print foundation F10")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var ctx := FilmContext.new()
	ctx.main = main
	ctx.view = main.view
	ctx.tree = self
	ctx.clock = FilmClock.new()
	FilmUI.ensure_test_viewport(ctx)

	var bus: CommandBus = main._ensure_command_bus()
	check(bus != null, "CommandBus")
	check(bus.has_command("print.get_fit_profile"), "print.get_fit_profile")
	check(bus.has_command("material.list"), "material.list")
	check(bus.has_command("export.threemf"), "export.threemf")

	main.view.new_document()
	main.view.doc.add_box(20, 20, 20, Vector3.ZERO)
	await ctx.after_regen()
	var listed: Dictionary = bus.run("print.list_fit_profiles")
	check(bool(listed.get("ok", false)), "list fit ok")
	var mats: Dictionary = bus.run("material.list")
	check(bool(mats.get("ok", false)), "material.list ok")
	var got: Dictionary = bus.run("material.get", {"id": "PETG"})
	check(bool(got.get("ok", false)), "material.get PETG")
	var over: Dictionary = bus.run("print.check_overhangs", {"threshold_deg": 45})
	check(bool(over.get("ok", false)), "overhangs ok")
	check(over.has("support_area_pct"), "support_area_pct")
	var walls: Dictionary = bus.run("print.check_min_wall", {"min_wall_mm": 1.2})
	check(bool(walls.get("ok", false)), "min wall ok")
	var beds: Dictionary = bus.run("print.detect_bed_faces")
	check(bool(beds.get("ok", false)), "bed faces ok")

	main._on_mode_menu(5)
	await FilmUI.wait_frames(self, 2)
	check(main.print_strip.visible, "Form strip")
	check(main.find_child("PrintChecks", true, false) != null, "Checks chip")
	check(main.find_child("PrintFit", true, false) != null, "Fit chip")
	main.print_strip.toggle_checks()
	await FilmUI.wait_frames(self, 2)
	var panel = main.find_child("PrintChecksPanel", true, false)
	if panel != null and not panel.visible:
		main.print_strip.toggle_checks()
		await FilmUI.wait_frames(self, 1)
		panel = main.find_child("PrintChecksPanel", true, false)
	check(panel != null and panel.visible, "PrintChecksPanel shown")
	main.print_strip.toggle_fit()
	await FilmUI.wait_frames(self, 1)
	var fit = main.find_child("PrintFitPanel", true, false)
	if fit != null and not fit.visible:
		main.print_strip.toggle_fit()
		await FilmUI.wait_frames(self, 1)
		fit = main.find_child("PrintFitPanel", true, false)
	check(fit != null and fit.visible, "PrintFitPanel shown")
	var per_side := false
	if fit != null:
		per_side = str(fit.get_child(0).get_child(0).get_child(0).text).findn("per side") >= 0
		if not per_side:
			for n in fit.find_children("*", "Label", true, false):
				if str(n.text).findn("per side") >= 0:
					per_side = true
					break
	check(per_side, "fit panel says per side")
	check(main.find_child("PrintGenerateGauge", true, false) != null, "Generate gauge")
	check(main.find_child("PrintCalibratePhrase", true, false) != null, "calibrate phrase")
	check(bool(bus.run("print.generate_clearance_gauge", {"include_coupon": true}).get("ok", false)), "generate gauge ok")
	var t0 := Time.get_ticks_msec()
	var applied: Dictionary = bus.run("print.calibrate_fit_profile", {"phrase": "0.25 freed"})
	check(bool(applied.get("ok", false)) and abs(float(applied.get("slide_mm", 0.0)) - 0.25) < 1e-6 and Time.get_ticks_msec() - t0 < 2000, "0.25 freed regen < 2s")
	main._on_mode_menu(0)
	finish()
