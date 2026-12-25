extends SceneTree
## Inspect the standalone local Blender fawn; native mode renders five angles.
## Godot --path . --audio-driver Dummy --script res://tools/previews/organic_fawn_preview.gd

const FOLDER := "res://assets/models/fawn_organic/"
var _stage: Node3D
var _camera: Camera3D
var _model: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
	root.size = Vector2i(800, 800)
	_stage = Node3D.new()
	root.add_child(_stage)
	current_scene = _stage
	_model = load(FOLDER + "fawn.glb").instantiate()
	_stage.add_child(_model)
	var triangles := 0
	var vertices := 0
	var meshes := _model.find_children("*", "MeshInstance3D", true, false)
	var bounds := AABB()
	var first := true
	var textured := false
	for child in meshes:
		var mesh := child as MeshInstance3D
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
		for surface in range(mesh.mesh.get_surface_count()):
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			assert(normals.size() == positions.size())
			for i in range(positions.size()):
				assert(positions[i].is_finite() and normals[i].is_finite())
				assert(normals[i].length() > 0.8)
			triangles += indices.size() / 3 if not indices.is_empty() else positions.size() / 3
			vertices += positions.size()
			var mat := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			assert(mat != null)
			if mat.albedo_texture != null and mat.albedo_texture.get_width() == 2048:
				assert(mat.albedo_texture.get_width() == 2048)
				textured = true
	assert(textured, "The coat must survive export and import.")
	assert(triangles >= 20000 and triangles <= 35000, "Outside the intended mobile asset budget.")
	assert(absf(bounds.size.y - 1.65) < 0.01 and absf(bounds.position.y) < 0.01)
	print("ORGANIC FAWN: %d triangles, %d vertices, %d meshes, height %.3f m, embedded 2K texture." % [triangles, vertices, meshes.size(), bounds.size.y])
	if DisplayServer.get_name() != "headless":
		_setup_lighting()
		var ground := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 1.08
		disc.bottom_radius = 1.08
		disc.height = 0.045
		disc.radial_segments = 96
		ground.mesh = disc
		ground.position = Vector3(0, -0.026, bounds.get_center().z)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("859472")
		mat.roughness = 1
		ground.material_override = mat
		_stage.add_child(ground)
		# A soft contact shadow, without hard shadow-map artefacts on tiny details.
		var contact := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.95, 1.25)
		contact.mesh = plane
		contact.position = Vector3(0, 0.002, bounds.get_center().z)
		var shader := Shader.new()
		shader.code = "shader_type spatial; render_mode unshaded, blend_mix, depth_draw_never, cull_disabled; void fragment(){ vec2 p=(UV-vec2(0.5))*2.0; ALBEDO=vec3(0.16,0.17,0.13); ALPHA=0.28*(1.0-smoothstep(0.1,1.0,length(p))); }"
		var shadow_mat := ShaderMaterial.new()
		shadow_mat.shader = shader
		contact.material_override = shadow_mat
		_stage.add_child(contact)
		_camera = Camera3D.new()
		_camera.fov = 32
		_stage.add_child(_camera)
		_camera.current = true
		var centre := bounds.get_center()
		var directions := [Vector3(0.63, 0.18, 0.80), Vector3(0, 0.10, 1), Vector3(1, 0.10, 0), Vector3(0.65, 0.18, -0.80)]
		var names := ["preview", "front", "side", "back"]
		var sheet := Image.create(3200, 800, false, Image.FORMAT_RGB8)
		for i in range(directions.size()):
			_camera.position = centre + directions[i].normalized() * 3.55
			_camera.look_at(centre + Vector3.UP * 0.025)
			await _settle()
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			shot.save_png(FOLDER + names[i] + ".png")
			sheet.blit_rect(shot, Rect2i(0,0,800,800), Vector2i(i*800,0))
		sheet.save_png(FOLDER + "turntable.png")
		var face := Vector3(0, 1.28, 0.50)
		_camera.position = face + Vector3(0.55, 0.09, 0.85).normalized() * 1.25
		_camera.look_at(face)
		await _settle()
		root.get_texture().get_image().save_png(FOLDER + "face.png")
	print("ORGANIC_FAWN_CHECKS_PASSED")
	_model = null
	_camera = null
	_stage.queue_free()
	_stage = null
	await process_frame
	await process_frame
	quit()

func _settle() -> void:
	for frame in range(5):
		await process_frame
	await RenderingServer.frame_post_draw

func _setup_lighting() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("e8e1d6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f2f0e9")
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.environment = env
	_stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-32,0)
	sun.light_color = Color("fff1dc")
	sun.light_energy = 0.55
	sun.shadow_enabled = false
	sun.directional_shadow_max_distance = 8
	sun.shadow_normal_bias = 0.5
	sun.shadow_bias = 0.06
	_stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18,135,0)
	fill.light_color = Color("d2dfea")
	fill.light_energy = 0.16
	_stage.add_child(fill)