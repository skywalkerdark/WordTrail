extends SceneTree
## Render the playable fawn and menu with the real Compatibility renderer.
var _game: Node3D
var _camera: Camera3D
var _shots: Array[Image] = []

func _initialize() -> void:
	_preview.call_deferred()

func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame
		if is_instance_valid(_camera):
			_camera.position = _game.player.position + Vector3(2.0, 1.3, -2.4)
			_camera.look_at(_game.player.position + Vector3(0, 0.72, 0))
	await RenderingServer.frame_post_draw

func _capture() -> void:
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	_shots.append(shot)

func _preview() -> void:
	root.size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.get_node("CourseProgress").storage_path = "res://.godot/verification/fawn-preview-course.save"
	root.get_node("GameProgress").storage_path = "res://.godot/verification/fawn-preview-world.save"
	root.get_node("GameSettings").storage_path = "res://.godot/verification/fawn-preview.cfg"
	root.get_node("CourseProgress").profile.owned_companions.append("fawn")
	root.get_node("CourseProgress").select_companion("fawn")
	root.get_node("CourseProgress").start_level(0, 0)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	root.add_child(_game)
	current_scene = _game
	_game.get_node("PauseMenu").set_paused(false)
	_game.get_node("PauseMenu").enabled = false
	await _frames(45)
	root.get_texture().get_image().save_png("res://.godot/previews/fawn-gameplay.png")
	_game.get_node("WordHUD").hide()
	_game.get_node("MobileControls").hide()
	_camera = Camera3D.new()
	_game.add_child(_camera)
	_camera.current = true
	_camera.fov = 48
	Input.action_press("ui_up")
	await _frames(21)
	await _capture()
	if OS.get_cmdline_user_args().has("--gallop"):
		await _frames(50)
		var gallop_sheet := Image.create(3840, 1080, false, Image.FORMAT_RGB8)
		DirAccess.make_dir_recursive_absolute("res://.godot/previews/fawn-gallop")
		for i in range(24):
			await _frames(2)
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			shot.save_png("res://.godot/previews/fawn-gallop/frame-%02d.png" % i)
			if i % 3 == 0:
				var tile := i / 3
				gallop_sheet.blit_rect(shot, Rect2i(0,0,960,540), Vector2i((tile % 4)*960,(tile / 4)*540))
		gallop_sheet.save_png("res://.godot/previews/fawn-gallop-cycle.png")
	_game.player.toggle_running_mode()
	await _frames(30)
	await _capture()
	Input.action_release("ui_up")
	await _frames(30)
	Input.action_press("ui_accept")
	await _frames(18)
	Input.action_release("ui_accept")
	await _capture()
	await _frames(80)
	_game.player.set_tracking(true)
	await _frames(100)
	await _capture()
	var sheet := Image.create(1920, 1080, false, Image.FORMAT_RGB8)
	for i in range(_shots.size()):
		sheet.blit_rect(_shots[i], Rect2i(0, 0, 960, 540), Vector2i((i % 2) * 960, (i / 2) * 540))
	sheet.save_png("res://.godot/previews/fawn-movement.png")
	_camera = null
	_game.queue_free()
	await process_frame
	await process_frame
	_game = null
	root.get_node("CourseProgress").browser_module = -1
	var menu: Node3D = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	for i in range(50): await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/fawn-main-menu.png")
	menu._next_sniff = 0.01
	for i in range(140): await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/fawn-menu-sniff.png")
	menu.queue_free()
	await process_frame
	await process_frame
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	for i in range(8): await process_frame
	print("FAWN_GAMEPLAY_PREVIEW_OK")
	quit()
