extends SceneTree


func _initialize() -> void:
	_preview.call_deferred()


func _capture(filename: String) -> void:
	for i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/" + filename)


func _preview() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(1280, 720)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	for i in range(90):
		await physics_frame
	await _capture("main_menu.png")
	menu._settings_button.pressed.emit()
	await _capture("settings_menu.png")
	menu._settings_menu._back_button.pressed.emit()
	menu._play_button.pressed.emit()
	await _capture("study_modes.png")
	menu._course_menu._show_levels(0)
	menu._course_menu._level_buttons[0].pressed.emit()
	await scene_changed
	var game = current_scene
	game.get_node("PauseMenu").set_paused(true)
	await _capture("main_menu_pause.png")
	print("Main menu previews saved.")
	quit()
