# F5: CommandBus registry is the MCP tool list; refusals are structured;
# describe/verify match the JSON contract.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)

const MODELING_PREFIXES := [
	"sketch.", "feature.", "document.", "assembly.", "asm.", "measure.", "print.",
	"view.", "select", "export", "import", "verify", "describe", "snapshot",
	"in_context.",
	"diagnose", "new_document", "run_commands", "history.", "undo", "redo",
	"body.", "material.", "pliers.", "clamp.", "sim.", "macro.", "feature_lib.",
	"vars.",
]


func _init() -> void:
	print("mcp parity")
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
	var bus: CommandBus = ctx.main._ensure_command_bus()
	check(bus != null, "CommandBus")
	_check_registry(bus)
	_check_refusals(bus)
	_check_describe_verify(ctx, bus)
	_check_batch(ctx, bus)
	ctx.main.queue_free()
	await process_frame


func _is_modeling(name: String) -> bool:
	for p in MODELING_PREFIXES:
		if name == p or name.begins_with(p):
			return true
	return false


func _check_registry(bus: CommandBus) -> void:
	print("- registry schemas + MCP list")
	var names: PackedStringArray = PackedStringArray()
	var missing_schema: PackedStringArray = PackedStringArray()
	for spec in bus.entries():
		if not (spec is Dictionary):
			continue
		var n := str(spec.get("name", ""))
		names.append(n)
		if not _is_modeling(n):
			continue
		var schema: Variant = spec.get("args_schema", null)
		if not (schema is Array):
			missing_schema.append(n)
	check(bus.has_command("run_commands"), "run_commands")
	check(bus.has_command("describe"), "describe")
	check(bus.has_command("verify"), "verify")
	check(bus.has_command("undo"), "undo")
	check(bus.has_command("history.list"), "history.list")
	check(bus.has_command("feature.extrude"), "feature.extrude")
	check(bus.has_command("sketch.rectangle"), "sketch.rectangle")
	check(bus.has_command("command.search"), "command.search")
	check(bus.has_command("command.suggest"), "command.suggest")
	check(bus.has_command("feature.press_pull"), "feature.press_pull")
	check(bus.has_command("feature.move_face"), "feature.move_face")
	check(bus.has_command("body.translate"), "body.translate")
	check(bus.has_command("body.rotate"), "body.rotate")
	check(bus.has_command("feature.eyedropper"), "feature.eyedropper")
	check(bus.has_command("sketch.spline_set_fit"), "sketch.spline_set_fit")
	check(bus.has_command("sketch.spline_set_pole"), "sketch.spline_set_pole")
	check(bus.has_command("sketch.spline_set_tangent"), "sketch.spline_set_tangent")
	check(bus.has_command("sketch.spline_mode"), "sketch.spline_mode")
	check(bus.has_command("sketch.spline_comb"), "sketch.spline_comb")
	check(bus.has_command("sketch.convert_edges"), "sketch.convert_edges")
	check(bus.has_command("asm.joint_limits"), "asm.joint_limits")
	check(bus.has_command("asm.mate_limits"), "asm.mate_limits")
	check(bus.has_command("asm.coupler"), "asm.coupler")
	check(bus.has_command("asm.add_coupler"), "asm.add_coupler")
	check(bus.has_command("asm.add_joint"), "asm.add_joint")
	check(bus.has_command("asm.set_joint_value"), "asm.set_joint_value")
	check(bus.has_command("asm.coupler_edit"), "asm.coupler_edit")
	check(bus.has_command("asm.as_built_joint"), "asm.as_built_joint")
	check(bus.has_command("asm.interference"), "asm.interference")
	check(bus.has_command("asm.clearance"), "asm.clearance")
	check(bus.has_command("asm.sweep"), "asm.sweep")
	check(bus.has_command("asm.fit_check_view"), "asm.fit_check_view")
	check(bus.has_command("print.get_fit_profile"), "print.get_fit_profile")
	check(bus.has_command("print.set_fit_profile"), "print.set_fit_profile")
	check(bus.has_command("print.set_profile"), "print.set_profile")
	check(bus.has_command("print.list_fit_profiles"), "print.list_fit_profiles")
	check(bus.has_command("print.check_overhangs"), "print.check_overhangs")
	check(bus.has_command("print.check_min_wall"), "print.check_min_wall")
	check(bus.has_command("print.detect_bed_faces"), "print.detect_bed_faces")
	check(bus.has_command("print.check_clearance"), "print.check_clearance")
	check(bus.has_command("print.set_orientation"), "print.set_orientation")
	check(bus.has_command("print.generate_clearance_gauge"), "print.generate_clearance_gauge")
	check(bus.has_command("print.measure_gauge_gaps"), "print.measure_gauge_gaps")
	check(bus.has_command("print.calibrate_fit_profile"), "print.calibrate_fit_profile")
	check(bus.has_command("feature.thread"), "feature.thread")
	check(bus.has_command("clamp.build"), "clamp.build")
	check(bus.has_command("clamp.dims"), "clamp.dims")
	check(bus.has_command("pliers.build"), "pliers.build")
	check(bus.has_command("pliers.dims"), "pliers.dims")
	check(bus.has_command("pliers.sweep"), "pliers.sweep")
	check(bus.has_command("feature.offset_faces_clearance"), "feature.offset_faces_clearance")
	check(bus.has_command("print.bed_edge_chamfer"), "print.bed_edge_chamfer")
	check(bus.has_command("hinge.build"), "hinge.build")
	check(bus.has_command("hinge.dims"), "hinge.dims")
	check(bus.has_command("feature.split_body"), "feature.split_body")
	check(bus.has_command("feature.update_split_cutter"), "feature.update_split_cutter")
	check(bus.has_command("in_context.link"), "in_context.link")
	check(bus.has_command("in_context.lip"), "in_context.lip")
	check(bus.has_command("in_context.status"), "in_context.status")
	check(bus.has_command("in_context.update"), "in_context.update")
	check(bus.has_command("feature.text"), "feature.text")
	check(bus.has_command("feature.snap_tab"), "feature.snap_tab")
	check(bus.has_command("feature.project_cut"), "feature.project_cut")
	check(bus.has_command("enclosure.build"), "enclosure.build")
	check(bus.has_command("print.auto_split_for_bed"), "print.auto_split_for_bed")
	check(bus.has_command("print.split_colour_bands"), "print.split_colour_bands")
	check(bus.has_command("print.assign_colour_regions"), "print.assign_colour_regions")
	check(bus.has_command("print.make_printable_checklist"), "print.make_printable_checklist")
	check(bus.has_command("feature.dovetail_connector"), "feature.dovetail_connector")
	check(bus.has_command("feature.gear"), "feature.gear")
	check(bus.has_command("gearbox.planetary"), "gearbox.planetary")
	check(bus.has_command("gearbox.dims"), "gearbox.dims")
	check(bus.has_command("manifold.build"), "manifold.build")
	check(bus.has_command("manifold.check_channels"), "manifold.check_channels")
	check(bus.has_command("manifold.dims"), "manifold.dims")
	check(bus.has_command("feature.heat_set_insert"), "feature.heat_set_insert")
	check(bus.has_command("feature.captive_nut"), "feature.captive_nut")
	check(bus.has_command("catalog.insert_and_mate"), "catalog.insert_and_mate")
	check(bus.has_command("catalog.fitting"), "catalog.fitting")
	check(bus.has_command("import.openscad"), "import.openscad")
	check(bus.has_command("feature.if_block"), "feature.if_block")
	check(bus.has_command("feature.for_block"), "feature.for_block")
	check(bus.has_command("feature.transform"), "feature.transform")
	check(bus.has_command("feature.hull"), "feature.hull")
	check(bus.has_command("feature.polyhedron"), "feature.polyhedron")
	check(bus.has_command("feature.region_boolean"), "feature.region_boolean")
	check(bus.has_command("sim.stability"), "sim.stability")
	check(bus.has_command("sim.drop"), "sim.drop")
	check(bus.has_command("sim.motion"), "sim.motion")
	check(bus.has_command("sim.motion.run"), "sim.motion.run")
	check(bus.has_command("sim.quick.cantilever"), "sim.quick.cantilever")
	check(bus.has_command("sim.quick.hoop"), "sim.quick.hoop")
	check(bus.has_command("sim.quick.beam"), "sim.quick.beam")
	check(bus.has_command("macro.record_start"), "macro.record_start")
	check(bus.has_command("macro.record_stop"), "macro.record_stop")
	check(bus.has_command("macro.status"), "macro.status")
	check(bus.has_command("macro.save"), "macro.save")
	check(bus.has_command("macro.load"), "macro.load")
	check(bus.has_command("macro.run"), "macro.run")
	check(bus.has_command("feature_lib.list"), "feature_lib.list")
	check(bus.has_command("feature_lib.get"), "feature_lib.get")
	check(bus.has_command("feature_lib.save"), "feature_lib.save")
	check(bus.has_command("feature_lib.delete"), "feature_lib.delete")
	check(bus.has_command("feature_lib.instantiate"), "feature_lib.instantiate")
	check(bus.has_command("print.check_fine_detail"), "print.check_fine_detail")
	check(bus.has_command("assembly.drag_to_mate"), "assembly.drag_to_mate")
	check(bus.has_command("assembly.copy_instance"), "assembly.copy_instance")
	check(bus.has_command("export.threemf"), "export.threemf")
	check(bus.has_command("material.list"), "material.list")
	check(bus.has_command("material.get"), "material.get")
	check(bus.has_command("material.assign"), "material.assign")
	check(missing_schema.is_empty(), "modeling commands have args_schema (%s)" % ",".join(missing_schema))
	var listed: Dictionary = {}
	var mcp_to_bus: Dictionary = {}
	var collisions: PackedStringArray = PackedStringArray()
	for spec in bus.entries():
		var bus_name := str(spec.get("name", ""))
		listed[bus_name] = true
		var mcp_name := bus_name.replace(".", "_")
		if mcp_to_bus.has(mcp_name) and str(mcp_to_bus[mcp_name]) != bus_name:
			collisions.append("%s/%s" % [mcp_to_bus[mcp_name], bus_name])
		mcp_to_bus[mcp_name] = bus_name
		mcp_to_bus[bus_name] = bus_name
	check(collisions.is_empty(), "MCP names unique (%s)" % ",".join(collisions))
	for n in names:
		if _is_modeling(n):
			check(listed.has(n), "MCP list has %s" % n)
	var unresolved: PackedStringArray = PackedStringArray()
	for spec in bus.entries():
		var bus_name := str(spec.get("name", ""))
		if bus_name == "":
			continue
		var mcp_name := bus_name.replace(".", "_")
		if str(mcp_to_bus.get(mcp_name, "")) != bus_name:
			unresolved.append(mcp_name)
		if not bus.has_command(bus_name):
			unresolved.append(bus_name)
	check(unresolved.is_empty(), "100%% tools/list names resolve (%s)" % ",".join(unresolved))
	check(bus.has_command(str(mcp_to_bus.get("asm_sweep", ""))), "asm_sweep → asm.sweep")
	check(bus.has_command(str(mcp_to_bus.get("export_threemf", ""))), "export_threemf")
	check(bus.has_command(str(mcp_to_bus.get("history_list", ""))), "history_list")
	check(bus.has_command(str(mcp_to_bus.get("clamp_build", ""))), "clamp_build")


func _check_refusals(bus: CommandBus) -> void:
	print("- structured refusals")
	var unk := bus.run("not_a_command")
	check(not bool(unk.get("ok", true)), "unknown ok:false")
	check(str(unk.get("code", "")) != "", "unknown code")
	check(str(unk.get("message", "")) != "", "unknown message")
	var mate := bus.run("assembly.mate", {"a": "F:only", "b": ""})
	check(not bool(mate.get("ok", true)), "mate one face ok:false")
	check(str(mate.get("code", "")) == "mate.incomplete", "mate.incomplete")
	var shell := bus.run("feature.shell", {"thickness": 1.0, "faces": []})
	check(not bool(shell.get("ok", true)), "shell no face ok:false")
	check(str(shell.get("code", "")) != "" and str(shell.get("message", "")) != "", "shell code+message")
	var open := bus.run("document.open", {})
	check(not bool(open.get("ok", true)), "open missing path")


func _check_describe_verify(ctx: FilmContext, bus: CommandBus) -> void:
	print("- describe / verify schema")
	var d: Dictionary = bus.run("describe")
	check(bool(d.get("ok", false)), "describe ok")
	var model: Variant = d.get("model", d)
	check(model is Dictionary, "describe payload")
	var v: Dictionary = bus.run("verify", {"spec": {"bodies": 0}})
	check(v.has("ok") or v.has("pass") or v.has("result") or bool(v.get("ok", false)), "verify ran")
	var live: Dictionary = SxQuery.describe(ctx.main)
	check(live.has("model"), "sx_query.describe.model")
	check(live.has("snapshot"), "sx_query.describe.snapshot")
	var ver: Dictionary = SxQuery.verify(ctx.main, {"bodies": 0})
	check(ver.has("ok"), "verify.ok")
	check(ver.has("pass"), "verify.pass")
	check(ver.has("diffs"), "verify.diffs")
	check(ver.has("message"), "verify.message")


func _check_batch(ctx: FilmContext, bus: CommandBus) -> void:
	print("- run_commands rollback")
	var batch := bus.run("run_commands", {"commands": [
		{"name": "not_a_command", "args": {}},
		{"name": "undo", "args": {}},
	]})
	check(not bool(batch.get("ok", true)), "batch fails")
	check(int(batch.get("failed_index", -2)) == 0, "failed_index 0")
	check(batch.get("error") is Dictionary, "batch error dict")
	var hist := bus.run("history.list")
	check(bool(hist.get("ok", false)), "history.list")
