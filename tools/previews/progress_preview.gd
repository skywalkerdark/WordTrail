extends SceneTree
var _progress: Node
var _settings: Node


func _initialize() -> void:
	_preview.call_deferred()


func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame
	await RenderingServer.frame_post_draw


func _capture(name: String) -> void:
	await _frames(6)
	root.get_texture().get_image().save_png("res://.godot/previews/" + name)


func _preview() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	_progress = root.get_node("GameProgress")
	_settings = root.get_node("GameSettings")
	var old_progress_path: String = _progress.storage_path
	var old_enabled: bool = _progress.persist_enabled
	var old_latest: Dictionary = _progress._latest.duplicate(true)
	var old_settings_path: String = _settings.storage_path
	var preferences := {}
	for key in _settings.DEFAULTS: preferences[key] = _settings.get(key)
	_progress.persist_enabled = true
	_progress.storage_path = "res://.godot/verification/progress-preview.save"
	_progress._latest = {}
	_settings.storage_path = "res://.godot/verification/progress-preview.cfg"
	_settings.set_option("study_mode", 1)
	_settings.set_option("child_mode", true)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await _frames(20)
	menu._next_sniff = 0.01
	await _frames(100)
	await _capture("progress-menu-circle-1.png")
	await _frames(120)
	await _capture("progress-menu-circle-2.png")
	await _frames(120)
	await _capture("progress-menu-circle-3.png")
	menu._start_game(1)
	await scene_changed
	var game = current_scene
	game.get_node("PauseMenu").enabled = false
	await _frames(10)
	# Preserve a complete valid deck while choosing a long word for the result.
	game.lesson._deck = game.lesson.BANK.entries_for(1)
	var chosen: Dictionary
	for entry in game.lesson._deck:
		if entry.id == "ro_cucumber": chosen = entry
	game.lesson._deck.erase(chosen)
	game.lesson._deck.append(chosen)
	game.lesson._start_word()
	await _frames(15)
	for i in range(2):
		for pickup in game.get_node("Letters").get_children():
			if pickup.active and pickup.glyph == game.lesson.expected_letter():
				game._on_letter_touched(pickup)
				break
		await _frames(10)
	await _frames(100)
	await _capture("progress-before-continue.png")
	game.get_node("PauseMenu").enabled = true
	game.get_node("PauseMenu").set_paused(true)
	game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	menu = current_scene
	await _frames(20)
	await _capture("progress-continue-menu.png")
	menu._continue_button.pressed.emit()
	await scene_changed
	game = current_scene
	game.get_node("PauseMenu").enabled = false
	await _frames(20)
	await _capture("progress-after-continue.png")
	while game.lesson.state == game.RULES.State.PLAYING:
		for pickup in game.get_node("Letters").get_children():
			if pickup.active and pickup.glyph == game.lesson.expected_letter():
				game._on_letter_touched(pickup)
				break
		await _frames(8)
	await _frames(100)
	await _capture("progress-translation-result.png")
	game.get_node("PauseMenu").enabled = true
	game.get_node("PauseMenu").set_paused(true)
	game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	menu = current_scene
	await _frames(10)
	menu._continue_button.pressed.emit()
	await scene_changed
	game = current_scene
	game.get_node("PauseMenu").enabled = false
	await _frames(15)
	await _capture("progress-restored-result.png")
	game.free()
	_progress.flush()
	_progress._latest = old_latest
	_progress.persist_enabled = old_enabled
	_progress.storage_path = old_progress_path
	for key in preferences: _settings.set_option(key, preferences[key])
	_settings._save_timer.stop()
	_settings.storage_path = old_settings_path
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer: voice.stop()
	OS.delay_msec(80)
	await _frames(4)
	print("PROGRESS PREVIEWS saved.")
	quit()
