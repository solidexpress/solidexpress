class_name FaceOverlay
extends RefCounted
## Per-body MeshInstance3D layers for exact face highlights. The body ArrayMesh
## is one surface; hover / selected / F3 / rule-preview / mate / analysis tints
## are separate overlay meshes from SxDocument.get_faces_mesh.


const SELECTED := "selected"
const HOVER := "hover"
const PREVIEW := "preview"
const FAILING := "failing"
const MATE := "mate"
const THIN := "thin"
const OVERHANG := "overhang"
const LAYERS: PackedStringArray = [
	FAILING, SELECTED, MATE, PREVIEW, HOVER, THIN, OVERHANG,
]


static func child_name(layer: String) -> String:
	return "FaceOverlay_" + layer


static func node_or_null(body_node: MeshInstance3D, layer: String) -> MeshInstance3D:
	if body_node == null:
		return null
	return body_node.get_node_or_null(child_name(layer)) as MeshInstance3D


static func ensure(body_node: MeshInstance3D, layer: String) -> MeshInstance3D:
	var n := node_or_null(body_node, layer)
	if n != null:
		return n
	n = MeshInstance3D.new()
	n.name = child_name(layer)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_node.add_child(n)
	return n


static func apply(body_node: MeshInstance3D, layer: String, mesh: ArrayMesh, mat: Material) -> void:
	if body_node == null:
		return
	var n := ensure(body_node, layer)
	var live := mesh != null and mesh.get_surface_count() > 0
	n.mesh = mesh if live else null
	n.material_override = mat if live else null
	n.visible = live


static func clear_all(body_node: MeshInstance3D) -> void:
	if body_node == null:
		return
	for layer in LAYERS:
		apply(body_node, layer, null, null)
