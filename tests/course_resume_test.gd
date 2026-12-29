extends SceneTree
## Real saved-level choices: cancel, resume, and a fresh run through the same tile.
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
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
func choices(browser: Control) -> Array[Node]:
	return browser._confirmation.find_children("*", "Button", true, false)
func run() -> void:
	root.size = Vector2i(793, 413)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/course-resume.cfg"
	settings.set_option("child_mode", true)
	settings.set_option("study_mode", 1)
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.storage_path = "res://.godot/verification/course-resume.save"
	course.persist_enabled = true
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/course-resume-world.save"
	progress.persist_enabled = true
	course.reset_all()
	course.profile.wallet = 10000
	course.start_level(0, 0)
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await frames(20)
	for pickup in game.get_node("Letters").get_children():
		if pickup.glyph != game.lesson.expected_letter():
			game._on_letter_touched(pickup)
			break
	for pickup in game.get_node("Letters").get_children():
		if pickup.glyph == game.lesson.expected_letter():
			game._on_letter_touched(pickup)
			break
	await frames()
	game.lesson.advance_time(30.0)
	game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	var menu = current_scene
	await frames()
	var saved: Dictionary = progress._latest.duplicate(true)
	check(saved.lesson.letter_index == 1 and saved.lesson.total_errors == 1, "The saved fixture must contain a partial word and an actual error.")
	var original_run: String = course.context(0).run
	var browser = menu._course_menu
	browser.open(0)
	await browser.wait_for_loading()
	browser._choose_level(0)
	await frames()
	var buttons := choices(browser)
	check(buttons.size() == 3 and buttons[0].text == "Так, продовжити" and buttons[1].text == "Почати спочатку" and buttons[2].text == "Скасувати", "A saved word must offer Resume, Start over and Cancel.")
	check(not browser._shelf.is_processing_input(), "The dialog must block underlying level gestures.")
	for viewport_size in [Vector2i(793, 413), Vector2i(960, 540), Vector2i(1280, 720)]:
		root.size = viewport_size
		root.content_scale_size = viewport_size
		await frames()
		for button in buttons:
			var rect: Rect2 = button.get_global_rect()
			check(absf(rect.get_center().x - viewport_size.x * 0.5) < 1.0 and rect.position.y >= 0 and rect.end.y <= viewport_size.y, "All modal actions must remain centered and inside the screen.")
			var style: StyleBoxFlat = button.get_theme_stylebox("normal")
			var caption_width: float = button.get_theme_font("font").get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
			var required: float = caption_width + style.content_margin_left + style.content_margin_right + button.get_theme_constant("icon_max_width") + button.get_theme_constant("h_separation")
			check(button.autowrap_mode == TextServer.AUTOWRAP_OFF and button.size.x >= required and is_equal_approx(button.size.x, buttons[0].size.x), "Captions and icons must fit on one line with equal button widths.")
		if OS.get_cmdline_user_args().has("--capture-ui"):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/verification/course-resume-%d.png" % viewport_size.x)
	buttons[2].pressed.emit()
	check(not is_instance_valid(browser._confirmation) and course.context(0).run == original_run and progress._latest == saved, "Cancel must preserve the saved attempt and its exact snapshot.")
	browser._choose_level(0)
	choices(browser)[0].pressed.emit()
	await scene_changed
	game = current_scene
	await frames()
	check(game.lesson.letter_index == 1 and game.lesson.total_errors == 1 and absf(game.lesson.seconds_left - saved.lesson.seconds_left) < 1.0 and game.lesson.course.run == original_run, "Resume must retain collected letters, errors, timer and the attempt token.")
	for i in range(10):
		check(game.get_node("Letters").get_child(i).position == saved.wave.letters[i].position, "Resume must preserve every letter position.")
	game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	menu = current_scene
	await frames()
	browser = menu._course_menu
	browser.open(0)
	await browser.wait_for_loading()
	browser._choose_level(0)
	var launches := [0]
	browser.level_requested.connect(func(): launches[0] += 1)
	var restart: Button = choices(browser)[1]
	restart.pressed.emit()
	browser._choose_level(0)
	await scene_changed
	game = current_scene
	await frames(10)
	check(launches[0] == 1 and game.lesson.course.run != original_run, "Start over must create exactly one new attempt, including on a double tap.")
	check(game.lesson.letter_index == 0 and game.lesson.total_errors == 0 and game.lesson.seconds_left > 299 and game.get_node("Letters").get_child_count() == 10, "Start over must reset the word, its errors and timer, with a complete fresh letter wave.")
	check(progress._resume.is_empty() and progress._latest.lesson.course.run == game.lesson.course.run and course.profile.wallet == 10000 and course.completed_count(0) == 0, "Restart must replace the pending save without changing the wallet or completing any word.")
	game.free()
	current_scene = null
	await frames()
	course.flush()
	progress.flush()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames()
	print("COURSE RESUME TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
