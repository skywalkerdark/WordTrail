extends Control
const CONTENT_BANK = preload("res://data/words/course_bank.gd")
## The course browser also owns the resumable ten-question module test.
signal closed
signal level_requested
const UI = preload("res://scripts/ui/menu_theme.gd")
const BANK = preload("res://data/words/course_bank.gd")
const SHELF = preload("res://scripts/ui/course/course_shelf.gd")
const LOADER = preload("res://scripts/ui/course/course_loading.gd")
const CATALOG_ROW = preload("res://scripts/ui/course/course_catalog_row.gd")
const BONUS_INVITATION = preload("res://scripts/ui/course/bonus_invitation.gd")
var _server_loading := false
var _catalog_refreshing := false
var _removing_course := false
var _server_token := 0
var _loading: ColorRect
var _course_loading := false
var _loading_layout_frames := -1
var _shelf: ScrollContainer
var _scroll: ScrollContainer
var _content: VBoxContainer
var _title: Label
var _status: Label
var _back: Button
var _screen := "language"
var _module := -1
var _reset_only := false
var _confirmation: Control
var _confirm_action: Callable
var _feedback := {}
var _starting := false
var _level_buttons: Array[Button] = []
var _module_buttons: Array[Button] = []
var _answer_buttons: Array[Button] = []
var _quiz_button: Button
var _review_button: Button
var _bonus_invitation: PanelContainer
var _review_cards: Array[PanelContainer] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.09, 0.08, 0.94)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 24)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	_title = UI.label("Румунська мова", 34, UI.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_back = UI.button("Назад", false, "back")
	_back.custom_minimum_size = Vector2(190, 56)
	header.add_child(_back)
	_back.pressed.connect(go_back)
	_status = UI.label("", 20, Color("bed7c0"))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_status)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)
	UI.balance_scrollbar(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 14)
	scroll.add_child(_content)
	_shelf = SHELF.new()
	layout.add_child(_shelf)
	_shelf.hide()
	_shelf.module_selected.connect(_select_module)
	_shelf.level_requested.connect(func(module, slot):
		_select_module(module)
		_choose_level(slot)
	)
	_shelf.bonus_requested.connect(func(module):
		_select_module(module)
		_choose_bonus()
	)
	_shelf.quiz_requested.connect(func(module):
		_select_module(module)
		_open_quiz()
	)
	_shelf.restart_requested.connect(_restart_module)
	_shelf.population_finished.connect(_on_course_built)
	_loading = LOADER.new()
	add_child(_loading)
	_shelf.population_progress.connect(func(completed, total):
		if _course_loading:
			_loading.set_progress(completed, total)
			if SceneLoader.active: SceneLoader.set_detail("Готуємо слова: %d / %d" % [completed, total])
	)
	visibility_changed.connect(func():
		if not visible: _cancel_loading()
	)
	CourseProgress.save_failed.connect(func(_error):
		if visible: _status.text = "Не вдалося зберегти прогрес. Перевір вільне місце."
	)
	hide()
	set_process(false)


func open(module: int = -1, reset_only: bool = false) -> void:
	_starting = false
	_reset_only = reset_only
	_module = module
	if CONTENT_BANK.service().enabled and CONTENT_BANK.service().installed(CONTENT_BANK.service().active_id).is_empty():
		module = -1
		_module = -1
	_feedback = {}
	show()
	if reset_only: _show_modules()
	elif module >= 0 and CourseProgress.unlocked(module): _load_course(module)
	else: _show_language()
	_back.grab_focus()


func _clear(title: String, status: String) -> void:
	_content.size_flags_vertical = Control.SIZE_FILL
	_content.alignment = BoxContainer.ALIGNMENT_BEGIN
	_content.add_theme_constant_override("separation", 14)
	_cancel_loading()
	_shelf.hide()
	_scroll.show()
	_scroll.scroll_vertical = 0
	_title.text = title
	_status.text = status
	_status.add_theme_color_override("font_color", Color("bed7c0"))
	_level_buttons.clear()
	_module_buttons.clear()
	_answer_buttons.clear()
	_quiz_button = null
	_review_button = null
	_bonus_invitation = null
	_review_cards.clear()
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()


func _button(parent: Node, caption: String, action: Callable, primary: bool = false, icon_name: String = "") -> Button:
	var button := UI.button(caption, primary, icon_name)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	if parent == _content and _reset_only:
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.custom_minimum_size.x = 520
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
	elif parent == _content: UI.center_half_width(button, true)
	elif parent is VBoxContainer: UI.center_half_width(button)
	return button


func _show_language() -> void:
	if CONTENT_BANK.service().enabled:
		_show_server_courses()
		return
	_screen = "language"
	_clear("Що будемо вивчати?", "10 модулів · 100 слів · Від перших слів до складного правопису")
	var language := _button(_content, "Румунська мова", _load_course.bind(maxi(0, _module)), true, "romania")
	# Flags retain their own colors instead of the monochrome action-icon tint.
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		language.add_theme_color_override("icon_" + state + "_color", Color.WHITE)


func _show_modules() -> void:
	if not _reset_only:
		_load_course(maxi(0, _module))
		return
	_screen = "modules"
	_clear("Скидання прогресу", "Рахунок: %s ★" % CourseProgress.money(CourseProgress.profile.wallet))
	var reset_all_button := _button(_content, "Скинути весь прогрес і рахунок", func():
		_confirm("Очистити всі рівні, тести, рекорди та рахунок?\nКуплені друзі також будуть видалені.", func(): CourseProgress.reset_all(); _show_modules())
	, false, "reset")
	reset_all_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	reset_all_button.add_theme_font_size_override("font_size", 22)
	var grid := GridContainer.new()
	grid.columns = 2 if size.x >= 960 else 1
	grid.resized.connect(func(): grid.columns = 2 if size.x >= 960 else 1)
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	_content.add_child(grid)
	for i in range(BANK.MODULES.size()):
		var record: Dictionary = CourseProgress.profile.modules[i]
		var status := "%d / %d слів" % [record.scores.size(), BANK.word_count(i)]
		if record.finished: status = "Завершено · рекорд %s ★" % CourseProgress.money(record.best_paid)
		elif not CourseProgress.unlocked(i): status = "Пройди попередній модуль"
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 6)
		grid.add_child(cell)
		var button := UI.button("%d. %s" % [i + 1, BANK.MODULES[i].title], false, "reset")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
		button.custom_minimum_size.y = 58
		button.add_theme_font_size_override("font_size", 21)
		button.disabled = not CourseProgress.unlocked(i)
		cell.add_child(button)
		button.pressed.connect(func():
			_confirm("Скинути проходження модуля %d? Рахунок і рекорд виплат залишаться." % (i + 1), func(): CourseProgress.restart_module(i); _show_modules())
		)
		var detail := UI.label(status, 18, Color("bfd5c0"))
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(detail)
		_module_buttons.append(button)


func _prepare_course(index: int) -> void:
	_module = clampi(index, 0, BANK.MODULES.size() - 1)
	_clear((str(CONTENT_BANK.service().active.course.title) if BANK.remote() else "Румунська мова") + " · Слова", "Рахунок: %s ★ · Гортай модулі ↕ та слова ↔" % CourseProgress.money(CourseProgress.profile.wallet))
	_scroll.hide()
	_shelf.selected_module = _module
	_shelf.show()


func _show_course(index: int = 0) -> void:
	_prepare_course(index)
	_screen = "course"
	_shelf.populate(_module)
	_select_module(_module)


func _load_course(index: int = 0) -> void:
	if _course_loading: return
	if CONTENT_BANK.service().required_update_pending(CONTENT_BANK.service().active_id):
		_show_server_courses()
		return
	_prepare_course(index)
	_screen = "loading"
	_course_loading = true
	_loading_layout_frames = -1
	_back.disabled = true
	_shelf.set_process_input(false)
	_loading.set_network(false)
	_loading.set_progress(0, _shelf._total_tiles())
	_loading.show()
	_loading.grab_focus()
	set_process(true)
	# Wait for the first painted loader, then let the shelf build on later frames.
	if DisplayServer.get_name() == "headless":
		get_tree().process_frame.connect(_on_loader_painted, CONNECT_ONE_SHOT)
	else:
		RenderingServer.frame_post_draw.connect(_on_loader_painted, CONNECT_ONE_SHOT)


func _on_loader_painted() -> void:
	if _course_loading and visible:
		_shelf.start_population(_module)


func _on_course_built() -> void:
	if _course_loading: _loading_layout_frames = 3


func _process(_delta: float) -> void:
	if not _course_loading or _loading_layout_frames < 0: return
	_loading_layout_frames -= 1
	if _loading_layout_frames > 0: return
	_select_module(_module)
	_screen = "course"
	_course_loading = false
	_loading.hide()
	_back.disabled = false
	_shelf.set_process_input(true)
	_back.grab_focus()
	set_process(false)


func _cancel_loading() -> void:
	if _server_loading or _catalog_refreshing:
		_server_token += 1
		CONTENT_BANK.service().cancel()
		_server_loading = false
		_catalog_refreshing = false
	_course_loading = false
	_loading_layout_frames = -1
	set_process(false)
	if RenderingServer.frame_post_draw.is_connected(_on_loader_painted):
		RenderingServer.frame_post_draw.disconnect(_on_loader_painted)
	if is_inside_tree() and get_tree().process_frame.is_connected(_on_loader_painted):
		get_tree().process_frame.disconnect(_on_loader_painted)
	if is_instance_valid(_loading): _loading.hide()
	if is_instance_valid(_back): _back.disabled = false
	if is_instance_valid(_shelf):
		_shelf.cancel_population()
		_shelf.set_process_input(true)


func _select_module(index: int) -> void:
	_module = index
	CourseProgress.browser_module = index
	if index < _shelf.rows.size():
		_level_buttons.assign(_shelf.rows[index].level_buttons)
		_quiz_button = _shelf.rows[index].quiz_button


func _restart_module(index: int) -> void:
	if _course_loading or not CourseProgress.unlocked(index): return
	_confirm("Почати модуль спочатку? Його рівні та тест буде очищено. Рахунок і рекорд виплат залишаться.", func():
		CourseProgress.restart_module(index)
		_load_course(index)
	)


func _choose_level(slot: int) -> void:
	if _course_loading or _starting or not CourseProgress.can_start(_module, slot): return
	var record: Dictionary = CourseProgress.profile.modules[_module]
	var id: String = record.order[slot]
	var start := func():
		if _starting: return
		if CourseProgress.start_level(_module, slot):
			_starting = true
			level_requested.emit()
	# Continuing preserves the attempt; starting over uses the normal fresh-run path.
	if not CourseProgress.context(_module).get("bonus",false) and record.active_slot == slot and GameProgress.has_save() and GameProgress._latest.lesson.get("course", {}) == CourseProgress.context(_module):
		if GameProgress._latest.lesson.state == 0:
			_confirm("Продовжити збережений пошук цього слова?", func():
				if _starting: return
				_starting = true
				CourseProgress.selection = CourseProgress.context(_module)
				GameProgress.prepare_resume()
				level_requested.emit()
			, start)
			return
	if record.scores.has(id) and not record.finished:
		_confirm("Повторити рівень? Попередні %s ★ буде знято з очок модуля, а нагороду розраховано заново." % CourseProgress.money(record.scores[id]), start)
	else: start.call()



func _choose_bonus() -> void:
	if _course_loading or _starting or not CourseProgress.can_start_bonus(_module): return
	var start := func():
		if _starting: return
		if CourseProgress.start_bonus(_module):
			_starting = true
			level_requested.emit()
	var context: Dictionary = CourseProgress.context(_module)
	if context.get("bonus",false) and GameProgress.has_save() and GameProgress._latest.lesson.get("course",{}) == context and GameProgress._latest.lesson.state in [0,1]:
		_confirm("Продовжити збережені бонусні речення?",func():
			if _starting: return
			_starting = true
			CourseProgress.selection = context
			GameProgress.prepare_resume()
			level_requested.emit()
		,start)
	else: start.call()


func _open_quiz() -> void:
	if _course_loading: return
	if CourseProgress.begin_quiz(_module): _show_quiz()


func _show_quiz() -> void:
	_screen = "quiz"
	var quiz: Dictionary = CourseProgress.profile.modules[_module].quiz
	if quiz.settled:
		_show_quiz_result()
		return
	var number: int = quiz.answers.size()
	var entry: Dictionary = BANK.entry(quiz.order[number])
	_clear("Фінальний тест · %d / %d" % [number + 1, BANK.word_count(_module)], "Обери правильний переклад. Озвучування доступне після відповіді.")
	var prompt := UI.label(entry.prompt, 42, UI.GOLD)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(prompt)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	_content.add_child(grid)
	for id in quiz.choices[number]:
		var button := _button(grid, BANK.entry(id).answer, func(): _answer(id))
		button.custom_minimum_size.y = 90
		_answer_buttons.append(button)
	_feedback = {}


func _answer(id: String) -> void:
	if not _feedback.is_empty(): return
	var quiz: Dictionary = CourseProgress.profile.modules[_module].quiz
	var number: int = quiz.answers.size()
	if number >= BANK.word_count(_module): return
	var correct_id: String = quiz.order[number]
	if not CourseProgress.answer_quiz(_module, id): return
	_feedback = {"correct": correct_id, "chosen": id}
	for i in range(_answer_buttons.size()):
		var button := _answer_buttons[i]
		button.disabled = true
		var option: String = quiz.choices[number][i]
		if option == correct_id:
			_highlight_answer(button, true)
		elif option == id:
			_highlight_answer(button, false)
	var entry: Dictionary = BANK.entry(correct_id)
	_status.text = "%s\n%s → %s" % ["✓ Правильно!" if id == correct_id else "✕ Не зовсім. Правильна відповідь:", entry.prompt, entry.answer]
	_status.add_theme_color_override("font_color", Color("bdf3cf") if id == correct_id else Color("ffc1b0"))
	_button(_content, "Послухати правильне слово", func(): GameAudio.play_word(correct_id, false), false, "speaker")
	_button(_content, "Результат" if quiz.settled else "Наступне запитання", _show_quiz, true, "review" if quiz.settled else "next").grab_focus()


func _highlight_answer(button: Button, correct: bool) -> void:
	var background := Color("235f46") if correct else Color("6a3439")
	var border := Color("8df1ae") if correct else Color("ffac96")
	button.add_theme_stylebox_override("disabled", UI.style(background, border, 18))
	button.add_theme_color_override("font_disabled_color", Color("efffe7") if correct else Color("fff0e8"))
	button.text = ("✓ " if correct else "✕ ") + button.text


func _show_quiz_result() -> void:
	_screen = "result"
	var quiz: Dictionary = CourseProgress.profile.modules[_module].quiz
	_clear("Модуль завершено!", "Правильних відповідей: %d / %d" % [quiz.correct, BANK.word_count(_module)])
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	var compact := get_viewport_rect().size.y < 650
	_content.add_theme_constant_override("separation", 6 if compact else 8)
	if CourseProgress.can_start_bonus(_module):
		_bonus_invitation = BONUS_INVITATION.new()
		_content.add_child(_bonus_invitation)
		UI.center_half_width(_bonus_invitation, true)
		_bonus_invitation.configure(_module, compact)
		_bonus_invitation.requested.connect(_choose_bonus)
	var summary := UI.label("За модуль: %s ★ × %.1f = %s ★\nНа рахунок: +%s ★ · Разом: %s ★" % [CourseProgress.money(CourseProgress.module_total(_module)), BANK.test_multiplier(quiz.correct, BANK.word_count(_module)), CourseProgress.money(quiz.award), CourseProgress.money(quiz.paid), CourseProgress.money(CourseProgress.profile.wallet)], 20 if compact else 24, UI.GOLD)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(summary)
	var explanation := UI.label("Повтор модуля додає лише різницю з попереднім рекордом.", 16 if compact else 18)
	explanation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(explanation)
	var actions := HBoxContainer.new()
	actions.name = "ResultActions"
	actions.add_theme_constant_override("separation", 12)
	_content.add_child(actions)
	UI.center_half_width(actions, true)
	_review_button = _result_button(actions, "Відповіді тесту", _show_quiz_review, "review", compact)
	_result_button(actions, "До рівнів", _load_course.bind(_module), "modules", compact)
	if _bonus_invitation != null: _bonus_invitation._action.grab_focus()


func _result_button(parent: HBoxContainer, caption: String, action: Callable, icon_name: String, compact: bool) -> Button:
	var button := UI.button(caption, false, icon_name)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 48 if compact else 56
	button.add_theme_font_size_override("font_size", 20 if compact else 22)
	button.add_theme_constant_override("icon_max_width", 30)
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	UI.apply_button(button, false, 18, Vector2(12, 8))
	parent.add_child(button)
	button.pressed.connect(action)
	return button


func _show_quiz_review() -> void:
	var quiz: Dictionary = CourseProgress.profile.modules[_module].quiz
	# Only completed tests may reveal answers. This view never mutates progress.
	if not quiz.get("settled", false): return
	_clear("Твої відповіді · Модуль %d" % (_module + 1), "Правильних відповідей: %d / %d" % [quiz.correct, quiz.answers.size()])
	_screen = "review"
	for i in range(quiz.answers.size()):
		var entry: Dictionary = BANK.entry(quiz.order[i])
		var chosen: Dictionary = BANK.entry(quiz.answers[i])
		var correct: bool = quiz.order[i] == quiz.answers[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.style(Color("193f39"), Color("8df1ae") if correct else Color("ffac96"), 18))
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		card.set_meta("question_id", entry.id)
		card.set_meta("chosen_id", chosen.id)
		_content.add_child(card)
		UI.center_half_width(card, true)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 12)
		card.add_child(column)
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 16)
		column.add_child(heading)
		var question := UI.label("%02d. %s" % [i + 1, entry.prompt], 26, UI.GOLD)
		question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		question.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heading.add_child(question)
		var listen := UI.button("Послухати", false, "speaker")
		listen.custom_minimum_size = Vector2(232, 56)
		listen.pressed.connect(func(): GameAudio.play_word(entry.id, false))
		heading.add_child(listen)
		var selected := UI.label("%s Твоя відповідь: %s" % ["✓" if correct else "✕", chosen.answer], 23, Color("bdf3cf") if correct else Color("ffc1b0"))
		selected.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(selected)
		var answer := UI.label("Правильна відповідь: %s" % entry.answer, 22, Color("bdf3cf"))
		answer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(answer)
		_review_cards.append(card)
	_button(_content, "До результату", _show_quiz_result, true, "back")


func _confirm(caption: String, action: Callable, restart_action: Callable = Callable(), accept_caption: String = "Так, продовжити", accept_icon: String = "check") -> void:
	if is_instance_valid(_confirmation): return
	_confirm_action = action
	_shelf.set_process_input(false)
	_confirmation = ColorRect.new()
	_confirmation.color = Color(0.02, 0.06, 0.05, 0.95)
	add_child(_confirmation)
	_confirmation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_confirmation.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = minf(650.0, size.x - 48.0)
	panel.add_theme_stylebox_override("panel", UI.style(Color("193f39"), UI.GOLD, 24))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	var text := UI.label(caption, 25)
	text.custom_minimum_size.x = panel.custom_minimum_size.x - 48.0
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(text)
	# Dialog actions need more room than the generic half-column buttons.
	var add_action := func(title: String, callback: Callable, primary: bool, icon_name: String) -> Button:
		var button := UI.button(title, primary, icon_name)
		button.custom_minimum_size.x = minf(460.0, text.custom_minimum_size.x)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
		column.add_child(button)
		button.pressed.connect(callback)
		return button
	add_action.call(accept_caption, func():
		var callback := _confirm_action
		_dismiss_confirmation()
		callback.call()
	, true, accept_icon)
	if restart_action.is_valid():
		add_action.call("Почати спочатку", func():
			_dismiss_confirmation()
			restart_action.call()
		, false, "restart")
	add_action.call("Скасувати", _dismiss_confirmation, false, "close").grab_focus()


func _dismiss_confirmation() -> void:
	if is_instance_valid(_confirmation):
		remove_child(_confirmation)
		_confirmation.queue_free()
	_confirmation = null
	_shelf.set_process_input(true)
	_confirm_action = Callable()
	_back.grab_focus()


func go_back() -> void:
	if _removing_course: return
	if _server_loading:
		_cancel_loading()
		_show_server_courses(false)
		return
	GameAudio.stop_word()
	if _course_loading:
		_show_language()
		_back.grab_focus()
		return
	if is_instance_valid(_confirmation):
		_dismiss_confirmation()
	elif _screen == "review": _show_quiz_result()
	elif _screen in ["result", "quiz"]: _load_course(_module)
	elif _screen == "course": _show_language()
	else:
		hide()
		closed.emit()


func _exit_tree() -> void:
	_cancel_loading()
	# A confirmation callback may capture this browser; release it on teardown.
	_confirm_action = Callable()


func wait_for_loading() -> void:
	while _course_loading: await get_tree().process_frame


func _show_server_courses(refresh: bool = true) -> void:
	_screen = "language"
	_clear("Що будемо вивчати?", "Обери курс. Після завантаження можна грати без інтернету.")
	_server_token += 1
	var token := _server_token
	var service = CONTENT_BANK.service()
	if refresh:
		service.catalog_checked = false
		service.available_revisions.clear()
	# Render immediately; a selected course waits for the in-flight metadata check.
	_render_server_courses()
	if refresh and not service.busy:
		_catalog_refreshing = true
		_status.text = "Перевіряємо курси та оновлення…"
		await service.refresh_catalog()
		if token != _server_token or not is_inside_tree() or not visible or _screen != "language": return
		_catalog_refreshing = false
		_render_server_courses()

func _render_server_courses() -> void:
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	var service = CONTENT_BANK.service()
	var items: Array = service.catalog.duplicate(true)
	var known := {}
	for item in items: known[item.id] = true
	for file in DirAccess.get_files_at(service.cache_dir.path_join("installed")):
		if not file.ends_with(".json"): continue
		var id := file.trim_suffix(".json")
		var saved: Dictionary = service.installed(id)
		if not known.has(id) and not saved.is_empty():
			items.append({"id": id, "title": saved.course.title, "target_language": saved.course.target_language})
	for item in items:
		var saved: Dictionary = service.installed(item.id)
		item.installed_revision = int(saved.get("revision", 0))
		item.required_update = service.required_update_pending(item.id)
	items.sort_custom(func(a: Dictionary, b: Dictionary):
		if (a.installed_revision > 0) != (b.installed_revision > 0): return a.installed_revision > 0
		return str(a.title).naturalnocasecmp_to(str(b.title)) < 0
	)
	_status.text = "Обери курс. Після завантаження можна грати без інтернету."
	if items.is_empty(): _status.text = "Курси поки недоступні. Перевір підключення до інтернету."
	for item in items:
		var id: String = item.id
		var ready: bool = item.installed_revision > 0
		if item.required_update: _status.text = "Потрібне обов’язкове оновлення курсу. Підключись до інтернету, щоб завантажити його."
		var row := CATALOG_ROW.new()
		var latest: int = service.available_revisions.get(id, 0) if service.catalog_checked else 0
		row.setup(item, ready, service.catalog_checked and known.has(id), latest, _open_cached_course.bind(id), _download_server_course.bind(id), _request_remove_course.bind(id))
		_content.add_child(row)


func _download_server_course(id: String) -> void:
	if _catalog_refreshing:
		_cancel_loading()
		while CONTENT_BANK.service().busy: await get_tree().process_frame
	if CONTENT_BANK.service().busy: return
	_clear("Завантаження курсу", "Усі доступні модулі завантажуються разом")
	_server_token += 1
	var token := _server_token
	_server_loading = true
	if not CONTENT_BANK.service().transfer_progress.is_connected(_server_progress): CONTENT_BANK.service().transfer_progress.connect(_server_progress)
	if not _loading.cancel_requested.is_connected(go_back): _loading.cancel_requested.connect(go_back)
	_loading.set_network(true)
	_loading.set_transfer(0, 1, "Перевіряємо курс…")
	_loading.show()
	await get_tree().process_frame
	var success: bool = await CONTENT_BANK.service().install_course(id)
	if token != _server_token or not is_inside_tree() or not visible: return
	_server_loading = false
	_loading.set_network(false)
	_loading.hide()
	if success and CourseProgress.select_server_course(id):
		_load_course(0)
	else:
		_show_server_courses(false)
		_status.text = CONTENT_BANK.service().last_error if not CONTENT_BANK.service().last_error.is_empty() else "Не вдалося відкрити курс. Спробуй ще раз."

func _server_progress(completed: int, total: int, message: String) -> void:
	if _server_loading and is_instance_valid(_loading): _loading.set_transfer(completed, total, message)


func _open_cached_course(id: String) -> void:
	var token := _server_token
	while _catalog_refreshing and token == _server_token: await get_tree().process_frame
	if token != _server_token or not visible or _screen != "language": return
	if CONTENT_BANK.service().required_update_pending(id):
		_render_server_courses()
		return
	if CourseProgress.select_server_course(id): _load_course(0)
	else: _download_server_course(id)


func _request_remove_course(id: String) -> void:
	var saved: Dictionary = CONTENT_BANK.service().installed(id)
	if saved.is_empty(): return
	# Pause the catalog check before opening a confirmation over the stable list.
	if _catalog_refreshing: _cancel_loading()
	_confirm("Видалити завантажений курс «%s»? Результати та очки збережуться. Курс можна буде завантажити знову." % saved.course.title, _remove_course.bind(id), Callable(), "Видалити", "delete")

func _remove_course(id: String) -> void:
	var service = CONTENT_BANK.service()
	while service.busy: await get_tree().process_frame
	GameAudio.stop_word()
	CourseProgress.flush()
	GameProgress.flush()
	_clear("Видаляємо курс…", "Результати та очки залишаються на пристрої.")
	_removing_course = true
	_back.disabled = true
	_loading.set_network(false)
	_loading.title.text = "Видаляємо курс…"
	_loading.detail.text = "Звільняємо місце на пристрої"
	_loading.show()
	await get_tree().process_frame
	var success: bool = await service.uninstall_course(id)
	if success and id == service.active_id:
		CourseProgress.browser_module = -1
		CourseProgress.open_quiz_on_return = false
	_removing_course = false
	_loading.hide()
	_back.disabled = false
	CourseProgress.changed.emit()
	_show_server_courses()
	if not success: _status.text = service.last_error if not service.last_error.is_empty() else "Не вдалося видалити курс. Спробуй ще раз."
