extends SceneTree
## Native contact sheets of the exact meshes used by the forest generator.
const ASSETS = preload("res://scripts/world/woodland_assets.gd")
const BIOME = preload("res://scripts/world/woodland_biome.gd")
const CATALOG = preload("res://data/locations/location_catalog.gd")
func _initialize() -> void: run.call_deferred()
func frames(count: int = 6) -> void:
	for i in range(count): await physics_frame
	await process_frame
func preview(kind: String, variant: int) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(264, 250)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var stage := Node3D.new()
	viewport.add_child(stage)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("20332e")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("d8e3dc")
	environment.environment.ambient_light_energy = 0.7
	stage.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_color = Color("fff0d5")
	sun.light_energy = 1.0
	stage.add_child(sun)
	var bounds := AABB()
	for mesh_kind in ["trunks", "leaves"] if kind == "trees" else [kind]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = ASSETS.mesh(mesh_kind, variant)
		if mesh_kind == "trunks":
			var bark := StandardMaterial3D.new()
			bark.vertex_color_use_as_albedo = true
			bark.roughness = 0.95
			mesh.material_override = bark
		else: mesh.material_override = BIOME.foliage_material(0.0)
		stage.add_child(mesh)
		bounds = mesh.mesh.get_aabb() if bounds.size == Vector3.ZERO else bounds.merge(mesh.mesh.get_aabb())
	var extent := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * extent * 4
	floor_mesh.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("34463a")
	material.roughness = 1
	floor_mesh.material_override = material
	stage.add_child(floor_mesh)
	var camera := Camera3D.new()
	stage.add_child(camera)
	var centre := bounds.get_center()
	camera.position = centre + Vector3(0.9, 0.6, 1.8).normalized() * extent * 2.0
	camera.look_at_from_position(camera.position, centre)
	camera.fov = 34
	camera.current = true
	return viewport
func run() -> void:
	root.size = Vector2i(1400, 720)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/woodland-variants/gallery.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	DirAccess.make_dir_recursive_absolute("res://.godot/verification/woodland-variants")
	for kind in ["trees", "bushes", "grass", "flowers"]:
		var sheet := VBoxContainer.new()
		root.add_child(sheet)
		sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var heading := Label.new()
		heading.text = "WordTrail · %s · %d" % [kind, CATALOG.WOODLAND_VARIANTS[kind].size()]
		heading.add_theme_font_size_override("font_size", 30)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sheet.add_child(heading)
		var centre := CenterContainer.new()
		centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sheet.add_child(centre)
		var grid := GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 16)
		centre.add_child(grid)
		for variant in range(CATALOG.WOODLAND_VARIANTS[kind].size()):
			var column := VBoxContainer.new()
			grid.add_child(column)
			var viewport := preview(kind, variant)
			column.add_child(viewport)
			var picture := TextureRect.new()
			picture.texture = viewport.get_texture()
			picture.custom_minimum_size = Vector2(264, 250)
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			column.add_child(picture)
			var caption := Label.new()
			caption.text = CATALOG.WOODLAND_VARIANTS[kind][variant]
			caption.add_theme_font_size_override("font_size", 23)
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			column.add_child(caption)
		await frames(12)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/verification/woodland-variants/%s.png" % kind)
		sheet.free()
		await frames(3)
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames()
	print("WOODLAND VARIANTS PREVIEW COMPLETE")
	quit()
