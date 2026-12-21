extends SceneTree
## Run separately: success intentionally terminates the real application.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await physics_frame
	game.lesson.state = game.lesson.State.GAME_OVER
	game._on_word_finished()
	if not game.hud._result.visible or not game.hud._exit_button.visible:
		push_error("Game over must display an exit button.")
		quit(1)
		return
	var unintended_restart := [false]
	game.hud.next_word_requested.connect(func(): unintended_restart[0] = true)
	game.hud._exit_button.pressed.emit()
	if unintended_restart[0]:
		push_error("Exit must not also emit a restart request.")
		quit(1)
		return
	print("EXIT BUTTON TEST: exit requested without restarting; application must terminate now.")
	create_timer(1.0).timeout.connect(func():
		push_error("Exit button did not terminate the application.")
		quit(1)
	)
