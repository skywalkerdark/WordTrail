extends SceneTree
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


func _run() -> void:
	var settings = root.get_node("GameSettings")
	var previous_path: String = settings.storage_path
	var previous := {}
	for option in settings.DEFAULTS:
		previous[option] = settings.get(option)
	settings.storage_path = "res://.godot/verification/menu-test.cfg"
	settings.reset_defaults()
	_check(settings.save_settings() == OK, "Preferences must save successfully.")
	settings.set_option("sound_volume", 0.0)
	settings.set_option("music_volume", 0.0)
	settings.set_option("camera_sensitivity", 1.6)
	settings.set_option("turn_speed", 1.4)
	settings.set_option("graphics_quality", 0)
	settings.save_settings()
	settings.camera_sensitivity = 0.5
	settings.turn_speed = 0.5
	settings.load_settings()
	_check(is_equal_approx(settings.camera_sensitivity, 1.6) and settings.graphics_quality == 0 and is_equal_approx(settings.turn_speed, 1.4), "Preferences must survive reload.")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("WordTrailMusic")) and AudioServer.is_bus_mute(AudioServer.get_bus_index("WordTrailEffects")), "Zero volume must actually mute music and sound buses.")
	var broken := ConfigFile.new()
	broken.set_value("audio", "sound", "invalid")
	broken.set_value("audio", "music", 4.0)
	broken.set_value("controls", "camera", -100.0)
	broken.set_value("graphics", "quality", 999)
	broken.set_value("controls", "turn_speed", "invalid")
	broken.save(settings.storage_path)
	settings.load_settings()
	_check(settings.sound_volume == settings.DEFAULTS.sound_volume and settings.music_volume == 1.0 and settings.camera_sensitivity == 0.4 and settings.graphics_quality == 2, "Invalid preferences must fall back or stay inside supported ranges.")
	_check(is_equal_approx(settings.turn_speed, 1.0), "Malformed steering preferences must fall back to the slower default.")
	broken.erase_section_key("controls", "turn_speed")
	broken.save(settings.storage_path)
	settings.turn_speed = 2.0
	settings.load_settings()
	_check(is_equal_approx(settings.turn_speed, 1.0), "Existing preference files without steering must receive the new default.")
	settings.set_option("turn_speed", 999.0)
	_check(is_equal_approx(settings.turn_speed, 2.0), "Steering must clamp its upper limit.")
	settings.set_option("turn_speed", -100.0)
	_check(is_equal_approx(settings.turn_speed, 0.5), "Steering must clamp its lower limit.")
	settings.set_option("turn_speed", NAN)
	_check(is_equal_approx(settings.turn_speed, 1.0), "Non-finite steering must fall back safely.")
	settings.reset_defaults()
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(15)
	var backdrop = menu.get_node("Backdrop")
	_check(menu.scene_file_path == "res://scenes/main_menu.tscn", "The application must start at the main menu.")
	_check(backdrop.menu_preview and not backdrop.lesson.search_active and backdrop.get_node("Letters").get_child_count() == 0, "The backdrop must not start a lesson, letter wave or timer.")
	_check(not backdrop.player.controls_enabled and not backdrop.hud.visible and not backdrop.get_node("MobileControls").visible, "The backdrop must hide gameplay UI and block movement.")
	_check(not backdrop.get_node("PauseMenu").enabled and not paused, "A hidden gameplay pause handler must not pause the main menu.")
	Input.action_press("ui_up")
	Input.action_press("ui_accept")
	var at: Vector3 = backdrop.player.position
	await _frames(20)
	Input.action_release("ui_up")
	Input.action_release("ui_accept")
	_check(Vector2(at.x, at.z).distance_to(Vector2(backdrop.player.position.x, backdrop.player.position.z)) < 0.001, "Movement and jump keys behind the menu must not move the fox.")
	backdrop.get_node("PauseMenu")._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not paused, "Backgrounding the title screen must not invoke gameplay pause.")
	menu._settings_button.pressed.emit()
	_check(menu._settings_menu.visible and not menu._column.visible, "Settings must open from their real menu button.")
	_check(root.disable_3d and not backdrop.player.can_process(), "Settings must suspend the main-menu 3D backdrop.")
	var panel = menu._settings_menu
	panel._sliders["camera_sensitivity"].value = 1.7
	panel._sliders["turn_speed"].value = 1.6
	panel._sliders["sound_volume"].value = 0.35
	panel._quality.item_selected.emit(0)
	_check(is_equal_approx(settings.camera_sensitivity, 1.7) and is_equal_approx(settings.sound_volume, 0.35) and settings.graphics_quality == 0 and is_equal_approx(settings.turn_speed, 1.6), "Visible controls must change real settings.")
	panel._quality.get_popup().popup()
	menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(panel.visible and not panel._quality.get_popup().visible, "Back must close the quality popup before the settings panel.")
	menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(not panel.visible and menu._column.visible and menu._settings_button.has_focus(), "Android Back must close settings and restore focus.")
	_check(not root.disable_3d and backdrop.player.can_process(), "Closing settings must restore the main-menu 3D backdrop.")
	settings.camera_sensitivity = 0.5
	settings.load_settings()
	_check(is_equal_approx(settings.camera_sensitivity, 1.7) and is_equal_approx(settings.turn_speed, 1.6), "Closing settings must flush slider changes before leaving.")
	menu._play_button.pressed.emit()
	_check(menu._course_menu.visible and not menu._transitioning, "Play must offer Romanian modules before launching a level.")
	menu._course_menu._show_modules()
	await menu._course_menu.wait_for_loading()
	menu._course_menu._level_buttons[0].pressed.emit()
	_check(menu._transitioning and menu._play_button.disabled, "Starting must lock repeated presses while changing scenes.")
	await scene_changed
	var game = current_scene
	await _frames()
	_check(game.scene_file_path == "res://scenes/main.tscn" and game.lesson.state == game.RULES.State.PLAYING and game.player.controls_enabled, "Play must enter a fresh, controllable game.")
	_check(game.lesson.letter_index == 0 and game.lesson.total_score == 0 and game.get_node("Letters").get_child_count() == 10, "New games must start with fresh progress and exactly ten letters.")
	_check(is_equal_approx(game.player.spring_arm.orbit_sensitivity, 0.0085), "Saved sensitivity must affect the actual camera.")
	# Measure real keyboard and joystick turns, including a live preference change.
	settings.set_option("turn_speed", 1.0)
	var initial_yaw: float = game.player.rotation.y
	Input.action_press("ui_right")
	await _frames(30)
	Input.action_release("ui_right")
	var default_turn := absf(angle_difference(initial_yaw, game.player.rotation.y))
	_check(absf(default_turn - (2.5 / 1.5) * 0.5) < 0.03, "The default keyboard turn must be exactly 1.5 times slower than before.")
	settings.set_option("turn_speed", 1.5)
	initial_yaw = game.player.rotation.y
	game.player.joystick.direction = Vector2.RIGHT
	await _frames(30)
	game.player.joystick.reset()
	var adjusted_turn := absf(angle_difference(initial_yaw, game.player.rotation.y))
	_check(absf(adjusted_turn - 2.5 * 0.5) < 0.03, "A live steering change must affect the joystick, with 150 percent matching the old speed.")
	_check(absf(adjusted_turn / default_turn - 1.5) < 0.04, "Keyboard and joystick must share the same steering multiplier.")
	settings.set_option("turn_speed", 1.6)
	_check(is_equal_approx(root.scaling_3d_scale, 0.75) and not game.get_node("DirectionalLight3D").shadow_enabled and game.world.simple_tree_shadows, "Economy graphics must lower 3D resolution and use safe baked shadows.")
	game.get_node("PauseMenu").set_paused(true)
	var seconds: float = game.lesson.seconds_left
	await _frames(15)
	_check(game.lesson.seconds_left == seconds, "The timer must still stop in pause.")
	game.get_node("PauseMenu")._main_menu_button.pressed.emit()
	await scene_changed
	menu = current_scene
	await _frames()
	_check(menu.scene_file_path == "res://scenes/main_menu.tscn" and not paused and not menu.get_node("Backdrop").lesson.search_active, "Returning from pause must open an unpaused, idle title screen.")
	_check(is_equal_approx(settings.camera_sensitivity, 1.7), "Returning to the menu must retain settings.")
	menu._settings_button.pressed.emit()
	menu._settings_menu._quality.item_selected.emit(2)
	menu._settings_menu._back_button.pressed.emit()
	menu._play_button.pressed.emit()
	menu._course_menu._show_course(0)
	root.get_node("CourseProgress").start_level(0, 0)
	menu._start_game(true)
	await scene_changed
	game = current_scene
	await _frames()
	_check(game.lesson.total_score == 0 and game.lesson.total_errors == 0 and game.lesson.completed_words.is_empty(), "Play after leaving must create a new session.")
	_check(root.msaa_3d == Viewport.MSAA_2X and root.scaling_3d_scale == 1.0, "High quality must enable anti-aliasing at full 3D resolution.")
	var audio = root.get_node("GameAudio")
	_check(audio._voices.size() == 4 and audio.MUSIC.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Audio must reuse a fixed voice pool and loop the meadow music.")
	game.free()
	for option in previous:
		settings.set_option(option, previous[option])
	settings._save_timer.stop()
	settings.storage_path = previous_path
	print("MAIN MENU TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)
