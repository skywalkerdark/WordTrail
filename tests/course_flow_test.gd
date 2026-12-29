extends SceneTree
const BANK = preload("res://data/words/romanian_bank.gd")
const SPEECH = preload("res://scripts/audio/speech_bank.gd")
var checks := 0
var failures := 0
var course: Node
var progress: Node
var settings: Node
var spoken: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func frames(count: int = 5) -> void:
	for i in range(count): await physics_frame
	await process_frame
	await root.get_node("SceneLoader").wait_until_idle()
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()

func right(game: Node) -> Node:
	for pickup in game.get_node("Letters").get_children():
		if pickup.active and pickup.glyph == game.lesson.expected_letter(): return pickup
	return null

func finish(game: Node) -> void:
	while game.lesson.state == game.RULES.State.PLAYING:
		right(game)._on_body_entered(game.player)
		await frames()
	while game.celebration.active:
		await physics_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	course = root.get_node("CourseProgress")
	progress = root.get_node("GameProgress")
	settings = root.get_node("GameSettings")
	course.storage_path = "res://.godot/verification/course-flow.save"
	progress.storage_path = "res://.godot/verification/course-flow-world.save"
	settings.storage_path = "res://.godot/verification/course-flow.cfg"
	course.persist_enabled = true
	progress.persist_enabled = true
	progress.discard()
	course.reset_all()
	settings.set_option("study_mode", 1)
	settings.set_option("child_mode", true)
	for entry in BANK.ENTRIES:
		check(SPEECH.CLIPS.has(entry.id) and SPEECH.CLIPS[entry.id].get_length() > 0.3, "Every course word must have an actual offline pronunciation recording.")
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(30)
	menu._play_button.pressed.emit()
	var browser = menu._course_menu
	check(browser.visible and browser._screen == "language", "Play must show the Romanian language choice.")
	browser._content.get_child(0).pressed.emit()
	check(browser._course_loading and browser._loading.visible, "Romanian must acknowledge the tap with a loader before building its tiles.")
	for frame in range(300):
		if not browser._course_loading: break
		await process_frame
	check(browser._screen == "course" and browser._shelf.rows.size() == 10 and browser._shelf.rows[1].get_meta("module_state") == "locked", "Romanian must open one illustrated course screen with ten graded module rows.")
	check(browser._level_buttons.size() == 10 and browser._level_buttons.all(func(button): return not button.disabled), "The first row must expose all ten words in the open module.")
	browser._level_buttons[0].pressed.emit()
	await scene_changed
	var game = current_scene
	await frames(30)
	check(game.lesson.is_course() and game.lesson.course.module == 0 and game.lesson.course.slot == 0 and game.get_node("Letters").get_child_count() == 10, "Selecting level one must launch a real course word with ten letters.")
	check(not game.hud._timer_caption.visible and game.hud._score_caption.text == "★" and not game.hud._word_errors.visible, "Child HUD must hide timer and module captions and word-error duplication.")
	check(not game.hud._penalty_label.visible and not game.hud._multiplier_label.visible, "Legacy penalties must not be shown in the course.")
	check(game.letter_spawn_radius == 28.8 and game.letter_min_radius_ratio == 0.15 and game.get_node("ScentTracker").sniff_duration == 10.0, "Spawn distances must stay unchanged and sniffing must last ten seconds.")
	var seed_value: int = game.world.active_seed
	var instance: int = game.world.get_instance_id()
	game.lesson.advance_time(20)
	var seconds: float = game.lesson.seconds_left
	right(game)._on_body_entered(game.player)
	await frames()
	check(game.lesson.seconds_left <= seconds and game.lesson.seconds_left > seconds - 1 and game.lesson.word_score == 0, "Collecting a letter must keep the word timer running and must not bank any points.")
	game.get_node("PauseMenu").set_paused(true)
	seconds = game.lesson.seconds_left
	await frames(20)
	check(game.lesson.seconds_left == seconds, "Pausing must freeze the course word timer.")
	game.get_node("PauseMenu").set_paused(false)
	var tracker = game.get_node("ScentTracker")
	check(not tracker.request_hint(), "Each new letter must enforce its own delay.")
	game.lesson.advance_time(tracker.search_delay)
	check(tracker.request_hint(), "The existing scent hint must remain available in a course level.")
	seconds = game.lesson.seconds_left
	await frames(590)
	check(tracker.sniffing and game.lesson.seconds_left < seconds - 9, "Sniffing must occupy nearly ten seconds of actual word time.")
	await frames(25)
	check(not tracker.sniffing, "Sniffing must finish after ten seconds.")
	game.checkpoint()
	progress.flush()
	course.flush()
	var snapshot: Dictionary = progress._latest.duplicate(true)
	check(progress.validate(snapshot), "Course snapshots must validate before being persisted.")
	game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	menu = current_scene
	await frames()
	# Simulate loss of all in-memory course/snapshot caches on a full application restart.
	course.profile = {}
	course.reload_saved()
	progress._latest = {}
	progress.reload_saved()
	check(menu._continue_button.visible, "A valid course snapshot must expose Continue.")
	menu._continue_button.pressed.emit()
	await scene_changed
	game = current_scene
	await frames()
	check(game.world.active_seed == snapshot.world.seed and game.player.position.distance_to(snapshot.player.position) < 0.1 and game.lesson.letter_index == snapshot.lesson.letter_index, "Continue must restore terrain, fox position and collected letter index.")
	for i in range(10):
		var pickup = game.get_node("Letters").get_child(i)
		check(pickup.glyph == snapshot.wave.letters[i].glyph and pickup.position == snapshot.wave.letters[i].position, "Every letter must retain its exact glyph and position after a full reload.")
	await finish(game)
	check(course.completed_count(0) == 1 and course.profile.wallet == 0 and game.hud._modules_button.visible, "Completing a level must save it provisionally and expose module navigation.")
	seed_value = game.world.active_seed
	instance = game.world.get_instance_id()
	game.hud._next_button.pressed.emit()
	var next_run: String = game.lesson.course.run
	game.hud._next_button.pressed.emit()
	check(game.lesson.course.run == next_run, "Double tapping Next must not restart the next word or replace its run token.")
	await frames()
	check(game.world.get_instance_id() == instance and game.world.active_seed == seed_value and game.lesson.course.slot == 1, "Next level must use the same world instance and seed.")
	check(game.lesson.seconds_left > 299 and game.lesson.letter_index == 0, "A new word, unlike a new letter, must start with a fresh full timer.")
	# Finish the real remaining levels and enter the browser-hosted final quiz.
	for slot in range(1, 10):
		await finish(game)
		if slot < 9:
			game.hud._next_button.pressed.emit()
			await frames()
	check(game.hud._next_button.tooltip_text == "Фінальний тест" and course.completed_count(0) == 10, "The last word must offer the module test.")
	game.hud._next_button.pressed.emit()
	await scene_changed
	menu = current_scene
	await frames()
	browser = menu._course_menu
	check(browser.visible and browser._screen == "quiz" and browser._answer_buttons.size() == 4, "The final test must present four Romanian answers to a Ukrainian prompt.")
	root.get_node("GameAudio").sound_requested.connect(func(kind, stream):
		if kind == &"speech": spoken.append(stream)
	)
	for number in range(10):
		var q: Dictionary = course.profile.modules[0].quiz
		var correct: String = q.order[number]
		var button = browser._answer_buttons[q.choices[number].find(correct)]
		button.pressed.emit()
		button.pressed.emit()
		check(q.answers.size() == number + 1, "Double tapping an answer must not answer the next question or duplicate a payment.")
		check(spoken.is_empty(), "Questions and answers must not auto-play pronunciation during the test.")
		browser._content.get_child(browser._content.get_child_count() - 1).pressed.emit()
		await frames()
	check(browser._screen == "result" and course.profile.modules[0].finished and course.profile.wallet > 0, "The test must settle the module and show the resulting wallet.")
	var wallet: int = course.profile.wallet
	browser._show_quiz_result()
	check(course.profile.wallet == wallet, "Reopening the result view must not produce a duplicate payout.")
	browser._show_course(0)
	browser._level_buttons[0].pressed.emit()
	await scene_changed
	game = current_scene
	await frames()
	check(game.lesson.course.practice, "Completed levels must reopen as training.")
	await finish(game)
	check(course.profile.wallet == wallet and game.hud._next_button.tooltip_text == "До рівнів", "Training must keep the wallet unchanged and return to level selection.")
	game.hud._next_button.pressed.emit()
	await scene_changed
	menu = current_scene
	await frames()
	menu._course_menu.hide()
	menu._column.show()
	menu._settings_button.pressed.emit()
	var reset_browser = menu._settings_menu._progress_panel
	reset_browser.open(-1, true)
	check(reset_browser._reset_only and reset_browser._module_buttons.size() == 10, "Settings must expose reset controls for every module and for all progress.")
	reset_browser._module_buttons[0].pressed.emit()
	check(is_instance_valid(reset_browser._confirmation), "A destructive progress reset must require confirmation.")
	reset_browser._dismiss_confirmation()
	check(course.completed_count(0) == 10 and course.profile.wallet == wallet, "Cancelling reset must preserve progress and wallet.")
	course.reset_all()
	progress.flush()
	check(not progress.reload_saved(), "An explicit reset tombstone must not resurrect an old world snapshot from backup.")
	check(course.profile.wallet == 0 and course.completed_count(0) == 0 and not course.unlocked(1), "Full reset must clear progress and wallet.")
	print("COURSE FLOW TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
