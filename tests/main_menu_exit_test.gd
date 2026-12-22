extends SceneTree
## A successful check intentionally exits the real application.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	menu._exit_button.pressed.emit()
	if menu._transitioning:
		push_error("Exit must not start a game.")
		quit(1)
		return
	print("MAIN MENU EXIT TEST: the application must terminate without starting a game.")
	create_timer(1.0).timeout.connect(func():
		push_error("The title-screen Exit button did not quit.")
		quit(1)
	)
