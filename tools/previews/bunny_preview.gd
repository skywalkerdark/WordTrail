extends SceneTree
## Standalone model turntable: no game state, save files or gameplay are modified.
## Godot --path . --audio-driver Dummy --script res://tools/previews/bunny_preview.gd

const MODEL := "res://assets/models/bunny/bunny.glb"
var _stage: Node3D
var _camera: Camera3D
var _rabbit: Node3D


func _initialize() -> void:
	_preview.call_deferred()


func _preview() -> void:
	# A silent model viewer should not start the game autoload soundtrack.
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
	root.size = Vector2i(800, 800)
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
	sky.tonemap_mode = Environment.TONE_MAPPER_LINEAR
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
	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.08
	disc.bottom_radius = 1.08
	disc.height = 0.065
	disc.radial_segments = 64
	ground.mesh = disc
	ground.position.y = -0.04
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color("7c9f70")
	grass.roughness = 1.0
	ground.material_override = grass
	_stage.add_child(ground)
	_rabbit = load(MODEL).instantiate()
	_stage.add_child(_rabbit)
	var player := _rabbit.find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert(player != null and player.has_animation("Idle"))
	player.play("Idle")
	player.advance(0.0)
	_camera = Camera3D.new()
	_camera.fov = 32
	_camera.position = Vector3(2.8, 1.75, 4.3)
	_stage.add_child(_camera)
	_camera.look_at(Vector3(0, 0.9, 0))
	_camera.current = true
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	var sheet := Image.create(2400, 800, false, Image.FORMAT_RGB8)
	var angles := [0.0, -70.0, 130.0]
	for i in range(angles.size()):
		_rabbit.rotation_degrees.y = angles[i]
		for frame in range(4):
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		if i == 0:
			shot.save_png("res://assets/models/bunny/preview.png")
		sheet.blit_rect(shot, Rect2i(0, 0, 800, 800), Vector2i(i * 800, 0))
	sheet.save_png("res://.godot/previews/bunny-turntable.png")
	print("BUNNY_PREVIEW_OK")
	player.stop()
	player = null
	_rabbit = null
	_camera = null
	_stage.queue_free()
	_stage = null
	await process_frame
	await process_frame
	quit()
