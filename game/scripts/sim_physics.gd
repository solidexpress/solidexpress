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
var _space: RID
var _rids: Array = []
var _dyn: Array = []
var _running := false
var _payload: Dictionary = {}
var _cancel := false
var _saved_hz := 60
var _gravity_area: RID


func _ready() -> void:
	name = "SimPhysics"
	set_process_unhandled_input(true)
	_world = World3D.new()
	_sv = SubViewport.new()
	_sv.name = "SimPhysicsWorld"
	_sv.world_3d = _world
	_sv.size = Vector2i(4, 4)
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sv.disable_3d = false
	var cam := Camera3D.new()
	cam.current = true
	_sv.add_child(cam)
	add_child(_sv)
	_space = _world.space
	_gravity_area = PhysicsServer3D.area_create()
	PhysicsServer3D.area_set_space(_gravity_area, _space)
	PhysicsServer3D.area_set_param(_gravity_area, PhysicsServer3D.AREA_PARAM_GRAVITY, 981.0)
	PhysicsServer3D.area_set_param(_gravity_area, PhysicsServer3D.AREA_PARAM_GRAVITY_VECTOR, Vector3(0, 0, -1))
	PhysicsServer3D.space_set_active(_space, false)


func prepare(payload: Dictionary) -> void:
	_payload = payload
	_clear_dyn()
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
		var shape := PhysicsServer3D.convex_polygon_shape_create()
		PhysicsServer3D.shape_set_data(shape, pts)
		if PhysicsServer3D.has_method("shape_set_margin"):
			PhysicsServer3D.call("shape_set_margin", shape, 0.005 * _span(pts))
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_RIGID)
		PhysicsServer3D.body_set_space(body, _space)
		PhysicsServer3D.body_add_shape(body, shape)
		var mass := maxf(0.001, float(p.get("mass_g", 1.0)) / 1000.0)
		PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_MASS, mass)
		var xf := Transform3D(Basis.IDENTITY, comv / UNIT)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
		_dyn.append({"body": body, "shape": shape})
		_rids.append(body)
		_rids.append(shape)
	_add_ground()


func run_drop(payload: Dictionary = {}) -> void:
	if not payload.is_empty():
		prepare(payload)
	_cancel = false
	_running = true
	var h := float(_payload.get("height_mm", 50.0)) / UNIT
	for rec in _dyn:
		var xf: Transform3D = PhysicsServer3D.body_get_state(rec["body"], PhysicsServer3D.BODY_STATE_TRANSFORM)
		xf.origin.z += h
		PhysicsServer3D.body_set_state(rec["body"], PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
		PhysicsServer3D.body_set_state(rec["body"], PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(rec["body"], PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	_saved_hz = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = HZ
	PhysicsServer3D.space_set_active(_space, true)
	status.emit("Drop preview (Esc or click to cancel)")
	var steps := int(3.0 * HZ)
	var n := 0
	while n < steps and not _cancel and is_inside_tree():
		await get_tree().physics_frame
		n += 1
	PhysicsServer3D.space_set_active(_space, false)
	Engine.physics_ticks_per_second = _saved_hz
	_running = false
	finished.emit()
	status.emit("Drop settle done")


func run_push(scale: float = 1.1) -> void:
	var g := float(_payload.get("critical_accel_g", 0.2))
	var impulse := g * scale * 981.0
	for rec in _dyn:
		var mass: float = PhysicsServer3D.body_get_param(rec["body"], PhysicsServer3D.BODY_PARAM_MASS)
		PhysicsServer3D.body_apply_impulse(rec["body"], Vector3(impulse * mass, 0, 0))
	if not _running:
		run_drop({})


func rest_basis() -> Basis:
	if _dyn.is_empty():
		return Basis.IDENTITY
	var xf: Transform3D = PhysicsServer3D.body_get_state(_dyn[0]["body"], PhysicsServer3D.BODY_STATE_TRANSFORM)
	return xf.basis


func _unhandled_input(event: InputEvent) -> void:
	if not _running:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel = true
	if event is InputEventMouseButton and event.pressed:
		_cancel = true


func _clear_dyn() -> void:
	for rid in _rids:
		if rid is RID and (rid as RID).is_valid():
			PhysicsServer3D.free_rid(rid)
	_rids.clear()
	_dyn.clear()


func _add_ground() -> void:
	var shape := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, Vector3(200, 200, 0.5))
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(body, _space)
	PhysicsServer3D.body_add_shape(body, shape)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM,
			Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.5)))
	_rids.append(body)
	_rids.append(shape)


func _span(pts: PackedVector3Array) -> float:
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for p in pts:
		mn = mn.min(p)
		mx = mx.max(p)
	return maxf(0.1, mx.distance_to(mn))


func _exit_tree() -> void:
	_clear_dyn()
	if _gravity_area.is_valid():
		PhysicsServer3D.free_rid(_gravity_area)
