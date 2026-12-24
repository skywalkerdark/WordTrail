extends Control
## The course browser also owns the resumable ten-question module test.
signal closed
signal level_requested
const UI = preload("res://scripts/ui/menu_theme.gd")
const BANK = preload("res://data/words/romanian_bank.gd")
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
	_back.custom_minimum_size = Vector2(150, 56)
	header.add_child(_back)
	_back.pressed.connect(go_back)
	_status = UI.label("", 20, Color("bed7c0"))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)
	UI.balance_scrollbar(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 14)
	scroll.add_child(_content)
	CourseProgress.save_failed.connect(func(_error):
		if visible: _status.text = "Не вдалося зберегти прогрес. Перевір вільне місце."
	)
	hide()


func open(module: int = -1, reset_only: bool = false) -> void:
	_starting = false
	_reset_only = reset_only
	_module = module
	_feedback = {}
	show()
	if reset_only: _show_modules()
	elif module >= 0 and CourseProgress.unlocked(module): _show_levels(module)
	else: _show_language()
	_back.grab_focus()


func _clear(title: String, status: String) -> void:
	_title.text = title
	_status.text = status
	_status.add_theme_color_override("font_color", Color("bed7c0"))
	_level_buttons.clear()
	_module_buttons.clear()
	_answer_buttons.clear()
	_quiz_button = null
	_review_button = null
	_review_cards.clear()
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()


func _button(parent: Node, caption: String, action: Callable, primary: bool = false, icon_name: String = "") -> Button:
	var button := UI.button(caption, primary, icon_name)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	if parent == _content: UI.center_half_width(button, true)
	elif parent is VBoxContainer: UI.center_half_width(button)
	return button


func _show_language() -> void:
	_screen = "language"
	_clear("Що будемо вивчати?", "10 модулів · 100 слів · Від перших слів до складного правопису")
	_button(_content, "Румунська мова", _show_modules, true)


func _show_modules() -> void:
	_screen = "modules"
	_clear("Скидання прогресу" if _reset_only else "Румунська мова · Модулі", "Рахунок: %s ★" % CourseProgress.money(CourseProgress.profile.wallet))
	if _reset_only:
		_button(_content, "Скинути весь прогрес і рахунок", func():
			_confirm("Очистити всі рівні, тести, рекорди та рахунок?", func(): CourseProgress.reset_all(); _show_modules())
		, false, "reset")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	_content.add_child(grid)
	for i in range(10):
		var record: Dictionary = CourseProgress.profile.modules[i]
		var status := "%d / 10 слів" % record.scores.size()
		if record.finished: status = "Завершено · рекорд %s ★" % CourseProgress.money(record.best_paid)
		elif not CourseProgress.unlocked(i): status = "Пройди попередній модуль"
		var caption := "%d. %s\n%s" % [i + 1, BANK.MODULES[i].title, status]
		var button := _button(grid, caption, func():
			if _reset_only:
				_confirm("Скинути проходження модуля %d? Рахунок і рекорд виплат залишаться." % (i + 1), func(): CourseProgress.restart_module(i); _show_modules())
			else: _show_levels(i)
		)
		button.custom_minimum_size.y = 86
		button.add_theme_font_size_override("font_size", 21)
		button.disabled = not CourseProgress.unlocked(i)
		_module_buttons.append(button)


func _show_levels(index: int) -> void:
	_module = index
	_screen = "levels"
	CourseProgress.browser_module = index
	var record: Dictionary = CourseProgress.profile.modules[index]
	var time := ceili(BANK.time_limit(index))
	_clear("%d. %s" % [index + 1, BANK.MODULES[index].title], "%s\nЧас на слово: %d:%02d · Максимум: %s ★ · Очки модуля: %s ★" % [BANK.MODULES[index].description, time / 60, time % 60, CourseProgress.money(roundi(BANK.max_points(index) * 100)), CourseProgress.money(CourseProgress.module_total(index))])
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_content.add_child(grid)
	for slot in range(10):
		var id: String = record.order[slot]
		var entry: Dictionary = BANK.entry(id)
		var done: bool = record.scores.has(id)
		var label := "%d. %s\n%s" % [slot + 1, entry.prompt, ("✓ %s ★" % CourseProgress.money(record.scores[id])) if done else "Зібрати слово"]
		var button := _button(grid, label, func(): _choose_level(slot))
		button.custom_minimum_size = Vector2(0, 114)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 18)
		button.disabled = not CourseProgress.can_start(index, slot)
		_level_buttons.append(button)
	if CourseProgress.completed_count(index) == 10:
		_quiz_button = _button(_content, "Результат модуля" if record.finished else "Фінальний тест · 10 запитань", _open_quiz, true, "review" if record.finished else "quiz")
	var note := UI.label("Тренування слів не змінює рахунок. Для нового результату пройди модуль ще раз." if record.finished else "Повтор рівня замінить його попередні очки. Виплата — після фінального тесту.", 19, Color("bed7c0"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(note)
	_button(_content, "Пройти модуль заново", func(): _confirm("Почати модуль спочатку? Його рівні та тест буде очищено. Рахунок і рекорд виплат залишаться.", func(): CourseProgress.restart_module(index); _show_levels(index)), false, "restart")


func _choose_level(slot: int) -> void:
	if _starting: return
	var record: Dictionary = CourseProgress.profile.modules[_module]
	var id: String = record.order[slot]
	# Continuing a saved attempt must never deduct its previous reward again.
	if record.active_slot == slot and GameProgress.has_save() and GameProgress._latest.lesson.get("course", {}) == CourseProgress.context(_module):
		if GameProgress._latest.lesson.state == 0:
			_confirm("Продовжити збережений пошук цього слова?", func():
				if _starting: return
				_starting = true
				CourseProgress.selection = CourseProgress.context(_module)
				GameProgress.prepare_resume()
				level_requested.emit()
			)
			return
	var start := func():
		if _starting: return
		if CourseProgress.start_level(_module, slot):
			_starting = true
			level_requested.emit()
	if record.scores.has(id) and not record.finished:
		_confirm("Повторити рівень? Попередні %s ★ буде знято з очок модуля, а нагороду розраховано заново." % CourseProgress.money(record.scores[id]), start)
	else: start.call()


func _open_quiz() -> void:
	if CourseProgress.begin_quiz(_module): _show_quiz()


func _show_quiz() -> void:
	_screen = "quiz"
	var quiz: Dictionary = CourseProgress.profile.modules[_module].quiz
	if quiz.settled:
		_show_quiz_result()
		return
	var number: int = quiz.answers.size()
	var entry: Dictionary = BANK.entry(quiz.order[number])
	_clear("Фінальний тест · %d / 10" % (number + 1), "Обери правильний переклад. Озвучування доступне після відповіді.")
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
	if number >= 10: return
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
	_clear("Модуль завершено!", "Правильних відповідей: %d / 10" % quiz.correct)
	var summary := UI.label("Слова: %s ★ × %.1f = %s ★\nНа рахунок додано: +%s ★\nРахунок: %s ★" % [CourseProgress.money(CourseProgress.module_total(_module)), BANK.test_multiplier(quiz.correct), CourseProgress.money(quiz.award), CourseProgress.money(quiz.paid), CourseProgress.money(CourseProgress.profile.wallet)], 30, UI.GOLD)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(summary)
	var explanation := UI.label("Повторне проходження приносить лише різницю з найкращою попередньою виплатою.", 19)
	explanation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(explanation)
	_review_button = _button(_content, "Переглянути всі відповіді", _show_quiz_review, false, "review")
	_button(_content, "До модулів", _show_modules, true, "modules")
	_button(_content, "До рівнів і тренування", _show_levels.bind(_module), false, "back")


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


func _confirm(caption: String, action: Callable) -> void:
	if is_instance_valid(_confirmation): return
	_confirm_action = action
	_confirmation = ColorRect.new()
	_confirmation.color = Color(0.02, 0.06, 0.05, 0.95)
	add_child(_confirmation)
	_confirmation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_confirmation.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 650
	panel.add_theme_stylebox_override("panel", UI.style(Color("193f39"), UI.GOLD, 24))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	var text := UI.label(caption, 25)
	text.custom_minimum_size.x = 600
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(text)
	_button(column, "Так, продовжити", func():
		var callback := _confirm_action
		_dismiss_confirmation()
		callback.call()
	, true, "check")
	_button(column, "Скасувати", _dismiss_confirmation, false, "close").grab_focus()


func _dismiss_confirmation() -> void:
	if is_instance_valid(_confirmation):
		remove_child(_confirmation)
		_confirmation.queue_free()
	_confirmation = null
	_confirm_action = Callable()
	_back.grab_focus()


func go_back() -> void:
	GameAudio.stop_word()
	if is_instance_valid(_confirmation):
		_dismiss_confirmation()
	elif _screen == "review": _show_quiz_result()
	elif _screen in ["levels", "result"]: _show_modules()
	elif _screen == "quiz": _show_levels(_module)
	elif _screen == "modules" and not _reset_only: _show_language()
	else:
		hide()
		closed.emit()


func _exit_tree() -> void:
	# A confirmation callback may capture this browser; release it on teardown.
	_confirm_action = Callable()
