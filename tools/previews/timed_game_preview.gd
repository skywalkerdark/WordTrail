extends SceneTree

var _game: Node3D


func _initialize() -> void:
	_preview.call_deferred()


func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame
	await RenderingServer.frame_post_draw


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/" + filename + ".png")


func _find(correct: bool) -> Area3D:
	for pickup in _game.get_node("Letters").get_children():
		if (pickup.glyph == _game.lesson.expected_letter()) == correct:
			return pickup
	return null


func _preview() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(1280, 720)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	_game.get_node("World").simple_tree_shadows = true
	_game.get_node("DirectionalLight3D").shadow_enabled = false
	_game.get_node("WordGame").lesson_seed = 2026
	root.add_child(_game)
	current_scene = _game
	await _frames(40)
	_game.get_node("PauseMenu").set_paused(false)
	await _capture("timed_game")
	_find(false)._on_body_entered(_game.player)
	await _frames(30)
	await _capture("timed_free_error")
	_game.lesson.seconds_left = 142.6
	_find(true)._on_body_entered(_game.player)
	await _frames(30)
	await _capture("timed_reward")
	await _frames(90)
	while _game.lesson.state == _game.lesson.State.PLAYING:
		_find(true)._on_body_entered(_game.player)
		await _frames(3)
	_game.hud._next_button.pressed.emit()
	await _frames(3)
	await _capture("timed_penalty_warning")
	_game.hud._next_button.pressed.emit()
	await _frames(8)
	_game.lesson.seconds_left = _game.lesson.search_limit - 5.0
	_find(true)._on_body_entered(_game.player)
	await _frames(30)
	await _capture("timed_multiplier")
	await _frames(90)
	_game.lesson.seconds_left = 9.5
	await _frames(1)
	await _capture("timed_warning")
	_game.get_node("PauseMenu").set_paused(true)
	await _frames(5)
	await _capture("timed_pause")
	_game.get_node("PauseMenu").set_paused(false)
	_game.lesson.total_score = 6
	_game.lesson.advance_time(301)
	await _frames(6)
	await _capture("timed_timeout")
	var wrong := _find(false)
	wrong._on_body_entered(_game.player)
	await _frames(100)
	await _capture("timed_game_over")
	_game.lesson.start_session()
	_game.lesson.completed_words.assign(_game.lesson.BANK.WORDS.slice(0, 69))
	_game.lesson._deck.assign([_game.lesson.BANK.entries_for(0).back()])
	_game.lesson._start_word()
	await _frames(4)
	_game.lesson.total_score = 1234567
	_game.lesson.seconds_left = 5.0
	_find(true)._on_body_entered(_game.player)
	await _frames(90)
	await _capture("timed_late_multiplier")
	print("Timed game previews saved to .godot/previews/timed_*.png")
	quit()
