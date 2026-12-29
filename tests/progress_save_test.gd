extends SceneTree
const RULES = preload("res://scripts/game/word_game.gd")
const SPEECH = preload("res://scripts/audio/speech_bank.gd")
var _checks := 0
var _failures := 0
var _spoken: Array[AudioStream] = []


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
	await root.get_node("SceneLoader").wait_until_idle()
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()


func _find(game: Node, correct: bool) -> Area3D:
	for pickup in game.get_node("Letters").get_children():
		if (pickup.glyph == game.lesson.expected_letter()) == correct:
			return pickup
	return null


func _seed_for(id: String) -> int:
	var probe = RULES.new()
	probe.study_mode = 1
	root.add_child(probe)
	probe.set_physics_process(false)
	var chosen := 0
	for seed_value in range(1, 1000):
		probe.lesson_seed = seed_value
		probe.start_session()
		if probe.speech_id == id:
			chosen = seed_value
			break
	probe.free()
	_check(chosen != 0, "The translation fixture must have a deterministic seed.")
	return chosen


func _check_wave(game: Node, letters: Array) -> void:
	_check(game.get_node("Letters").get_child_count() == letters.size(), "Continue must retain the complete letter wave.")
	for i in range(letters.size()):
		var pickup = game.get_node("Letters").get_child(i)
		_check(pickup.glyph == letters[i].glyph and pickup.position == letters[i].position and pickup.wave_id == game._wave_id, "Every letter must keep its original glyph, exact position and wave membership.")
		_check(game.world._reachable_points.has(pickup.position), "Restored letters must remain reachable in the restored terrain.")


func _rule_roundtrips() -> void:
	for mode in [0, 1]:
		var lesson = RULES.new()
		var clone = RULES.new()
		root.add_child(lesson)
		root.add_child(clone)
		lesson.set_physics_process(false)
		clone.set_physics_process(false)
		lesson.study_mode = mode
		lesson.child_mode = false
		lesson.lesson_seed = 42
		lesson.start_session()
		_check(RULES.validate_progress(lesson.export_progress()), "A fresh lesson must be serializable.")
		while lesson.state != RULES.State.SESSION_COMPLETE:
			while lesson.state == RULES.State.PLAYING:
				lesson.submit_letter(lesson.expected_letter())
				if lesson.state == RULES.State.PLAYING: lesson.begin_search()
			var data: Dictionary = lesson.export_progress()
			_check(clone.import_progress(data) and clone.export_progress() == data, "Every completed word must round-trip with its remaining deck and exact RNG state.")
			lesson.next_word()
			if lesson.state == RULES.State.PENALTY_WARNING:
				data = lesson.export_progress()
				_check(clone.import_progress(data) and clone.state == RULES.State.PENALTY_WARNING, "The penalty acknowledgement screen must survive a save.")
				lesson.acknowledge_penalties()
		_check(clone.state == RULES.State.SESSION_COMPLETE and clone.completed_words.size() == lesson.word_count(), "A completed session must restore its actual results.")
		lesson.free()
		clone.free()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var progress = root.get_node("GameProgress")
	var settings = root.get_node("GameSettings")
	_check(not progress.persist_enabled, "Command-line test scripts must not overwrite the player's real save.")
	progress.flush()
	var old_path: String = progress.storage_path
	var old_enabled: bool = progress.persist_enabled
	var old_latest: Dictionary = progress._latest.duplicate(true)
	var settings_path: String = settings.storage_path
	var preferences := {}
	for key in settings.DEFAULTS: preferences[key] = settings.get(key)
	progress.storage_path = "res://.godot/verification/progress-test.save"
	progress.persist_enabled = true
	progress._latest = {}
	settings.storage_path = "res://.godot/verification/progress-preferences.cfg"
	settings.set_option("study_mode", 1)
	settings.set_option("child_mode", true)
	settings.set_option("sound_volume", 0.7)
	_rule_roundtrips()
	var audio = root.get_node("GameAudio")
	audio.sound_requested.connect(func(kind, stream):
		if kind == &"speech": _spoken.append(stream)
	)
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").world_size = Vector2(110, 90)
	game.get_node("World").generation_seed = -9223372036854770000
	game.get_node("WordGame").lesson_seed = _seed_for("ro_cucumber")
	root.add_child(game)
	current_scene = game
	await _frames(30)
	_check(game.lesson.current_word == "CASTRAVETE", "The fixture must start with a long Romanian word.")
	_find(game, true)._on_body_entered(game.player)
	await _frames()
	var wrong := _find(game, false)
	game.player.position = Vector3(wrong.position.x, game.world.get_height_at(wrong.position.x, wrong.position.z), wrong.position.z)
	game.player.velocity = Vector3.ZERO
	await _frames(15)
	_check(wrong._inside and game.lesson.total_errors == 1, "The physical wrong-letter overlap must be recorded once.")
	game.player.rotation.y = 1.2
	game.player.toggle_running_mode()
	game.player.spring_arm._world_yaw = 0.7
	game.player.spring_arm._pitch = -0.4
	game.player.spring_arm._apply_pose()
	game.get_node("PauseMenu").set_paused(true)
	var maximum := 0
	for i in range(20):
		game.lesson.seconds_left = 120.0 + i
		var began := Time.get_ticks_usec()
		game.checkpoint()
		maximum = maxi(maximum, Time.get_ticks_usec() - began)
	progress.flush()
	var saved: Dictionary = progress._latest.duplicate(true)
	_check(progress.validate(saved) and saved.lesson.letter_index == 1 and saved.lesson.seconds_left == 139.0, "A checkpoint must contain the actual collected prefix and remaining time.")
	_check(saved.world.seed == -9223372036854770000, "Large signed 64-bit terrain seeds must not be rounded through JSON.")
	var heights: PackedFloat32Array = game.world._heights.duplicate()
	var obstacles: Array = game.world._obstacles.duplicate()
	game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	var menu = current_scene
	await _frames()
	_check(menu._continue_button.visible and menu._play_button.tooltip_text == "Грати" and menu._continue_button.icon != menu._play_button.icon, "The main menu must distinguish Continue from starting a new game.")
	progress.flush()
	progress._latest = {}
	_check(progress.reload_saved() and progress._latest == saved, "A disk reload must recover the newest coalesced checkpoint exactly.")
	menu._continue_button.pressed.emit()
	await scene_changed
	game = current_scene
	await _frames(8)
	_check(game.lesson.letter_index == 1 and game.lesson.total_errors == saved.lesson.total_errors and game.lesson.total_score == saved.lesson.total_score, "Continue must preserve progress, score and errors without charging an overlapping wrong letter again.")
	_check(absf(game.lesson.seconds_left - saved.lesson.seconds_left) < 0.2, "Continue must preserve the remaining timer instead of granting a fresh deadline.")
	_check(game.world.active_seed == saved.world.seed and game.world.world_size == Vector2(110, 90) and game.world._heights == heights and game.world._obstacles == obstacles, "Continue must restore the same hills and all solid obstacles, including custom world dimensions.")
	_check(game.player.position.distance_to(saved.player.position) < 0.02 and absf(angle_difference(game.player.rotation.y, saved.player.yaw)) < 0.001 and not game.player.running_enabled, "Continue must restore the fox's position, orientation and walking mode.")
	_check_wave(game, saved.wave.letters)
	_check(game.hud._word_row.get_child(0).get_child(0).text == "C" and game.hud._word_row.get_child(1).get_child(0).text == "?", "Restoring progress must reveal only letters already collected.")
	# Reconstruct the next choices independently from the saved lesson RNG.
	var clone = RULES.new()
	root.add_child(clone)
	clone.set_physics_process(false)
	clone.import_progress(saved.lesson)
	clone.submit_letter(clone.expected_letter())
	var next_choices: Array[String] = clone.make_letter_choices()
	clone.free()
	var world_rng: int = game.world._rng.state
	var next_positions: Array[Vector3] = game.world.get_letter_positions(10, game.player.position, game.letter_spawn_radius, game.letter_spawn_radius * game.letter_min_radius_ratio)
	game.world._rng.state = world_rng
	_find(game, true)._on_body_entered(game.player)
	await _frames()
	for i in range(10):
		var pickup = game.get_node("Letters").get_child(i)
		_check(pickup.glyph == next_choices[i] and pickup.position == next_positions[i], "The next wave after Continue must use the original random sequence.")
	var before_speech := _spoken.size()
	while game.lesson.state == RULES.State.PLAYING:
		_find(game, true)._on_body_entered(game.player)
		await _frames()
	while game.celebration.active:
		await physics_frame
	await _frames(ceili((audio.COMPLETE.get_length() + 0.1) * 60) + 8)
	_check(game.hud._result_original.visible and game.hud._result_original.text == "ОГІРОК" and game.hud._result_word.text == "CASTRAVETE", "A completed translation must show the Ukrainian original followed by the Romanian answer.")
	_check(_spoken.size() == before_speech + 1 and _spoken[-1] == SPEECH.CLIPS["ro_cucumber"], "Completion must pronounce the Romanian translation exactly once, without Ukrainian speech.")
	game.hud._result_repeat.pressed.emit()
	_check(_spoken.size() == before_speech + 2 and _spoken[-1] == SPEECH.CLIPS["ro_cucumber"], "The completed result must allow repeating only Romanian pronunciation.")
	game.get_node("PauseMenu").set_paused(true)
	var completed_score: int = game.lesson.total_score
	game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	menu = current_scene
	await _frames()
	menu._continue_button.pressed.emit()
	await scene_changed
	game = current_scene
	await _frames()
	_check(game.lesson.state == RULES.State.WORD_COMPLETE and game.lesson.total_score == completed_score and game.hud._result_original.visible and game.get_node("Letters").get_child_count() == 0, "Continue from a completed word must restore its result without duplicating rewards or letters.")
	game.hud._next_button.pressed.emit()
	await _frames()
	_check(game.lesson.word_number == 2 and game.lesson.state == RULES.State.PLAYING, "The restored result must still advance to the next word normally.")
	game.lesson.total_score = 0
	_find(game, false)._on_body_entered(game.player)
	await _frames()
	_check(game.lesson.state == RULES.State.GAME_OVER and progress.validate(progress._latest), "Game over must also produce a valid resumable result.")
	_check(not game.hud._result_original.visible and not game.hud._result_repeat.visible, "An unfinished word at game over must not reveal or pronounce the answer.")
	game.free()
	progress.flush()
	# Backup recovery and schema validation use real files, never the player's slot.
	var backup: Dictionary = progress._read(progress.storage_path + ".bak")
	_check(not backup.is_empty(), "Atomic saves must retain a valid previous checkpoint.")
	var file := FileAccess.open(progress.storage_path, FileAccess.WRITE)
	file.store_var({"version": 999}, false)
	file.close()
	_check(progress.reload_saved() and progress._latest == backup, "An invalid primary save must fall back to its valid backup.")
	for mutation in ["world", "player", "wave", "lesson"]:
		var invalid: Dictionary = saved.duplicate(true)
		invalid[mutation] = null
		_check(not progress.validate(invalid), "Missing save sections must be rejected without starting a broken game.")
	var invalid: Dictionary = saved.duplicate(true)
	invalid.lesson.seconds_left = NAN
	_check(not progress.validate(invalid), "Non-finite saved timers must be rejected.")
	invalid = saved.duplicate(true)
	invalid.wave.letters[0].glyph = "!"
	_check(not progress.validate(invalid), "Invalid glyphs must be rejected before loading a mesh.")
	invalid = saved.duplicate(true)
	invalid.lesson.deck[0] = invalid.lesson.deck[1]
	_check(not progress.validate(invalid), "Duplicate deck entries must not be accepted.")
	progress._latest = old_latest
	progress._resume = {}
	progress.persist_enabled = old_enabled
	progress.storage_path = old_path
	for key in preferences: settings.set_option(key, preferences[key])
	settings._save_timer.stop()
	settings.storage_path = settings_path
	print("PROGRESS SAVE TESTS: %d checks, %d failures; max snapshot %.3f ms" % [_checks, _failures, maximum / 1000.0])
	quit(1 if _failures else 0)
