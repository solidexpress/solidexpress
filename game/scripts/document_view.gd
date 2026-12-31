class_name DocumentView
extends Node3D
## View-model bridging SxDocument (kernel, Z-up) to the scene tree.
## Lives under ModelSpace (rotated so kernel +Z is world up). One
## MeshInstance3D child per body; the body ArrayMesh is a single surface.
## Face hover/selection uses overlay meshes from get_faces_mesh.

signal document_changed
signal selection_changed(body_id: String, face_id: String)
## Emitted when section clipping is enabled or cleared (world bg, HUD, etc.).
signal section_changed(enabled: bool)
## Emitted on every viewport pick (armed ops read the hit point from here).
signal picked(body_id: String, face_id: String, point: Vector3)
## Emitted when a pick lands on a hole/hex feature pocket.
signal hole_feature_picked(fid: String)

const BODY_COLOR := Color(0.66, 0.67, 0.70)
## Cold brushed-metal defaults so canyon HDRI reflections read on bodies.
## When Scenic is off, drop metallic so flat ambient does not look cloudy.
const BODY_METALLIC := 0.92
const BODY_ROUGHNESS := 0.35
const BODY_METALLIC_FLAT := 0.0
const BODY_ROUGHNESS_FLAT := 0.78
const SELECTED_BODY_COLOR := Color(0.55, 0.68, 0.9)
const SELECTED_FACE_COLOR := Color(1.0, 0.76, 0.03)
const HOVER_BODY_COLOR := Color(0.78, 0.84, 0.92)
const HOVER_FACE_COLOR := Color(0.45, 0.78, 0.95)
## Select-by-rule live preview. Distinct from hover, selection gold, and F3 red.
const PREVIEW_TINT := Color(0.12, 0.78, 0.72)
const MATE_ANCHOR_COLOR := Color(0.35, 0.85, 0.45)
const EDGE_COLOR := Color(0.22, 0.24, 0.28)
const FAILING_COLOR := Color(0.95, 0.3, 0.25)
const DATUM_PLANE_COLOR := Color(0.35, 0.55, 0.85, 0.22)
const DATUM_AXIS_COLOR := Color(0.85, 0.35, 0.2)
const DATUM_POINT_COLOR := Color(0.2, 0.7, 0.45)
const OVERLAY_BIAS := 0.08

enum DisplayMode { SHADED, SHADED_EDGES, WIREFRAME }

var doc: SxDocument = SxDocument.new()
## Length unit of a new part. Millimetres; no converter and no dialog.
var units := "mmgs"
## Plane name Normal To frames when no sketch is active. Empty skips it.
var datum_focus := ""
## True while graph_changed is clearing selection so panels can keep a hole edit.
var refreshing_graph := false
## Primary (most recent) selection — single-select API, kept for panels/tests.
var selected_body := ""
var selected_face := ""
var selected_edge := ""
## Multi-select sets (Ctrl+click). Always contain the primary selection too:
## whole bodies, individual faces, and individual edges respectively.
var selected_bodies: Array[String] = []
var selected_faces: Array[String] = []
var selected_edges: Array[String] = []
## One click may name an edge the screen cannot (orthographic twins).
## The next dressup pick consumes it; a leftover is dropped by the caller.
var _offered_edge := ""
## Selected component instance (viewport click on an instance mesh).
var selected_instance := ""
## Box-select can name several instances; selected_instance is the primary.
var selected_instances: Array[String] = []
# World-space point of the most recent viewport pick (armed hole/ops flows).
var last_pick_point := Vector3.ZERO
## Pre-selection hover (distinct from selected materials).
var hovered_body := ""
var hovered_face := ""
var hovered_edge := ""
## Live Select… preview (not committed). Cleared on menu hide.
var preview_faces: Array[String] = []
var preview_edges: Array[String] = []
var display_mode := DisplayMode.SHADED_EDGES
var _scenic_reflections := false
## Presentation-only body albedo/emission (films). a=0 means off.
var _film_part_color := Color(0, 0, 0, 0)
var _film_part_emission := 0.0
## True while a section (clipping) plane is active on body meshes.
## Edge overlay lines are not clipped in v1.
var section_enabled := false
var zebra_enabled := false
# Wave 6.3 paint toggles and per-face maps
var thickness_paint_enabled := false
var overhang_paint_enabled := false
var print_preview_enabled := false
var _print_basis := Basis.IDENTITY
var _thin_faces := {}        # face_id -> true
var _overhang_faces := {}    # face_id -> true
## Body ids currently hidden from view / picking (id -> true).
var hidden_bodies := {}
## Origin-plane quads (Front/Top/Right). Films hide these so the camera is
## not inside huge translucent sheets.
var origin_planes_visible := false
## Body ids remembered by Copy/Cut for Paste (cut clones may be hidden).
var _clipboard_bodies: Array[String] = []
## Pastes since last copy — scales the XY offset so each paste lands further away.
var _clipboard_paste_count := 0
## True when clipboard holds cut materializations (hidden until first paste).
var _clipboard_cut := false
## Copied component instances (ids + pose snapshot). Mates are not copied.
var _clipboard_instances: Array[Dictionary] = []
var _clipboard_instance_paste_count := 0

const EDGE_PICK_TOLERANCE := 2.5  # model units (mm)
## Same band as EdgeScreenPick.TIE_PX. A model-point pick has no stacked twin.
const EDGE_PICK_SCREEN_TIE_PX := 8.0
const DATUM_PLANE_HALF := 20.0  # ~40 unit square
const DATUM_AXIS_HALF_LEN := 100.0
const DATUM_POINT_RADIUS := 1.5

var _body_nodes := {}  # body_id -> MeshInstance3D
var _datum_nodes := {}  # datum_id -> Node3D
var _instance_nodes := {}  # instance_id -> MeshInstance3D
var _face_ids := {}    # body_id -> PackedStringArray
var _body_materials := {}  # body_id -> ShaderMaterial (tinted by body color)
var _instance_materials := {}  # instance_id -> Material
var _edge_highlight: MeshInstance3D
var _selection_corners: MeshInstance3D
## SketchPadOverlay — typed loosely to avoid class_name cycle with DocumentView.
var sketch_pads: Node3D
var path_overlay: Node3D
## Sketch feature currently being edited (hides that yellow pad); "" = none.
var _editing_sketch_fid := ""
var _base_material: ShaderMaterial
var _selected_body_material: ShaderMaterial
var _selected_face_material: ShaderMaterial
var _hover_body_material: ShaderMaterial
var _hover_face_material: ShaderMaterial
var _preview_face_material: ShaderMaterial
var _preview_edge_material: StandardMaterial3D
var _mate_anchor_material: ShaderMaterial
## First face of an armed mate pick — stays tinted green until the second
## pick so users can see the anchor (AssemblyPanel sets/clears this).
var mate_anchor_face := "":
	set(v):
		mate_anchor_face = v
		_apply_selection_materials()
var _edge_material: StandardMaterial3D
var _selected_edge_material: StandardMaterial3D
var _hover_edge_material: StandardMaterial3D
var _selected_edge_overlay: StandardMaterial3D
var _failing_edge_overlay: StandardMaterial3D
var _failing_face_material: ShaderMaterial
var _failing_body_material: ShaderMaterial
var failing_ids: Array = []
var _wireframe_hidden_material: StandardMaterial3D
var _datum_plane_material: StandardMaterial3D
var _datum_axis_material: StandardMaterial3D
var _datum_point_material: StandardMaterial3D
var _body_shader: Shader
var _section_shader: Shader
var _section_point := Vector3.ZERO
var _section_normal := Vector3.RIGHT
## Last named preset ("Front"/"Top"/"Right"), or "" for the default +X cut.
var section_plane_name := ""


func _ready() -> void:
	_body_shader = _make_body_shader()
	_base_material = _make_material(BODY_COLOR)
	_selected_body_material = _make_material(SELECTED_BODY_COLOR)
	_selected_face_material = _overlay_shader_material(SELECTED_FACE_COLOR, 0.45)
	_hover_body_material = _make_material(HOVER_BODY_COLOR)
	_hover_face_material = _overlay_shader_material(HOVER_FACE_COLOR, 0.2)
	_preview_face_material = _overlay_shader_material(PREVIEW_TINT, 0.35)
	_preview_edge_material = StandardMaterial3D.new()
	_preview_edge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_edge_material.albedo_color = PREVIEW_TINT
	_preview_edge_material.no_depth_test = true
	_mate_anchor_material = _overlay_shader_material(MATE_ANCHOR_COLOR, 0.45)
	_edge_material = StandardMaterial3D.new()
	_edge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_edge_material.albedo_color = EDGE_COLOR
	_edge_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_selected_edge_material = StandardMaterial3D.new()
	_selected_edge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_selected_edge_material.albedo_color = SELECTED_BODY_COLOR
	_hover_edge_material = StandardMaterial3D.new()
	_hover_edge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_edge_material.albedo_color = HOVER_FACE_COLOR
	_hover_edge_material.no_depth_test = true
	_selected_edge_overlay = StandardMaterial3D.new()
	_selected_edge_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_selected_edge_overlay.albedo_color = SELECTED_FACE_COLOR
	_selected_edge_overlay.no_depth_test = true
	_failing_edge_overlay = StandardMaterial3D.new()
	_failing_edge_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_failing_edge_overlay.albedo_color = FAILING_COLOR
	_failing_edge_overlay.no_depth_test = true
	_failing_body_material = _make_material(FAILING_COLOR, 0.45)
	_failing_face_material = _overlay_shader_material(FAILING_COLOR, 0.45)
	_wireframe_hidden_material = StandardMaterial3D.new()
	_wireframe_hidden_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wireframe_hidden_material.albedo_color = Color(0, 0, 0, 0)
	_datum_plane_material = StandardMaterial3D.new()
	_datum_plane_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_datum_plane_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_datum_plane_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_datum_plane_material.albedo_color = DATUM_PLANE_COLOR
	_datum_axis_material = StandardMaterial3D.new()
	_datum_axis_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_datum_axis_material.albedo_color = DATUM_AXIS_COLOR
	_datum_point_material = StandardMaterial3D.new()
	_datum_point_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_datum_point_material.albedo_color = DATUM_POINT_COLOR
	_section_shader = _make_section_shader()
	_edge_highlight = MeshInstance3D.new()
	_edge_highlight.name = "EdgeHighlight"
	_edge_highlight.material_override = _selected_edge_overlay
	add_child(_edge_highlight)
	sketch_pads = SketchPadOverlay.new()
	sketch_pads.name = "SketchPads"
	sketch_pads.view = self
	add_child(sketch_pads)
	path_overlay = PathOverlay.new()
	path_overlay.name = "PathOverlay"
	path_overlay.view = self
	add_child(path_overlay)
	var corner_mat := StandardMaterial3D.new()
	corner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	corner_mat.albedo_color = Color(0.15, 0.55, 1.0)
	corner_mat.no_depth_test = true
	_selection_corners = MeshInstance3D.new()
	_selection_corners.name = "SelectionCorners"
	_selection_corners.material_override = corner_mat
	add_child(_selection_corners)
	OriginPlanes.seed(doc)
	refresh()


## Front faces full albedo; back faces darker so hole/shell interiors read.
## Must stay fully opaque (no ALPHA write): translucent body materials force
## Godot's transparent pass and turn a boolean hole into a slideshow on orbit.
func _make_body_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(0.66, 0.67, 0.70, 1.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.92;
uniform float roughness : hint_range(0.0, 1.0) = 0.35;
uniform float emission_energy : hint_range(0.0, 2.0) = 0.0;
uniform float overlay_bias = 0.0;

void vertex() {
	VERTEX += NORMAL * overlay_bias;
}

void fragment() {
	if (albedo_color.a < 0.01) {
		discard;
	}
	bool back = !FRONT_FACING;
	ALBEDO = albedo_color.rgb * (back ? 0.55 : 1.0);
	METALLIC = metallic;
	ROUGHNESS = roughness;
	EMISSION = albedo_color.rgb * emission_energy;
}
"""
	return s


func _make_material(color: Color, emission_energy: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _body_shader
	m.set_shader_parameter("albedo_color", color)
	m.set_shader_parameter("metallic", _body_metal())
	m.set_shader_parameter("roughness", _body_rough())
	m.set_shader_parameter("emission_energy", emission_energy)
	return m


func _stamp_overlay(mat: ShaderMaterial) -> ShaderMaterial:
	if mat == null:
		return null
	mat.set_shader_parameter("overlay_bias", OVERLAY_BIAS)
	mat.render_priority = 1
	return mat


func _overlay_shader_material(color: Color, emission_energy: float = 0.0) -> ShaderMaterial:
	return _stamp_overlay(_make_material(color, emission_energy))


func face_overlay(body_id: String, layer: String) -> MeshInstance3D:
	return FaceOverlay.node_or_null(_body_nodes.get(body_id), layer)


func set_scenic_reflections(on: bool) -> void:
	_scenic_reflections = on
	_refresh_body_material_params()
	refresh()


func apply_film_body_look(color: Color, emission_energy: float = 0.16) -> void:
	_film_part_color = color
	_film_part_emission = emission_energy
	_refresh_film_body_materials()


func _film_part_look() -> bool:
	return _film_part_color.a > 0.01


func _refresh_film_body_materials() -> void:
	if not _film_part_look():
		return
	for mid in _body_materials.keys():
		var m: ShaderMaterial = _body_materials[mid]
		if m != null:
			m.set_shader_parameter("albedo_color", _film_part_color)
			m.set_shader_parameter("metallic", _body_metal())
			m.set_shader_parameter("roughness", _body_rough())
			m.set_shader_parameter("emission_energy", _film_part_emission)
	if _base_material != null:
		_base_material.set_shader_parameter("albedo_color", _film_part_color)
		_base_material.set_shader_parameter("emission_energy", _film_part_emission)


func _body_metal() -> float:
	return BODY_METALLIC if _scenic_reflections else BODY_METALLIC_FLAT


func _body_rough() -> float:
	return BODY_ROUGHNESS if _scenic_reflections else BODY_ROUGHNESS_FLAT


func _refresh_body_material_params() -> void:
	for mid in _body_materials.keys():
		var m: ShaderMaterial = _body_materials[mid]
		if m != null:
			m.set_shader_parameter("metallic", _body_metal())
			m.set_shader_parameter("roughness", _body_rough())
	for m in [_selected_body_material, _hover_body_material, _base_material]:
		if m != null:
			m.set_shader_parameter("metallic", _body_metal())
			m.set_shader_parameter("roughness", _body_rough())


func _make_section_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(0.66, 0.67, 0.70, 1.0);
uniform vec3 section_point = vec3(0.0);
uniform vec3 section_normal = vec3(1.0, 0.0, 0.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.92;
uniform float roughness : hint_range(0.0, 1.0) = 0.35;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 2.0) = 0.0;
uniform bool zebra_on = false;
uniform bool section_on = false;
uniform float overlay_bias = 0.0;

varying vec3 world_normal;
varying vec3 model_position;

void vertex() {
	// VERTEX is model space here. fragment() sees VERTEX in view space,
	// so the clip has to ride a varying. section_point / section_normal
	// are model coordinates (the uniform run_display_tests pins).
	VERTEX += NORMAL * overlay_bias;
	model_position = VERTEX;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	// Open the cut. A 1 mm shell has no face on the plane; the sample lands
	// on a back face just off it, and that face would cover the canvas cap.
	// FRONT_FACING stays so the cut can still be told apart.
	float section_side = dot(model_position - section_point, section_normal);
	bool back = !FRONT_FACING;
	if (section_on && (section_side > -5.0 || back)) {
		discard;
	}
	// Wireframe mode hides solid faces via transparent albedo.
	if (albedo_color.a < 0.01) {
		discard;
	}
	vec3 base = albedo_color.rgb;
	if (zebra_on) {
		vec3 n = normalize(world_normal);
		float bands = sin(dot(n, vec3(8.0, 0.4, 2.0)) * 6.0) * 0.5 + 0.5;
		base = mix(vec3(0.08, 0.08, 0.09), vec3(0.92, 0.92, 0.90), bands);
	}
	ALBEDO = base;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	EMISSION = emission_color.rgb * emission_energy;
}
"""
	return s


func _make_section_material(albedo: Color, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _section_shader
	m.set_shader_parameter("albedo_color", albedo)
	m.set_shader_parameter("section_point", _section_point)
	m.set_shader_parameter("section_normal", _section_normal)
	m.set_shader_parameter("metallic", _body_metal())
	m.set_shader_parameter("roughness", _body_rough())
	m.set_shader_parameter("emission_color", emission)
	m.set_shader_parameter("emission_energy", emission_energy)
	m.set_shader_parameter("zebra_on", zebra_enabled)
	m.set_shader_parameter("section_on", section_enabled)
	return m


func set_zebra(on: bool) -> void:
	zebra_enabled = on
	refresh()


# --- Wave 6.3: analysis paint API ---
func set_thickness_paint(on: bool) -> void:
	thickness_paint_enabled = on
	refresh()


func set_overhang_paint(on: bool) -> void:
	overhang_paint_enabled = on
	refresh()


func set_print_preview(on: bool) -> void:
	print_preview_enabled = on
	_sync_print_basis()
	refresh()


func _sync_print_basis() -> void:
	_print_basis = Basis.IDENTITY
	if doc == null or not print_preview_enabled:
		return
	var s: Dictionary = doc.print_setup()
	var r = s.get("rot", [])
	if r is PackedFloat64Array or r is Array:
		if r.size() >= 9:
			_print_basis = Basis(
				Vector3(float(r[0]), float(r[3]), float(r[6])),
				Vector3(float(r[1]), float(r[4]), float(r[7])),
				Vector3(float(r[2]), float(r[5]), float(r[8])))


func seed_print_paint() -> void:
	if doc == null:
		return
	var target := selected_body
	if target == "":
		var ids: PackedStringArray = doc.body_ids()
		if ids.size() > 0:
			target = ids[0]
	if target == "":
		return
	set_paint_data(doc.print_analyze(target))


## Called with the result of print_analyze / print_orient to seed paint maps.
func set_paint_data(report: Dictionary) -> void:
	_thin_faces.clear()
	_overhang_faces.clear()
	if report.has("thin_faces"):
		for f in report["thin_faces"]:
			_thin_faces[str(f)] = true
	if report.has("overhang_face_area"):
		for f in report["overhang_face_area"].keys():
			if float(report["overhang_face_area"][f]) > 0.0:
				_overhang_faces[str(f)] = true
	_apply_selection_materials()


## Enable section-view clipping. Fragments with
## `dot(world_pos - point, normal) > 0` are discarded on body meshes.
## Edge overlay lines are left unclipped in v1.
func set_section_plane(point: Vector3, normal: Vector3) -> void:
	_section_point = point
	_section_normal = normal.normalized() if normal.length_squared() > 1e-12 else Vector3.RIGHT
	section_enabled = true
	_apply_selection_materials()
	section_changed.emit(true)


func section_point() -> Vector3:
	return _section_point


func section_normal() -> Vector3:
	return _section_normal


## Disable section-view clipping and restore body ShaderMaterials.
## Keeps `section_plane_name` so K can restore the last preset.
func clear_section_plane() -> void:
	section_enabled = false
	_apply_selection_materials()
	section_changed.emit(false)


func set_display_mode(mode: int) -> void:
	display_mode = mode
	_apply_selection_materials()


func cycle_display_mode() -> int:
	set_display_mode((display_mode + 1) % 3)
	return display_mode


# --- creation (palette drop / click-to-place) ---

## Default edge length (mm) for palette primitives — sized for the close 0.1 mm grid view.
const DEFAULT_PRIMITIVE_MM := 5.0


## Default footprint/height used when the place HUD has not overridden sizes.
static func default_primitive_size(kind: String) -> Vector3:
	var s := DEFAULT_PRIMITIVE_MM
	match kind:
		"box":
			return Vector3(s, s, s)
		"cylinder":
			return Vector3(s, s, s)  # W=H=diameter, D=height
		"sphere":
			return Vector3(s, s, s)  # diameter
		"cone":
			return Vector3(s, 0.0, s)  # bottom Ø, top Ø (0 = apex), height
		"torus":
			return Vector3(s * 1.2, s * 0.32, s * 0.32)  # major Ø, tube Ø
		_:
			return Vector3(s, s, s)


## Insert a palette primitive sitting on a floor through `world_point`.
## Default: world XY floor, height along +Z. Pass `sit_normal` / `plane_x` to
## place on an active plane (height along sit_normal, footprint along plane_x/y).
## Optional `size` (W,H,D mm) overrides the default; see `default_primitive_size`.
func insert_primitive(kind: String, world_point: Vector3, size := Vector3.ZERO,
		sit_normal := Vector3(0, 0, 1), plane_x := Vector3(1, 0, 0)) -> String:
	var p := world_point
	var s := size if size.x > 0.0 else default_primitive_size(kind)
	var n := sit_normal.normalized()
	if n.length_squared() < 1e-12:
		n = Vector3(0, 0, 1)
	var x := plane_x - n * plane_x.dot(n)
	if x.length_squared() < 1e-12:
		x = n.cross(Vector3(0, 0, 1))
		if x.length_squared() < 1e-12:
			x = Vector3.RIGHT
	x = x.normalized()
	var y := n.cross(x).normalized()
	var origin := p
	var a := 0.0
	var b := 0.0
	var c := 0.0
	match kind:
		"box":
			a = s.x
			b = s.y
			c = s.z
			origin = p - x * (s.x * 0.5) - y * (s.y * 0.5)
		"cylinder":
			# a=radius, b=height — HUD W/H are diameter; D is height.
			a = s.x * 0.5
			b = s.z
			c = 0.0
			origin = p
		"sphere":
			a = s.x * 0.5
			b = 0.0
			c = 0.0
			origin = p + n * (s.x * 0.5)
		"cone":
			# a=bottom radius, b=top radius, c=height
			a = s.x * 0.5
			b = s.y * 0.5
			c = s.z
			origin = p
		"torus":
			a = s.x * 0.5
			b = s.y * 0.5
			c = 0.0
			origin = p + n * (s.y * 0.5)
		_:
			push_error("unknown primitive kind: " + kind)
			return ""
	var fid := doc.graph_add_primitive(kind, a, b, c, origin)
	if fid == "":
		return ""
	# Stamp orientation when not the default Z-up / +X frame (regen rebuilds).
	var needs_frame := not n.is_equal_approx(Vector3(0, 0, 1)) \
			or not x.is_equal_approx(Vector3(1, 0, 0))
	if needs_frame:
		var params := _feature_params_by_id(fid)
		if not params.is_empty():
			params["origin"] = _vec3_to_param(origin)
			params["z_dir"] = _vec3_to_param(n)
			params["x_dir"] = _vec3_to_param(x)
			doc.graph_set_params(fid, JSON.stringify(params))
	var id := body_of_feature(fid)
	# Pretty name ("Box") is stamped in graph_add_primitive — same undo step.
	_after_mutation()
	if id != "":
		select_entity(id, "")
	return id


# --- Wave 6.5: mechanic-tool inserts (built from sketch + extrude / booleans) ---

## Read `jaw_af` from variables when present; default 10.0 mm when missing.
func _default_jaw_af() -> float:
	for v in doc.list_variables():
		var name := str(v.get("name", "")).strip_edges()
		if name == "jaw_af":
			var val: Variant = v.get("value", NAN)
			if typeof(val) == TYPE_FLOAT and not is_nan(val):
				return float(val)
			var expr := str(v.get("expr", ""))
			var parsed := expr.to_float()
			if parsed > 0.0:
				return parsed
	return 10.0


## Build a hexagonal prism aligned Z-up with across-flats `af_mm` and height `length_mm`.
## Uses a 30°-rotated hex so the AABB X-span equals AF exactly.
func insert_hex_driver_blank(af_mm := 0.0, length_mm := 20.0, origin := Vector3.ZERO) -> String:
	var af := af_mm if af_mm > 0.0 else _default_jaw_af()
	var R := af / sqrt(3.0)
	var sk := SxSketch.new()
	sk.set_plane(origin, Vector3(1, 0, 0), Vector3(0, 1, 0))
	var pts: PackedVector2Array = []
	for i in range(6):
		var th := deg_to_rad(30.0 + float(i) * 60.0)
		pts.append(Vector2(R * cos(th), R * sin(th)))
	for i in range(6):
		var a := pts[i]
		var b := pts[(i + 1) % 6]
		sk.add_line(a.x, a.y, b.x, b.y)
	var sk_fid: String = doc.graph_add_sketch(sk)
	if sk_fid == "":
		return ""
	var ex_fid: String = doc.graph_add_extrude(sk_fid, length_mm, false, "new", "")
	if ex_fid == "":
		return ""
	var id := body_of_feature(ex_fid)
	_after_mutation()
	if id != "":
		select_entity(id, "")
	return id


## Cylinder with a through hex cut (internal hex socket). Returns the body id.
func insert_hex_socket_blank(af_mm := 0.0, height_mm := 20.0, outer_d_mm := 0.0, origin := Vector3.ZERO) -> String:
	var af := af_mm if af_mm > 0.0 else _default_jaw_af()
	var od := outer_d_mm if outer_d_mm > 0.0 else maxf(af * 1.8, af + 6.0)
	var cyl: String = doc.add_cylinder(od * 0.5, height_mm, origin)
	if cyl == "":
		return ""
	# Make a slightly taller hex and cut it through.
	var hex: String = insert_hex_driver_blank(af, height_mm + 2.0, origin - Vector3(0, 0, 1.0))
	if hex == "":
		return cyl
	boolean_bodies(cyl, hex, "cut")
	_after_mutation()
	select_entity(cyl, "")
	return cyl


## Open-end wrench head blank: rectangular pad with a side-open hex notch.
## Geometry is approximate; AF tracks `jaw_af` (or 10 mm fallback).
func insert_open_end_blank(af_mm := 0.0, thickness_mm := 8.0, origin := Vector3.ZERO) -> String:
	var af := af_mm if af_mm > 0.0 else _default_jaw_af()
	var width := af * 2.0
	var length := af * 3.0
	# Base block centered at origin on XY; height along +Z.
	var base: String = doc.add_box(length, width, thickness_mm, origin - Vector3(length * 0.5, width * 0.5, 0.0))
	if base == "":
		return ""
	# Hex notch near one end, open to the side (positive Y).
	var notch_center := origin + Vector3(-length * 0.25, width * 0.5 - af * 0.35, 0.0)
	var hex: String = insert_hex_driver_blank(af, thickness_mm + 2.0, notch_center - Vector3(0, 0, 1.0))
	if hex != "":
		boolean_bodies(base, hex, "cut")
	_after_mutation()
	select_entity(base, "")
	return base


# --- feature graph helpers ---

func body_of_feature(fid: String) -> String:
	if fid == "":
		return ""
	for f in doc.graph_features():
		if f["id"] == fid:
			return f["output_body"]
	return ""


func feature_of_body(body_id: String) -> String:
	for f in doc.graph_features():
		if str(f.get("output_body", "")) == body_id:
			return str(f.get("id", ""))
	return ""


## Body that owns `face_id`. Prefers the live kernel list over the mesh cache.
func body_of_face(face_id: String) -> String:
	if face_id == "" or doc == null:
		return ""
	for body_id in doc.body_ids():
		if doc.get_face_ids(body_id).has(face_id):
			return str(body_id)
	var cached := _owner_body_of(face_id)
	return cached if cached != selected_body else ""


## Nearest hole/hex feature whose axis is within the tool radius of `point`
## (distance measured in the plane perpendicular to the hole direction so
## pocket-floor clicks still resolve).
func hole_feature_near_point(body_id: String, point: Vector3) -> String:
	var prim: String = feature_of_body(body_id)
	var best := ""
	var best_d := 1e9
	for f in doc.graph_features():
		if str(f.get("type", "")) != "hole":
			continue
		var raw: String = str(f.get("params", "{}"))
		var hp = JSON.parse_string(raw)
		if typeof(hp) != TYPE_DICTIONARY:
			continue
		if prim != "" and str(hp.get("target", "")) != prim:
			continue
		if not hp.has("position"):
			continue
		var arr = hp["position"]
		if typeof(arr) != TYPE_ARRAY or arr.size() < 3:
			continue
		var pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		var dir := Vector3(0, 0, 1)
		if hp.has("direction"):
			var darr = hp["direction"]
			if typeof(darr) == TYPE_ARRAY and darr.size() >= 3:
				dir = Vector3(float(darr[0]), float(darr[1]), float(darr[2]))
		if dir.length_squared() < 1e-12:
			dir = Vector3(0, 0, 1)
		dir = dir.normalized()
		var diam := evaluated_param_number(hp.get("diameter", 6.0), 6.0)
		var r := _hole_pick_radius(hp, diam)
		var delta := point - pos
		delta -= dir * delta.dot(dir)  # in-plane only
		var d := delta.length()
		if d <= r and d < best_d:
			best_d = d
			best = str(f.get("id", ""))
	return best


func _body_owning_hole(fid: String) -> String:
	for f in doc.graph_features():
		if str(f.get("id", "")) != fid:
			continue
		var hp = JSON.parse_string(str(f.get("params", "{}")))
		if typeof(hp) != TYPE_DICTIONARY:
			return ""
		return body_of_feature(str(hp.get("target", "")))
	return ""


## Radius that still counts as "on this hole": hex vertices sit at AF/√3.
func _hole_pick_radius(hp: Dictionary, diam: float) -> float:
	if str(hp.get("type", "")) == "hex":
		return diam / sqrt(3.0) + 0.5
	return maxf(diam * 0.55, 3.0)


## Through-void pick: the ray misses the solid, so test it against each hole axis
## in the plane through the stored position.
func hole_feature_along_ray(origin: Vector3, direction: Vector3) -> String:
	var dir := direction.normalized() if direction.length_squared() > 1e-12 else direction
	if dir.length_squared() < 1e-12:
		return ""
	var best := ""
	var best_d := 1e9
	for f in doc.graph_features():
		if str(f.get("type", "")) != "hole":
			continue
		var hp = JSON.parse_string(str(f.get("params", "{}")))
		if typeof(hp) != TYPE_DICTIONARY or not hp.has("position"):
			continue
		var arr = hp["position"]
		if typeof(arr) != TYPE_ARRAY or arr.size() < 3:
			continue
		var pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		var axis := Vector3(0, 0, 1)
		if hp.has("direction"):
			var darr = hp["direction"]
			if typeof(darr) == TYPE_ARRAY and darr.size() >= 3:
				axis = Vector3(float(darr[0]), float(darr[1]), float(darr[2]))
		if axis.length_squared() < 1e-12:
			axis = Vector3(0, 0, 1)
		axis = axis.normalized()
		var denom := dir.dot(axis)
		if absf(denom) < 1e-6:
			continue
		var t := (pos - origin).dot(axis) / denom
		if t <= 1e-4:
			continue
		var hit: Vector3 = origin + dir * t
		var delta := hit - pos
		delta -= axis * delta.dot(axis)
		var diam := evaluated_param_number(hp.get("diameter", 6.0), 6.0)
		var r := _hole_pick_radius(hp, diam)
		var d := delta.length()
		if d <= r and d < best_d:
			best_d = d
			best = str(f.get("id", ""))
	return best


## Number or `=jaw_af+clearance` style expression. A trailing junk token uses `fallback`.
func evaluated_param_number(value, fallback: float) -> float:
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	var s := str(value).strip_edges()
	if s.begins_with("="):
		s = s.substr(1).strip_edges()
	if s == "":
		return fallback
	if s.is_valid_float():
		return float(s)
	var vars := {}
	for entry in doc.list_variables():
		var nm := str(entry.get("name", "")).strip_edges()
		var val = entry.get("value", NAN)
		if nm != "" and typeof(val) == TYPE_FLOAT and not is_nan(val):
			vars[nm] = float(val)
	var idx := [0]
	var n := _parse_add(s, idx, vars)
	_skip_spaces(s, idx)
	if idx[0] < s.length():
		return fallback
	return n


func _parse_add(s: String, idx: Array, vars: Dictionary) -> float:
	var v := _parse_term(s, idx, vars)
	while idx[0] < s.length():
		_skip_spaces(s, idx)
		if idx[0] >= s.length():
			break
		var c := s[idx[0]]
		if c == "+":
			idx[0] += 1
			v += _parse_term(s, idx, vars)
		elif c == "-":
			idx[0] += 1
			v -= _parse_term(s, idx, vars)
		else:
			break
	return v


func _parse_term(s: String, idx: Array, vars: Dictionary) -> float:
	var v := _parse_unary(s, idx, vars)
	while idx[0] < s.length():
		_skip_spaces(s, idx)
		if idx[0] >= s.length():
			break
		var c := s[idx[0]]
		if c == "*":
			idx[0] += 1
			v *= _parse_unary(s, idx, vars)
		elif c == "/":
			idx[0] += 1
			var d := _parse_unary(s, idx, vars)
			v = v / d if absf(d) > 1e-12 else v
		else:
			break
	return v


func _parse_unary(s: String, idx: Array, vars: Dictionary) -> float:
	_skip_spaces(s, idx)
	if idx[0] < s.length() and s[idx[0]] == "-":
		idx[0] += 1
		return -_parse_unary(s, idx, vars)
	if idx[0] < s.length() and s[idx[0]] == "+":
		idx[0] += 1
		return _parse_unary(s, idx, vars)
	if idx[0] < s.length() and s[idx[0]] == "(":
		idx[0] += 1
		var val := _parse_add(s, idx, vars)
		_skip_spaces(s, idx)
		if idx[0] < s.length() and s[idx[0]] == ")":
			idx[0] += 1
		return val
	return _parse_atom(s, idx, vars)


func _parse_atom(s: String, idx: Array, vars: Dictionary) -> float:
	_skip_spaces(s, idx)
	var start := int(idx[0])
	if start >= s.length():
		return 0.0
	var ch0 := s[start]
	if ch0.is_valid_int() or ch0 == ".":
		var end := start + 1
		while end < s.length() and (s[end].is_valid_int() or s[end] == "."):
			end += 1
		idx[0] = end
		return float(s.substr(start, end - start))
	var end2 := start
	while end2 < s.length():
		var ch := s[end2]
		var ident := ch == "_" or (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z")
		if end2 > start and ch >= "0" and ch <= "9":
			ident = true
		if not ident:
			break
		end2 += 1
	idx[0] = end2
	var name := s.substr(start, end2 - start)
	if vars.has(name):
		return float(vars[name])
	return 0.0


func _skip_spaces(s: String, idx: Array) -> void:
	while idx[0] < s.length() and (s[idx[0]] == " " or s[idx[0]] == "\t"):
		idx[0] += 1


## Feature dict for the body, or {} when it is not a timeline feature.
func feature_info(body_id: String) -> Dictionary:
	var fid := feature_of_body(body_id)
	if fid == "":
		return {}
	for f in doc.graph_features():
		if f["id"] == fid:
			return f
	return {}


## Parsed params of a body's owning feature, or {}.
func feature_params(body_id: String) -> Dictionary:
	var info := feature_info(body_id)
	if info.is_empty():
		return {}
	var parsed = JSON.parse_string(info.get("params", "{}"))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## True when the body is a resizable timeline primitive.
func is_primitive_body(body_id: String) -> bool:
	var info := feature_info(body_id)
	return not info.is_empty() and str(info.get("type", "")) == "primitive"


## True when the body is an import_step / import_stl feature (uniform scale).
func is_import_body(body_id: String) -> bool:
	var info := feature_info(body_id)
	if info.is_empty():
		return false
	var t := str(info.get("type", ""))
	return t == "import_step" or t == "import_stl"


## True when W×H×D (or uniform scale) can be edited on the selection.
func is_scalable_body(body_id: String) -> bool:
	return is_primitive_body(body_id) or is_import_body(body_id)


## Combined selection AABB in model space: {min, max, size, center} or {}.
func selection_bbox() -> Dictionary:
	var ids: Array[String] = []
	for b in selected_bodies:
		ids.append(b)
	if ids.is_empty() and selected_body != "":
		ids.append(selected_body)
	if ids.is_empty():
		return {}
	var mn := Vector3(1e12, 1e12, 1e12)
	var mx := Vector3(-1e12, -1e12, -1e12)
	var any := false
	for id in ids:
		var bb: Dictionary = doc.measure_bbox(id)
		if bb.is_empty():
			continue
		any = true
		mn = mn.min(bb["min"])
		mx = mx.max(bb["max"])
	if not any:
		return {}
	return {"min": mn, "max": mx, "size": mx - mn, "center": (mn + mx) * 0.5}


## Resize a primitive body so its AABB becomes `new_min`..`new_max`.
## Returns false when the body is not a primitive or the edit fails.
## Cylinders / cones honor optional `z_dir` so end-face stretches change length
## after a rotate, instead of rewriting an upright Z-axis solid.
func resize_primitive_aabb(body_id: String, new_min: Vector3, new_max: Vector3) -> bool:
	if not is_primitive_body(body_id):
		return false
	var info := feature_info(body_id)
	var params := feature_params(body_id)
	if params.is_empty():
		return false
	var size := new_max - new_min
	if size.x < 0.1 or size.y < 0.1 or size.z < 0.1:
		return false
	var old_bb: Dictionary = doc.measure_bbox(body_id)
	var old_min: Vector3 = old_bb["min"] if not old_bb.is_empty() else new_min
	var old_max: Vector3 = old_bb["max"] if not old_bb.is_empty() else new_max
	var old_size := old_max - old_min
	# Remap hole/hex positions into the new AABB so W/H/D edit keeps openings.
	var hole_updates: Array = []  # {fid, params}
	var prim_fid: String = str(info.get("id", ""))
	for f in doc.graph_features():
		if str(f.get("type", "")) != "hole":
			continue
		var raw: String = str(f.get("params", "{}"))
		var hp = JSON.parse_string(raw)
		if typeof(hp) != TYPE_DICTIONARY:
			continue
		if str(hp.get("target", "")) != prim_fid:
			continue
		if not hp.has("position"):
			continue
		var arr = hp["position"]
		if typeof(arr) != TYPE_ARRAY or arr.size() < 3:
			continue
		var pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		var fx := 0.5
		var fy := 0.5
		var fz := 1.0
		if old_size.x > 1e-6:
			fx = clampf((pos.x - old_min.x) / old_size.x, 0.0, 1.0)
		if old_size.y > 1e-6:
			fy = clampf((pos.y - old_min.y) / old_size.y, 0.0, 1.0)
		if old_size.z > 1e-6:
			fz = clampf((pos.z - old_min.z) / old_size.z, 0.0, 1.0)
		var npos := Vector3(
			new_min.x + fx * size.x,
			new_min.y + fy * size.y,
			new_min.z + fz * size.z)
		if str(hp.get("type", "")) == "hex":
			var af := evaluated_param_number(hp.get("diameter", 10.0), 10.0)
			var hdir := Vector3(0, 0, -1)
			if hp.has("direction"):
				var darr = hp["direction"]
				if typeof(darr) == TYPE_ARRAY and darr.size() >= 3:
					hdir = Vector3(float(darr[0]), float(darr[1]), float(darr[2]))
			npos = _clamp_hex_center(npos, hdir, af, new_min, new_max)
		hp["position"] = [npos.x, npos.y, npos.z]
		hole_updates.append({"fid": str(f.get("id")), "params": hp})
	var kind := str(params.get("kind", "box"))
	match kind:
		"box":
			params["a"] = size.x
			params["b"] = size.y
			params["c"] = size.z
			params["origin"] = [new_min.x, new_min.y, new_min.z]
		"cylinder":
			_apply_cyl_cone_aabb_params(params, size, new_min, new_max, false)
		"sphere":
			var r2 := minf(size.x, minf(size.y, size.z)) * 0.5
			params["a"] = r2
			params["origin"] = [new_min.x + r2, new_min.y + r2, new_min.z + r2]
		"cone":
			_apply_cyl_cone_aabb_params(params, size, new_min, new_max, true)
		"torus":
			params["a"] = size.x * 0.5
			params["b"] = size.z * 0.5
			params["origin"] = [new_min.x + size.x * 0.5, new_min.y + size.y * 0.5,
					new_min.z + size.z * 0.5]
		_:
			return false
	# Write remapped holes first (no regen), then primitive (one regen).
	for u in hole_updates:
		if doc.has_method("graph_set_params_no_regen"):
			doc.graph_set_params_no_regen(str(u["fid"]), JSON.stringify(u["params"]))
		else:
			doc.graph_set_params(str(u["fid"]), JSON.stringify(u["params"]))
	var keep := body_id
	if not doc.graph_set_params(info["id"], JSON.stringify(params)):
		return false
	_after_mutation()
	select_entity(keep, "")
	if hole_updates.size() > 0:
		# Soft toast via document_changed consumers; ops panel may also note.
		pass
	return true


static func _param_vec3(params: Dictionary, key: String, fallback: Vector3) -> Vector3:
	if not params.has(key):
		return fallback
	var v = params[key]
	if typeof(v) != TYPE_ARRAY and typeof(v) != TYPE_PACKED_FLOAT32_ARRAY \
			and typeof(v) != TYPE_PACKED_FLOAT64_ARRAY:
		return fallback
	if v.size() < 3:
		return fallback
	return Vector3(float(v[0]), float(v[1]), float(v[2]))


static func _vec3_to_param(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


## Map a world AABB onto cylinder/cone params using `z_dir` (default +Z).
static func _apply_cyl_cone_aabb_params(params: Dictionary, size: Vector3,
		new_min: Vector3, new_max: Vector3, is_cone: bool) -> void:
	var z := _param_vec3(params, "z_dir", Vector3(0, 0, 1))
	if z.length_squared() < 1e-12:
		z = Vector3(0, 0, 1)
	else:
		z = z.normalized()
	var axis := _dominant_axis(z)
	var height: float = size[axis]
	var r_a := size[(axis + 1) % 3]
	var r_b := size[(axis + 2) % 3]
	var r := minf(r_a, r_b) * 0.5
	params["a"] = r
	if is_cone:
		params["b"] = float(params.get("b", 0.0))
		params["c"] = height
	else:
		params["b"] = height
	var center := (new_min + new_max) * 0.5
	var origin := center - z * (height * 0.5)
	params["origin"] = _vec3_to_param(origin)
	params["z_dir"] = _vec3_to_param(z)
	if not params.has("x_dir"):
		var x := Vector3(1, 0, 0) if absf(z.dot(Vector3(1, 0, 0))) < 0.9 else Vector3(0, 0, -1)
		x = (x - z * x.dot(z)).normalized()
		params["x_dir"] = _vec3_to_param(x)


static func _dominant_axis(v: Vector3) -> int:
	if absf(v.x) >= absf(v.y) and absf(v.x) >= absf(v.z):
		return 0
	if absf(v.y) >= absf(v.x) and absf(v.y) >= absf(v.z):
		return 1
	return 2


## Re-read cylinder/cone radius+height+origin from the live body AABB so a prior
## push/pull (or any BREP edit) does not get wiped by the next parametric regen.
func _sync_cyl_cone_params_from_body(body_id: String, params: Dictionary) -> void:
	var kind := str(params.get("kind", ""))
	if kind != "cylinder" and kind != "cone":
		return
	var bb: Dictionary = doc.measure_bbox(body_id)
	if bb.is_empty():
		return
	_apply_cyl_cone_aabb_params(params, bb["max"] - bb["min"], bb["min"], bb["max"],
			kind == "cone")


func graph_changed() -> void:
	refreshing_graph = true
	clear_selection()
	refreshing_graph = false
	_after_mutation()


## Keep a hex center on the resized box. Inset the axes perpendicular to the
## hole direction by the circumradius (AF/√3), plus 0.5 mm when the face allows.
func _clamp_hex_center(pos: Vector3, direction: Vector3, af: float,
		mn: Vector3, mx: Vector3) -> Vector3:
	var n := direction.normalized() if direction.length_squared() > 1e-12 else Vector3(0, 0, -1)
	var r := maxf(af, 0.0) / sqrt(3.0)
	var out := pos
	for axis in range(3):
		if absf(n[axis]) > 0.75:
			continue
		var span: float = mx[axis] - mn[axis]
		var half := span * 0.5
		var margin := r + 0.5
		if half <= r + 0.05:
			margin = maxf(0.0, half - 0.05)
		elif half < margin:
			margin = r
		out[axis] = clampf(out[axis], mn[axis] + margin, mx[axis] - margin)
	return out


## Boolean two bodies. Timeline-owned bodies get a graph Boolean feature so later
## primitive edits / regenerates keep the cut (tool stays consumed). Free bodies
## use the imperative boolean_op path.
func boolean_bodies(target: String, tool: String, op: String) -> bool:
	if target == "" or tool == "" or target == tool:
		return false
	var target_fid := feature_of_body(target)
	var tool_fid := feature_of_body(tool)
	if target_fid != "" and tool_fid != "":
		var fid := doc.graph_add_boolean(op, target_fid, tool_fid)
		if fid == "":
			return false
		_after_mutation()
		return true
	if not doc.boolean_op(target, tool, op, false):
		return false
	_after_mutation()
	return true


# --- selection ---

## Ray in model space. Returns true on hit. With `additive` (Shift/Ctrl+click) the
## hit entity is toggled into the multi-select sets instead of replacing the
## selection: a face (or edge) when the hit body is already selected, else
## the whole body. Hidden bodies are skipped (pick-through).
func select_ray(origin: Vector3, direction: Vector3, additive := false) -> bool:
	var hit: Dictionary = _pick_visible(origin, direction)
	if hit.is_empty():
		var void_fid := hole_feature_along_ray(origin, direction)
		if void_fid != "" and not additive:
			var owner := _body_owning_hole(void_fid)
			if owner != "":
				select_entity(owner, "")
			hole_feature_picked.emit(void_fid)
			return true
		if not additive:
			clear_selection()
		return false
	# Record the pick before selection logic so armed ops (hole place, etc.)
	# receive the hit point via the `picked` signal / last_pick_point.
	last_pick_point = hit["point"]
	picked.emit(hit["body"], hit["face"], hit["point"])
	if additive:
		_toggle_hit(hit)
		return true
	# Prefer selecting a hole/hex feature when the click is on its pocket.
	var hole_fid: String = hole_feature_near_point(str(hit["body"]), hit["point"] as Vector3)
	if hole_fid != "":
		select_entity(str(hit["body"]), "")
		hole_feature_picked.emit(hole_fid)
		return true
	# First click on a body selects the body; clicking again refines to an
	# edge (when the hit point is within tolerance of one) or the hit face.
	if selected_body == hit["body"]:
		var edge := _edge_near_point(hit["body"], hit["point"])
		if edge != "" and edge != selected_edge:
			select_edge(hit["body"], edge)
			return true
		if selected_face != hit["face"]:
			select_entity(hit["body"], hit["face"])
			return true
	select_entity(hit["body"], "")
	return true


## Kernel pick that advances past hidden bodies so the next solid can be hit.
func _to_model(p: Vector3) -> Vector3:
	if not print_preview_enabled or _print_basis == Basis.IDENTITY:
		return p
	return _print_basis.inverse() * p


func _to_print(p: Vector3) -> Vector3:
	if not print_preview_enabled or _print_basis == Basis.IDENTITY:
		return p
	return _print_basis * p


func _pick_visible(origin: Vector3, direction: Vector3) -> Dictionary:
	var d := direction.normalized() if direction.length_squared() > 1e-12 else direction
	var o := origin
	if print_preview_enabled and _print_basis != Basis.IDENTITY:
		var o2 := _to_model(o)
		d = (_to_model(o + d) - o2)
		if d.length_squared() > 1e-12:
			d = d.normalized()
		o = o2
	for _i in range(32):
		var hit: Dictionary = doc.pick(o, d)
		if hit.is_empty():
			return {}
		if not hidden_bodies.has(hit["body"]):
			if hit.has("point") and hit["point"] is Vector3:
				hit["point"] = _to_print(hit["point"])
			return hit
		var pt: Vector3 = hit["point"]
		o = pt + d * 0.05
	return {}


func _toggle_hit(hit: Dictionary) -> void:
	var body: String = hit["body"]
	var body_selected := body == selected_body or selected_bodies.has(body)
	# In a multi-body set, ctrl+click on a member deselects it (SolidWorks
	# behavior); refinement to faces/edges applies to single-body selections.
	if selected_bodies.size() > 1 and selected_bodies.has(body):
		selected_bodies.erase(body)
	elif body_selected:
		# Refine within an already-selected body: edge first, then face.
		var edge := _edge_near_point(body, hit["point"])
		if edge != "":
			_toggle_in(selected_edges, edge)
		else:
			_toggle_in(selected_faces, hit["face"])
		# Keep the body's whole-body tint only if it has no sub-selection left.
		if selected_faces.is_empty() and selected_edges.is_empty():
			if not selected_bodies.has(body):
				selected_bodies.append(body)
		else:
			selected_bodies.erase(body)
	else:
		_toggle_in(selected_bodies, body)
	_sync_primary_from_sets()
	_apply_selection_materials()
	_highlight_edge()
	selection_changed.emit(selected_body, selected_face)


func _toggle_in(arr: Array[String], id: String) -> void:
	if arr.has(id):
		arr.erase(id)
	else:
		arr.append(id)


## Primary selection mirrors the most recently added set entry so existing
## single-select consumers (panels, cards) keep working during multi-select.
func _sync_primary_from_sets() -> void:
	if not selected_edges.is_empty():
		selected_edge = selected_edges.back()
		selected_body = _owner_body_of(selected_edge)
		selected_face = ""
	elif not selected_faces.is_empty():
		selected_face = selected_faces.back()
		selected_edge = ""
		selected_body = _owner_body_of(selected_face)
	elif not selected_bodies.is_empty():
		selected_body = selected_bodies.back()
		selected_face = ""
		selected_edge = ""
	else:
		selected_body = ""
		selected_face = ""
		selected_edge = ""


func _owner_body_of(subshape_id: String) -> String:
	for body_id in _face_ids:
		var faces: PackedStringArray = _face_ids[body_id]
		if faces.has(subshape_id):
			return body_id
	# Not a face: check edges per body.
	for body_id in _body_nodes:
		var lines: Dictionary = doc.get_edge_lines(body_id)
		if lines.has(subshape_id):
			return body_id
	return selected_body


## Number of selected entities across all sets (0 when nothing selected).
func selection_size() -> int:
	var n := selected_bodies.size() + selected_faces.size() + selected_edges.size()
	if n == 0 and selected_body != "":
		n = 1
	return n


## Closest edge of `body_id` to a model-space point, "" when none in tolerance.
func _edge_near_point(body_id: String, point: Vector3) -> String:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return edge_near_point(body_id, point, EDGE_PICK_TOLERANCE, cam)


## Public edge pick with optional wider tolerance (armed fillet / chamfer).
func edge_near_point(body_id: String, point: Vector3, tolerance_mm: float = EDGE_PICK_TOLERANCE, camera: Camera3D = null) -> String:
	var lines: Dictionary = doc.get_edge_lines(body_id)
	if camera == null:
		var best_id := ""
		var best_d := tolerance_mm
		for edge_id in lines:
			var pts: PackedVector3Array = lines[edge_id]
			for i in range(pts.size() - 1):
				var d := SketchGeom.point_segment_distance_3d(point, pts[i], pts[i + 1])
				if d < best_d:
					best_d = d
					best_id = edge_id
		return best_id
	var ray := (-camera.global_transform.basis.z).normalized()
	var screen := camera.unproject_position(_model_to_world(point))
	var best_id := ""
	var best_px := INF
	var best_align := -1.0
	for edge_id in lines:
		var pts: PackedVector3Array = lines[edge_id]
		var d3 := INF
		for i in range(pts.size() - 1):
			d3 = minf(d3, SketchGeom.point_segment_distance_3d(point, pts[i], pts[i + 1]))
		if d3 >= tolerance_mm:
			continue
		var px := _polyline_screen_distance(camera, screen, pts)
		var align := absf(_model_to_world_dir(edge_direction(body_id, str(edge_id))).dot(ray))
		var closer := px < best_px - EDGE_PICK_SCREEN_TIE_PX
		var tie := absf(px - best_px) <= EDGE_PICK_SCREEN_TIE_PX
		if best_id == "" or closer or (tie and align > best_align + EdgeScreenPick.ALIGN):
			best_id = str(edge_id)
			best_px = px
			best_align = align
	return best_id


## Screen position of a model-space point under `camera`.
func model_to_screen(camera: Camera3D, point: Vector3) -> Vector2:
	return camera.unproject_position(_model_to_world(point))


## Closest edge of `body_id` to a screen position, within `max_px`, "" when none.
## Ranking is EdgeScreenPick: the edge under the cursor, then the end-on
## edge, then the nearer of two stacked twins.
func edge_near_screen(body_id: String, camera: Camera3D, screen: Vector2, max_px: float) -> String:
	var lines: Dictionary = doc.get_edge_lines(body_id)
	var ray := (-camera.global_transform.basis.z).normalized()
	var best_id := ""
	var best: EdgeScreenPick = null
	for edge_id in lines:
		var near := _polyline_screen_nearest(camera, screen, lines[edge_id])
		var px: float = near["px"]
		if px > max_px or not _edge_point_visible(camera, near["point"]):
			continue
		var edge_dir := _model_to_world_dir(edge_direction(body_id, str(edge_id)))
		var align := absf(edge_dir.dot(ray))
		var cam_d := camera.global_position.distance_to(_model_to_world(near["point"]))
		var rank := EdgeScreenPick.new(px, align, cam_d, edge_dir)
		if best == null or rank.beats(best):
			best = rank
			best_id = str(edge_id)
	return best_id


## Millimetres from `camera` to the midpoint of `edge_id`.
func edge_camera_distance(body_id: String, edge_id: String, camera: Camera3D) -> float:
	if camera == null or edge_id == "":
		return INF
	var pts := _edge_polyline(body_id, edge_id)
	if pts.size() < 2:
		return INF
	var mid: Vector3 = pts[0].lerp(pts[pts.size() - 1], 0.5)
	return camera.global_position.distance_to(_model_to_world(mid))


func _model_to_world(p: Vector3) -> Vector3:
	return to_global(p) if is_inside_tree() else p


func _model_to_world_dir(d: Vector3) -> Vector3:
	if not is_inside_tree() or d.length_squared() < 1e-12:
		return d
	return (global_transform.basis * d).normalized()


func _polyline_screen_distance(camera: Camera3D, screen: Vector2, pts: PackedVector3Array) -> float:
	return _polyline_screen_nearest(camera, screen, pts)["px"]


## Closest approach of the projected polyline to `screen`: {px, point (model space)}.
func _polyline_screen_nearest(camera: Camera3D, screen: Vector2, pts: PackedVector3Array) -> Dictionary:
	var best := INF
	var best_pt := Vector3.ZERO
	var best_cam := INF
	for i in range(pts.size() - 1):
		var wa := _model_to_world(pts[i])
		var wb := _model_to_world(pts[i + 1])
		if camera.is_position_behind(wa) and camera.is_position_behind(wb):
			continue
		var a := camera.unproject_position(wa)
		var b := camera.unproject_position(wb)
		var ab := b - a
		# An end-on segment projects to one pixel, so the closest-point `t`
		# collapses to 0 and only the first vertex is tested. Sample both
		# ends; the one nearer the camera is the end the viewer can see.
		var samples: Array[Vector3] = [pts[i], pts[i + 1]]
		if ab.length_squared() >= 1e-6:
			var t := clampf((screen - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			samples = [pts[i].lerp(pts[i + 1], t)]
		for model_pt in samples:
			var world := _model_to_world(model_pt)
			if camera.is_position_behind(world):
				continue
			var sp := camera.unproject_position(world)
			var d := screen.distance_to(sp)
			var cam_d := camera.global_position.distance_squared_to(world)
			var closer := d < best - 0.01
			if closer:
				best = d
				best_pt = model_pt
				best_cam = cam_d
			elif absf(d - best) <= 0.01 and cam_d < best_cam:
				if d < best:
					best = d
				best_pt = model_pt
				best_cam = cam_d
	return {"px": best, "point": best_pt}


## False when a solid face sits between the camera and `model_pt` (a hidden edge
## must not be snapped to through a wall).
func _edge_point_visible(camera: Camera3D, model_pt: Vector3) -> bool:
	var world_pt := _model_to_world(model_pt)
	var sp := camera.unproject_position(world_pt)
	var wo := camera.project_ray_origin(sp)
	var wd := camera.project_ray_normal(sp)
	var o := to_local(wo) if is_inside_tree() else wo
	var d := (to_local(wo + wd) - o) if is_inside_tree() else wd
	if d.length_squared() < 1e-12:
		return true
	d = d.normalized()
	var dist := (model_pt - o).dot(d)
	var hit: Dictionary = doc.pick(o, d)
	if hit.is_empty() or not (hit.get("point") is Vector3):
		return true
	var hit_dist := ((hit["point"] as Vector3) - o).dot(d)
	return hit_dist >= dist - maxf(0.3, dist * 0.002)


## Closest point on any edge of `body_id` to `point` (no pick tolerance).
## Returns `point` unchanged when the body has no edge polylines.
func closest_edge_point(body_id: String, point: Vector3) -> Vector3:
	var lines: Dictionary = doc.get_edge_lines(body_id)
	var best := point
	var best_d := INF
	for edge_id in lines:
		var pts: PackedVector3Array = lines[edge_id]
		for i in range(pts.size() - 1):
			var q := SketchGeom.closest_point_on_segment_3d(point, pts[i], pts[i + 1])
			var d := point.distance_squared_to(q)
			if d < best_d:
				best_d = d
				best = q
	return best


## Snap candidates for tap-measure / planting the X: corners, edge midpoints,
## and face (surface) midpoints. Nearest Euclidean wins.
func measure_snap_candidates(body_id: String) -> Array[Vector3]:
	var candidates: Array[Vector3] = []
	var bb: Dictionary = doc.measure_bbox(body_id)
	if not bb.is_empty():
		var mn: Vector3 = bb["min"]
		var mx: Vector3 = bb["max"]
		for x in [mn.x, mx.x]:
			for y in [mn.y, mx.y]:
				for z in [mn.z, mx.z]:
					candidates.append(Vector3(x, y, z))
	var lines: Dictionary = doc.get_edge_lines(body_id)
	for edge_id in lines:
		var pts: PackedVector3Array = lines[edge_id]
		if pts.is_empty():
			continue
		candidates.append(pts[0])
		if pts.size() > 1:
			candidates.append(pts[pts.size() - 1])
			candidates.append(_polyline_midpoint(pts))
	for face_id in doc.get_face_ids(body_id):
		candidates.append(doc.face_midpoint(face_id))
	return candidates


func _polyline_midpoint(pts: PackedVector3Array) -> Vector3:
	if pts.size() < 2:
		return pts[0] if pts.size() == 1 else Vector3.ZERO
	var total := 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total < 1e-12:
		return pts[0]
	var half := total * 0.5
	var acc := 0.0
	for i in range(pts.size() - 1):
		var seg := pts[i].distance_to(pts[i + 1])
		if acc + seg >= half:
			var t := 0.0 if seg < 1e-12 else (half - acc) / seg
			return pts[i].lerp(pts[i + 1], t)
		acc += seg
	return pts[pts.size() - 1]


## Closest measure snap (corner / edge mid / surface mid) to `point`.
func closest_measure_snap(body_id: String, point: Vector3) -> Vector3:
	var candidates := measure_snap_candidates(body_id)
	if candidates.is_empty():
		return closest_edge_point(body_id, point)
	var best: Vector3 = candidates[0]
	var best_d := point.distance_squared_to(best)
	for i in range(1, candidates.size()):
		var c: Vector3 = candidates[i]
		var d := point.distance_squared_to(c)
		if d < best_d:
			best_d = d
			best = c
	return best


## Closest corner to `point` — AABB corners plus edge endpoints (vertices).
## Used when planting / replanting the measure X so it snaps to corners.
## Prefer `closest_measure_snap` for full corner + mid + surface snap.
func closest_corner_point(body_id: String, point: Vector3) -> Vector3:
	var candidates: Array[Vector3] = []
	var bb: Dictionary = doc.measure_bbox(body_id)
	if not bb.is_empty():
		var mn: Vector3 = bb["min"]
		var mx: Vector3 = bb["max"]
		for x in [mn.x, mx.x]:
			for y in [mn.y, mx.y]:
				for z in [mn.z, mx.z]:
					candidates.append(Vector3(x, y, z))
	var lines: Dictionary = doc.get_edge_lines(body_id)
	for edge_id in lines:
		var pts: PackedVector3Array = lines[edge_id]
		if pts.is_empty():
			continue
		candidates.append(pts[0])
		if pts.size() > 1:
			candidates.append(pts[pts.size() - 1])
	if candidates.is_empty():
		return closest_edge_point(body_id, point)
	var best: Vector3 = candidates[0]
	var best_d := point.distance_squared_to(best)
	for i in range(1, candidates.size()):
		var c: Vector3 = candidates[i]
		var d := point.distance_squared_to(c)
		if d < best_d:
			best_d = d
			best = c
	return best


## Foot of the perpendicular from `from` onto `body_id` (closest surface point).
## Falls back to closest edge point when the kernel query fails.
func closest_surface_point(body_id: String, from: Vector3) -> Vector3:
	var r: Dictionary = doc.closest_point_on(body_id, from)
	if not r.is_empty() and r.has("point_b"):
		return r["point_b"] as Vector3
	return closest_edge_point(body_id, from)


## Distance from `point` to the tessellated polyline of `edge_id`, or INF.
func edge_distance_to_point(body_id: String, edge_id: String, point: Vector3) -> float:
	var pts := _edge_polyline(body_id, edge_id)
	if pts.size() < 2:
		return INF
	var best := INF
	for i in range(pts.size() - 1):
		best = minf(best, SketchGeom.point_segment_distance_3d(point, pts[i], pts[i + 1]))
	return best


## True when `a` and `b` are the same id or occupy the same curve (seam split /
## coincident twins that fillet pick can resolve as two UUIDs).
func edges_share_geometry(body_id: String, a: String, b: String) -> bool:
	var ia := str(a)
	var ib := str(b)
	if ia == "" or ib == "":
		return false
	if ia == ib:
		return true
	var pa := _edge_polyline(body_id, ia)
	var pb := _edge_polyline(body_id, ib)
	if pa.size() < 2 or pb.size() < 2:
		return false
	var a0 := pa[0]
	var a1 := pa[pa.size() - 1]
	var b0 := pb[0]
	var b1 := pb[pb.size() - 1]
	var same := a0.distance_to(b0) <= 0.25 and a1.distance_to(b1) <= 0.25
	var flip := a0.distance_to(b1) <= 0.25 and a1.distance_to(b0) <= 0.25
	if not (same or flip):
		return false
	var la := float(doc.measure_edge_length(ia))
	var lb := float(doc.measure_edge_length(ib))
	return absf(la - lb) <= 0.2


func _edge_polyline(body_id: String, edge_id: String) -> PackedVector3Array:
	var lines: Dictionary = doc.get_edge_lines(body_id)
	if lines.has(edge_id):
		return lines[edge_id]
	var want := str(edge_id)
	for k in lines:
		if str(k) == want:
			return lines[k]
	return PackedVector3Array()


## Screen-pixel distance from `screen` to the projected polyline of `edge_id`.
func edge_screen_distance(body_id: String, edge_id: String, camera: Camera3D, screen: Vector2) -> float:
	if camera == null:
		return INF
	var pts := _edge_polyline(body_id, edge_id)
	if pts.size() < 2:
		return INF
	return _polyline_screen_distance(camera, screen, pts)


func offer_edge(edge_id: String) -> void:
	_offered_edge = edge_id


func take_offered_edge() -> String:
	var id := _offered_edge
	_offered_edge = ""
	return id


func select_edge(body_id: String, edge_id: String) -> void:
	selected_body = body_id
	selected_face = ""
	selected_edge = edge_id
	selected_bodies.clear()
	selected_faces.clear()
	selected_edges.assign([edge_id] if edge_id != "" else [])
	_apply_selection_materials()
	_highlight_edge()
	selection_changed.emit(selected_body, selected_face)


func pick_info(origin: Vector3, direction: Vector3) -> Dictionary:
	return _pick_visible(origin, direction)


## Select every visible body whose center unprojects inside `rect` (screen space).
## With `additive` false, replaces the selection; with true, unions into
## `selected_bodies`. Primary selection syncs to the last body in the set.
func select_in_rect(rect: Rect2, camera: Camera3D, model_space: Node3D,
		additive := false, crossing := false) -> void:
	var band := rect.abs()
	var hits: Array[String] = []
	for id in _body_nodes:
		if hidden_bodies.has(id):
			continue
		var scr: Rect2 = body_screen_aabb(id, camera, model_space)
		if scr.size == Vector2.ZERO:
			continue
		var ok := band.encloses(scr) if not crossing else band.intersects(scr)
		if ok:
			hits.append(id)
	var ihits: Array[String] = []
	for id in _instance_nodes:
		var inode: MeshInstance3D = _instance_nodes[id]
		if inode == null or inode.mesh == null or not inode.visible:
			continue
		var scr_i: Rect2 = _node_screen_aabb(inode, camera)
		if scr_i.size == Vector2.ZERO:
			continue
		var ok_i := band.encloses(scr_i) if not crossing else band.intersects(scr_i)
		if ok_i:
			ihits.append(str(id))
	if not ihits.is_empty():
		if additive:
			for id in ihits:
				if not selected_instances.has(id):
					selected_instances.append(id)
		else:
			selected_instances.assign(ihits)
			selected_bodies.clear()
			selected_faces.clear()
			selected_edges.clear()
			selected_body = ""
			selected_face = ""
			selected_edge = ""
		selected_instance = selected_instances[selected_instances.size() - 1]
		_apply_instance_highlight()
		_apply_selection_materials()
		selection_changed.emit("", "")
		return
	if not additive:
		selected_bodies.assign(hits)
		selected_faces.clear()
		selected_edges.clear()
	else:
		for id in hits:
			if not selected_bodies.has(id):
				selected_bodies.append(id)
	_sync_primary_from_sets()
	_apply_selection_materials()
	_highlight_edge()
	selection_changed.emit(selected_body, selected_face)


## Axis-aligned screen rect covering the body's mesh AABB, or zero-size if behind.
## `model_space` is unused (kept for call-site symmetry with pad picks).
func body_screen_aabb(body_id: String, camera: Camera3D, _model_space: Node3D = null) -> Rect2:
	return _node_screen_aabb(_body_nodes.get(body_id), camera)


static func _node_screen_aabb(node: MeshInstance3D, camera: Camera3D) -> Rect2:
	if node == null or node.mesh == null or camera == null:
		return Rect2()
	var aabb := node.get_aabb()
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	var any := false
	for i in range(8):
		var world: Vector3 = node.to_global(aabb.get_endpoint(i))
		if camera.is_position_behind(world):
			continue
		var s: Vector2 = camera.unproject_position(world)
		mn = mn.min(s)
		mx = mx.max(s)
		any = true
	if not any:
		return Rect2()
	return Rect2(mn, mx - mn)


## Feature similarity key for Select Similar (primitive kind or feature type).
func body_similarity_key(body_id: String) -> String:
	var info := feature_info(body_id)
	if info.is_empty():
		return ""
	var t := str(info.get("type", ""))
	if t == "primitive":
		return "primitive:%s" % str(feature_params(body_id).get("kind", ""))
	return t


## Expand selection to every visible body sharing a similarity key with the
## current selection (or primary body). Returns how many bodies were added.
func select_similar() -> int:
	var seeds: Array[String] = []
	for b in selected_bodies:
		seeds.append(b)
	if seeds.is_empty() and selected_body != "":
		seeds.append(selected_body)
	if seeds.is_empty():
		return 0
	var keys := {}
	for b in seeds:
		var k := body_similarity_key(b)
		if k != "":
			keys[k] = true
	if keys.is_empty():
		return 0
	var added := 0
	for id in _body_nodes:
		if hidden_bodies.has(id) or selected_bodies.has(id):
			continue
		if keys.has(body_similarity_key(id)):
			selected_bodies.append(id)
			added += 1
	if added > 0:
		selected_faces.clear()
		selected_edges.clear()
		_sync_primary_from_sets()
		_apply_selection_materials()
		_highlight_edge()
		selection_changed.emit(selected_body, selected_face)
	return added


# --- visibility (hide / isolate) ---

func set_body_hidden(id: String, hidden: bool) -> void:
	if id == "":
		return
	if hidden:
		hidden_bodies[id] = true
		_remove_body_from_selection(id)
	else:
		hidden_bodies.erase(id)
	_apply_selection_materials()


## Hide every body not in `ids`. Empty `ids` unhides all (same as unhide_all).
func isolate(ids: Array) -> void:
	if ids.is_empty():
		unhide_all()
		return
	for body_id in _body_nodes.keys():
		if ids.has(body_id):
			hidden_bodies.erase(body_id)
		else:
			hidden_bodies[body_id] = true
			_remove_body_from_selection(body_id)
	_apply_selection_materials()


func unhide_all() -> void:
	if hidden_bodies.is_empty():
		_apply_selection_materials()
		return
	hidden_bodies.clear()
	_apply_selection_materials()


func _remove_body_from_selection(body_id: String) -> void:
	selected_bodies.erase(body_id)
	var drop_faces: Array[String] = []
	for f in selected_faces:
		if _owner_body_of(f) == body_id:
			drop_faces.append(f)
	for f in drop_faces:
		selected_faces.erase(f)
	var drop_edges: Array[String] = []
	for e in selected_edges:
		if _owner_body_of(e) == body_id:
			drop_edges.append(e)
	for e in drop_edges:
		selected_edges.erase(e)
	_sync_primary_from_sets()
	_highlight_edge()
	selection_changed.emit(selected_body, selected_face)


func select_entity(body_id: String, face_id: String) -> void:
	selected_body = body_id
	selected_face = face_id
	selected_edge = ""
	selected_bodies.assign([body_id] if body_id != "" and face_id == "" else [])
	selected_faces.assign([face_id] if face_id != "" else [])
	selected_edges.clear()
	if selected_instance != "" or not selected_instances.is_empty():
		selected_instance = ""
		selected_instances.clear()
		_apply_instance_highlight()
	_apply_selection_materials()
	_highlight_edge()
	selection_changed.emit(selected_body, selected_face)


## Select every face on a body (multi-face selection; body stays primary).
func select_all_faces(body_id: String) -> int:
	if body_id == "":
		return 0
	var faces: PackedStringArray = _face_ids.get(body_id, PackedStringArray())
	if faces.is_empty():
		faces = doc.get_face_ids(body_id)
	if faces.is_empty():
		return 0
	selected_body = body_id
	selected_face = faces[0]
	selected_edge = ""
	selected_bodies.clear()
	selected_faces.clear()
	selected_edges.clear()
	for f in faces:
		selected_faces.append(f)
	if selected_instance != "":
		selected_instance = ""
		_apply_instance_highlight()
	_apply_selection_materials()
	_highlight_edge()
	selection_changed.emit(selected_body, selected_face)
	return selected_faces.size()


## Select every body in the document (whole-body multi-select).
func select_all_bodies() -> int:
	var bodies: PackedStringArray = doc.body_ids()
	selected_faces.clear()
	selected_edges.clear()
	selected_edge = ""
	selected_face = ""
	selected_bodies.clear()
	for b in bodies:
		if not hidden_bodies.has(b):
			selected_bodies.append(b)
	selected_body = selected_bodies[0] if not selected_bodies.is_empty() else ""
	if selected_instance != "":
		selected_instance = ""
		_apply_instance_highlight()
	_apply_selection_materials()
	_highlight_edge()
	selection_changed.emit(selected_body, "")
	return selected_bodies.size()


## Uniform scale for an import_step / import_stl body. Returns false on miss.
func set_import_scale(body_id: String, scale: float) -> bool:
	if not is_import_body(body_id) or scale <= 0.0:
		return false
	var info := feature_info(body_id)
	var params := feature_params(body_id)
	if info.is_empty() or params.is_empty():
		return false
	params["scale"] = scale
	var keep := body_id
	if not doc.graph_set_params(info["id"], JSON.stringify(params)):
		return false
	_after_mutation()
	select_entity(keep, "")
	return true

func select_instance(instance_id: String) -> void:
	select_entity("", "")
	selected_instance = instance_id
	selected_instances.assign([instance_id] if instance_id != "" else [])
	_apply_instance_highlight()
	selection_changed.emit("", "")


func _apply_instance_highlight() -> void:
	for id in _instance_nodes:
		var node: MeshInstance3D = _instance_nodes[id]
		if node == null:
			continue
		var sid := str(id)
		if sid == selected_instance or selected_instances.has(sid):
			node.material_override = _make_material(SELECTED_BODY_COLOR)
		else:
			node.material_override = _instance_materials.get(id)


## First component instance the ray hits. Transforms the ray into the source
## body and reuses the kernel face pick so two instances of one source are
## distinguishable. Returns {} or {id, point, distance, face}. AABB is a
## fallback for drag when the B-rep miss (no face in that case).
func pick_instance(origin: Vector3, direction: Vector3) -> Dictionary:
	var best := {}
	var best_t := INF
	var d := direction.normalized() if direction.length_squared() > 1e-12 else direction
	var sources := {}
	for inst in doc.instance_list():
		sources[str(inst.get("id", ""))] = str(inst.get("source_body", ""))
	for id in _instance_nodes:
		var node: MeshInstance3D = _instance_nodes[id]
		if node == null or node.mesh == null or not node.visible:
			continue
		var iid := str(id)
		var inv := node.transform.affine_inverse()
		var local_o: Vector3 = inv * origin
		var local_d: Vector3 = inv.basis * d
		if local_d.length_squared() < 1e-16:
			continue
		local_d = local_d.normalized()
		var src: String = str(sources.get(iid, ""))
		var hit := {}
		if src != "" and doc.has_method("pick_body"):
			hit = doc.pick_body(src, local_o, local_d)
		if not hit.is_empty():
			var t: float = float(hit.get("distance", INF))
			if t >= 0.0 and t < best_t:
				best_t = t
				best = {
					"id": iid,
					"point": node.transform * hit["point"],
					"distance": t,
					"face": str(hit.get("face", "")),
				}
			continue
		var t_aabb := _ray_aabb_t(local_o, local_d, node.mesh.get_aabb())
		if t_aabb >= 0.0 and t_aabb < best_t:
			best_t = t_aabb
			best = {
				"id": iid,
				"point": origin + d * t_aabb,
				"distance": t_aabb,
			}
	return best


## Slab-test ray/AABB intersection distance, or -1.0 on miss.
static func _ray_aabb_t(origin: Vector3, dir: Vector3, aabb: AABB) -> float:
	var t_min := 0.0
	var t_max := INF
	for axis in 3:
		var o := origin[axis]
		var d := dir[axis]
		var lo: float = aabb.position[axis]
		var hi: float = aabb.position[axis] + aabb.size[axis]
		if absf(d) < 1e-12:
			if o < lo or o > hi:
				return -1.0
			continue
		var t0 := (lo - o) / d
		var t1 := (hi - o) / d
		if t0 > t1:
			var tmp := t0
			t0 = t1
			t1 = tmp
		t_min = maxf(t_min, t0)
		t_max = minf(t_max, t1)
		if t_min > t_max:
			return -1.0
	return t_min


func clear_selection() -> void:
	select_entity("", "")


## Remove one face from the selection. A lone host face clears the selection.
## A body selected alongside that face (or a wider face/edge pick) stays.
func drop_face(face_id: String) -> void:
	if face_id == "" or (selected_face != face_id and not selected_faces.has(face_id)):
		return
	if selected_faces.size() <= 1 and selected_edges.is_empty() and selected_instance == "":
		if selected_bodies.is_empty():
			clear_selection()
		else:
			var body := selected_body if selected_body != "" else selected_bodies[0]
			select_entity(body, "")
		return
	selected_faces.erase(face_id)
	if selected_face == face_id:
		selected_face = selected_faces.back() if not selected_faces.is_empty() else ""
	_apply_selection_materials()
	_highlight_edge()
	selection_changed.emit(selected_body, selected_face)


## Pre-highlight under the pointer. Distinct from selection colors.
## Pass empty strings to clear. No-op when the hover target is unchanged.
func set_hover(body_id: String, face_id: String = "", edge_id: String = "") -> void:
	if body_id == hovered_body and face_id == hovered_face and edge_id == hovered_edge:
		return
	hovered_body = body_id
	hovered_face = face_id
	hovered_edge = edge_id
	_apply_selection_materials()
	_highlight_edge()


func clear_hover() -> void:
	set_hover("", "", "")


func set_preview_refs(faces: Array, edges: Array) -> void:
	preview_faces.assign(faces)
	preview_edges.assign(edges)
	_apply_selection_materials()
	_highlight_edge()


func clear_preview_refs() -> void:
	if preview_faces.is_empty() and preview_edges.is_empty():
		return
	preview_faces.clear()
	preview_edges.clear()
	_apply_selection_materials()
	_highlight_edge()


## Red overlay on failing face/edge/body ids. No-op when the set is unchanged.
func set_failing_ids(ids: Array) -> void:
	var next: Array = []
	for id in ids:
		var s := str(id)
		if s != "" and not next.has(s):
			next.append(s)
	if str(next) == str(failing_ids):
		return
	failing_ids = next
	_apply_selection_materials()
	_highlight_edge()


func apply_topo_ids(ids: PackedStringArray) -> void:
	var faces: Array[String] = []
	var edges: Array[String] = []
	var body := ""
	for raw in ids:
		var info: Dictionary = doc.resolve_topo_ref(str(raw)) if doc.has_method("resolve_topo_ref") else {}
		if info.is_empty():
			continue
		var kind := str(info.get("kind", ""))
		var eid := str(info.get("id", ""))
		body = str(info.get("body", body))
		if kind == "face":
			faces.append(eid)
		elif kind == "edge":
			edges.append(eid)
	selected_body = body
	selected_faces.assign(faces)
	selected_edges.assign(edges)
	selected_face = faces.back() if not faces.is_empty() else ""
	selected_edge = edges.back() if not edges.is_empty() else ""
	selected_bodies.clear()
	if body != "" and faces.is_empty() and edges.is_empty():
		selected_bodies.assign([body])
	_apply_selection_materials()
	_highlight_edge()
	selection_changed.emit(selected_body, selected_face)


## Card markdown of the innermost selected entity ("" if nothing selected).
func selection_card() -> String:
	if selected_edge != "":
		var md := doc.card_markdown(selected_edge)
		if md != "":
			return md
		return "## Edge\n`%s`\nlength %.2f mm" % [selected_edge, doc.measure_edge_length(selected_edge)]
	if selected_face != "":
		return doc.card_markdown(selected_face)
	if selected_body != "":
		return doc.card_markdown(selected_body)
	return ""


## Outward normal (model space) of the selected face, from its tessellation.
func selected_face_normal() -> Vector3:
	return face_normal(selected_body, selected_face)


func body_center(body_id: String) -> Vector3:
	var node: MeshInstance3D = _body_nodes.get(body_id)
	if node == null:
		return Vector3.ZERO
	var aabb := node.get_aabb()
	return aabb.get_center()


# --- editing ---

func move_selected(delta: Vector3) -> bool:
	if selected_body == "":
		return false
	# Live BREP translate — never regenerate on move (regen would rebuild
	# primitives and undo booleans / pull / other committed shape edits).
	if not doc.translate_body(selected_body, delta):
		return false
	_nudge_related_placements(selected_body, delta)
	_after_mutation()
	return true


## Rotate the selected body about `axis_point` along `axis_dir` by `angle` (rad).
func rotate_selected(axis_point: Vector3, axis_dir: Vector3, angle: float) -> bool:
	if selected_body == "":
		return false
	if absf(angle) < 1e-12 or axis_dir.length_squared() < 1e-12:
		return true
	if not doc.rotate_body(selected_body, axis_point, axis_dir, angle):
		return false
	_transform_related_placements(selected_body, axis_point, Basis(axis_dir.normalized(), angle))
	_after_mutation()
	return true


## Feature ids whose placement should track a move/rotate of `body_id`: the body
## owner plus boolean tools (and their placements) that cut/fuse into it.
func _related_feature_ids(body_id: String) -> Array[String]:
	var out: Array[String] = []
	var fid := feature_of_body(body_id)
	if fid == "":
		return out
	out.append(fid)
	for f in doc.graph_features():
		var p = JSON.parse_string(str(f.get("params", "{}")))
		if typeof(p) != TYPE_DICTIONARY:
			continue
		if str(f.get("type", "")) == "boolean" and str(p.get("target", "")) == fid:
			var tool_fid := str(p.get("tool", ""))
			if tool_fid != "" and not out.has(tool_fid):
				out.append(tool_fid)
		elif str(p.get("target", "")) == fid:
			# Hole / fillet / etc. store world positions that must track the body.
			var child := str(f.get("id", ""))
			if child != "" and not out.has(child):
				out.append(child)
	return out


func _nudge_related_placements(body_id: String, delta: Vector3) -> void:
	for fid in _related_feature_ids(body_id):
		_nudge_feature_placement(fid, delta)


func _transform_related_placements(body_id: String, axis_point: Vector3, R: Basis) -> void:
	for fid in _related_feature_ids(body_id):
		_transform_feature_placement(fid, axis_point, R)


func _feature_record(fid: String) -> Dictionary:
	for f in doc.graph_features():
		if str(f.get("id", "")) == fid:
			return f
	return {}


func _feature_params_by_id(fid: String) -> Dictionary:
	var f := _feature_record(fid)
	if f.is_empty():
		return {}
	var parsed = JSON.parse_string(str(f.get("params", "{}")))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _write_feature_params_quiet(fid: String, params: Dictionary) -> bool:
	return doc.graph_set_params_no_regen(fid, JSON.stringify(params))


func _nudge_feature_placement(fid: String, delta: Vector3) -> void:
	var params := _feature_params_by_id(fid)
	if params.is_empty():
		return
	if params.has("origin"):
		params["origin"] = _vec3_to_param(_param_vec3(params, "origin", Vector3.ZERO) + delta)
	if params.has("position"):
		params["position"] = _vec3_to_param(_param_vec3(params, "position", Vector3.ZERO) + delta)
	_write_feature_params_quiet(fid, params)


func _transform_feature_placement(fid: String, axis_point: Vector3, R: Basis) -> void:
	var rec := _feature_record(fid)
	var params := _feature_params_by_id(fid)
	if params.is_empty():
		return
	if params.has("origin"):
		var o := _param_vec3(params, "origin", Vector3.ZERO)
		params["origin"] = _vec3_to_param(axis_point + R * (o - axis_point))
	if params.has("position"):
		var p := _param_vec3(params, "position", Vector3.ZERO)
		params["position"] = _vec3_to_param(axis_point + R * (p - axis_point))
	# Primitives always keep an axis frame so later stretch/regen stay oriented.
	var is_prim := str(rec.get("type", "")) == "primitive"
	if is_prim or params.has("z_dir") or params.has("x_dir"):
		var z0 := _param_vec3(params, "z_dir", Vector3(0, 0, 1))
		var x0 := _param_vec3(params, "x_dir", Vector3(1, 0, 0))
		if z0.length_squared() < 1e-12:
			z0 = Vector3(0, 0, 1)
		if x0.length_squared() < 1e-12:
			x0 = Vector3(1, 0, 0)
		var new_z := (R * z0).normalized()
		var new_x := (R * x0).normalized()
		new_x = (new_x - new_z * new_x.dot(new_z)).normalized()
		if new_x.length_squared() < 1e-12:
			var hint := Vector3(1, 0, 0) if absf(new_z.dot(Vector3(1, 0, 0))) < 0.9 \
					else Vector3(0, 0, -1)
			new_x = (hint - new_z * hint.dot(new_z)).normalized()
		params["z_dir"] = _vec3_to_param(new_z)
		params["x_dir"] = _vec3_to_param(new_x)
	if params.has("direction"):
		params["direction"] = _vec3_to_param(
				(R * _param_vec3(params, "direction", Vector3(0, 0, 1))).normalized())
	_write_feature_params_quiet(fid, params)


func push_pull_selected(distance: float) -> bool:
	if selected_face == "":
		return false
	var face := selected_face
	var body := selected_body
	var info := feature_info(body)
	var target_fid := feature_of_body(body)
	if target_fid == "" and not info.is_empty():
		target_fid = str(info.get("id", ""))
	# Record DirectEdit only on feature-graph bodies (extrude/cut/boolean).
	# Palette primitives bake length into params; a following DirectEdit
	# cannot re-find the face UUID after Box/Cylinder regenerate.
	if target_fid != "" and doc.has_method("graph_add_push_pull") \
			and not is_primitive_body(body) and not is_import_body(body):
		var de := doc.graph_add_push_pull(target_fid, face, distance)
		if de != "":
			if doc.has_method("graph_rename_no_undo"):
				doc.graph_rename_no_undo(de, "Move face %.1f mm" % distance)
			_after_mutation()
			select_entity(body, "")
			return true
	if not info.is_empty() and str(info.get("type", "")).begins_with("import"):
		var conn: Dictionary = doc.implicit_connector("", face)
		var dir: Vector3 = conn.get("z_dir", Vector3.UP) if not conn.is_empty() else Vector3.UP
		var de2 := doc.graph_add_direct_edit(str(info["id"]), "push_pull", face, distance, dir)
		if de2 != "":
			_after_mutation()
			select_entity(body, "")
			return true
	var ok := doc.push_pull(face, distance)
	if ok and is_primitive_body(body):
		# Bake pull into cylinder/cone params without rebuilding (keeps length).
		var params := feature_params(body)
		if not info.is_empty() and not params.is_empty():
			_sync_cyl_cone_params_from_body(body, params)
			_write_feature_params_quiet(info["id"], params)
	_after_mutation()
	if ok:
		# Face ids are reassigned after a shape change (naming v0); keep the
		# body selected so the user can continue working.
		select_entity(body, "")
	return ok


## Delete every selected body. Timeline-owned bodies remove their feature
## (fails if later features depend on it); free bodies delete directly.
func delete_selected() -> bool:
	var ids: Array[String] = []
	for b in selected_bodies:
		if b != "" and not ids.has(b):
			ids.append(b)
	if selected_body != "" and not ids.has(selected_body):
		ids.append(selected_body)
	if ids.is_empty():
		return false
	var any := _delete_body_ids(ids)
	clear_selection()
	_after_mutation()
	return any


func _delete_body_ids(ids: Array[String]) -> bool:
	var any := false
	for body_id in ids:
		var fid := feature_of_body(body_id)
		var ok: bool
		if fid != "":
			ok = doc.graph_remove(fid)
		else:
			ok = doc.delete_body(body_id)
		if ok:
			any = true
			hidden_bodies.erase(body_id)
	return any


## True when Paste / Paste Special have something to place.
func has_clipboard() -> bool:
	_prune_clipboard()
	return not _clipboard_bodies.is_empty() or not _clipboard_instances.is_empty()


func _prune_clipboard() -> void:
	var live := {}
	for id in doc.body_ids():
		live[id] = true
	var keep: Array[String] = []
	for id in _clipboard_bodies:
		if live.has(id):
			keep.append(id)
	_clipboard_bodies = keep
	if _clipboard_bodies.is_empty():
		_clipboard_cut = false
	var live_i := {}
	for inst in doc.instance_list():
		live_i[str(inst.get("id", ""))] = true
	var keep_i: Array[Dictionary] = []
	for snap in _clipboard_instances:
		if live_i.has(str(snap.get("id", ""))):
			keep_i.append(snap)
	_clipboard_instances = keep_i


## Drop hidden cut orphans when starting a fresh copy/cut.
func _discard_cut_orphans() -> void:
	if not _clipboard_cut:
		return
	var orphans: Array[String] = []
	for id in _clipboard_bodies:
		if hidden_bodies.has(id):
			orphans.append(id)
	if not orphans.is_empty():
		_delete_body_ids(orphans)
		_after_mutation()
	_clipboard_bodies.clear()
	_clipboard_cut = false
	_clipboard_paste_count = 0


## Remember currently selected bodies or instances for paste.
## Returns how many were copied.
func copy_selection() -> int:
	_discard_cut_orphans()
	var inst_ids: Array[String] = []
	for iid in selected_instances:
		if iid != "" and not inst_ids.has(iid):
			inst_ids.append(iid)
	if inst_ids.is_empty() and selected_instance != "":
		inst_ids.append(selected_instance)
	if not inst_ids.is_empty():
		_clipboard_bodies.clear()
		_clipboard_paste_count = 0
		_clipboard_cut = false
		_clipboard_instances.clear()
		_clipboard_instance_paste_count = 0
		for inst in doc.instance_list():
			var iid := str(inst.get("id", ""))
			if inst_ids.has(iid):
				_clipboard_instances.append({
					"id": iid,
					"source_body": str(inst.get("source_body", "")),
					"translation": inst.get("translation", Vector3.ZERO),
					"rotation_axis": inst.get("rotation_axis", Vector3(0, 0, 1)),
					"rotation_angle_deg": float(inst.get("rotation_angle_deg", 0.0)),
					"name": str(inst.get("name", "inst")),
				})
		return _clipboard_instances.size()
	var ids: Array[String] = []
	for b in selected_bodies:
		ids.append(b)
	if ids.is_empty() and selected_body != "":
		ids.append(selected_body)
	_clipboard_bodies.clear()
	_clipboard_paste_count = 0
	_clipboard_cut = false
	_clipboard_instances.clear()
	_clipboard_instance_paste_count = 0
	var live := {}
	for id in doc.body_ids():
		live[id] = true
	for id in ids:
		if live.has(id) and not _clipboard_bodies.has(id):
			_clipboard_bodies.append(id)
	return _clipboard_bodies.size()


## Cut = copy + remove. Materializes independent clones (hidden) so Paste works
## after the originals are gone. Returns how many landed on the clipboard.
func cut_selection() -> int:
	var n := copy_selection()
	if n == 0:
		return 0
	var sources: Array[String] = _clipboard_bodies.duplicate()
	var clones: Array[String] = []
	for id in sources:
		var bb0: Dictionary = doc.measure_bbox(id)
		if bb0.is_empty():
			continue
		# Pattern once, then snap the clone back onto the source pose.
		var made: PackedStringArray = doc.linear_pattern(id, Vector3(1, 0, 0), 1.0, 2)
		if made.is_empty():
			continue
		var c: String = made[0]
		var bb1: Dictionary = doc.measure_bbox(c)
		if not bb1.is_empty():
			doc.translate_body(c, bb0["min"] - bb1["min"])
		var src_name := doc.body_name(id)
		if src_name != "":
			doc.rename_body(c, src_name)
		clones.append(c)
	if clones.is_empty():
		_clipboard_bodies.clear()
		return 0
	_delete_body_ids(sources)
	for c in clones:
		set_body_hidden(c, true)
	_clipboard_bodies = clones
	_clipboard_cut = true
	_clipboard_paste_count = 0
	clear_selection()
	_after_mutation()
	return clones.size()


## Default Paste step: 20% of combined AABB on the ground plane (XY).
func clipboard_paste_step() -> Vector3:
	_prune_clipboard()
	if _clipboard_bodies.is_empty():
		return Vector3(10, 10, 0)
	var mn := Vector3(1e12, 1e12, 1e12)
	var mx := Vector3(-1e12, -1e12, -1e12)
	var any := false
	for id in _clipboard_bodies:
		var bb: Dictionary = doc.measure_bbox(id)
		if bb.is_empty():
			continue
		any = true
		mn = mn.min(bb["min"])
		mx = mx.max(bb["max"])
	if not any:
		return Vector3(10, 10, 0)
	var size: Vector3 = mx - mn
	var step := Vector3(size.x * 0.2, size.y * 0.2, 0.0)
	if step.length_squared() < 1e-8:
		step = Vector3(1.0, 1.0, 0.0)
	return step


## Paste copied instances: new instance of each source, offset ~30 mm, not
## Fixed, mates not copied.
func _paste_instances(offset := Vector3(NAN, NAN, NAN)) -> Array[String]:
	if _clipboard_instances.is_empty():
		return []
	_clipboard_instance_paste_count += 1
	var step := Vector3(30, 0, 0) * float(_clipboard_instance_paste_count)
	if not is_nan(offset.x):
		step = offset * float(_clipboard_instance_paste_count)
	var created: Array[String] = []
	for snap in _clipboard_instances:
		var src := str(snap.get("source_body", ""))
		if src == "":
			continue
		var t: Vector3 = snap.get("translation", Vector3.ZERO) + step
		var axis: Vector3 = snap.get("rotation_axis", Vector3(0, 0, 1))
		var ang: float = float(snap.get("rotation_angle_deg", 0.0))
		var iname: String = str(snap.get("name", "inst")) + " copy"
		var iid: String = doc.add_instance(src, t, axis, ang, iname)
		if iid == "":
			continue
		doc.set_instance_fixed(iid, false)
		created.append(iid)
	if created.is_empty():
		return []
	selected_instance = created[created.size() - 1]
	selected_instances.assign(created)
	selected_body = ""
	selected_face = ""
	selected_edge = ""
	selected_bodies.clear()
	selected_faces.clear()
	selected_edges.clear()
	_after_mutation()
	_apply_instance_highlight()
	selection_changed.emit("", "")
	return created


## Paste clipboard bodies. When `offset` is omitted (NaN sentinel), uses the
## stepped 20% ground-plane delta. Cut bodies are revealed on first paste.
## Returns the new (or revealed) body ids; selection is set to them.
func paste_clipboard(offset := Vector3(NAN, NAN, NAN)) -> Array[String]:
	_prune_clipboard()
	if not _clipboard_instances.is_empty():
		return _paste_instances(offset)
	if _clipboard_bodies.is_empty():
		return []

	var use_custom := not is_nan(offset.x)
	var step := offset if use_custom else clipboard_paste_step()
	if not use_custom:
		_clipboard_paste_count += 1
		step = step * float(_clipboard_paste_count)
	elif _clipboard_cut:
		# First paste after cut with an explicit offset — still a "first" paste.
		pass
	else:
		_clipboard_paste_count += 1

	if _clipboard_cut:
		var revealed: Array[String] = []
		for id in _clipboard_bodies:
			set_body_hidden(id, false)
			if step.length_squared() > 1e-12:
				doc.translate_body(id, step)
			revealed.append(id)
		_clipboard_cut = false
		_clipboard_paste_count = 1 if use_custom else _clipboard_paste_count
		selected_body = revealed[revealed.size() - 1]
		selected_face = ""
		selected_edge = ""
		selected_bodies.assign(revealed)
		selected_faces.clear()
		selected_edges.clear()
		if selected_instance != "":
			selected_instance = ""
			_apply_instance_highlight()
		_after_mutation()
		selection_changed.emit(selected_body, selected_face)
		return revealed

	var sources: Array[String] = _clipboard_bodies.duplicate()
	var spacing := step.length()
	if spacing < 1e-8:
		# In-place paste: still need distinct bodies — nudge then snap via pattern+translate.
		spacing = 1.0
		step = Vector3(1, 0, 0)
	var direction := step / spacing

	var created: Array[String] = []
	for id in sources:
		var made: PackedStringArray = doc.linear_pattern(id, direction, spacing, 2)
		if made.size() > 0:
			var c: String = made[0]
			# When custom offset was not a pure step from pattern origin, snap.
			if use_custom:
				var bb0: Dictionary = doc.measure_bbox(id)
				var bb1: Dictionary = doc.measure_bbox(c)
				if not bb0.is_empty() and not bb1.is_empty():
					doc.translate_body(c, (bb0["min"] + offset) - bb1["min"])
			created.append(c)
	if created.is_empty():
		return []
	selected_body = created[created.size() - 1]
	selected_face = ""
	selected_edge = ""
	selected_bodies.assign(created)
	selected_faces.clear()
	selected_edges.clear()
	if selected_instance != "":
		selected_instance = ""
		_apply_instance_highlight()
	_after_mutation()
	selection_changed.emit(selected_body, selected_face)
	return created


## Paste Special: place linked instances of clipboard bodies at `offset`.
func paste_clipboard_as_instances(offset := Vector3.ZERO) -> int:
	_prune_clipboard()
	if _clipboard_bodies.is_empty():
		return 0
	var n := 0
	for id in _clipboard_bodies:
		var iname: String = doc.body_name(id) + " (inst)"
		var iid: String = doc.add_instance(id, offset, Vector3(0, 0, 1), 0.0, iname)
		if iid != "":
			n += 1
	if n > 0:
		_after_mutation()
	return n


func set_selection_alias(text: String) -> void:
	var target := selected_face if selected_face != "" else selected_body
	if target != "":
		doc.set_card_alias(target, text)

func undo() -> bool:
	var ok := doc.undo()
	clear_selection()
	_after_mutation()
	return ok


func redo() -> bool:
	var ok := doc.redo()
	clear_selection()
	_after_mutation()
	return ok


func save(path: String) -> bool:
	return doc.save(path)


func load_from(path: String) -> bool:
	var ok := doc.load(path)
	clear_selection()
	hidden_bodies.clear()
	_clipboard_bodies.clear()
	_clipboard_paste_count = 0
	_clipboard_cut = false
	_clipboard_instances.clear()
	_clipboard_instance_paste_count = 0
	_after_mutation()
	return ok


func new_document(kind := "part") -> void:
	doc = SxDocument.new()
	units = "mmgs"
	if doc.has_method("set_kind"):
		doc.set_kind("assembly" if kind == "assembly" else "part")
	OriginPlanes.seed(doc)
	clear_selection()
	hidden_bodies.clear()
	_clipboard_bodies.clear()
	_clipboard_paste_count = 0
	_clipboard_cut = false
	_clipboard_instances.clear()
	_clipboard_instance_paste_count = 0
	_after_mutation()


func new_assembly() -> void:
	new_document("assembly")


## Hide a modelling body and place an instance of it at identity. Insert →
## New Part uses this so the revolved pin is a component, not a ground solid.
func adopt_as_component(body_id: String, name: String = "Part") -> String:
	if body_id == "" or doc == null:
		return ""
	set_body_hidden(body_id, true)
	var iid: String = doc.add_instance(body_id, Vector3.ZERO, Vector3(0, 0, 1), 0.0, name)
	if iid == "":
		set_body_hidden(body_id, false)
		return ""
	refresh()
	return iid


# --- rendering ---

func refresh() -> void:
	var live := {}
	for body_id in doc.body_ids():
		live[body_id] = true
		_rebuild_body(body_id)
	for body_id in _body_nodes.keys().duplicate():
		if not live.has(body_id):
			_body_nodes[body_id].queue_free()
			_body_nodes.erase(body_id)
			_face_ids.erase(body_id)
			_body_materials.erase(body_id)
			hidden_bodies.erase(body_id)
	_refresh_datums()
	_refresh_instances()
	refresh_sketch_pads(_editing_sketch_fid)
	refresh_path_overlay()
	# refresh() rebuilds meshes; surface overrides must be reapplied or bodies
	# keep Godot's default matte white (films call refresh without _after_mutation).
	_apply_selection_materials()
	_highlight_edge()


## Rebuild yellow sketch pads. Pass editing_fid to hide that pad while editing.
func refresh_sketch_pads(editing_fid: String = "") -> void:
	_editing_sketch_fid = editing_fid
	if sketch_pads != null and sketch_pads.has_method("refresh"):
		sketch_pads.call("refresh", doc, editing_fid)


func refresh_path_overlay() -> void:
	if path_overlay != null and path_overlay.has_method("refresh"):
		path_overlay.call("refresh", doc)


## Unit direction of an edge (first→last polyline point), or ZERO if unknown.
func edge_direction(body_id: String, edge_id: String) -> Vector3:
	if body_id == "" or edge_id == "":
		return Vector3.ZERO
	var lines: Dictionary = doc.get_edge_lines(body_id)
	if not lines.has(edge_id):
		return Vector3.ZERO
	var pts: PackedVector3Array = lines[edge_id]
	if pts.size() < 2:
		return Vector3.ZERO
	var d: Vector3 = pts[pts.size() - 1] - pts[0]
	if d.length_squared() < 1e-12:
		return Vector3.ZERO
	return d.normalized()


## Face normal from tessellation (model space), or ZERO if unknown.
func face_normal(body_id: String, face_id: String) -> Vector3:
	if body_id == "" or face_id == "" or doc == null or not doc.has_method("get_faces_mesh"):
		return Vector3.ZERO
	var mesh: ArrayMesh = doc.get_faces_mesh(body_id, PackedStringArray([face_id]))
	if mesh == null or mesh.get_surface_count() < 1:
		return Vector3.ZERO
	var arrays: Array = mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	return normals[0] if normals.size() > 0 else Vector3.ZERO


## Faces of one body whose unit normal meets `min_dot` against `want`.
## Each record is {id, normal, centre}. The caller keeps its own tie-break.
func faces_matching(body_id: String, want: Vector3, min_dot: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if doc == null or body_id == "" or want.length_squared() < 1e-12:
		return out
	var target := want.normalized()
	for face_id in doc.get_face_ids(body_id):
		var n := face_normal(body_id, str(face_id))
		if n.length_squared() < 1e-12:
			continue
		n = n.normalized()
		if n.dot(target) < min_dot:
			continue
		var mid: Variant = doc.face_midpoint(str(face_id))
		var centre := (mid as Vector3) if mid is Vector3 else Vector3.ZERO
		out.append({"id": str(face_id), "normal": n, "centre": centre})
	return out


## Planar when the bbox is flat, else when every mesh normal agrees.
func face_is_planar(body_id: String, face_id: String) -> bool:
	if doc == null or body_id == "" or face_id == "":
		return false
	var bb: Dictionary = doc.measure_bbox(face_id)
	if not bb.is_empty():
		var ext: Vector3 = bb["max"] - bb["min"]
		var mx := maxf(ext.x, maxf(ext.y, ext.z))
		var mn := minf(ext.x, minf(ext.y, ext.z))
		if mx > 1e-6 and mn <= maxf(1e-4, mx * 0.02):
			return true
	if not doc.has_method("get_faces_mesh"):
		return false
	var mesh: ArrayMesh = doc.get_faces_mesh(body_id, PackedStringArray([face_id]))
	if mesh == null or mesh.get_surface_count() < 1:
		return false
	var arrays: Array = mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if normals.is_empty():
		return false
	var n0 := normals[0].normalized()
	for i in normals.size():
		if absf(normals[i].normalized().dot(n0)) < 0.999:
			return false
	return true


func body_node(body_id: String) -> MeshInstance3D:
	return _body_nodes.get(body_id)


func datum_node(datum_id: String) -> Node3D:
	return _datum_nodes.get(datum_id)


func instance_node(instance_id: String) -> MeshInstance3D:
	return _instance_nodes.get(instance_id)


func set_origin_planes_visible(on: bool) -> void:
	origin_planes_visible = on
	_refresh_datums()


func _refresh_datums() -> void:
	var live := {}
	for d in doc.datum_list():
		var id: String = d["id"]
		live[id] = true
		_rebuild_datum(d)
	for id in _datum_nodes.keys().duplicate():
		if not live.has(id):
			_datum_nodes[id].queue_free()
			_datum_nodes.erase(id)


func _rebuild_datum(d: Dictionary) -> void:
	var id: String = d["id"]
	var kind: String = d["kind"]
	var node: Node3D = _datum_nodes.get(id)
	if node == null:
		node = MeshInstance3D.new()
		node.name = "Datum_" + id.left(8)
		add_child(node)
		_datum_nodes[id] = node
	var mi := node as MeshInstance3D
	match kind:
		"plane":
			var origin_quad := OriginPlanes.is_origin_name(str(d.get("name", "")))
			var show_quad := origin_planes_visible or not origin_quad
			mi.mesh = _make_datum_plane_mesh(d) if show_quad else null
			mi.material_override = _datum_plane_material
			mi.transform = Transform3D.IDENTITY
			mi.visible = show_quad
		"axis":
			mi.mesh = _make_datum_axis_mesh(d)
			mi.material_override = _datum_axis_material
			mi.transform = Transform3D.IDENTITY
		"point":
			var sphere := SphereMesh.new()
			sphere.radius = DATUM_POINT_RADIUS
			sphere.height = DATUM_POINT_RADIUS * 2.0
			sphere.radial_segments = 12
			sphere.rings = 6
			mi.mesh = sphere
			mi.material_override = _datum_point_material
			var pos: Vector3 = d["position"]
			mi.transform = Transform3D(Basis.IDENTITY, pos)
		_:
			mi.mesh = null


func _make_datum_plane_mesh(d: Dictionary) -> ArrayMesh:
	var fr := OriginPlanes.frame(d)
	var origin: Vector3 = fr["origin"]
	var normal: Vector3 = fr["normal"]
	var x_dir: Vector3 = fr["x"]
	var y_dir: Vector3 = fr["y"]
	var hx := x_dir * DATUM_PLANE_HALF
	var hy := y_dir * DATUM_PLANE_HALF
	var c0 := origin - hx - hy
	var c1 := origin + hx - hy
	var c2 := origin + hx + hy
	var c3 := origin - hx + hy
	var verts := PackedVector3Array([c0, c1, c2, c0, c2, c3])
	var norms := PackedVector3Array()
	for _i in range(6):
		norms.append(normal)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_datum_axis_mesh(d: Dictionary) -> ImmediateMesh:
	var point: Vector3 = d["point"]
	var direction: Vector3 = d["direction"].normalized()
	var a := point - direction * DATUM_AXIS_HALF_LEN
	var b := point + direction * DATUM_AXIS_HALF_LEN
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_add_vertex(a)
	im.surface_add_vertex(b)
	im.surface_end()
	return im


# Instances reuse the source body's ArrayMesh with a node-local transform.
# Display modes / section shader are skipped in v1 (except WIREFRAME mesh hide).
func _refresh_instances() -> void:
	var live := {}
	for inst in doc.instance_list():
		var id: String = inst["id"]
		live[id] = true
		_rebuild_instance(inst)
	for id in _instance_nodes.keys().duplicate():
		if not live.has(id):
			_instance_nodes[id].queue_free()
			_instance_nodes.erase(id)
			_instance_materials.erase(id)
			if selected_instance == str(id):
				selected_instance = ""


func _rebuild_instance(inst: Dictionary) -> void:
	var id: String = inst["id"]
	var source: String = inst["source_body"]
	var node: MeshInstance3D = _instance_nodes.get(id)
	if node == null:
		node = MeshInstance3D.new()
		node.name = "Instance_" + id.left(8)
		add_child(node)
		_instance_nodes[id] = node
	# Prefer sharing the already-tessellated body mesh; fall back to get_mesh.
	var src_node: MeshInstance3D = _body_nodes.get(source)
	if src_node != null and src_node.mesh != null:
		node.mesh = src_node.mesh
	else:
		node.mesh = doc.get_mesh(source)
	var translation: Vector3 = inst["translation"]
	var axis: Vector3 = inst["rotation_axis"]
	var angle_deg: float = inst["rotation_angle_deg"]
	var basis := Basis.IDENTITY
	if axis.length_squared() > 1e-12 and absf(angle_deg) > 1e-9:
		basis = Basis(axis.normalized(), deg_to_rad(angle_deg))
	node.transform = Transform3D(basis, translation)
	var tint: Color = doc.get_body_color(source).lightened(0.28)
	_instance_materials[id] = _make_material(tint)
	node.material_override = _make_material(SELECTED_BODY_COLOR) \
			if id == selected_instance else _instance_materials[id]
	# WIREFRAME: hide solid mesh (no instance edge overlay in v1).
	node.visible = display_mode != DisplayMode.WIREFRAME


func _after_mutation() -> void:
	refresh()
	_apply_selection_materials()
	_highlight_edge()
	document_changed.emit()


func _rebuild_body(body_id: String) -> void:
	var node: MeshInstance3D = _body_nodes.get(body_id)
	if node == null:
		node = MeshInstance3D.new()
		node.name = "Body_" + body_id.left(8)
		add_child(node)
		_body_nodes[body_id] = node
		var edges := MeshInstance3D.new()
		edges.name = "Edges"
		node.add_child(edges)
	node.transform = Transform3D(_print_basis, Vector3.ZERO) if print_preview_enabled \
			else Transform3D.IDENTITY
	node.mesh = doc.get_mesh(body_id)
	_face_ids[body_id] = doc.get_face_ids(body_id)
	var albedo := _film_part_color if _film_part_look() else doc.get_body_color(body_id)
	var emit := _film_part_emission if _film_part_look() else 0.0
	_body_materials[body_id] = _make_material(albedo, emit)
	_rebuild_edges(node.get_node("Edges") as MeshInstance3D, body_id)
	var shown := not hidden_bodies.has(body_id)
	node.visible = shown
	var edges_child: MeshInstance3D = node.get_node_or_null("Edges") as MeshInstance3D
	if edges_child != null:
		edges_child.visible = shown and display_mode != DisplayMode.SHADED


func _rebuild_edges(edge_node: MeshInstance3D, body_id: String) -> void:
	var lines: Dictionary = doc.get_edge_lines(body_id)
	var im := ImmediateMesh.new()
	var have_any := false
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	for edge_id in lines:
		var pts: PackedVector3Array = lines[edge_id]
		if pts.size() < 2:
			continue
		if not have_any:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES if cam != null else Mesh.PRIMITIVE_LINES)
			have_any = true
		for i in range(pts.size() - 1):
			if cam != null:
				_append_world_ribbon(im, cam, pts[i], pts[i + 1], 1.75)
			else:
				im.surface_add_vertex(pts[i])
				im.surface_add_vertex(pts[i + 1])
	if have_any:
		im.surface_end()
	edge_node.mesh = im
	edge_node.material_override = _edge_material


func _append_world_ribbon(im: ImmediateMesh, cam: Camera3D, a: Vector3, b: Vector3, width_px: float) -> void:
	var sa := cam.unproject_position(a)
	var sb := cam.unproject_position(b)
	if sa.distance_to(sb) < 0.8:
		return
	var dir := (sb - sa).normalized()
	var n := Vector2(-dir.y, dir.x) * (width_px * 0.5)
	var p0 := cam.project_position(sa + n, cam.global_position.distance_to(a))
	var p1 := cam.project_position(sa - n, cam.global_position.distance_to(a))
	var p2 := cam.project_position(sb - n, cam.global_position.distance_to(b))
	var p3 := cam.project_position(sb + n, cam.global_position.distance_to(b))
	im.surface_add_vertex(p0)
	im.surface_add_vertex(p1)
	im.surface_add_vertex(p2)
	im.surface_add_vertex(p0)
	im.surface_add_vertex(p2)
	im.surface_add_vertex(p3)


func _highlight_edge() -> void:
	# F3 failing red wins over Select… cyan preview. Preview otherwise
	# wins while the submenu is open (does not replace committed arrays).
	var failing_edges: Array[String] = []
	var targets: Array[String] = []
	var use_preview := not preview_edges.is_empty()
	if use_preview:
		targets.append_array(preview_edges)
	else:
		targets.append_array(selected_edges)
		if targets.is_empty() and selected_edge != "":
			targets.append(selected_edge)
	var use_hover := targets.is_empty() and hovered_edge != ""
	if use_hover:
		targets.append(hovered_edge)
	if doc != null:
		for body_id in _body_nodes:
			var lines: Dictionary = doc.get_edge_lines(body_id)
			for id in failing_ids:
				var s := str(id)
				if lines.has(s) and not failing_edges.has(s):
					failing_edges.append(s)
					if not targets.has(s):
						targets.append(s)
	if targets.is_empty():
		_edge_highlight.mesh = null
		return
	var im := ImmediateMesh.new()
	var have_any := false
	for body_id in _body_nodes:
		var lines: Dictionary = doc.get_edge_lines(body_id)
		for edge_id in targets:
			if not lines.has(edge_id):
				continue
			var pts: PackedVector3Array = lines[edge_id]
			if pts.size() < 2:
				continue
			if not have_any:
				im.surface_begin(Mesh.PRIMITIVE_LINES)
				have_any = true
			for i in range(pts.size() - 1):
				im.surface_add_vertex(pts[i])
				im.surface_add_vertex(pts[i + 1])
	if have_any:
		im.surface_end()
		_edge_highlight.mesh = im
		if not failing_edges.is_empty():
			_edge_highlight.material_override = _failing_edge_overlay
		elif use_preview:
			_edge_highlight.material_override = _preview_edge_material
		elif use_hover:
			_edge_highlight.material_override = _hover_edge_material
		else:
			_edge_highlight.material_override = _selected_edge_overlay
	else:
		_edge_highlight.mesh = null


func _apply_selection_materials() -> void:
	for body_id in _body_nodes:
		var node: MeshInstance3D = _body_nodes[body_id]
		var faces: PackedStringArray = _face_ids.get(body_id, PackedStringArray())
		var body_selected: bool = body_id == selected_body or selected_bodies.has(body_id)
		var whole_body_selected: bool = selected_bodies.has(body_id) \
			or (body_id == selected_body and selected_face == "" and selected_edge == "")
		var base: ShaderMaterial = _body_materials.get(body_id, _base_material)
		var body_shown := not hidden_bodies.has(body_id)
		node.visible = body_shown
		var edges: MeshInstance3D = node.get_node_or_null("Edges") as MeshInstance3D
		if edges != null:
			edges.visible = body_shown and display_mode != DisplayMode.SHADED
			if display_mode == DisplayMode.WIREFRAME and body_selected:
				edges.material_override = _selected_edge_material
			else:
				edges.material_override = _edge_material
		var clip := section_enabled or zebra_enabled or thickness_paint_enabled \
				or overhang_paint_enabled
		var body_hovered: bool = body_id == hovered_body and hovered_face == "" \
				and hovered_edge == "" and not whole_body_selected
		var body_failing: bool = body_id != "" and failing_ids.has(body_id)
		var mat: Material
		if display_mode == DisplayMode.WIREFRAME:
			mat = _make_section_material(Color(0, 0, 0, 0)) if clip else _wireframe_hidden_material
		elif body_failing:
			mat = _make_section_material(FAILING_COLOR, FAILING_COLOR, 0.35) if clip \
					else _failing_body_material
		elif whole_body_selected:
			mat = _make_section_material(SELECTED_BODY_COLOR) if clip else _selected_body_material
		elif body_hovered:
			mat = _make_section_material(HOVER_BODY_COLOR) if clip else _hover_body_material
		elif clip:
			var c: Color = base.get_shader_parameter("albedo_color")
			mat = _make_section_material(c)
		else:
			mat = base
		if node.mesh != null and node.mesh.get_surface_count() > 0:
			node.set_surface_override_material(0, mat)
		_apply_face_overlays(body_id, node, faces, clip)
	# Instances: v1 skips section/display shading; only honor WIREFRAME hide.
	for iid in _instance_nodes:
		var inode: MeshInstance3D = _instance_nodes[iid]
		inode.visible = display_mode != DisplayMode.WIREFRAME
		if _instance_materials.has(iid):
			inode.material_override = _instance_materials[iid]
	_rebuild_selection_corners()


func _overlay_section(color: Color, emission: Color = Color(0, 0, 0),
		energy: float = 0.0) -> ShaderMaterial:
	return _stamp_overlay(_make_section_material(color, emission, energy))


func _apply_face_overlays(body_id: String, node: MeshInstance3D, faces: PackedStringArray,
		clip: bool) -> void:
	if display_mode == DisplayMode.WIREFRAME or node == null or doc == null \
			or not doc.has_method("get_faces_mesh"):
		FaceOverlay.clear_all(node)
		return
	var buckets := {
		FaceOverlay.FAILING: PackedStringArray(),
		FaceOverlay.SELECTED: PackedStringArray(),
		FaceOverlay.MATE: PackedStringArray(),
		FaceOverlay.PREVIEW: PackedStringArray(),
		FaceOverlay.HOVER: PackedStringArray(),
		FaceOverlay.THIN: PackedStringArray(),
		FaceOverlay.OVERHANG: PackedStringArray(),
	}
	for face_here in faces:
		if face_here == "":
			continue
		var face_selected: bool = face_here == selected_face or selected_faces.has(face_here)
		if failing_ids.has(face_here):
			_bucket_face(buckets, FaceOverlay.FAILING, face_here)
		elif face_selected:
			_bucket_face(buckets, FaceOverlay.SELECTED, face_here)
		elif face_here == mate_anchor_face:
			_bucket_face(buckets, FaceOverlay.MATE, face_here)
		elif preview_faces.has(face_here):
			_bucket_face(buckets, FaceOverlay.PREVIEW, face_here)
		elif face_here == hovered_face:
			_bucket_face(buckets, FaceOverlay.HOVER, face_here)
		elif thickness_paint_enabled and _thin_faces.has(face_here):
			_bucket_face(buckets, FaceOverlay.THIN, face_here)
		elif overhang_paint_enabled and _overhang_faces.has(face_here):
			_bucket_face(buckets, FaceOverlay.OVERHANG, face_here)
	var mats := {
		FaceOverlay.FAILING: _overlay_section(FAILING_COLOR, FAILING_COLOR, 0.35) if clip \
				else _failing_face_material,
		FaceOverlay.SELECTED: _overlay_section(SELECTED_FACE_COLOR, SELECTED_FACE_COLOR, 0.35) \
				if clip else _selected_face_material,
		FaceOverlay.MATE: _mate_anchor_material,
		FaceOverlay.PREVIEW: _overlay_section(PREVIEW_TINT, PREVIEW_TINT, 0.3) if clip \
				else _preview_face_material,
		FaceOverlay.HOVER: _overlay_section(HOVER_FACE_COLOR) if clip else _hover_face_material,
		FaceOverlay.THIN: _overlay_section(Color(0.95, 0.35, 0.30)) if clip \
				else _overlay_shader_material(Color(0.95, 0.35, 0.30)),
		FaceOverlay.OVERHANG: _overlay_section(Color(0.98, 0.70, 0.25)) if clip \
				else _overlay_shader_material(Color(0.98, 0.70, 0.25)),
	}
	for layer in FaceOverlay.LAYERS:
		var ids: PackedStringArray = buckets[layer]
		var mesh: ArrayMesh = doc.get_faces_mesh(body_id, ids) if ids.size() > 0 else null
		FaceOverlay.apply(node, layer, mesh, mats[layer])


func _bucket_face(buckets: Dictionary, layer: String, face_id: String) -> void:
	var ids: PackedStringArray = buckets[layer]
	ids.append(face_id)
	buckets[layer] = ids


## AABB corners are dimmed (survey #6): node stays, mesh is empty.
func _rebuild_selection_corners() -> void:
	if _selection_corners == null:
		return
	_selection_corners.mesh = null
