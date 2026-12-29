extends SceneTree
## Exercises child/adult presentation, real layout rectangles and saved quiz review.
const BANK = preload("res://data/words/romanian_bank.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func frames(count: int = 10) -> void:
	for i in range(count): await physics_frame
	await process_frame
	await root.get_node("SceneLoader").wait_until_idle()
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()


func capture(name_value: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/ui-" + name_value + ".png")


func centered_half(control: Control) -> bool:
	var width: float = control.get_viewport_rect().size.x
	return absf(control.size.x - width * 0.5) < 2 and absf(control.get_global_rect().get_center().x - width * 0.5) < 2


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/ui-layout.cfg"
	settings.set_option("child_mode", true)
	settings.set_option("sound_volume", 0.0)
	settings.set_option("music_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.storage_path = "res://.godot/verification/ui-layout-course.save"
	course.persist_enabled = true
	course.reset_all()
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/ui-layout-world.save"
	progress.persist_enabled = false
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(25)
	for button in [menu._play_button, menu._settings_button, menu._exit_button]:
		check(not button.text.is_empty() and button.icon != null and not button.tooltip_text.is_empty(), "Child main actions must show both their captions and identifiable icons.")
		check(button.icon_alignment == HORIZONTAL_ALIGNMENT_LEFT and button.vertical_icon_alignment == VERTICAL_ALIGNMENT_CENTER, "Horizontal action icons must sit beside their captions.")
	var wallet: PanelContainer = menu._wallet_panel
	var style: StyleBoxFlat = wallet.get_theme_stylebox("panel")
	check(style.content_margin_left == style.content_margin_right and style.content_margin_top == style.content_margin_bottom, "Wallet padding must be symmetrical.")
	check(menu._wallet.vertical_alignment == VERTICAL_ALIGNMENT_CENTER and menu._wallet.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "Wallet contents must be centered.")
	check(menu._wallet.get_global_rect().get_center().distance_to(wallet.get_global_rect().get_center()) < 1, "Wallet content area must have equal margins.")
	await capture("main-child")
	menu._continue_button.show()
	await frames()
	check(menu._column.get_child(menu._column.get_child_count() - 1).get_global_rect().end.y <= menu.get_viewport().get_visible_rect().size.y - 24, "The menu must fit with both Play and Continue visible.")
	await capture("main-with-continue")
	root.size = Vector2i(960, 540)
	await frames()
	check(menu._column.get_child(menu._column.get_child_count() - 1).get_global_rect().end.y <= menu.get_viewport().get_visible_rect().size.y - 24, "The menu must keep all actions inside a smaller landscape window.")
	await capture("main-compact")
	root.size = Vector2i(1280, 720)
	menu._continue_button.hide()
	menu._play_button.pressed.emit()
	var browser = menu._course_menu
	await frames()
	var language: Button = browser._content.get_child(0)
	check(centered_half(language) and language.text == "Румунська мова", "The language choice must keep its learning label and occupy half the screen, centered.")
	await capture("language-child")
	root.size = Vector2i(1536, 864)
	await frames()
	check(centered_half(language), "Full-width actions must remain centered and half-width after resizing.")
	root.size = Vector2i(1280, 720)
	browser._show_modules()
	await browser.wait_for_loading()
	await frames()
	await capture("modules-child")
	browser._show_course(0)
	await frames()
	await capture("levels-child")
	browser.hide()
	menu._column.show()
	menu._settings_button.pressed.emit()
	await frames()
	check(menu._settings_menu._back_button.text == "Готово" and menu._settings_menu._child_mode_button.text.contains("Дитячий режим") and menu._settings_menu._back_button.icon != null, "Settings actions must retain captions and icons in child mode.")
	check(absf(menu._settings_menu._child_mode_button.get_global_rect().get_center().x - menu._settings_menu._back_button.get_global_rect().get_center().x) < 1, "Scrollable settings actions and the footer must share one center axis.")
	await capture("settings-child")
	settings.set_option("child_mode", false)
	await frames()
	check(menu._play_button.text == "Грати" and menu._settings_menu._back_button.text == "Готово", "Disabling child mode must immediately restore menu captions.")
	await capture("settings-adult")
	settings.set_option("child_mode", true)
	menu._settings_menu._back_button.pressed.emit()
	for slot in range(10):
		check(course.start_level(0, slot), "A review fixture must progress through the actual ten course levels.")
		check(course.finish_level(course.selection, 400), "A review fixture must record real level scores.")
	check(course.begin_quiz(0), "Completed words must unlock the final test.")
	for i in range(10):
		var q: Dictionary = course.profile.modules[0].quiz
		var chosen: String = q.order[i]
		if i % 2 == 1:
			for option in q.choices[i]:
				if option != chosen:
					chosen = option
					break
		course.answer_quiz(0, chosen)
	course.flush()
	check(course.reload_saved(), "Detailed test results must survive a disk reload.")
	var saved_quiz: Dictionary = course.profile.modules[0].quiz.duplicate(true)
	var saved_wallet: int = course.profile.wallet
	menu._column.hide()
	browser.open(0)
	await browser.wait_for_loading()
	browser._quiz_button.pressed.emit()
	await frames()
	check(is_instance_valid(browser._review_button), "Module results must expose the detailed answer review.")
	await capture("test-result-child")
	browser._review_button.pressed.emit()
	await frames()
	check(browser._screen == "review" and browser._review_cards.size() == 10, "Review must include every question, including correct answers.")
	for i in range(10):
		var card: PanelContainer = browser._review_cards[i]
		var column: VBoxContainer = card.get_child(0)
		var correct: Dictionary = BANK.entry(saved_quiz.order[i])
		var chosen: Dictionary = BANK.entry(saved_quiz.answers[i])
		check(card.get_meta("question_id") == correct.id and card.get_meta("chosen_id") == chosen.id, "Review order and selected answers must match the persisted test.")
		check(column.get_child(1).text.contains(chosen.answer) and column.get_child(2).text.contains(correct.answer), "Each review card must display the chosen answer and the correct translation.")
		check(centered_half(card), "Review cards must share centered, equal-width geometry.")
		var border: Color = card.get_theme_stylebox("panel").border_color
		check(border == (Color("8df1ae") if i % 2 == 0 else Color("ffac96")), "Correct and incorrect answers must remain visibly distinguishable.")
		var listen: Button = column.get_child(0).get_child(1)
		check(listen.icon != null and listen.text == "Послухати", "Every reviewed word must have a labelled pronunciation button with an icon.")
		var listen_style: StyleBoxFlat = listen.get_theme_stylebox("normal")
		var caption_width := listen.get_theme_font("font").get_string_size(listen.text, HORIZONTAL_ALIGNMENT_LEFT, -1, listen.get_theme_font_size("font_size")).x
		check(listen.size.x - listen_style.content_margin_left - listen_style.content_margin_right - caption_width - listen.get_theme_constant("h_separation") >= 32, "A pronunciation icon must retain at least 32 pixels beside its caption.")
		listen.pressed.emit()
	check(course.profile.wallet == saved_wallet and course.profile.modules[0].quiz == saved_quiz, "Review and pronunciation must never alter answers or pay points again.")
	await capture("test-review-child")
	settings.set_option("child_mode", false)
	await frames()
	check(browser._review_cards[0].get_child(0).get_child(0).get_child(1).text == "Послухати", "Review actions must also restore adult captions live.")
	await capture("test-review-adult")
	settings.set_option("child_mode", true)
	var scroll: ScrollContainer = browser._content.get_parent()
	scroll.scroll_vertical = 10000
	await frames()
	await capture("test-review-bottom")
	root.size = Vector2i(1536, 864)
	await frames()
	check(centered_half(browser._review_cards[0]), "Review cards must resize with the window.")
	root.size = Vector2i(1280, 720)
	browser.go_back()
	await frames()
	check(browser._screen == "result" and course.profile.wallet == saved_wallet, "Back from review must return to the summary without changing the wallet.")
	browser._show_course(0)
	browser._level_buttons[0].pressed.emit()
	await scene_changed
	var game = current_scene
	await frames(25)
	check(not game.hud._timer_caption.visible and game.hud._score_caption.text == "★" and not game.hud._word_errors.visible, "Child HUD must omit redundant timer, module and per-word error captions.")
	for button in [game.hud._repeat_button, game.get_node("MobileControls/RunButton"), game.get_node("MobileControls/JumpButton"), game.get_node("MobileControls/ScentButton"), game.get_node("PauseMenu")._menu_button]:
		check(not button.text.is_empty() and button.icon != null, "All in-game actions must show both captions and icons in child mode.")
	check(game.hud._score_panel.size.x == game.hud._clock_panel.size.x, "Score and timer cards must have matching widths.")
	check(absf(game.hud._score_panel.get_global_rect().position.y - game.hud._stats_panel.get_global_rect().end.y - 16) < 1, "HUD card spacing must use the actual content height and keep a 16-pixel gap.")
	check(absf(game.hud._score_panel.get_global_rect().end.y - game.hud._clock_panel.get_global_rect().end.y) < 1, "Child side cards must share an aligned bottom edge.")
	await capture("game-child")
	game.get_node("PauseMenu").set_paused(true)
	await frames()
	await capture("pause-child")
	game.get_node("PauseMenu").set_paused(false)
	settings.set_option("child_mode", false)
	await frames()
	check(game.hud._timer_caption.visible and game.hud._score_caption.text == "★  Модуль" and game.hud._word_errors.visible, "Adult HUD must keep its explanatory captions.")
	check(game.get_node("MobileControls/RunButton").text == "Біг" and game.get_node("MobileControls/JumpButton").text == "Стрибок", "Adult action captions must be restored live.")
	check(game.hud._repeat_button.icon == null and game.get_node("MobileControls/ScentButton").icon_alignment == HORIZONTAL_ALIGNMENT_LEFT, "Adult text must not overlap a centered icon.")
	await capture("game-adult")
	settings.set_option("child_mode", true)
	# A practice word must retain real result navigation and pronunciation.
	var finish_frames := 0
	while game.lesson.state == game.RULES.State.PLAYING and finish_frames < 200:
		finish_frames += 1
		for pickup in game.get_node("Letters").get_children():
			if pickup.active and pickup.glyph == game.lesson.expected_letter():
				game._on_letter_touched(pickup)
				break
		await frames(2)
	await frames(30)
	while game.celebration.active:
		await physics_frame
	check(game.hud._next_button.text == "До рівнів" and game.hud._next_button.icon != null, "Child results must retain their correct action and icon.")
	await capture("word-result-child")
	# Let completion callbacks settle before destroying a native rendered scene.
	var audio = root.get_node("GameAudio")
	await frames(ceili((audio.COMPLETE.get_length() + 0.15) * 60))
	for player in audio.get_children():
		if player is AudioStreamPlayer: player.stop()
	game.free()
	current_scene = null
	await frames(5)
	print("UI LAYOUT TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
