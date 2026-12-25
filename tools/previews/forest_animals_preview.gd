extends SceneTree
## Model integrity checks in headless mode; native mode also renders the gallery.
## Godot --path . --audio-driver Dummy --script res://tools/previews/forest_animals_preview.gd
const ANIMALS := {
	"fawn": "Оленятко", "squirrel": "Білочка", "capybara": "Капібара", "wolf": "Вовк",
	"bear_cub": "Ведмежатко", "monkey": "Мавпочка", "panda": "Панда", "jaguar": "Ягуар",
}
var _stage: Node3D
var _camera: Camera3D
var _ground: MeshInstance3D
var _caption: Label
var _checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check_model(model: Node3D) -> void:
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	assert(skeleton.get_bone_count() == 21)
	var mesh := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	assert(mesh.skin != null)
	var vertices := 0
	var has_coat := false
	for surface in range(mesh.mesh.get_surface_count()):
		var material := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
		has_coat = has_coat or (material != null and material.albedo_texture != null)
		var arrays := mesh.mesh.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		assert(normals.size() == positions.size())
		var count: int = weights.size() / positions.size()
		assert(count == 4 or count == 8)
		for i in range(positions.size()):
			assert(positions[i].is_finite() and normals[i].is_finite())
			var sum := 0.0
			for j in range(count):
				var index: int = i * count + j
				assert(joints[index] >= 0 and joints[index] < skeleton.get_bone_count())
				assert(weights[index] >= 0 and weights[index] <= 1.001)
				sum += weights[index]
			assert(absf(sum - 1.0) < 0.01)
			_checks += 3
		vertices += positions.size()
	if String(model.name) in ["fawn", "jaguar"]:
		assert(has_coat, "The patterned coat must survive GLB export and Godot import.")
	var animation := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert(animation != null and animation.has_animation("Idle"))
	var idle := animation.get_animation("Idle")
	assert(idle.loop_mode == Animation.LOOP_LINEAR and absf(idle.length - 10.0) < 0.05)
	animation.play("Idle")
	animation.advance(0.0)
	var head := skeleton.find_bone("head")
	var first := skeleton.get_bone_pose_rotation(head)
	animation.advance(2.5)
	assert(first.angle_to(skeleton.get_bone_pose_rotation(head)) > 0.01)
	animation.advance(20.0)
	assert(animation.is_playing())
	animation.seek(0, true)
	_checks += 5
	print("ANIMAL VERIFIED: %s, %d vertices, 21 bones, looping Idle" % [model.name, vertices])

func _setup() -> void:
	_stage = Node3D.new()
	root.add_child(_stage)
	current_scene = _stage
	var environment := WorldEnvironment.new()
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("203d35")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("c7deeb")
	sky.ambient_light_energy = 0.45
	environment.environment = sky
	_stage.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -32, 0)
	sun.light_color = Color("fff2d9")
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	_stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 135, 0)
	fill.light_color = Color("bfd9f4")
	fill.light_energy = 0.22
	_stage.add_child(fill)
	_ground = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.12
	disc.bottom_radius = 1.12
	disc.height = 0.05
	disc.radial_segments = 64
	_ground.mesh = disc
	_ground.position.y = -0.03
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color("7c9f70")
	grass.roughness = 1
	_ground.material_override = grass
	_stage.add_child(_ground)
	_camera = Camera3D.new()
	_camera.fov = 32
	_stage.add_child(_camera)
	_camera.current = true
	var layer := CanvasLayer.new()
	_stage.add_child(layer)
	_caption = Label.new()
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 48)
	_caption.add_theme_color_override("font_color", Color("fff0cc"))
	layer.add_child(_caption)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_top = 28
	_caption.offset_bottom = 90

func _run() -> void:
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
	var rendered := DisplayServer.get_name() != "headless"
	root.size = Vector2i(640, 640)
	_setup()
	var sheet := Image.create(2560, 1280, false, Image.FORMAT_RGB8) if rendered else null
	var index := 0
	for id in ANIMALS:
		var model: Node3D = load("res://assets/models/%s/%s.glb" % [id, id]).instantiate()
		_stage.add_child(model)
		_check_model(model)
		if rendered:
			var mesh := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
			var bounds := mesh.get_aabb()
			var centre := bounds.get_center()
			var distance := maxf(3.2, maxf(bounds.size.y * 2.5, bounds.size.x * 1.8 + bounds.size.z * 1.1))
			var target := centre + Vector3.UP * 0.05
			_camera.position = target + Vector3(0.50, 0.21, 0.82).normalized() * distance
			_camera.look_at(target)
			_ground.position.z = centre.z
			_caption.text = ANIMALS[id]
			for frame in range(5): await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			shot.save_png("res://assets/models/%s/preview.png" % id)
			sheet.blit_rect(shot, Rect2i(0,0,640,640), Vector2i(index % 4 * 640, index / 4 * 640))
		model.queue_free()
		await process_frame
		await process_frame
		index += 1
	if rendered:
		sheet.save_png("res://assets/models/forest_animals_preview.png")
	print("FOREST ANIMAL CHECKS: %d checks passed, 8 models" % _checks)
	_camera = null
	_ground = null
	_caption = null
	_stage.queue_free()
	_stage = null
	await process_frame
	await process_frame
	quit()
