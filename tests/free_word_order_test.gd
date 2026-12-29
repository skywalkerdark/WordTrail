extends SceneTree
## Free word choice, ordered wraparound and lossless migration of shuffled saves.
const BANK = preload("res://data/words/romanian_bank.gd")
var checks := 0
var failures := 0
var course: Node
var progress: Node
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 4) -> void:
	for i in range(count): await physics_frame
	await process_frame
	await root.get_node("SceneLoader").wait_until_idle()
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()
func capture(name_value: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/free-word-order-" + name_value + ".png")
func right(game: Node) -> Area3D:
	for pickup in game.get_node("Letters").get_children():
		if pickup.active and pickup.glyph == game.lesson.expected_letter(): return pickup
	return null
func complete(game: Node) -> void:
	while game.lesson.state == game.RULES.State.PLAYING:
		right(game)._on_body_entered(game.player)
		await frames(2)
	game.celebration.cancel()
	game._on_celebration_finished()
func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/free-order.cfg"
	settings.set_option("study_mode", 1)
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	course = root.get_node("CourseProgress")
	progress = root.get_node("GameProgress")
	course.storage_path = "res://.godot/verification/free-order-course.save"
	progress.storage_path = "res://.godot/verification/free-order-world.save"
	course.persist_enabled = false
	progress.persist_enabled = false
	course.reset_all()
	for index in range(10):
		check(course.profile.modules[index].order == BANK.MODULES[index].words, "Fresh modules must use the fixed catalog sequence.")
		for slot in range(10): check(course.can_start(index, slot) == (index == 0), "Every word in an open module must be available; other modules retain their locks.")
	var order: Array = course.profile.modules[0].order.duplicate()
	course.restart_module(0)
	check(course.profile.modules[0].order == order, "Restarting a module must not shuffle its word tiles.")
	# Exhaust all completion patterns and starting positions, including zero-point words.
	for mask in range(1024):
		var record: Dictionary = course.profile.modules[0]
		record.scores.clear()
		var remaining: Array[int] = []
		for slot in range(10):
			if mask & (1 << slot): record.scores[order[slot]] = 0
			else: remaining.append(slot)
		check(course.begin_quiz(0) == (mask == 1023), "A final test must require all ten distinct completed words, even with zero reward.")
		record.quiz = {}
		for after in range(-1, 10):
			var later := remaining.filter(func(slot): return slot > after)
			var expected: int = later[0] if not later.is_empty() else remaining[0] if not remaining.is_empty() else -1
			check(course.next_slot(0, after) == expected, "Next must choose the first remaining word to the right, then wrap to the earliest omission.")
	course.reset_all()
	# The actual Next action must skip completed tiles and keep the same world.
	for slot in [7, 9]:
		course.start_level(0, slot)
		course.finish_level(course.selection, 100)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await menu.wait_for_loading()
	var browser = menu._course_menu
	check(browser.visible and browser._level_buttons.all(func(button): return not button.disabled) and browser._quiz_button == null, "The real course browser must expose all ten words while withholding the unfinished final test.")
	await capture("levels")
	browser._level_buttons[6].pressed.emit()
	await scene_changed
	var game = current_scene
	await root.get_node("SceneLoader").wait_until_idle()
	check(game.lesson.course.slot == 6, "An arbitrary uncompleted word must launch from its actual tile.")
	var world_id: int = game.world.get_instance_id()
	var seed_value: int = game.world.active_seed
	for slot in [6, 8, 0, 1, 2, 3, 4, 5]:
		check(game.lesson.course.slot == slot, "Real Next navigation must follow the remaining words in cyclic catalog order.")
		await complete(game)
		if slot != 5:
			check(game.hud._next_button.text == "Наступний рівень" and not course.unlocked(1), "Before completing every word, Next must stay in the same module and keep the next module locked.")
			game.hud._next_button.pressed.emit()
			await frames()
			check(game.world.get_instance_id() == world_id and game.world.active_seed == seed_value, "Moving to another word must retain the existing location.")
	check(course.completed_count(0) == 10 and game.hud._next_button.text == "Фінальний тест", "Completing the last missing word must offer the final test even when its tile is in the middle.")
	game.hud._next_button.pressed.emit()
	await scene_changed
	menu = current_scene
	await root.get_node("SceneLoader").wait_until_idle()
	browser = menu._course_menu
	check(browser._screen == "quiz" and browser._answer_buttons.size() == 4 and not course.unlocked(1), "The final test must open normally and remain required to unlock the next module.")
	menu.free()
	current_scene = null
	await frames()
	# Reproduce a real older save with reversed tile orders and a partial word.
	course.persist_enabled = true
	progress.persist_enabled = true
	course.reset_all()
	course.profile.wallet = 12345
	for record in course.profile.modules: record.order.reverse()
	# A historical completed attempt can coexist with a replay and another partial quiz.
	course.profile.modules[0].ever_completed = true
	course.profile.modules[0].best_paid = 500
	for id in course.profile.modules[1].order: course.profile.modules[1].scores[id] = 100
	course.begin_quiz(1)
	for i in range(3): course.answer_quiz(1, course.profile.modules[1].quiz.order[i])
	check(course.profile.modules[1].quiz.answers.size() == 3, "The legacy fixture must include an in-progress final test to preserve.")
	course.profile.modules[0].scores[course.profile.modules[0].order[5]] = 250
	course.start_level(0, 2)
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await frames(12)
	for pickup in game.get_node("Letters").get_children():
		if pickup.glyph != game.lesson.expected_letter():
			game._on_letter_touched(pickup)
			break
	game._on_letter_touched(right(game))
	await frames()
	game.lesson.advance_time(27)
	game.checkpoint()
	course.flush()
	progress.flush()
	var old_profile: Dictionary = course.profile.duplicate(true)
	var snapshot: Dictionary = progress._latest.duplicate(true)
	check(snapshot.lesson.course.slot == 2 and snapshot.lesson.letter_index == 1 and snapshot.lesson.total_errors == 1, "The migration fixture must contain a genuinely shuffled, partially collected word with an error.")
	game.free()
	current_scene = null
	await frames()
	check(course.reload_saved() and progress.reload_saved(), "Both legacy course and world saves must load successfully.")
	var migrated: Dictionary = old_profile.duplicate(true)
	for index in range(10):
		var record: Dictionary = migrated.modules[index]
		var id: String = record.order[record.active_slot] if record.active_slot >= 0 else ""
		record.order = BANK.MODULES[index].words.duplicate()
		if not id.is_empty(): record.active_slot = record.order.find(id)
	check(course.profile == migrated, "Migration may only reorder word slots and remap the current word; all rewards, tokens, quizzes, purchases and wallet must remain exact.")
	var expected_snapshot: Dictionary = snapshot.duplicate(true)
	expected_snapshot.lesson.course.slot = BANK.MODULES[0].words.find(snapshot.lesson.course.entry_id)
	check(progress._latest == expected_snapshot and course.matches(progress._latest.lesson.course), "The old world snapshot must follow the same word to its new slot without modifying letters, timer, terrain or character.")
	course.flush()
	check(course.reload_saved() and course.profile == migrated, "Fixed-order migration must persist and be idempotent.")
	menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await menu.wait_for_loading()
	check(menu._continue_button.visible, "An older shuffled save must retain its actual Continue action.")
	menu._continue_button.pressed.emit()
	await scene_changed
	game = current_scene
	await root.get_node("SceneLoader").wait_until_idle()
	check(game.lesson.course.entry_id == snapshot.lesson.course.entry_id and game.lesson.course.slot == expected_snapshot.lesson.course.slot and game.lesson.letter_index == 1 and game.lesson.total_errors == 1 and absf(game.lesson.seconds_left - snapshot.lesson.seconds_left) < 0.3, "Continue must restore the same partial word and timer under its fixed new level number.")
	for i in range(10):
		var pickup = game.get_node("Letters").get_child(i)
		check(pickup.glyph == snapshot.wave.letters[i].glyph and pickup.position == snapshot.wave.letters[i].position, "Every migrated letter must retain its exact glyph and position.")
	check(game.world.active_seed == snapshot.world.seed and course.profile.wallet == 12345, "Migration and Continue must not replace the world or spend wallet points.")
	game.free()
	current_scene = null
	course.flush()
	progress.flush()
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("FREE WORD ORDER TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
