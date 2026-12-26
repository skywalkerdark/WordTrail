extends "res://tests/imported_companions_test.gd"
## The visible belly must remain with the torso through a full gallop cycle.
var _mesh: MeshInstance3D
var _skeleton: Skeleton3D
var _spine: int
var _belly := {}
var _actor: CharacterBody3D
var _camera: Camera3D
var _capture := false
var _vertices: PackedVector3Array
var _weights: PackedFloat32Array
var _binds: PackedInt32Array
var _bind_bones: Array[int] = []
var _inverse_binds: Array[Transform3D] = []

func observe(count: int, label: String, limit: float) -> void:
	var worst := 0.0
	for frame in range(count):
		await frames(1)
		var inverse := _skeleton.get_bone_global_pose(_spine).affine_inverse()
		var palette: Array[Transform3D] = []
		for i in range(_bind_bones.size()):
			palette.append(_skeleton.get_bone_global_pose(_bind_bones[i]) * _inverse_binds[i])
		for index in _belly:
			var point := Vector3.ZERO
			for influence in range(4):
				var at: int = index * 4 + influence
				point += (palette[_binds[at]] * _vertices[index]) * _weights[at]
			var relative := inverse * point
			worst = maxf(worst, relative.distance_to(_belly[index]))
		if _capture:
			_camera.position = _actor.position + Vector3(3.2, 1.2, 0.2)
			_camera.look_at(_actor.position + Vector3.UP * 0.95)
			if frame % 25 == 0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.godot/verification/stag-belly/%s-%03d.png" % [label, frame])
	check(worst < limit, "The actual belly skin must not follow the swinging legs (%s): %.4f m" % [label, worst])
	print("STAG BELLY ", label, " torso_relative_deformation=", worst, " m")

func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/verification/stag-belly")
	_capture = OS.get_cmdline_user_args().has("--capture")
	root.size = Vector2i(1280, 720)
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/stag-belly/settings.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	root.get_node("CourseProgress").persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	var game = load("res://scenes/main.tscn").instantiate()
	game.menu_preview = true
	var world = game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(parameter, 0)
	game.get_node("Fox").character_override = "stag"
	root.add_child(game)
	current_scene = game
	await frames(30)
	_actor = game.player
	var animator = game.player.fox_animator
	_skeleton = animator._skeleton
	_mesh = animator._model.find_children("*", "MeshInstance3D", true, false)[0]
	_spine = _skeleton.find_bone("spine")
	# Cache the skin buffers once; test sampling must not decompress the entire
	# imported mesh for every vertex in every frame.
	var arrays := _mesh.mesh.surface_get_arrays(0)
	_vertices = arrays[Mesh.ARRAY_VERTEX]
	_weights = arrays[Mesh.ARRAY_WEIGHTS]
	_binds = arrays[Mesh.ARRAY_BONES]
	for i in range(_mesh.skin.get_bind_count()):
		_bind_bones.append(_skeleton.find_bone(_mesh.skin.get_bind_name(i)))
		_inverse_binds.append(_mesh.skin.get_bind_pose(i))
	var to_skeleton := _skeleton.global_transform.affine_inverse() * _mesh.global_transform
	var to_spine := _skeleton.get_bone_global_rest(_spine).affine_inverse()
	for i in range(_vertices.size()):
		var point := to_skeleton * _vertices[i]
		# Adult stag is two metres tall; test its underside between all four legs.
		if point.y > 0.58 and point.y < 0.74 and point.z > -0.36 and point.z < 0.04:
			_belly[i] = to_spine * point
	check(_belly.size() > 100, "Measure a dense sample of the actual belly surface.")
	if _capture:
		_camera = Camera3D.new()
		game.add_child(_camera)
		_camera.current = true
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.size = 2.5
	_actor.controls_enabled = true
	_actor.running_enabled = false
	Input.action_press("ui_up")
	await observe(90, "walk", 0.06)
	_actor.running_enabled = true
	await observe(150, "run", 0.06)
	check(animator.state == &"run", "Inspect deformation while the stag is actually running.")
	Input.action_press("ui_right")
	await observe(60, "turn", 0.06)
	Input.action_release("ui_right")
	Input.action_press("ui_accept")
	await observe(30, "jump", 0.08)
	Input.action_release("ui_accept")
	Input.action_release("ui_up")
	await observe(60, "landing", 0.08)
	_actor.controls_enabled = false
	_actor.set_tracking(true, 10.0)
	await observe(100, "sniff", 0.10)
	game.free()
	current_scene = null
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames(8)
	print("STAG BELLY TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)