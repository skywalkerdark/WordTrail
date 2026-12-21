extends SceneTree
## Visual review with a real renderer. Contact sheets go into .godot/previews/.
## Godot --fixed-fps 60 --path . --script res://tools/previews/fox_animation_preview.gd

var _game: Node3D
var _camera: Camera3D
var _caption: Label
var _shots: Array[Image] = []


func _initialize() -> void:
	_preview.call_deferred()


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
		_camera.position = _game.player.position + Vector3(3.4, 1.25, 1.0)
		_camera.look_at(_game.player.position + Vector3(0, 0.65, 0))
	await RenderingServer.frame_post_draw


func _capture(text_value: String) -> void:
	_caption.text = text_value
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	_shots.append(shot)


func _sheet(filename: String) -> void:
	var sheet := Image.create(2560, 360 * ceili(_shots.size() / 4.0), false, Image.FORMAT_RGB8)
	for i in range(_shots.size()):
		sheet.blit_rect(_shots[i], Rect2i(0, 0, 640, 360), Vector2i((i % 4) * 640, (i / 4) * 360))
	sheet.save_png("res://.godot/previews/" + filename + ".png")
	_shots.clear()


func _preview() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(640, 360)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	root.add_child(_game)
	current_scene = _game
	_game.get_node("PauseMenu").set_paused(false)
	_game.get_node("PauseMenu").hide()
	_game.get_node("MobileControls").hide()
	_game.get_node("WordHUD").hide()
	_camera = Camera3D.new()
	_game.add_child(_camera)
	_camera.current = true
	_camera.fov = 48.0
	var overlay := CanvasLayer.new()
	root.add_child(overlay)
	_caption = Label.new()
	_caption.position = Vector2(16, 16)
	_caption.add_theme_font_size_override("font_size", 25)
	_caption.add_theme_color_override("font_color", Color.BLACK)
	overlay.add_child(_caption)
	await _frames(60)
	_game.player.toggle_running_mode()
	Input.action_press("ui_up")
	for i in range(12):
		await _frames(6)
		await _capture("Walk %02d" % i)
	_sheet("fox_walk")
	Input.action_release("ui_up")
	await _frames(30)
	_game.player.position = Vector3(0.0, 0.15, 0.0)
	_game.player.velocity = Vector3.ZERO
	_game.player.toggle_running_mode()
	await _frames(30)
	Input.action_press("ui_up")
	await _frames(30)
	for i in range(12):
		await _frames(3)
		await _capture("Run %02d" % i)
	_sheet("fox_run")
	Input.action_release("ui_up")
	await _frames(30)
	_game.player.position = Vector3(0.0, 0.15, 0.0)
	_game.player.velocity = Vector3.ZERO
	await _frames(30)
	Input.action_press("ui_accept")
	for i in range(12):
		await _frames(2 if i == 0 else 6)
		if i == 0:
			Input.action_release("ui_accept")
		await _capture("Jump: " + str(_game.player.fox_animator.state))
	_sheet("fox_jump")
	await _frames(45)
	var animator = _game.player.fox_animator
	for t in [0.0, 0.6, 1.3, 2.0, 2.8, 3.5, 4.4, 5.1, 5.8, 6.5, 7.4, 8.2]:
		animator.idle_time = animator.idle_delay + t + 0.01
		await _frames(8)
		await _capture("Bored %.1fs" % t)
	_sheet("fox_bored")
	print("Fox animation previews saved to .godot/previews/fox_*.png")
	quit()
