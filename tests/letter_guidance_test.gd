extends SceneTree
const LEGACY = preload("res://scripts/game/word_game.gd")
const COURSE = preload("res://scripts/game/module_lesson.gd")
const LETTER = preload("res://scripts/game/letter_pickup.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func frames(count: int = 3) -> void:
	for i in range(count): await physics_frame
	await process_frame
	await process_frame
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()


func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/guidance-" + label + ".png")


func fits(button: Button) -> bool:
	var font := button.get_theme_font("font")
	var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
	var style := button.get_theme_stylebox("disabled" if button.disabled else "normal")
	var needed: float = width + style.content_margin_left + style.content_margin_right + 32 + button.get_theme_constant("h_separation")
	if needed > button.size.x + 1: print("Button fit: ", button.text, " needs ", needed, " has ", button.size.x)
	return needed <= button.size.x + 1


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/guidance.cfg"
	settings.set_option("study_mode", 1)
	settings.set_option("child_mode", true)
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/guidance-world.save"
	progress.persist_enabled = true
	progress.discard()
	progress.flush()
	var course = root.get_node("CourseProgress")
	course.storage_path = "res://.godot/verification/guidance-course.save"
	course.persist_enabled = true
	course.reset_all()
	check(course.start_level(0, 0), "A fresh course must start.")
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await frames(35)
	game.get_node("PauseMenu").set_paused(false)
	# Automation may move OS focus; explicit pause coverage below owns this test.
	game.get_node("PauseMenu").enabled = false
	var lesson = game.lesson
	lesson.set_physics_process(false)
	lesson.letter_search_elapsed = 0.0
	var tracker = game.get_node("ScentTracker")
	var button: Button = game.get_node("MobileControls/ScentButton")
	await frames()
	check(button.disabled and button.text.contains("20") and fits(button), "A new letter must show a fitting disabled 20-second countdown.")
	check(not tracker.can_request() and not tracker.request_hint(), "Direct tracking requests must respect the delay.")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_F
	button._input(key)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.index = 1
	touch.position = button.get_global_rect().get_center()
	button._input(touch)
	button.pressed.emit()
	check(not tracker.sniffing and not game.player.tracking_active, "Keyboard, touch and button callbacks must not bypass the gate.")
	lesson.advance_time(19.99)
	await frames()
	check(not tracker.can_request() and button.disabled and not button._hint_visible, "A request must remain blocked just before twenty seconds.")
	var elapsed: float = lesson.letter_search_elapsed
	game.get_node("PauseMenu").enabled = true
	game.get_node("PauseMenu").set_paused(true)
	lesson.advance_time(100)
	await frames(35)
	check(lesson.letter_search_elapsed == elapsed and not tracker.request_hint(), "Paused time must not reduce the wait.")
	game.get_node("PauseMenu").set_paused(false)
	game.get_node("PauseMenu").enabled = false
	for pickup in game.get_node("Letters").get_children():
		if pickup.glyph != lesson.expected_letter():
			pickup._on_body_entered(game.player)
			break
	check(lesson.letter_search_elapsed == elapsed and lesson.word_errors == 1, "An incorrect letter must not restart the delay.")
	lesson.advance_time(0.01)
	await frames()
	check(tracker.can_request() and not button.disabled and button.text == "Вистежити" and button._hint_visible, "Tracking/reminder boundary: clock=%.9f wait=%.9f paused=%s floor=%s disabled=%s hint=%s." % [lesson.letter_search_elapsed, tracker.wait_seconds(), paused, game.player.is_on_floor(), button.disabled, button._hint_visible])
	check(button._hint_pulse != null and button._hint_pulse.is_running(), "The available reminder must retain its pulse.")
	lesson.advance_time(19.99)
	await frames()
	check(button._hint_visible, "The reminder must stay visible for its full twenty seconds.")
	lesson.advance_time(0.02)
	await frames()
	check(not button._hint_visible and not button.disabled, "The child reminder must hide after twenty seconds while the action stays available.")
	lesson.advance_time(19.99)
	await frames()
	check(not button._hint_visible, "The hidden phase must also last twenty seconds.")
	lesson.advance_time(0.02)
	await frames()
	check(button._hint_visible, "The reminder must reappear after another twenty seconds without a pickup.")
	await capture("ready")
	button._input(key)
	check(tracker.sniffing and not button._hint_visible, "F must start tracking and dismiss the reminder after the delay.")
	await frames()
	tracker.cancel()
	lesson.advance_time(25)
	await frames()
	check(not button._hint_visible, "Using tracking must stop reminders for that letter.")
	for pickup in game.get_node("Letters").get_children():
		if pickup.active and pickup.glyph == lesson.expected_letter():
			pickup._on_body_entered(game.player)
			break
	await frames()
	check(lesson.letter_index == 1 and lesson.letter_search_elapsed == 0 and button.disabled and not tracker.request_hint(), "A correct pickup must start a fresh delay for the next letter.")
	lesson.advance_time(8.25)
	game.checkpoint()
	progress.flush()
	course.flush()
	var saved: Dictionary = progress._latest.duplicate(true)
	check(progress.validate(saved) and saved.lesson.letter_search_elapsed == 8.25, "A checkpoint must include the current letter's exact elapsed search time.")
	game.free()
	current_scene = null
	course.profile = {}
	course.reload_saved()
	progress._latest = {}
	check(progress.reload_saved() and progress.prepare_resume(), "A cold disk reload must restore the saved level.")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	lesson = game.lesson
	lesson.set_physics_process(false)
	tracker = game.get_node("ScentTracker")
	button = game.get_node("MobileControls/ScentButton")
	await frames(35)
	game.get_node("PauseMenu").set_paused(false)
	game.get_node("PauseMenu").enabled = false
	check(lesson.letter_search_elapsed == 8.25 and is_equal_approx(tracker.wait_seconds(), 11.75) and button.disabled and fits(button), "Continue must restore the remaining wait rather than restarting or bypassing it.")
	for i in range(saved.wave.letters.size()):
		var pickup = game.get_node("Letters").get_child(i)
		check(pickup.position == saved.wave.letters[i].position and pickup.glyph == saved.wave.letters[i].glyph, "Restoring the wait must preserve every letter's position and glyph.")
	lesson.advance_time(11.75)
	await frames()
	check(tracker.can_request(), "The restored delay must expire after only its remaining time.")
	var legacy = LEGACY.new()
	root.add_child(legacy)
	legacy.set_physics_process(false)
	legacy.lesson_seed = 42
	legacy.start_session()
	legacy.advance_time(13.5)
	var old: Dictionary = legacy.export_progress()
	check(old.letter_search_elapsed == 13.5 and LEGACY.validate_progress(old), "Legacy lessons must also persist elapsed letter time.")
	old.erase("letter_search_elapsed")
	check(legacy.import_progress(old) and legacy.letter_search_elapsed == 0, "Older legacy saves must import safely with a fresh wait.")
	old = saved.lesson.duplicate(true)
	old.erase("letter_search_elapsed")
	check(COURSE.validate_course(old), "Older course saves must remain valid without the new optional field.")
	for invalid in [-1.0, NAN, INF, "20"]:
		old.letter_search_elapsed = invalid
		check(not COURSE.validate_course(old), "Invalid elapsed time must be rejected on import.")
	legacy.free()
	# Check accent classification and red rejection feedback without replacing sprites.
	var sample = LETTER.new()
	root.add_child(sample)
	var halo_id: int = sample._halo.get_instance_id()
	for glyph in ["Ă", "Â", "Î", "A", "E", "I", "O", "U", "ă", "î"]:
		check(LETTER.is_vowel(glyph), "Romanian accented and plain vowels must be classified correctly.")
	for glyph in ["B", "C", "Ș", "Ț", "Й", "Ж"]:
		check(not LETTER.is_vowel(glyph), "Romanian and Ukrainian consonants must stay in the second colour group.")
	sample.reset_for_wave("Ă", 1, Vector3(100, 0, 0))
	sample.reject()
	sample._process(0.0)
	check(sample._material.albedo_color.is_equal_approx(Color("ff786e")), "Rejecting a vowel must still flash red.")
	sample.reset_for_wave("Ș", 2, Vector3(100, 0, 0))
	check(sample._material.albedo_color == LETTER.CONSONANT_COLOR and sample._halo.modulate == LETTER.CONSONANT_GLOW and sample._halo.get_instance_id() == halo_id, "Reuse after rejection must restore the new glyph's colour on the same sprite.")
	check(sample._halo.billboard == BaseMaterial3D.BILLBOARD_ENABLED and not sample._halo.shaded and sample._halo.texture.width == 128 and sample._halo.position.z < 0 and sample._halo.material_override.blend_mode == BaseMaterial3D.BLEND_MODE_ADD, "The halo must be a small unshaded billboard behind the solid glyph.")
	sample.free()
	progress.persist_enabled = false
	# Arrange a safe, close-up palette preview only in the isolated visual test.
	if OS.get_cmdline_user_args().has("--capture-ui"):
		game.hud._notice.hide()
		var index := 0
		for pickup in game.get_node("Letters").get_children():
			if index < 3:
				var x := float(index - 1) * 1.8
				var z := -4.0 if index == 1 else -0.8
				var at := Vector3(x, game.world.get_height_at(x, z) + 1.0, z)
				pickup.reset_for_wave(["Ă", "Î", "B"][index], game._wave_id, at)
				pickup.collector = null
			else:
				pickup.deactivate()
				pickup.hide()
			index += 1
		game.player.controls_enabled = false
		lesson.letter_search_elapsed = 0
		await frames(5)
		await capture("colours")
	game.free()
	current_scene = null
	course.flush()
	progress.flush()
	for child in root.get_node("GameAudio").get_children():
		if child is AudioStreamPlayer: child.stop()
	await frames(8)
	print("LETTER GUIDANCE TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
