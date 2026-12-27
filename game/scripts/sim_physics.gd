class_name SimPhysics
extends Node
## Isolated Jolt drop/settle preview. 1 cm unit, 240 Hz. No V-HACD.

signal status(text: String)
signal finished

const UNIT := 10.0  # mm per physics unit
const HZ := 240

var view: DocumentView
var _world: World3D
var _sv: SubViewport
var _dyn: Array = []  # RigidBody3D
var _running := false
var _payload: Dictionary = {}
var _cancel := false
var _saved_hz := 60
var _host: Node3D


func _ready() -> void:
	name = "SimPhysics"
	set_process_unhandled_input(true)
	_world = World3D.new()
	_sv = SubViewport.new()
	_sv.name = "SimPhysicsWorld"
	_sv.world_3d = _world
	_sv.size = Vector2i(8, 8)
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sv.disable_3d = false
	_sv.own_world_3d = true
	var cam := Camera3D.new()
	cam.current = true
	_sv.add_child(cam)
	_host = Node3D.new()
	_host.name = "SimBodies"
	_sv.add_child(_host)
	add_child(_sv)
	var g := Area3D.new()
	g.name = "Gravity"
	g.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	g.gravity = 981.0
	g.gravity_direction = Vector3(0, 0, -1)
	var gshape := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(400, 400, 400)
	gshape.shape = gbox
	g.add_child(gshape)
	_host.add_child(g)


func prepare(payload: Dictionary) -> void:
	_payload = payload
	_clear_dyn()
	_add_ground()
	var parts: Array = payload.get("parts", [])
	for p in parts:
		if not (p is Dictionary):
			continue
		var verts: Array = p.get("vertices_mm", [])
		var com: Array = p.get("com", [0, 0, 0])
		var comv := Vector3(float(com[0]), float(com[1]), float(com[2]))
		var pts := PackedVector3Array()
		var i := 0
		while i + 2 < verts.size():
			var w := Vector3(float(verts[i]), float(verts[i + 1]), float(verts[i + 2]))
			pts.append((w - comv) / UNIT)
			i += 3
		if pts.size() < 4:
			continue
		var convex := ConvexPolygonShape3D.new()
		convex.points = pts
		convex.margin = 0.005 * _span(pts)
		var body := RigidBody3D.new()
		body.mass = maxf(0.001, float(p.get("mass_g", 1.0)) / 1000.0)
		body.gravity_scale = 1.0
		body.continuous_cd = true
		body.position = comv / UNIT
		var cs := CollisionShape3D.new()
		cs.shape = convex
		body.add_child(cs)
		_host.add_child(body)
		_dyn.append(body)


func tilt(axis: Vector3, deg: float) -> void:
	var b := Basis(axis.normalized(), deg_to_rad(deg))
	for body in _dyn:
		if body is RigidBody3D:
			body.basis = b * body.basis


func run_drop(payload: Dictionary = {}) -> void:
	if not payload.is_empty():
		prepare(payload)
	_cancel = false
	_running = true
	var h := float(_payload.get("height_mm", 50.0)) / UNIT
	for body in _dyn:
		if body is RigidBody3D:
			body.position.z += h
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			body.sleeping = false
			body.freeze = false
	_saved_hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = HZ
	status.emit("Drop preview (Esc or click to cancel)")
	var steps := int(3.0 * HZ)
	var n := 0
	while n < steps and not _cancel and is_inside_tree():
		await get_tree().physics_frame
		n += 1
	Engine.physics_ticks_per_second = _saved_hz
	_running = false
	finished.emit()
	status.emit("Drop settle done")


func run_push(scale: float = 1.1) -> void:
	var g := float(_payload.get("critical_accel_g", 0.2))
	var impulse := g * scale * 981.0
	for body in _dyn:
		if body is RigidBody3D:
			body.apply_central_impulse(Vector3(impulse * body.mass, 0, 0))
	if not _running:
		run_drop({})


func rest_basis() -> Basis:
	if _dyn.is_empty():
		return Basis.IDENTITY
	var body: RigidBody3D = _dyn[0]
	return body.global_transform.basis


func _unhandled_input(event: InputEvent) -> void:
	if not _running:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel = true
	if event is InputEventMouseButton and event.pressed:
		_cancel = true


func _clear_dyn() -> void:
	for body in _dyn:
		if is_instance_valid(body):
			body.queue_free()
	_dyn.clear()
	if _host != null:
		for c in _host.get_children():
			if c.name != "Gravity":
				c.queue_free()


func _add_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 400, 1.0)
	cs.shape = box
	ground.add_child(cs)
	ground.position = Vector3(0, 0, -0.5)
	_host.add_child(ground)


func _span(pts: PackedVector3Array) -> float:
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for p in pts:
		mn = mn.min(p)
		mx = mx.max(p)
	return maxf(0.1, mx.distance_to(mn))
