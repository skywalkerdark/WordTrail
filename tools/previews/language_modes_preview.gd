extends SceneTree
var _settings: Node
var _old_path := ""
var _previous := {}


func _initialize() -> void:
	_preview.call_deferred()


func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame
	await RenderingServer.frame_post_draw


func _capture(filename: String) -> void:
	await _frames(8)
	root.get_texture().get_image().save_png("res://.godot/previews/" + filename)


func _preview() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(1280, 720)
	_settings = root.get_node("GameSettings")
	_old_path = _settings.storage_path
	_settings.storage_path = "res://.godot/verification/language-preview.cfg"
	for option in _settings.DEFAULTS:
		_previous[option] = _settings.get(option)
	_settings.set_option("child_mode", true)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await _frames(30)
	menu._next_sniff = 0.01
	await _frames(110)
	await _capture("languages-menu-sniff.png")
	menu._settings_button.pressed.emit()
	await _capture("languages-settings.png")
	menu._settings_menu._back_button.pressed.emit()
	menu._play_button.pressed.emit()
	await _capture("languages-selection.png")
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 3.0
	var speech_bus := AudioServer.get_bus_index("WordTrailSpeech")
	AudioServer.add_bus_effect(speech_bus, capture)
	menu._mode_buttons[1].pressed.emit()
	await scene_changed
	var game = current_scene
	game.get_node("PauseMenu").enabled = false
	# A ten-letter word exercises the widest answer row and Romanian mesh accents.
	game.lesson._deck.assign([{"id": "ro_cucumber", "prompt": "ОГІРОК", "answer": "CASTRAVETE"}])
	game.lesson._start_word()
	await _frames(30)
	await _capture("languages-romanian-hidden.png")
	var samples := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	print("Romanian native mixer: %d speech frames, peak %.4f" % [samples.size(), peak])
	assert(samples.size() > 0 and peak > 0.001, "Speech must reach the native audio mixer.")
	AudioServer.remove_bus_effect(speech_bus, 0)
	for i in range(2):
		for pickup in game.get_node("Letters").get_children():
			if pickup.active and pickup.glyph == game.lesson.expected_letter():
				game._on_letter_touched(pickup)
				break
		await _frames(10)
	await _frames(100)
	await _capture("languages-romanian-progress.png")
	game.get_node("ScentTracker").request_hint()
	await _frames(460)
	await _capture("languages-romanian-trail.png")
	_settings.set_option("child_mode", false)
	await _capture("languages-romanian-full-ui.png")
	game.free()
	for option in _previous:
		_settings.set_option(option, _previous[option])
	_settings._save_timer.stop()
	_settings.storage_path = _old_path
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer: voice.stop()
	OS.delay_msec(80)
	await _frames(4)
	print("LANGUAGE PREVIEWS saved.")
	quit()
