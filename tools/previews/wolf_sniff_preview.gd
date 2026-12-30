extends SceneTree
## Flat-ground capture of the actual hint: -- LABEL [cw|ccw|blocked] [settle].
## Writes frames, a contact sheet and paw/head telemetry below .godot/verification.
var _game: Node3D
func _initialize() -> void: run.call_deferred()
func frames(count: int) -> void:
	for i in range(count): await physics_frame
	await process_frame
func run() -> void:
	var label := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "preview"
	var folder := "res://.godot/verification/wolf-sniff-" + label
	DirAccess.make_dir_recursive_absolute(folder)
	root.size = Vector2i(800, 500)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/wolf-sniff-preview.cfg"
	for option in ["music_volume", "sound_volume", "voice_volume"]: settings.set_option(option, 0.0)
	settings.study_mode = 0
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	root.get_node("GameProgress")._resume = {}
	course.reset_all()
	course.select_companion("wolf")
	_game = load("res://scenes/main.tscn").instantiate()
	var world = _game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(parameter, 0)
	root.add_child(_game)
	current_scene = _game
	await _game.wait_for_loading()
	await _game.wait_for_wave()
	await frames(30)
	for name_value in ["WordHUD", "MobileControls", "Letters"]: _game.get_node(name_value).hide()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a5ae9e")
	world.get_node("MeadowTerrain").material_override = material
	var grid := ImmediateMesh.new()
	grid.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(-8, 9):
		grid.surface_add_vertex(Vector3(i * 0.5, 0.005, -4))
		grid.surface_add_vertex(Vector3(i * 0.5, 0.005, 4))
		grid.surface_add_vertex(Vector3(-4, 0.005, i * 0.5))
		grid.surface_add_vertex(Vector3(4, 0.005, i * 0.5))
	grid.surface_end()
	var grid_node := MeshInstance3D.new()
	grid_node.mesh = grid
	var grid_material := StandardMaterial3D.new()
	grid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_material.albedo_color = Color("738276")
	grid_node.material_override = grid_material
	_game.add_child(grid_node)
	var camera := Camera3D.new()
	_game.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 5.5
	camera.position = Vector3(5.1, 3.6, -5.3)
	camera.look_at(Vector3(0.8, 0.55, 0))
	camera.current = true
	var tracker = _game.get_node("ScentTracker")
	_game.lesson.advance_time(tracker.search_delay)
	await frames(2)
	var mode := OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "cw"
	if mode in ["ccw", "blocked"]:
		world._obstacles.append(Vector3(1.2, 0, 0.45))
		if mode == "blocked": world._obstacles.append(Vector3(-1.2, 0, 0.45))
		world._build_scent_obstacle_bins()
	assert(tracker.request_hint())
	assert(tracker._circle.is_empty() if mode == "blocked" else tracker._circle_direction == (-1.0 if mode == "ccw" else 1.0))
	var data: Array[Dictionary] = []
	var shots: Array[Image] = []
	var actor = _game.player
	var animator = actor.fox_animator
	var skeleton: Skeleton3D = animator._skeleton
	var settling := OS.get_cmdline_user_args().has("settle")
	if settling: await frames(420)
	for index in range(150):
		await frames(1 if settling else 4)
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		picture.save_png(folder + "/frame%03d.png" % index)
		if index in [10, 25, 40, 55, 70, 85, 100, 115, 130]: shots.append(picture)
		var paws: Array = []
		for leg in animator._legs:
			var sole := skeleton.to_global(skeleton.get_bone_global_pose(leg.sole).origin)
			paws.append([sole.x, sole.y, sole.z])
		var head := skeleton.to_global(skeleton.get_bone_global_pose(animator._bones.head).origin)
		var nose := skeleton.to_global(skeleton.get_bone_global_pose(animator._bones.nose).origin)
		var look := (nose - head).normalized()
		var forward: Vector3 = -actor.global_basis.z
		data.append({"look": [look.x, look.y, look.z], "forward": [forward.x, forward.y, forward.z], "walking": animator._search_walk_weight, "t": tracker.elapsed, "position": [actor.position.x, actor.position.y, actor.position.z], "yaw": actor.rotation.y, "paws": paws, "head": [head.x, head.y, head.z], "phase": animator.gait_phase})
	var sheet := Image.create(2400, 1500, false, Image.FORMAT_RGB8)
	for i in range(shots.size()):
		sheet.blit_rect(shots[i], Rect2i(0, 0, 800, 500), Vector2i((i % 3) * 800, (i / 3) * 500))
	sheet.save_png(folder + "/contact-sheet.png")
	var file := FileAccess.open(folder + "/motion.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	_game.free()
	current_scene = null
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	OS.delay_msec(80)
	await frames(8)
	print("WOLF SNIFF PREVIEW ", label, " saved to ", folder)
	quit()
