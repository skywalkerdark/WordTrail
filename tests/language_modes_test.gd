extends SceneTree
## End-to-end language, speech, privacy of hidden letters and child presentation.
const BANK = preload("res://data/words/word_bank.gd")
const RULES = preload("res://scripts/game/word_game.gd")
const SPEECH = preload("res://scripts/audio/speech_bank.gd")
const GLYPHS = preload("res://assets/letters/romanian_letters.res")
var _checks := 0
var _failures := 0
var _speech_events: Array[AudioStream] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _frames(count: int = 4) -> void:
	for i in range(count):
		await physics_frame
	await process_frame


func _key(code: Key, down: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	root.push_input(event)


func _find(game: Node, correct: bool) -> Area3D:
	for pickup in game.get_node("Letters").get_children():
		if (pickup.glyph == game.lesson.expected_letter()) == correct:
			return pickup
	return null


func _finish(game: Node) -> void:
	while game.lesson.state == RULES.State.PLAYING:
		_find(game, true)._on_body_entered(game.player)
		await _frames()


func _check_hidden(game: Node) -> void:
	for index in range(game.hud._word_row.get_child_count()):
		var displayed: String = game.hud._word_row.get_child(index).get_child(0).text
		_check(displayed == (game.lesson.current_word[index] if index < game.lesson.letter_index else "?"), "Only already collected Romanian letters may be displayed.")
	_check(not game.hud._progress.text.contains("«"), "The progress label must not reveal the next Romanian letter.")


func _rules() -> void:
	var ids := {}
	var answers := {}
	_check(BANK.ROMANIAN.ENTRIES.size() == 60 and BANK.ROMANIAN.ALPHABET.length() == 31, "Romanian mode must contain sixty translations and all thirty-one letters.")
	for entry in BANK.ROMANIAN.ENTRIES:
		_check(not ids.has(entry.id) and not answers.has(entry.answer) and entry.prompt != entry.answer, "Translation IDs and answers must be unique, with a distinct Ukrainian prompt.")
		ids[entry.id] = true
		answers[entry.answer] = true
		_check(SPEECH.CLIPS.has(entry.id), "Every playable Romanian word must have a bundled recording.")
		var stream: AudioStreamOggVorbis = SPEECH.CLIPS[entry.id]
		_check(not stream.loop and stream.get_length() > 0.3 and stream.get_length() < 8.0, "Pronunciation must be an imported, non-looping recording with a sensible duration.")
		for glyph in entry.answer:
			_check(BANK.ROMANIAN.ALPHABET.contains(glyph), "Answers must use the Romanian alphabet, including modern comma-below diacritics.")
	for glyph in BANK.ROMANIAN.ALPHABET:
		var mesh: Mesh = GLYPHS.get_item_mesh(GLYPHS.find_item_by_name(glyph))
		_check(mesh is ArrayMesh and mesh.resource_name == glyph and mesh.get_aabb().size.z > 0.1, "Every Romanian letter must have pre-baked extruded geometry.")
	var lesson = RULES.new()
	lesson.study_mode = BANK.Mode.ROMANIAN
	lesson.lesson_seed = 82
	root.add_child(lesson)
	lesson.set_physics_process(false)
	lesson.start_session()
	_check(lesson.child_mode and lesson.word_count() == 60 and lesson.prompt_word != lesson.current_word, "The default Romanian lesson must use child mode and translated prompts.")
	var seen := {}
	while lesson.state == RULES.State.PLAYING:
		_check(not seen.has(lesson.current_word), "Words must not repeat within the Romanian session.")
		seen[lesson.current_word] = true
		var entry: Dictionary = BANK.ROMANIAN.ENTRIES.filter(func(item): return item.id == lesson.speech_id)[0]
		_check(entry.prompt == lesson.prompt_word and entry.answer == lesson.current_word, "Prompt, answer and audio must refer to the same entry.")
		while lesson.state == RULES.State.PLAYING:
			var expected: String = lesson.expected_letter()
			var choices: Array[String] = lesson.make_letter_choices()
			_check(choices.size() == 10 and choices.count(expected) == 1, "Each Romanian wave must include exactly one next letter.")
			var distinct := {}
			for glyph in choices:
				distinct[glyph] = true
				_check(BANK.ROMANIAN.ALPHABET.contains(glyph), "Romanian distractors must not mix in Cyrillic.")
			_check(distinct.size() == 10, "Romanian wave letters must be distinct.")
			_check(lesson.submit_letter(expected.to_lower()), "Romanian lowercase input and accented letters must be accepted in order.")
		lesson.next_word()
		_check(lesson.state != RULES.State.PENALTY_WARNING, "Child mode must proceed directly to the second word.")
	_check(seen.size() == 60 and lesson.state == RULES.State.SESSION_COMPLETE, "The complete Romanian deck must finish normally.")
	lesson.free()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var settings = root.get_node("GameSettings")
	var previous := {}
	for option in settings.DEFAULTS:
		previous[option] = settings.get(option)
	var old_path: String = settings.storage_path
	settings.storage_path = "res://.godot/verification/language-test.cfg"
	settings.reset_defaults()
	_check(settings.child_mode, "Child mode must be enabled by default.")
	settings.set_option("child_mode", false)
	settings.set_option("study_mode", 1)
	settings.save_settings()
	settings.child_mode = true
	settings.study_mode = 0
	settings.load_settings()
	_check(not settings.child_mode and settings.study_mode == 1, "Child mode and selected language must survive a settings reload.")
	var old := ConfigFile.new()
	old.set_value("learning", "child_mode", "invalid")
	old.set_value("learning", "mode", "invalid")
	old.save(settings.storage_path)
	settings.load_settings()
	_check(settings.child_mode and settings.study_mode == 0, "Old or malformed settings must receive safe learning defaults.")
	_rules()
	settings.set_option("child_mode", true)
	settings.set_option("sound_volume", 0.7)
	var audio = root.get_node("GameAudio")
	audio.sound_requested.connect(func(kind, stream):
		if kind == &"speech": _speech_events.append(stream)
	)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await _frames(20)
	var at: Vector3 = menu.get_node("Backdrop").player.position
	menu._next_sniff = 0.01
	await _frames(10)
	var fox = menu.get_node("Backdrop").player
	_check(fox.tracking_active and fox.fox_animator.sniffing and menu._sniff_left > 0, "The title-screen fox must occasionally play its sniff animation.")
	await _frames(150)
	_check(at.distance_to(fox.position) > 0.4 and fox.fox_animator.movement_weight > 0.1, "Menu sniffing must actually walk around a circle, not only lower the head.")
	await _frames(320)
	_check(not fox.tracking_active and not fox.fox_animator.sniffing and at.distance_to(fox.position) < 0.1, "Menu sniffing must finish near its starting position without a teleport.")
	_check(not menu.get_node("Backdrop").lesson.search_active and menu.get_node("Backdrop/ScentTracker/ScentTrail").points.is_empty(), "Menu animation must never start a lesson or scent hint.")
	menu._settings_button.pressed.emit()
	menu._settings_menu._child_mode_button.button_pressed = false
	menu._settings_menu._child_mode_button.pressed.emit()
	_check(not settings.child_mode, "The actual child-mode button must change the persisted preference.")
	menu._settings_menu._child_mode_button.button_pressed = true
	menu._settings_menu._child_mode_button.pressed.emit()
	menu._settings_menu._back_button.pressed.emit()
	menu._play_button.pressed.emit()
	_check(menu._mode_panel.visible and not menu._transitioning and not menu._column.visible, "Play must first offer language selection.")
	menu._go_back()
	_check(not menu._mode_panel.visible and menu._play_button.has_focus(), "Back from language selection must return to Play.")
	menu._play_button.pressed.emit()
	menu._mode_buttons[1].pressed.emit()
	await scene_changed
	var game = current_scene
	await _frames(20)
	# Keep geometry and target selection reproducible for the navigation assertions.
	game.world.generation_seed = 42
	game.world.generate()
	game.player.position = game.world.get_spawn_position()
	game.lesson.lesson_seed = 2026
	_speech_events.clear()
	game.lesson.start_session()
	await _frames()
	_check(game.lesson.study_mode == BANK.Mode.ROMANIAN and game.lesson.child_mode and game.lesson.word_count() == 60, "The Romanian menu choice must start a real Romanian session.")
	_check(game.hud._prompt_title.text == game.lesson.prompt_word and game.hud._task_label.visible and game.hud._repeat_button.visible, "The HUD must display the Ukrainian prompt, translation task and pronunciation button.")
	_check(not game.hud._multiplier_label.visible and not game.hud._penalty_label.visible, "Child mode must hide both multiplier and penalty explanation.")
	_check_hidden(game)
	_check(_speech_events.size() == 1 and _speech_events[-1] == SPEECH.CLIPS[game.lesson.speech_id], "A new Romanian word must automatically request its own recording exactly once.")
	game.hud._repeat_button.pressed.emit()
	_check(_speech_events.size() == 2 and audio._speech.stream == SPEECH.CLIPS[game.lesson.speech_id], "Repeat must use the same dedicated pronunciation player without overlapping voices.")
	# Exercise native playback suspension even with a dummy output device.
	audio._speech.play()
	game.get_node("PauseMenu").set_paused(true)
	var requests := _speech_events.size()
	game.hud._repeat_button.pressed.emit()
	_check(audio._speech.stream_paused and _speech_events.size() == requests, "Pause must suspend speech and reject repeat requests.")
	game.get_node("PauseMenu").set_paused(false)
	await _frames()
	_check(not audio._speech.stream_paused, "Resume must restore the pronunciation stream.")
	var running: bool = game.player.running_enabled
	_key(KEY_R, true)
	await _frames()
	_check(game.player.running_enabled != running, "The physical R key must toggle running.")
	_key(KEY_R, true, true)
	await _frames()
	_check(game.player.running_enabled != running, "Keyboard auto-repeat must not toggle R repeatedly.")
	_key(KEY_R, false)
	_find(game, false)._on_body_entered(game.player)
	_check(not game.hud._notice_text.text.contains("«") and game.lesson.letter_index == 0, "Wrong-letter feedback must not reveal the expected Romanian letter.")
	_check(not game.hud._reward_detail.text.contains("штраф") and not game.hud._reward_detail.text.contains("Наступ"), "Child feedback must not explain free training or the next penalty.")
	_check_hidden(game)
	_find(game, true)._on_body_entered(game.player)
	await _frames()
	_check(game.lesson.letter_index == 1 and not game.hud._reward_detail.text.contains("×"), "A successful pickup must reveal one letter and hide the reward multiplier in child mode.")
	_check_hidden(game)
	var active_streams := _speech_events.size()
	game.lesson.advance_time(301.0)
	await _frames()
	_check(game.hud._notice_text.text == "Час вийшов. Послухай слово й спробуй ще!", "Romanian timeout feedback must not leak the next letter or free-penalty tutorial.")
	_check(_speech_events.size() == active_streams, "Regenerating a wave must not replay the whole word automatically.")
	_check_hidden(game)
	var tracker = game.get_node("ScentTracker")
	_key(KEY_F, true)
	await _frames()
	_key(KEY_F, false)
	_check(game.get_node("MobileControls/ScentButton").text == "Шукаю сліди", "The sniff button must use the new Ukrainian search caption.")
	_check(tracker.sniffing and tracker._target.glyph == game.lesson.expected_letter(), "F must track the correct Romanian letter despite its hidden HUD slot.")
	_key(KEY_R, true)
	await _frames()
	_key(KEY_R, false)
	_check(game.player.running_enabled != running, "R must remain blocked while the fox is sniffing.")
	await _frames(440)
	for i in range(600):
		if tracker._path_task < 0: break
		OS.delay_msec(1)
		await _frames(1)
	_check(tracker.trail.visible and tracker.trail.points.size() > 1, "Romanian mode must retain the existing obstacle-avoiding scent trail.")
	tracker.cancel()
	settings.set_option("child_mode", false)
	_check(game.hud._multiplier_label.visible and game.hud._penalty_label.visible, "Disabling child mode must restore the full HUD immediately.")
	await _finish(game)
	game.hud._next_button.pressed.emit()
	_check(game.lesson.state == RULES.State.PENALTY_WARNING and game.hud._result.visible, "Full mode must retain the original second-word warning.")
	settings.set_option("child_mode", true)
	await _frames()
	_check(game.lesson.word_number == 2 and game.lesson.state == RULES.State.PLAYING and not game.hud._result.visible and game.player.controls_enabled, "Enabling child mode during a warning must dismiss it and start the next word.")
	game.lesson.total_score = 20
	var wrong = _find(game, false)
	wrong._on_body_entered(game.player)
	_check(game.lesson.total_score == 14 and game.lesson.next_penalty() == 8, "Child mode must preserve the six-point initial charge and eight-point next charge.")
	_check(not game.hud._reward_detail.text.contains("Наступ"), "Child feedback must not reveal the next charge.")
	game.lesson.total_score = 0
	wrong._on_body_exited(game.player)
	wrong._on_body_entered(game.player)
	await _frames()
	_check(game.lesson.state == RULES.State.GAME_OVER and game.lesson.total_score == -8, "Child mode must retain game over on a negative score.")
	_check(game.hud._result_word.text == game.lesson.prompt_word, "Losing must not reveal the unfinished Romanian answer in the result.")
	_check_hidden(game)
	game.get_node("PauseMenu")._restart()
	await scene_changed
	game = current_scene
	await _frames()
	_check(game.lesson.is_translation_mode() and game.lesson.child_mode and game.lesson.total_score == 0, "Restart must retain language and child settings while resetting progress.")
	_check_hidden(game)
	game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	menu = current_scene
	await _frames()
	_check(not audio._speech.playing and not audio._in_game, "Returning to the menu must stop pronunciation.")
	menu._play_button.pressed.emit()
	menu._mode_buttons[0].pressed.emit()
	await scene_changed
	game = current_scene
	await _frames()
	_check(not game.lesson.is_translation_mode() and game.lesson.word_count() == 70 and not game.hud._repeat_button.visible, "Ukrainian selection must retain the original seventy-word gameplay.")
	_check(game.hud._word_row.get_child(0).get_child(0).text == game.lesson.current_word[0], "Ukrainian mode must still display the word to assemble.")
	game.free()
	for option in previous:
		settings.set_option(option, previous[option])
	settings._save_timer.stop()
	settings.storage_path = old_path
	print("LANGUAGE MODE TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)
