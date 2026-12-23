extends SceneTree
var _game: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _frames(count: int = 4) -> void:
	for i in range(count):
		await physics_frame
	await RenderingServer.frame_post_draw

func _capture(name: String) -> void:
	await _frames()
	root.get_texture().get_image().save_png("res://.godot/previews/" + name + ".png")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(1280, 720)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	_game.get_node("WordGame").lesson_seed = 2026
	root.add_child(_game)
	current_scene = _game
	await _frames(40)
	await _capture("controls_ready")
	var buttons: Array[Button] = [_game.get_node("MobileControls/RunButton"), _game.get_node("MobileControls/JumpButton"), _game.get_node("MobileControls/ScentButton")]
	var rectangles: Array[Rect2] = []
	for button in buttons:
		rectangles.append(button.get_global_rect())
		print(button.name, ": ", button.get_global_rect(), " minimum ", button.get_combined_minimum_size())
	var run_rect := buttons[0].get_global_rect()
	var jump_rect := buttons[1].get_global_rect()
	var scent_rect := buttons[2].get_global_rect()
	var joystick_rect: Rect2 = _game.get_node("MobileControls/Joystick").get_global_rect()
	if run_rect.size != jump_rect.size or run_rect.size.x != run_rect.size.y or not is_equal_approx(jump_rect.position.x - run_rect.end.x, 16.0) or not is_equal_approx(run_rect.position.y - scent_rect.end.y, 16.0) or not is_equal_approx(run_rect.get_center().y, joystick_rect.get_center().y):
		push_error("Action buttons must be equal circles with aligned centres and even gaps.")
		quit(1)
		return
	_game.get_node("ScentTracker").request_hint()
	await _frames(120)
	await _capture("controls_sniffing")
	for i in range(buttons.size()):
		if not rectangles[i].is_equal_approx(buttons[i].get_global_rect()):
			push_error("Disabled controls changed their geometry.")
			quit(1)
			return
	_game.get_node("ScentTracker").cancel()
	_game.player.toggle_running_mode()
	await _capture("controls_walking")
	root.size = Vector2i(1600, 720)
	await _capture("controls_wide")
	root.size = Vector2i(1280, 800)
	await _capture("controls_tall")
	root.size = Vector2i(1280, 720)
	_game.get_node("PauseMenu").set_paused(true)
	await _capture("controls_paused")
	_game.get_node("PauseMenu").set_paused(false)
	print("CONTROL PREVIEWS saved; enabled and disabled bounds match.")
	root.get_node("GameAudio")._music.stop()
	root.get_node("GameAudio")._ambience.stop()
	_game.queue_free()
	OS.delay_msec(80)
	await _frames()
	quit()
