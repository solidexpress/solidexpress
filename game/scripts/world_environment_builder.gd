class_name WorldEnvironmentBuilder
extends RefCounted
## WorldEnvironment / canyon HDRI / shop AO. Main keeps same-name wrappers.

var host: Node


func bind(node: Node) -> void:
	host = node


func _build_world() -> void:
	var main = host
	main.camera = OrbitCamera.new()
	main.camera.name = "Camera"
	main.add_child(main.camera)
	# view/model_space wired after they exist (end of _build_world).

	# Soft key light for crisp shadows; canyon HDRI supplies most illumination
	# and the specular/reflection content metals need.
	var sun =  DirectionalLight3D.new()
	sun.name = "KeyLight"
	sun.rotation_degrees = Vector3(-45, -30, 0)
	sun.light_energy = 0.55
	sun.shadow_enabled = true
	main.add_child(sun)

	main._world_env = WorldEnvironment.new()
	main._world_env.name = "WorldEnvironment"
	main._world_env.environment = _make_canyon_environment()
	main.add_child(main._world_env)
	_sync_world_background()  # flat shop default (scenic is View-opt-in)

	# Kernel is Z-up; Godot is Y-up. ModelSpace maps kernel +Z to world +Y.
	main.model_space = Node3D.new()
	main.model_space.name = "ModelSpace"
	main.model_space.basis = Basis(Vector3.RIGHT, -PI / 2.0)
	main.add_child(main.model_space)

	main.view = DocumentView.new()
	main.view.name = "DocumentView"
	main.view.section_changed.connect(_on_section_changed)
	main.model_space.add_child(main.view)
	# Canvas cap, above the other overlays so the cut colour wins the wall
	# pixel. The polygons stay on the cut, so the HUD stays clear.
	var cap_layer =  CanvasLayer.new()
	cap_layer.name = "SectionCapLayer"
	cap_layer.layer = 5
	main.add_child(cap_layer)
	var cap =  SectionCap.new()
	cap.name = "SectionCap"
	cap.view = main.view
	cap_layer.add_child(cap)
	# Bed ghost overlay (hidden by default; Form only).
	main.bed_ghost = PrintBedGhost.new()
	main.bed_ghost.name = "PrintBedGhost"
	main.model_space.add_child(main.bed_ghost)

	main.sketch_mode = SketchMode.new()
	main.sketch_mode.name = "SketchMode"
	main.sketch_mode.view = main.view
	main.sketch_mode.camera = main.camera
	main.model_space.add_child(main.sketch_mode)

	# Grid (+ origin plate) comes from WorldGizmos (mounted by ViewportInteraction).
	# RGB origin sticks live on ViewHud as OriginTriadHud.
	main.camera.view = main.view
	main.camera.model_space = main.model_space

## Section cuts / sketch ortho reveal the infinite sky through the workplane;
## a flat clear color reads better than the canyon panorama in those modes.
func _on_section_changed(_enabled: bool) -> void:
	var main = host
	_sync_world_background()
	if main.view_hud != null and main.view != null:
		main.view_hud.sync_from_view(main.view)

## Shop / Scenic / Solid / Transparent. Section and live sketch still flatten
## Scenic to Shop so cuts and entities stay readable. Transparent keeps IBL
## (sky for reflections) with an alpha-0 clear colour.
func _sync_world_background() -> void:
	var main = host
	if main._world_env == null or main._world_env.environment == null:
		return
	if main.presentation_lock:
		main.show_scenic_bg = false
		main.view_backdrop = Main.ViewBackdrop.SHOP
	var e =  main._world_env.environment
	var flatten =  main.presentation_lock \
			or (main.view != null and main.view.section_enabled) \
			or (main.sketch_mode != null and main.sketch_mode.active)
	var mode =  main.view_backdrop
	if flatten and mode == Main.ViewBackdrop.SCENIC:
		mode = Main.ViewBackdrop.SHOP
	main.show_scenic_bg = (mode == Main.ViewBackdrop.SCENIC) and not flatten
	e.ssr_enabled = main.show_scenic_bg
	match mode:
		Main.ViewBackdrop.SCENIC:
			if e.sky != null:
				e.background_mode = Environment.BG_SKY
			else:
				e.background_mode = Environment.BG_COLOR
				e.background_color = Main.ViewportExport.SHOP_BG
		Main.ViewBackdrop.SOLID:
			e.background_mode = Environment.BG_COLOR
			e.background_color = Color(main.solid_backdrop_color.r, main.solid_backdrop_color.g,
					main.solid_backdrop_color.b, 1.0)
		Main.ViewBackdrop.TRANSPARENT:
			e.background_mode = Environment.BG_COLOR
			e.background_color = Color(0, 0, 0, 0)
		_:
			e.background_mode = Environment.BG_COLOR
			e.background_color = Main.ViewportExport.SHOP_BG

## Canyon HDRI as infinite background + IBL. The sky shader pins the workplane
## to the bottom of the panorama so scenic detail sits above the active plane.
func _make_canyon_environment() -> Environment:
	var panorama: Texture2D = load("res://canyon_hdri/textures/canyon_lighting_4k.hdr") as Texture2D
	var sky_shader: Shader = load("res://canyon_hdri/resources/canyon_floor_sky.gdshader") as Shader
	if panorama == null or sky_shader == null:
		push_warning("Canyon HDRI assets missing — falling back to flat ambient")
		var fallback := Environment.new()
		fallback.background_mode = Environment.BG_COLOR
		fallback.background_color = Color(0.16, 0.17, 0.20)
		fallback.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		fallback.ambient_light_color = Color(0.55, 0.57, 0.62)
		fallback.ambient_light_energy = 0.7
		_apply_shop_ao(fallback)
		return fallback

	var mat := ShaderMaterial.new()
	mat.shader = sky_shader
	mat.set_shader_parameter("source_panorama", panorama)
	mat.set_shader_parameter("energy_multiplier", 1.0)
	# Keep the polar-stretched nadir under the workplane (not on the horizon).
	mat.set_shader_parameter("underside_v_frac", 0.32)

	var sky := Sky.new()
	sky.sky_material = mat
	# Match the pack defaults (radiance_size = 5 → 1024, quality process).
	sky.radiance_size = Sky.RADIANCE_SIZE_1024
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	var e := Environment.new()
	# Shop default is flat; sky assets stay loaded for View → Scenic.
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.16, 0.17, 0.20)
	e.sky = sky
	e.background_energy_multiplier = 1.0
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.57, 0.62)
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.0
	_apply_shop_ao(e)
	e.ssr_enabled = false
	return e

func _apply_shop_ao(e: Environment) -> void:
	e.ssao_enabled = true
	e.ssao_radius = 0.04
	e.ssao_intensity = 0.6
