# Parameter sheet, promote-to-variable, customize layout, MCP vars.* verbs.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)


func _init() -> void:
	print("parameter sheet customizer")
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	await _run()
	check(FilmUI.fail_count == 0, "FilmUI click path stayed on screen (%d)" % FilmUI.fail_count)
	finish()


func _run() -> void:
	var ctx := await FilmHarness.boot(self, ROOT_SIZE)
	if ctx == null or ctx.main == null:
		check(false, "boot")
		return
	var main = ctx.main
	var bus: CommandBus = main._ensure_command_bus()
	_mcp_verbs(bus)
	_sheet_ui(main, bus)
	_promote(main, bus)
	_customize_layout(main)
	main.queue_free()
	await process_frame


func _mcp_verbs(bus: CommandBus) -> void:
	print("- MCP vars.* verbs")
	check(bus.has_command("vars.list_all"), "vars.list_all")
	check(bus.has_command("vars.set_meta"), "vars.set_meta")
	check(bus.has_command("vars.promote"), "vars.promote")
	check(bus.has_command("vars.emit_schema"), "vars.emit_schema")
	check(bus.has_command("vars.apply_batch"), "vars.apply_batch")
	check(bus.has_command("vars.export_variants"), "vars.export_variants")
	bus.run("document.new", {"kind": "part"})
	var listed: Dictionary = bus.run("vars.list_all")
	check(bool(listed.get("ok", false)), "vars.list_all ok")
	check(listed.get("parameters") is Array, "parameters array")
	bus.run("document.new", {"kind": "part"})
	# Seed a user var via the document API then metadata via CommandBus.
	var doc = bus.main.view.doc
	check(doc.set_variable("w", "20"), "set w")
	var meta: Dictionary = bus.run("vars.set_meta", {
		"name": "w", "label": "Width", "unit": "mm", "min": 5.0, "max": 80.0, "step": 1.0,
		"group": "Size",
	})
	check(bool(meta.get("ok", false)), "vars.set_meta ok")
	var schema: Dictionary = bus.run("vars.emit_schema")
	check(bool(schema.get("ok", false)), "vars.emit_schema ok")
	var sch: Dictionary = schema.get("schema", {}) if schema.get("schema") is Dictionary else {}
	check(str(sch.get("$schema", "")).contains("2020-12"), "draft-2020-12")
	var batch: Dictionary = bus.run("vars.apply_batch", {"params": {"w": "24"}})
	check(bool(batch.get("ok", false)), "vars.apply_batch ok (%s)" % str(batch.get("message", "")))
	var variants: Dictionary = bus.run("vars.export_variants")
	check(bool(variants.get("ok", false)), "vars.export_variants ok")


func _sheet_ui(main, bus: CommandBus) -> void:
	print("- Parameter Sheet UI")
	var vp: VariablesPanel = main.variables_panel
	check(vp != null, "variables panel")
	check(vp.get_node_or_null("VariablesTitle") != null or vp.find_child("VariablesTitle", true, false) != null,
			"Parameters title node")
	main.show_variables = true
	main._update_panel_visibility()
	vp.refresh()
	check(vp.add_variable("h", "12"), "add user param")
	check(vp._rows.has("h"), "row for h")
	check(vp.find_child("ModelParamsToggle", true, false) != null, "model params toggle")
	check(vp.find_child("SolverBanner", true, false) != null, "solver banner")
	(void)bus


func _promote(main, bus: CommandBus) -> void:
	print("- promote model parameter")
	bus.run("document.new", {"kind": "part"})
	var view = main.view
	var box: String = view.doc.graph_add_primitive("box", 10.0, 10.0, 10.0, Vector3.ZERO)
	check(box != "", "box feature")
	view.graph_changed()
	var listed: Dictionary = bus.run("vars.list_all")
	var key := ""
	for p in listed.get("parameters", []):
		if str(p.get("kind", "")) == "feature" and str(p.get("param", "")) == "a":
			key = str(p.get("key", ""))
			break
	check(key != "", "model param Primitive1.a (%s)" % key)
	if key == "":
		return
	var promo: Dictionary = bus.run("vars.promote", {"key": key, "name": "width"})
	check(bool(promo.get("ok", false)), "vars.promote ok (%s)" % str(promo.get("message", "")))
	var names: PackedStringArray = PackedStringArray()
	for e in view.doc.list_variables():
		names.append(str(e.get("name", "")))
	check(names.has("width"), "width user param exists")


func _customize_layout(main) -> void:
	print("- customize layout")
	main.customize_mode = true
	main.show_variables = true
	if main.variables_panel != null:
		main.variables_panel.customize_mode = true
		main.variables_panel.refresh()
	main._update_panel_visibility()
	check(main.variables_panel.visible, "parameter sheet visible in customizer")
	check(main.variables_panel.customize_mode, "customize_mode flag")
	if main.top_chrome != null:
		check(not main.top_chrome.visible, "CAD chrome hidden")
	main.customize_mode = false
	main.variables_panel.customize_mode = false
	main.show_variables = false
	main._update_panel_visibility()
