extends SceneTree
var _game: Node3D
var _camera: Camera3D
var _shots: Array[Image] = []
func _initialize() -> void:
	_preview.call_deferred()
func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame
	await RenderingServer.frame_post_draw
func _preview() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(640, 360)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	_game.get_node("WordGame").lesson_seed = 2026
	root.add_child(_game)
	current_scene = _game
	_game.get_node("PauseMenu").enabled = false
	_game.get_node("PauseMenu").hide()
	_game.get_node("MobileControls").hide()
	_game.hud.hide()
	_camera = Camera3D.new()
	_game.add_child(_camera)
	_camera.position = _game.player.position + Vector3(4.2, 2.2, -3.2)
	_camera.look_at(_game.player.position + Vector3(0.7, 0.4, 0))
	_camera.fov = 40.0
	_camera.current = true
	await _frames(35)
	_game.get_node("ScentTracker").request_hint()
	var previous := 0
	for frame in [30, 100, 175, 250, 325, 405]:
		await _frames(frame - previous)
		previous = frame
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		_shots.append(shot)
	var sheet := Image.create(1920, 720, false, Image.FORMAT_RGB8)
	for i in range(_shots.size()):
		sheet.blit_rect(_shots[i], Rect2i(0, 0, 640, 360), Vector2i((i % 3) * 640, (i / 3) * 360))
	sheet.save_png("res://.godot/previews/fox_sniff.png")
	await _frames(45)
	root.size = Vector2i(1280, 720)
	_game.player.get_node("SpringArm3D/Camera3D").current = true
	_game.get_node("MobileControls").show()
	_game.get_node("PauseMenu").show()
	_game.hud.show()
	await _frames(30)
	root.get_texture().get_image().save_png("res://.godot/previews/scent_gameplay.png")
	_camera.current = true
	var points: PackedVector3Array = _game.get_node("ScentTracker/ScentTrail").points
	if not points.is_empty():
		var bounds := AABB(points[0], Vector3.ZERO)
		for point in points:
			bounds = bounds.expand(point)
		var center := bounds.get_center()
		_camera.position = center + Vector3(0, maxf(18.0, maxf(bounds.size.x, bounds.size.z) * 1.3), 0.1)
		_camera.look_at(center)
		_camera.fov = 55.0
	_game.get_node("MobileControls").hide()
	_game.get_node("PauseMenu").hide()
	_game.hud.hide()
	await _frames(2)
	root.get_texture().get_image().save_png("res://.godot/previews/scent_path.png")
	print("SCENT PREVIEWS saved.")
	var audio = root.get_node("GameAudio")
	audio._music.stop()
	audio._ambience.stop()
	_game.queue_free()
	OS.delay_msec(80)
	await _frames(4)
	quit()
