class_name SimOverlay
extends Node3D
## COM ball, plumb, support polygon, tip-edge arrow, clash faces, clearance badge.

var view: DocumentView
var badge: Label
var last_report: Dictionary = {}
var _com: MeshInstance3D
var _plumb: MeshInstance3D
var _poly: MeshInstance3D
var _arrow: MeshInstance3D
var _clash: MeshInstance3D


func _ready() -> void:
	name = "SimOverlay"
	_com = _ball(Color(1.0, 0.85, 0.2))
	add_child(_com)
	_plumb = MeshInstance3D.new()
	add_child(_plumb)
	_poly = MeshInstance3D.new()
	add_child(_poly)
	_arrow = MeshInstance3D.new()
	add_child(_arrow)
	_clash = MeshInstance3D.new()
	add_child(_clash)
	visible = false


func show_stability(r: Dictionary) -> void:
	last_report = r
	visible = true
	var com: Array = r.get("com", [0, 0, 0])
	var c := _vec(com)
	_com.position = c
	_com.visible = true
	var poly: Array = r.get("support_polygon", [])
	var pts: PackedVector3Array = PackedVector3Array()
	for p in poly:
		pts.append(_vec(p))
	_set_lines(_poly, pts, true, Color(0.2, 0.9, 0.35) if bool(r.get("stable", false)) else Color(0.95, 0.25, 0.2))
	var ground := c
	if pts.size() > 0:
		ground = Vector3(c.x, c.y, pts[0].z)
		if absf(c.z - pts[0].z) < absf(c.y - pts[0].y):
			ground = Vector3(c.x, pts[0].y, c.z)
	# Plumb along world Z unless the polygon sits on another plane.
	if pts.size() > 0:
		ground = Vector3(float(com[0]), float(com[1]), pts[0].z)
	_set_lines(_plumb, PackedVector3Array([c, ground]), false, Color(0.7, 0.75, 0.9))
	var te: Array = r.get("tip_edge", [])
	if te.size() >= 2:
		var a := _vec(te[0])
		var b := _vec(te[1])
		var mid := (a + b) * 0.5
		_set_lines(_arrow, PackedVector3Array([c, mid]), false, Color(1.0, 0.4, 0.15))
	if badge != null:
		badge.text = "min clearance —"
		badge.visible = true


func show_motion(r: Dictionary) -> void:
	visible = true
	var clash := r.has("first_clash_frame")
	if badge != null:
		badge.visible = true
		if clash:
			badge.text = "clash @ frame %s" % str(r.get("first_clash_frame"))
			badge.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
		else:
			badge.text = "clear"
			badge.add_theme_color_override("font_color", Color(0.3, 0.85, 0.4))


func set_clearance(mm: float, clash: bool) -> void:
	if badge == null:
		return
	badge.visible = true
	badge.text = "min clearance %.3f mm" % mm
	badge.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25) if clash else Color(0.3, 0.85, 0.4))


func kernel_numbers() -> Dictionary:
	return last_report


func _vec(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO


func _ball(color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.2
	sm.height = 2.4
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mi.material_override = mat
	return mi


func _set_lines(mi: MeshInstance3D, pts: PackedVector3Array, loop: bool, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, mat)
	for p in pts:
		im.surface_add_vertex(p)
	if loop and pts.size() > 0:
		im.surface_add_vertex(pts[0])
	im.surface_end()
	mi.mesh = im
	mi.material_override = mat
