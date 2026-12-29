extends SceneTree

const RULES = preload("res://scripts/game/word_game.gd")
const WORLD = preload("res://scripts/world/world_generator.gd")
var _checks := 0
var _failures := 0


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


func _run() -> void:
	root.get_node("GameSettings").child_mode = false
	root.get_node("GameSettings").study_mode = 0
	_rules()
	_shadows()
	await _scene()
	print("TIMED GAME TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _next_rules(lesson: Node) -> void:
	lesson.next_word()
	if lesson.state == RULES.State.PENALTY_WARNING:
		lesson.acknowledge_penalties()


func _finish_rules(lesson: Node) -> void:
	while lesson.state == RULES.State.PLAYING:
		lesson.submit_letter(lesson.expected_letter())


func _wrong(lesson: Node) -> String:
	return "А" if lesson.expected_letter() != "А" else "Б"


func _rules() -> void:
	var lesson = RULES.new()
	lesson.child_mode = false
	root.add_child(lesson)
	lesson.set_physics_process(false)
	lesson.lesson_seed = 42
	for sample in [[300.0, 30], [299.99, 29], [20.0, 2], [19.99, 1], [10.0, 1], [9.99, 0]]:
		lesson.start_session()
		lesson.seconds_left = sample[0]
		lesson.submit_letter(lesson.expected_letter())
		_check(lesson.total_score == sample[1], "The first word must preserve the original ten-second scoring.")
		_check(not lesson.search_active, "Time must stop until the next wave is ready.")
	lesson.start_session()
	_check(lesson.total_score == 0 and lesson.search_limit == 300.0, "A session starts at zero points and five minutes.")
	var previous_reward := 0
	for index in range(RULES.BANK.WORDS.size()):
		_check(lesson.search_limit == maxf(10.0, 300.0 - 10.0 * index), "Deadlines decrease by ten seconds down to a positive ten-second minimum.")
		_check(is_equal_approx(lesson.score_multiplier(), pow(1.1, index)), "Each word must multiply rewards by another ten percent.")
		lesson.seconds_left = lesson.search_limit - 5.0
		var reward: int = lesson.available_points()
		_check(reward > previous_reward, "The same five-second search must earn more at every word, including the shortest deadlines.")
		if index < 3:
			_check(reward == [29, 31, 35][index], "The first three five-second rewards must match the documented formula.")
		previous_reward = reward
		_finish_rules(lesson)
		var completed_multiplier: float = lesson.score_multiplier()
		_check(is_equal_approx(completed_multiplier, pow(1.1, index)), "Finishing a word must preserve its own multiplier in the result.")
		_next_rules(lesson)
	_check(lesson.state == RULES.State.SESSION_COMPLETE, "All seventy timed words can be completed.")
	lesson.start_session()
	lesson.advance_time(282.1)
	paused = true
	lesson.advance_time(200)
	_check(is_equal_approx(lesson.seconds_left, 17.9), "Pause must preserve the exact remaining time.")
	paused = false
	lesson.advance_time(-10)
	_check(is_equal_approx(lesson.seconds_left, 17.9), "Negative deltas must not create more time.")
	lesson.submit_letter(lesson.expected_letter())
	_check(lesson.total_score == 1, "Pausing must not change the earned score.")
	lesson.start_session()
	for i in range(4):
		lesson.submit_letter(_wrong(lesson))
	_check(lesson.total_score == 0 and lesson.total_errors == 4 and lesson.state == RULES.State.PLAYING and lesson.last_penalty == 0, "All first-word mistakes must be free and must not escalate paid penalties.")
	lesson.advance_time(300)
	_check(lesson.total_errors == 5 and lesson.total_score == 0 and lesson.letter_index == 0, "First-word timeout must retry for free without losing progress.")
	lesson.advance_time(1000)
	_check(lesson.total_errors == 5, "A timeout may only count once while awaiting respawn.")
	_finish_rules(lesson)
	lesson.next_word()
	_check(lesson.state == RULES.State.PENALTY_WARNING and lesson.word_number == 1, "The second word must wait for warning acknowledgement.")
	var frozen: float = lesson.seconds_left
	lesson.advance_time(1000)
	lesson.next_word()
	_check(lesson.seconds_left == frozen and lesson.state == RULES.State.PENALTY_WARNING, "The warning must stop time and cannot be skipped by ordinary Next calls.")
	lesson.acknowledge_penalties()
	_check(lesson.word_number == 2 and lesson.next_penalty() == 6 and lesson.search_limit == 290, "Acknowledgement starts word two with the initial six-point penalty.")
	lesson.total_score = 100
	lesson.submit_letter(_wrong(lesson))
	_check(lesson.total_score == 94 and lesson.last_penalty == 6 and lesson.next_penalty() == 8, "The first paid error costs six; the next in this word costs eight.")
	lesson.submit_letter(_wrong(lesson))
	_check(lesson.total_score == 86 and lesson.last_penalty == 8 and lesson.next_penalty() == 10, "Repeated errors in the same word must increase each charge by two.")
	_finish_rules(lesson)
	_next_rules(lesson)
	_check(lesson.word_number == 3 and lesson.next_penalty() == 9, "An error in a different word must cost one more than the last actual charge, not the unused next charge.")
	var before: int = lesson.total_score
	lesson.advance_time(300)
	_check(lesson.last_penalty == 9 and lesson.total_score == before - 9 and lesson.next_penalty() == 11, "Timeout and wrong letters must share the same escalating penalty ladder.")
	_finish_rules(lesson)
	_next_rules(lesson)
	_finish_rules(lesson)
	_next_rules(lesson)
	_check(lesson.next_penalty() == 10, "Words completed without errors must not increase the paid-error ladder.")
	lesson.start_session()
	_finish_rules(lesson)
	_next_rules(lesson)
	lesson.total_score = 6
	lesson.submit_letter(_wrong(lesson))
	_check(lesson.total_score == 0 and lesson.state == RULES.State.PLAYING, "Zero points must still allow play.")
	lesson.advance_time(300)
	_check(lesson.total_score == -8 and lesson.state == RULES.State.GAME_OVER, "A repeated error below zero must end play with the actual eight-point charge.")
	var errors: int = lesson.total_errors
	lesson.submit_letter(lesson.current_word[0])
	lesson.advance_time(1000)
	lesson.next_word()
	lesson.acknowledge_penalties()
	_check(lesson.total_score == -8 and lesson.total_errors == errors and lesson.state == RULES.State.GAME_OVER, "Game over must reject late input, acknowledgements and timer updates.")
	lesson.start_session()
	_finish_rules(lesson)
	_next_rules(lesson)
	lesson.total_score = 100
	lesson.submit_letter(_wrong(lesson))
	_finish_rules(lesson)
	_next_rules(lesson)
	_check(lesson.next_penalty() == 7, "A second paid mistake in another word must cost exactly seven.")
	lesson.start_session()
	_check(lesson.last_penalty == 0 and lesson.next_penalty() == 0 and lesson.score_multiplier() == 1.0 and lesson.total_score == 0, "Restart must reset the multiplier, free training and the whole penalty ladder.")
	lesson.free()


func _shadows() -> void:
	var plain = WORLD.new()
	plain.generation_seed = 42
	root.add_child(plain)
	plain.generate()
	var baked = WORLD.new()
	baked.generation_seed = 42
	baked.simple_tree_shadows = true
	root.add_child(baked)
	baked.generate()
	var original: Array = plain.get_node("MeadowTerrain").mesh.surface_get_arrays(0)
	var shaded: Array = baked.get_node("MeadowTerrain").mesh.surface_get_arrays(0)
	var normal_deviation := 0.0
	for i in range(original[Mesh.ARRAY_NORMAL].size()):
		normal_deviation = maxf(normal_deviation, original[Mesh.ARRAY_NORMAL][i].distance_to(shaded[Mesh.ARRAY_NORMAL][i]))
	# ArrayMesh repacks octahedral normals when the surface is rebuilt.
	_check(original[Mesh.ARRAY_VERTEX] == shaded[Mesh.ARRAY_VERTEX] and normal_deviation < 0.0001, "Baked shadows must preserve terrain geometry and normals within storage precision.")
	_check(plain.placed_counts == baked.placed_counts and plain.get_child_count() == baked.get_child_count(), "Shadows must add no objects, collisions or draw calls.")
	_check(plain._batches["TreeTrunks"]["transforms"] == baked._batches["TreeTrunks"]["transforms"], "Shadows must preserve seeded object placement.")
	var darker := 0
	var unchanged := 0
	for i in range(original[Mesh.ARRAY_COLOR].size()):
		var before: Color = original[Mesh.ARRAY_COLOR][i]
		var after: Color = shaded[Mesh.ARRAY_COLOR][i]
		if before.is_equal_approx(after):
			unchanged += 1
		else:
			darker += 1
			_check(after.r <= before.r and after.g <= before.g and after.b <= before.b and after.a == before.a, "Tree shadows must only darken the ground and preserve opacity.")
	_check(darker > 100 and unchanged > darker, "Shadows must be visible and remain local to trees.")
	baked.generate()
	_check(baked.get_node("MeadowTerrain").mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] == shaded[Mesh.ARRAY_COLOR], "Regenerating a seed must not accumulate darker shadows.")
	plain.free()
	baked.free()


func _find(game: Node, correct: bool) -> Area3D:
	for pickup in game.get_node("Letters").get_children():
		if (pickup.glyph == game.lesson.expected_letter()) == correct:
			return pickup
	return null


func _scene() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	game.get_node("World").simple_tree_shadows = true
	game.get_node("DirectionalLight3D").shadow_enabled = false
	root.add_child(game)
	current_scene = game
	await _frames(12)
	var seconds_before: float = game.lesson.seconds_left
	await _frames(30)
	_check(game.lesson.seconds_left < seconds_before - 0.4, "Live gameplay must tick the clock.")
	_find(game, true)._on_body_entered(game.player)
	await _frames()
	_check(game.lesson.total_score == 29 and game.lesson.letter_index == 1, "A real pickup must convert remaining time once.")
	_check(game.hud._reward_layer.visible and game.hud._reward_sparks.filter(func(spark): return spark.visible).size() > 2, "A correct pickup must produce animated reward particles.")
	game.get_node("PauseMenu").set_paused(true)
	seconds_before = game.lesson.seconds_left
	var displayed_before: int = game.hud._displayed_score
	await _frames(20)
	_check(game.lesson.seconds_left == seconds_before and game.hud._displayed_score == displayed_before, "Pause must freeze both the timer and reward animation.")
	game.get_node("PauseMenu").set_paused(false)
	# Complete training and inspect the actual warning and confirmation UI.
	while game.lesson.state == RULES.State.PLAYING:
		_find(game, true)._on_body_entered(game.player)
		await _frames()
	while game.celebration.active:
		await physics_frame
	game.hud._next_button.pressed.emit()
	_check(game.lesson.state == RULES.State.PENALTY_WARNING and game.hud._result.visible and not game.player.controls_enabled, "Warning must block play before the second word.")
	_check(not game.hud._reward_layer.visible, "Reward particles must not obscure the penalty warning.")
	seconds_before = game.lesson.seconds_left
	await _frames(40)
	_check(game.lesson.seconds_left == seconds_before, "The live warning must freeze the search clock.")
	game.get_node("PauseMenu").set_paused(true)
	game.get_node("PauseMenu").set_paused(false)
	_check(game.lesson.state == RULES.State.PENALTY_WARNING and game.hud._next_button.has_focus(), "Returning from pause must preserve the warning and button focus.")
	game.hud._next_button.pressed.emit()
	await _frames()
	_check(game.lesson.word_number == 2 and game.player.controls_enabled and not game.hud._result.visible, "Confirmation must start the second word and restore controls.")
	var old_wave: int = game._wave_id
	var old_target: String = game.lesson.expected_letter()
	var stale := _find(game, true)
	game.lesson.total_score = 6
	game.lesson.advance_time(301)
	game._on_letter_touched(stale)
	_check(game.lesson.total_score == 0 and game.lesson.letter_index == 0 and game.lesson.last_penalty == 6, "An expired wave must charge six once and reject stale pickups.")
	await _frames()
	_check(game._wave_id > old_wave and game.lesson.expected_letter() == old_target and game.get_node("Letters").get_child_count() == 10, "Timeout must regenerate the same target.")
	_check(game.lesson.seconds_left > 289 and game.lesson.search_active, "Retry must use the full current-word deadline.")
	# Reset the terrain RNG so both requests have exactly the same candidates.
	game.world._rng.seed = 9001
	var normal_positions: Array[Vector3] = game.world.get_letter_positions(10, game.player.position, game.letter_spawn_radius)
	game.world._rng.seed = 9001
	game.lesson.search_limit = 10.0
	game._rebuilding_wave = true
	game._wave_id += 1
	game._replace_wave()
	var i := 0
	for pickup in game.get_node("Letters").get_children():
		_check(pickup.position == normal_positions[i], "A short deadline must not alter letter distances or positions for the same terrain RNG.")
		i += 1
	_find(game, false)._on_body_entered(game.player)
	await _frames()
	_check(game.lesson.state == RULES.State.GAME_OVER and game.lesson.total_score == -8, "A second error in the word must end a zero-score game at minus eight.")
	_check(game.hud._result.visible and not game.player.controls_enabled and game.get_node("Letters").get_child_count() == 0, "Game over must show its result, stop movement and clear letters.")
	_check(game.hud._next_button.text == "Почати заново" and game.hud._exit_button.visible, "Game over must offer both Restart and Exit.")
	_check(game.hud._progress.text != "Усі букви зібрано!", "An unfinished word must not be described as completed after loss.")
	seconds_before = game.lesson.seconds_left
	await _frames(100)
	_check(game.lesson.seconds_left == seconds_before and game.hud._displayed_score == -8, "Game over must stop time and finish displaying the actual charge.")
	game.hud._next_button.pressed.emit()
	await scene_changed
	game = current_scene
	await _frames()
	_check(game.lesson.total_score == 0 and game.lesson.next_penalty() == 0 and game.lesson.search_limit == 300 and game.player.controls_enabled, "Restart after loss must restore free training, score and five-minute searches.")
