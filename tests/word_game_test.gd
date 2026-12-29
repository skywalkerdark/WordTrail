extends SceneTree
## Godot --headless --fixed-fps 60 --path . --script res://tests/word_game_test.gd

const BANK = preload("res://data/words/word_bank.gd")
const RULES = preload("res://scripts/game/word_game.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _frames(count: int = 3) -> void:
	for frame in range(count):
		await physics_frame
	await process_frame
	await root.get_node("SceneLoader").wait_until_idle()
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()


func _run() -> void:
	root.get_node("GameSettings").child_mode = false
	root.get_node("GameSettings").study_mode = 0
	_check(BANK.WORDS.size() == 70, "Lesson must contain 70 words.")
	_check(BANK.ALPHABET.length() == 33, "Distractors must use all 33 Ukrainian letters.")
	_check(not BANK.WORDS.has("АВТОБУС"), "Excluded example word must not be used.")
	for glyph in BANK.ALPHABET:
		_check(ThemeDB.fallback_font.has_char(glyph.unicode_at(0)), "Bundled engine font must cover Ukrainian %s." % glyph)
	var unique := {}
	for word in BANK.WORDS:
		unique[word] = true
		for glyph in word:
			_check(BANK.ALPHABET.contains(glyph), "Words must contain only Ukrainian letters.")
	_check(unique.size() == 70, "Word list must not contain duplicates.")
	for seed_value in [1, 42, 2026]:
		_check_rules(seed_value)
	await _check_scene()
	print("WORD GAME TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_choices(lesson: Node) -> void:
	var choices: Array[String] = lesson.make_letter_choices()
	_check(choices.size() == 10, "Each wave must contain ten letters.")
	_check(choices.count(lesson.expected_letter()) == 1, "Exactly one letter must match the next required letter.")
	var seen := {}
	for glyph in choices:
		seen[glyph] = true
		_check(BANK.ALPHABET.contains(glyph), "Every distractor must be a Ukrainian letter.")
	_check(seen.size() == 10, "Letters within one wave must be distinct.")


func _check_rules(seed_value: int) -> void:
	var lesson = RULES.new()
	lesson.child_mode = false
	root.add_child(lesson)
	lesson.lesson_seed = seed_value
	lesson.start_session()
	# Reserve credit while testing repeated wrong-letter interactions.
	lesson.total_score = 18
	var seen := {}
	for word_index in range(BANK.WORDS.size()):
		_check(not seen.has(lesson.current_word), "Words must not repeat within a session.")
		seen[lesson.current_word] = true
		var current: String = lesson.current_word
		lesson.next_word()
		_check(lesson.current_word == current, "An unfinished word cannot be skipped.")
		_check(not lesson.submit_letter("!") and lesson.word_errors == 0, "Non-letter input must not corrupt lesson state.")
		for index in range(current.length()):
			var expected := current.substr(index, 1)
			_check(lesson.expected_letter() == expected, "Letters must follow their positions, including repeated letters.")
			_check_choices(lesson)
			if index == 0:
				var wrong := "Б" if expected == "А" else "А"
				_check(not lesson.submit_letter(wrong), "A wrong letter must not be accepted.")
				_check(lesson.letter_index == 0 and lesson.word_errors == 1 and lesson.total_errors == word_index + 1, "Wrong letters must add errors without losing progress.")
			_check(lesson.submit_letter(expected.to_lower()), "Correct Ukrainian letters must advance progress.")
			_check(lesson.letter_index == index + 1, "Each correct letter must advance exactly one position.")
		_check(lesson.completed_words.size() == word_index + 1, "Completed words must be counted once.")
		_check(lesson.expected_letter().is_empty() and lesson.make_letter_choices().is_empty(), "Completed words must not generate extra letters.")
		_check(not lesson.submit_letter(current[0]), "Late input must not change a completed word.")
		if word_index < BANK.WORDS.size() - 1:
			_check(lesson.state == RULES.State.WORD_COMPLETE, "A finished word must wait for the Next button.")
			lesson.next_word()
			if lesson.state == RULES.State.PENALTY_WARNING:
				lesson.acknowledge_penalties()
			_check(lesson.word_errors == 0 and lesson.letter_index == 0, "Next word must reset per-word progress and errors.")
	_check(lesson.state == RULES.State.SESSION_COMPLETE and seen.size() == 70, "All 70 words must finish the session.")
	lesson.start_session()
	_check(lesson.completed_words.is_empty() and lesson.total_errors == 0, "A new session must reset totals.")
	lesson.free()


func _find_letter(game: Node3D, correct: bool) -> Area3D:
	for pickup in game.get_node("Letters").get_children():
		if (pickup.glyph == game.lesson.expected_letter()) == correct:
			return pickup
	return null


func _check_wave(game: Node3D) -> void:
	var letters: Array[Node] = game.get_node("Letters").get_children()
	_check(letters.size() == 10, "Scene must display exactly ten active letters.")
	var matches := 0
	var seen := {}
	for pickup in letters:
		matches += 1 if pickup.glyph == game.lesson.expected_letter() else 0
		seen[pickup.glyph] = true
		_check(pickup.active and pickup.wave_id == game._wave_id, "Only the current wave may be active.")
		_check(game.world._reachable_points.has(pickup.position), "Every letter must lie in the start-connected walking region.")
		_check(game.world._is_open(Vector2(pickup.position.x, pickup.position.z), 0.8, 0.25), "Letters must clear trees, shrubs and rocks.")
		_check(absf(pickup.position.y - game.world.get_height_at(pickup.position.x, pickup.position.z) - 1.0) < 0.001, "Letter pickup height must follow the actual terrain.")
		var mesh: Mesh = pickup.get_node("LetterVisual/Glyph").mesh
		_check(mesh is ArrayMesh and mesh.resource_name == pickup.glyph and mesh.get_aabb().size.z > 0.1 and mesh.get_aabb().size.x > 0.01, "Letters must be visible extruded glyph meshes.")
		_check(pickup._material.emission_enabled, "Letter material must glow.")
	_check(matches == 1 and seen.size() == 10, "Scene must contain one correct letter and nine distinct distractors.")
	for i in range(letters.size()):
		for j in range(i):
			var a: Vector3 = letters[i].position
			var b: Vector3 = letters[j].position
			_check(Vector2(a.x - b.x, a.z - b.z).length() >= 2.19, "Letters must not overlap each other.")


func _finish_word(game: Node3D) -> void:
	while game.lesson.state == RULES.State.PLAYING:
		var pickup := _find_letter(game, true)
		if pickup == null:
			_check(false, "Correct letter is missing; cannot finish the word.")
			return
		pickup._on_body_entered(game.player)
		await _frames()
	while game.celebration.active:
		await physics_frame


func _check_scene() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	game.get_node("WordGame").lesson_seed = 2026
	root.add_child(game)
	current_scene = game
	await _frames(12)
	game.lesson.total_score = 18
	_check_wave(game)
	var wrong := _find_letter(game, false)
	var right := _find_letter(game, true)
	var wave_before: int = game._wave_id
	var word_before: String = game.lesson.current_word
	var old_ids := []
	for pickup in game.get_node("Letters").get_children():
		old_ids.append(pickup.get_instance_id())
	# Verify real Area3D collisions with the fox, not just direct rule calls.
	game.player.position = wrong.position - Vector3.UP * 0.95
	game.player.velocity = Vector3.ZERO
	await _frames(8)
	_check(game.lesson.total_errors == 1 and game.lesson.letter_index == 0, "Touching a wrong physical letter must count one error.")
	_check(game._wave_id == wave_before and game.get_node("Letters").get_child_count() == 10, "Wrong choices must keep the current wave.")
	_check(wrong._flash > 0.0, "Wrong letter must give visible feedback.")
	wrong._on_body_entered(game.player)
	await _frames(60)
	_check(game.lesson.total_errors == 1, "Remaining inside a wrong letter must not repeatedly add errors.")
	game.player.position = Vector3(0, 0.2, 0)
	await _frames(8)
	game.player.position = wrong.position - Vector3.UP * 0.95
	game.player.velocity = Vector3.ZERO
	await _frames(8)
	_check(game.lesson.total_errors == 2, "Leaving and touching the wrong letter again must count a new attempt.")
	game.player.position = Vector3(0, 0.2, 0)
	await _frames(8)
	game.get_node("PauseMenu").set_paused(true)
	var clock_before: float = right._clock
	game._on_letter_touched(right)
	await _frames(6)
	_check(game.lesson.letter_index == 0 and right._clock == clock_before, "Pause must freeze collection and floating letters.")
	game.get_node("PauseMenu").set_paused(false)
	right._on_body_entered(game.player)
	wrong._on_body_entered(game.player)
	_check(game.lesson.letter_index == 1 and game.lesson.total_errors == 2, "Stale callbacks must not collect twice or introduce a spurious error.")
	await _frames()
	_check_wave(game)
	for pickup in game.get_node("Letters").get_children():
		_check(old_ids.has(pickup.get_instance_id()), "Correct choices must reuse pickup bodies while replacing the whole wave.")
	var next_right := _find_letter(game, true)
	game.player.position = next_right.position - Vector3.UP * 0.95
	game.player.velocity = Vector3.ZERO
	await _frames(8)
	_check(game.lesson.letter_index == 2, "A correct physical collision must advance once and respawn safely away from the fox.")
	await _finish_word(game)
	_check(game.lesson.completed_words.size() == 1 and game.get_node("Letters").get_child_count() == 0, "A complete word must clear the field.")
	_check(game.hud._result.visible and not game.player.controls_enabled, "Word result must be shown and block movement input.")
	await _frames(20)
	var position_before: Vector3 = game.player.position
	Input.action_press("ui_up")
	Input.action_press("ui_accept")
	await _frames(12)
	Input.action_release("ui_up")
	Input.action_release("ui_accept")
	_check(Vector2(game.player.position.x - position_before.x, game.player.position.z - position_before.z).length() < 0.02, "Keys behind the result dialog must not move the fox.")
	game.hud._next_button.pressed.emit()
	_check(game.lesson.state == RULES.State.PENALTY_WARNING and game.hud._result.visible, "The second word must explain penalties before play.")
	game.hud._next_button.pressed.emit()
	await _frames()
	_check(game.lesson.current_word != word_before and game.lesson.word_errors == 0 and game.lesson.total_errors == 2, "Next button must keep totals and start a different word.")
	_check(game.player.controls_enabled and not game.hud._result.visible, "Next word must restore normal control.")
	_check_wave(game)
	while game.lesson.state != RULES.State.SESSION_COMPLETE:
		await _finish_word(game)
		if game.lesson.state == RULES.State.WORD_COMPLETE:
			game.hud._next_button.pressed.emit()
			await _frames()
	_check(game.lesson.completed_words.size() == 70 and game.hud._next_button.text == "Грати ще", "Session completion must offer a new game after all 70 words.")
	game.get_node("PauseMenu").set_paused(true)
	game.get_node("PauseMenu").set_paused(false)
	_check(not game.player.controls_enabled and game.hud._result.visible, "Resuming the menu must preserve a word/session result dialog.")
	_check(game.hud._next_button.has_focus(), "Returning from the menu must restore keyboard focus to the result button.")
	var seed_before: int = game.world.active_seed
	game.hud._next_button.pressed.emit()
	await scene_changed
	game = current_scene
	await _frames()
	_check(game.lesson.total_errors == 0 and game.lesson.completed_words.is_empty() and game.lesson.letter_index == 0, "Play again must reset the whole session.")
	_check(game.world.active_seed != seed_before, "Play again must also generate a fresh location.")
	_check_wave(game)
