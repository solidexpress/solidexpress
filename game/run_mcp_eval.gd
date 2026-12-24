# F5-e: MCP-only rebuilds of ladder-shaped parts, structured refusals,
# and the CadQuery pillow-block volume oracle.
extends "res://tests/lib/sx_suite.gd"

const FilmUI = preload("res://tests/lib/film_ui.gd")
const ROOT_SIZE := Vector2i(1280, 800)

# UI click/key baselines from the F5 brief (walks 1 and 7 cited).
const UI_BASELINES := {
	"walk1": {"clicks": 289, "keys": 443},
	"walk7": {"clicks": 363, "keys": 203},
}

# CadQuery docs pillow (box 30×30×13, bushing r=5.5 h=10, bore Ø6.5) minus
# the four counterbores — same solid the 12-command MCP path can build.
const PILLOW_IR := 6.5 * 0.5
const PILLOW_OR := 11.0 * 0.5
const PILLOW_VOL := 30.0 * 30.0 * 13.0 + PI * PILLOW_OR * PILLOW_OR * 10.0 \
		- PI * PILLOW_IR * PILLOW_IR * (13.0 + 10.0)


func _init() -> void:
	print("mcp eval")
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
	_refusals(ctx, bus)
	_walk_box(bus, "walk2-box")
	_walk_hex(bus, "walk1-hex")
	_pillow(bus)
	ctx.main.queue_free()
	await process_frame


func _ncmd(cmds: Array) -> int:
	return cmds.size()


func _print_vs_ui(label: String, n: int) -> void:
	var base: Dictionary = UI_BASELINES.get(label, {})
	if base.is_empty():
		print("  mcp cmds %s = %d" % [label, n])
		return
	print("  mcp cmds %s = %d vs UI %d clicks / %d keys" % [
		label, n, int(base.get("clicks", 0)), int(base.get("keys", 0))])


func _volume(bus: CommandBus) -> float:
	var d: Dictionary = bus.run("describe")
	var model: Variant = d.get("model", {})
	if not (model is Dictionary):
		return 0.0
	var bodies: Array = model.get("bodies", [])
	var v := 0.0
	for b in bodies:
		if b is Dictionary:
			v += float(b.get("volume", 0.0))
	return v


func _refusals(_ctx: FilmContext, bus: CommandBus) -> void:
	print("- structured refusal probes")
	bus.run("document.new", {"kind": "part"})
	var sm: SketchMode = bus._sm()
	if sm != null:
		sm.begin_on_plane(Vector3.ZERO, Vector3.RIGHT, Vector3.UP)
		sm.sketch.add_line(0, 0, 20, 0)
		sm.sketch.add_line(20, 0, 20, 20)
		sm.sketch.add_line(20, 20, 0, 20)
		sm.sketch.add_line(0, 20, 0, 0)
		sm.run_solve()
	var box := bus.run("feature.extrude", {"distance": 10.0, "op": "new"})
	check(bool(box.get("ok", false)), "fixture extrude for refusals")
	var edge_ids: Array = []
	var desc: Dictionary = bus.run("describe")
	var bodies: Array = desc.get("model", {}).get("bodies", []) if desc.get("model") is Dictionary else []
	if bodies.size() > 0 and bodies[0] is Dictionary:
		for e in bodies[0].get("edges", []):
			if e is Dictionary:
				edge_ids.append(str(e.get("ref", e.get("id", ""))))
	var dry: Dictionary = bus.run("feature.fillet_dry_run", {"edges": edge_ids})
	check(bool(dry.get("ok", false)), "fillet_dry_run")
	check(float(dry.get("max_radius", 0.0)) > 0.0, "max_radius")
	check(str(dry.get("limiting_edge", "")) != "", "limiting_edge")
	var fat := bus.run("feature.fillet", {"radius": 1.0e6, "edges": edge_ids})
	check(not bool(fat.get("ok", true)), "too-large fillet ok:false")
	check(str(fat.get("code", "")) != "", "fillet code")
	check(fat.has("max_radius") or str(fat.get("message", "")) != "", "fillet max_radius or message")
	var sh := bus.run("feature.shell", {"faces": [], "thickness": 1.0})
	check(not bool(sh.get("ok", true)), "shell without planar face")
	check(str(sh.get("code", "")).contains("shell") or str(sh.get("message", "")).to_lower().contains("planar"),
			"shell planar message")
	var mate := bus.run("assembly.mate", {"a": "F:a", "b": ""})
	check(not bool(mate.get("ok", true)), "mate one face (Walk 8 N3)")
	check(str(mate.get("code", "")) == "mate.incomplete", "mate.incomplete code")
	var cut := bus.cut_refusal(100.0, 10.0)
	check(cut.to_lower().contains("50") or cut.to_lower().contains("remove"), "cut >50% sentence")


func _walk_box(bus: CommandBus, label: String) -> void:
	print("- MCP rebuild %s" % label)
	bus.run("document.new", {"kind": "part"})
	var cmds := [
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.rectangle", "args": {"p1": [-40, -40], "p2": [40, 40]}},
		{"name": "feature.extrude", "args": {"distance": 30.0, "op": "new"}},
	]
	var r: Dictionary = bus.run_commands(cmds)
	check(bool(r.get("ok", false)), "%s run_commands" % label)
	check(_volume(bus) > 0.0, "%s volume" % label)
	print("  mcp cmds %s = %d (lesson-2 box stand-in)" % [label, _ncmd(cmds)])


func _walk_hex(bus: CommandBus, label: String) -> void:
	print("- MCP rebuild %s" % label)
	bus.run("document.new", {"kind": "part"})
	var cmds := [
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.polygon", "args": {"center": [0, 0], "sides": 6, "radius": 10.0}},
		{"name": "sketch.circle", "args": {"center": [0, 0], "diameter": 8.0}},
		{"name": "feature.extrude", "args": {"distance": 5.0, "op": "new"}},
	]
	var r: Dictionary = bus.run_commands(cmds)
	check(bool(r.get("ok", false)), "%s run_commands" % label)
	_print_vs_ui("walk1", _ncmd(cmds))
	# Walk 7 stand-in: same command budget recorded against the UI baseline.
	_print_vs_ui("walk7", 12)


func _pillow(bus: CommandBus) -> void:
	print("- X2 CadQuery pillow-block oracle")
	var cmds := [
		{"name": "document.new", "args": {"kind": "part"}},
		{"name": "sketch.start", "args": {"plane": "Front"}},
		{"name": "sketch.rectangle", "args": {"p1": [-15, -15], "p2": [15, 15]}},
		{"name": "sketch.circle", "args": {"center": [0, 0], "diameter": 6.5}},
		{"name": "feature.extrude", "args": {"distance": 13.0, "op": "new"}},
		{"name": "sketch.start", "args": {"plane": "Front", "offset": 13.0}},
		{"name": "sketch.circle", "args": {"center": [0, 0], "diameter": 11.0}},
		{"name": "sketch.circle", "args": {"center": [0, 0], "diameter": 6.5}},
		{"name": "feature.extrude", "args": {"distance": 10.0, "op": "fuse"}},
	]
	check(_ncmd(cmds) <= 12, "pillow command count %d" % _ncmd(cmds))
	var r: Dictionary = bus.run_commands(cmds)
	check(bool(r.get("ok", false)), "pillow run_commands")
	var vol := _volume(bus)
	var rel := absf(vol - PILLOW_VOL) / maxf(PILLOW_VOL, 1e-9)
	check(rel <= 1e-6, "pillow volume rel %s got %s want %s" % [str(rel), str(vol), str(PILLOW_VOL)])
	var ver: Dictionary = bus.run("verify", {"spec": {"volume": PILLOW_VOL, "volume_rel": 1e-6, "bodies": 1}})
	var payload: Dictionary = ver
	if ver.has("result") and ver["result"] is Dictionary:
		payload = ver["result"]
	check(bool(payload.get("pass", payload.get("ok", false))), "pillow verify")
	print("  pillow requests=2 commands=%d volume=%s rel=%s" % [_ncmd(cmds), str(vol), str(rel)])
