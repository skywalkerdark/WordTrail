extends SceneTree
## Real-renderer follow-camera sequence, saved to .godot/previews/camera_*.png.

var _game: Node3D
var _caption: Label
var _shots: Array[Image] = []


func _initialize() -> void:
	_preview.call_deferred()


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
	await RenderingServer.frame_post_draw


func _capture(stage: String) -> void:
	var rig: SpringArm3D = _game.player.get_node("SpringArm3D")
	var lag := rad_to_deg(angle_difference(_game.player.global_rotation.y, rig.global_rotation.y))
	_caption.text = "%s | camera lag %.0f degrees" % [stage, lag]
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.resize(640, 360, Image.INTERPOLATE_LANCZOS)
	_shots.append(image)


func _preview() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(1280, 720)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	_game.get_node("WordGame").lesson_seed = 42
	root.add_child(_game)
	current_scene = _game
	await _frames(45)
	_game.get_node("PauseMenu").set_paused(false)
	_game.get_node("WordHUD").hide()
	var overlay := CanvasLayer.new()
	root.add_child(overlay)
	_caption = Label.new()
	_caption.position = Vector2(24, 24)
	_caption.add_theme_font_size_override("font_size", 29)
	_caption.add_theme_color_override("font_color", Color.WHITE)
	_caption.add_theme_color_override("font_shadow_color", Color.BLACK)
	_caption.add_theme_constant_override("shadow_offset_x", 2)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	overlay.add_child(_caption)
	await _capture("Straight")
	Input.action_press("ui_up")
	Input.action_press("ui_right")
	for i in range(5):
		await _frames(12)
		await _capture("Turning %.1fs" % ((i + 1) * 0.2))
	Input.action_release("ui_right")
	for i in range(4):
		await _frames(18)
		await _capture("Catching up %.1fs" % ((i + 1) * 0.3))
	Input.action_release("ui_up")
	await _frames(60)
	await _capture("Settled")
	var sheet := Image.create(2560, 1080, false, Image.FORMAT_RGB8)
	for i in range(_shots.size()):
		sheet.blit_rect(_shots[i], Rect2i(0, 0, 640, 360), Vector2i((i % 4) * 640, (i / 4) * 360))
	sheet.save_png("res://.godot/previews/camera_turn.png")
	print("Camera turn preview saved to .godot/previews/camera_turn.png")
	quit()
