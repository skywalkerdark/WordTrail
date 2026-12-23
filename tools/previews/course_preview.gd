extends SceneTree
func _initialize() -> void:
	_run.call_deferred()

func frames(count: int = 12) -> void:
	for i in range(count): await process_frame
	await RenderingServer.frame_post_draw

func capture(name_value: String) -> void:
	await frames()
	root.get_texture().get_image().save_png("res://.godot/previews/course-" + name_value + ".png")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.get_node("GameSettings").storage_path = "res://.godot/verification/course-preview.cfg"
	var course = root.get_node("CourseProgress")
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await frames(30)
	await capture("title")
	menu._play_button.pressed.emit()
	await capture("language")
	menu._course_menu._show_modules()
	await capture("modules")
	menu._course_menu._show_levels(0)
	await capture("levels")
	menu._course_menu._level_buttons[0].pressed.emit()
	await scene_changed
	var game = current_scene
	await frames(30)
	await capture("game")
	game.lesson.advance_time(73)
	while game.lesson.state == game.RULES.State.PLAYING:
		for pickup in game.get_node("Letters").get_children():
			if pickup.active and pickup.glyph == game.lesson.expected_letter():
				game._on_letter_touched(pickup)
				break
		await frames(2)
	await frames(50)
	await capture("word-result")
	game._return_to_modules()
	await scene_changed
	menu = current_scene
	await frames()
	var browser = menu._course_menu
	for slot in range(1, 10):
		course.start_level(0, slot)
		course.finish_level(course.selection, 425)
	browser._show_levels(0)
	await capture("complete-levels")
	browser._open_quiz()
	await capture("quiz")
	for i in range(10):
		var q: Dictionary = course.profile.modules[0].quiz
		var chosen: String = q.order[i]
		if i == 1:
			for option in q.choices[i]:
				if option != chosen:
					chosen = option
					break
		browser._answer(chosen)
		if i <= 1:
			await capture("quiz-correct" if i == 0 else "quiz-wrong")
		browser._show_quiz()
	browser._show_quiz_result()
	await capture("quiz-result")
	browser.hide()
	menu._column.show()
	menu._settings_button.pressed.emit()
	await capture("settings")
	menu._settings_menu._progress_panel.open(-1, true)
	await capture("reset")
	menu._settings_menu._progress_panel._module_buttons[0].pressed.emit()
	await capture("confirmation")
	menu._settings_menu._progress_panel._dismiss_confirmation()
	for player in root.get_node("GameAudio").get_children():
		if player is AudioStreamPlayer: player.stop()
	await frames(3)
	print("COURSE PREVIEWS saved.")
	quit()
