extends SceneTree
## Real startup and round trips must acknowledge loading before any expensive work.
var checks := 0
var failures := 0
var loader: CanvasLayer
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 3) -> void:
	for i in range(count): await process_frame
func capture(name_value: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/loading-" + name_value + ".png")
func run() -> void:
	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/scene-loading.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	settings.set_option("child_mode", true)
	var course = root.get_node("CourseProgress")
	var progress = root.get_node("GameProgress")
	course.persist_enabled = false
	progress.storage_path = "res://.godot/verification/scene-loading-world.save"
	progress.persist_enabled = true
	course.reset_all()
	progress.discard()
	course.browser_module = -1
	loader = root.get_node("SceneLoader")
	# Activity must animate even when the scene tree is paused, and stop when hidden.
	loader.begin("Перевіряємо індикатор…")
	paused = true
	await frames(4)
	check(loader._activity._elapsed > 0.0 and loader._activity.can_process(),
		"Loading dots must keep animating while gameplay is paused.")
	paused = false
	await loader.finish()
	await frames(2)
	check(not loader._activity.is_processing() and loader._activity._elapsed == 0.0,
		"A hidden loading indicator must reset and stop processing.")
	var boot = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(boot)
	current_scene = boot
	await frames(1)
	check(loader.active and loader.overlay.visible and current_scene == boot, "Startup must show feedback before replacing the lightweight bootstrap.")
	var overlay_id: int = loader.overlay.get_instance_id()
	await scene_changed
	var menu = current_scene
	check(loader.active and loader.overlay.visible, "The same loader must survive entry into the main menu.")
	await loader.wait_until_idle()
	check(menu.scene_file_path == "res://scenes/main_menu.tscn" and not loader.overlay.visible, "Startup must finish on a usable menu without leaving a loading overlay.")
	menu._play_button.pressed.emit()
	menu._course_menu._content.get_child(0).pressed.emit()
	await menu._course_menu.wait_for_loading()
	menu._course_menu._level_buttons[0].pressed.emit()
	check(loader.active and loader.overlay.visible and current_scene == menu, "Level selection must paint feedback before world creation.")
	menu._start_game(true)
	check(await loader.change_scene("res://scenes/main.tscn", "Duplicate") == ERR_BUSY, "Repeated transitions must be rejected without replacing the active load.")
	await scene_changed
	var game = current_scene
	check(loader.active and loader.overlay.get_instance_id() == overlay_id, "The loading layer must persist across scene destruction.")
	var seconds: float = game.lesson.seconds_left
	await loader.wait_until_idle()
	check(game.lesson.seconds_left >= seconds - 0.05, "A new level must not spend its word timer behind the loading screen.")
	check(game.player.controls_enabled and game.get_node("Letters").get_child_count() == 10, "The ready level must have controls and its complete letter wave.")
	var pause = game.get_node("PauseMenu")
	pause.set_paused(true)
	await frames()
	var button: Button = pause._main_menu_button
	check(button.text == "До списку рівнів" and button.icon != null and button.autowrap_mode == TextServer.AUTOWRAP_OFF, "Pause navigation must clearly name the actual level-list destination and keep its icon.")
	var font: Font = button.get_theme_font("font")
	var style: StyleBox = button.get_theme_stylebox("normal")
	var required := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x + style.get_minimum_size().x + button.get_theme_constant("icon_max_width") + button.get_theme_constant("h_separation")
	check(button.size.x >= required, "The renamed button must fit on one line at phone-sized landscape resolution.")
	var seed_value: int = game.world.active_seed
	button.pressed.emit()
	check(loader.active and loader.overlay.visible and not paused and not game.player.controls_enabled, "Return from pause must immediately acknowledge loading and disable the departing game.")
	check(progress._latest.world.seed == seed_value, "The active level must be checkpointed before leaving.")
	pause._return_to_main_menu()
	await capture("return")
	if current_scene == game: await scene_changed
	menu = current_scene
	check(loader.active, "The return loader must cover both the new backdrop and course construction.")
	await capture("levels-progress")
	await loader.wait_until_idle()
	var browser = menu._course_menu
	check(browser.visible and browser._screen == "course" and browser._shelf.rows.size() == 10 and browser._module == 0, "Return must finish on the current module with all ten rows prepared.")
	check(loader.overlay.get_instance_id() == overlay_id and not loader.overlay.visible, "Round trips must reuse one loader and hide it after completion.")
	await capture("levels-ready")
	# Resume and restart a course word through the real pause menu.
	browser._choose_level(0)
	var choices: Array[Node] = browser._confirmation.find_children("*", "Button", true, false)
	choices[0].pressed.emit()
	await scene_changed
	game = current_scene
	await loader.wait_until_idle()
	pause = game.get_node("PauseMenu")
	game.lesson.advance_time(30)
	pause.set_paused(true)
	pause._restart()
	check(loader.active and loader.overlay.visible, "Course restart must acknowledge its work before resetting the word.")
	await loader.wait_until_idle()
	check(game.lesson.letter_index == 0 and game.lesson.seconds_left > 299.9 and game.player.controls_enabled and not paused, "Restart must leave a fresh playable word with its full timer.")
	progress.flush()
	game.free()
	current_scene = null
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("SCENE LOADING TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
