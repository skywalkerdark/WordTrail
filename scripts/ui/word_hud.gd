extends CanvasLayer
const CONTENT_BANK = preload("res://data/words/course_bank.gd")
const UI = preload("res://scripts/ui/menu_theme.gd")

signal modules_requested
signal next_word_requested
signal exit_requested
signal repeat_pronunciation_requested

var _collect_hint: Label
var _course := false
var _bonus := false
var _sentence_row: HBoxContainer
var _sentence_before: Label
var _sentence_after: Label
var _sentence_picture: TextureRect
var _timer_caption: Label
var _score_caption: Label
var _modules_button: Button
var _word_row: HBoxContainer
var _progress: Label
var _words_count: Label
var _errors: Label
var _word_errors: Label
var _notice: PanelContainer
var _notice_text: Label
var _notice_timer: Timer
var _result: ColorRect
var _result_title: Label
var _result_word: Label
var _result_original: Label
var _result_repeat: Button
var _result_summary: Label
var _next_button: Button
var _exit_button: Button
var _root: Control
var _score_value: Label
var _time_label: Label
var _clock_panel: PanelContainer
var _time_bar: ProgressBar
var _potential_points: Label
var _reward_layer: Control
var _reward_tween: Tween
var _displayed_score := 0
var _timer_second := -1
var _timer_points := -1
var _multiplier_label: Label
var _penalty_label: Label
var _reward_total := 0
var _reward_popup: PanelContainer
var _reward_amount: Label
var _reward_detail: Label
var _reward_style: StyleBoxFlat
var _reward_sparks: Array[Label] = []
var _shown_word := ""
var _translation := false
var _child_mode := true
var _word_panel: PanelContainer
var _prompt_title: Label
var _task_label: Label
var _repeat_button: Button
var _heading_balance: Control
var _stats_panel: PanelContainer
var _score_panel: PanelContainer


func _ready() -> void:
	layer = 10
	_build()


func _style(background: Color, border: Color, radius: int = 18) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	return box


func _label(text_value: String, size_value: int, color: Color = Color("f8eed5")) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", size_value)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _panel(parent: Control, preset: Control.LayoutPreset, offsets: Rect2) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	panel.offset_left = offsets.position.x
	panel.offset_top = offsets.position.y
	panel.offset_right = offsets.end.x
	panel.offset_bottom = offsets.end.y
	panel.add_theme_stylebox_override("panel", _style(Color(0.12, 0.24, 0.22, 0.94), Color("799b81")))
	return panel


func _pass_through(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in control.get_children():
		if child is Control:
			_pass_through(child)


func _build() -> void:
	var root := Control.new()
	_root = root
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stats := _panel(root, Control.PRESET_TOP_LEFT, Rect2(24, 20, 264, 139))
	_stats_panel = stats
	var stats_column := VBoxContainer.new()
	stats_column.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_column.add_theme_constant_override("separation", 4)
	stats.add_child(stats_column)
	stats_column.add_child(_label("WordTrail", 17, Color("c0d2b8")))
	_words_count = _label("", 22)
	stats_column.add_child(_words_count)
	_errors = _label("Помилки: 0", 22)
	stats_column.add_child(_errors)
	_word_errors = _label("У цьому слові: 0", 17, Color("c0d2b8"))
	stats_column.add_child(_word_errors)
	_pass_through(stats)
	var word_panel := _panel(root, Control.PRESET_CENTER_TOP, Rect2(-295, 20, 590, 164))
	var word_column := VBoxContainer.new()
	_word_panel = word_panel
	word_column.add_theme_constant_override("separation", 6)
	word_panel.add_child(word_column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	word_column.add_child(heading)
	_heading_balance = Control.new()
	_heading_balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(_heading_balance)
	_prompt_title = _label("Збери слово", 19, Color("c0d2b8"))
	_prompt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_prompt_title)
	_repeat_button = UI.button("Послухати", false, "speaker")
	_repeat_button.show_icon_with_text = false
	_repeat_button.custom_minimum_size = Vector2(140, 40)
	_repeat_button.add_theme_font_size_override("font_size", 18)
	UI.apply_button(_repeat_button, false, 12, Vector2(12, 6))
	_repeat_button.tooltip_text = "Повторити вимову" if CONTENT_BANK.service().enabled else "Повторити вимову румунською"
	_repeat_button.pressed.connect(func(): repeat_pronunciation_requested.emit())
	heading.add_child(_repeat_button)
	_repeat_button.focus_mode = Control.FOCUS_NONE
	_repeat_button.hide()
	_task_label = _label("Переклади та склади слово" if CONTENT_BANK.service().enabled else "Переклади на румунську мову та склади слово", 17, Color("c0d2b8"))
	_task_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	word_column.add_child(_task_label)
	_task_label.hide()
	_word_row = HBoxContainer.new()
	_word_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_word_row.add_theme_constant_override("separation", 6)
	word_column.add_child(_word_row)
	_sentence_row = HBoxContainer.new()
	_sentence_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_sentence_row.add_theme_constant_override("separation",8)
	word_column.add_child(_sentence_row)
	_sentence_before = _label("",25)
	_sentence_before.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sentence_before.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sentence_row.add_child(_sentence_before)
	_sentence_picture = TextureRect.new()
	_sentence_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sentence_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sentence_picture.custom_minimum_size = Vector2(64,64)
	_sentence_row.add_child(_sentence_picture)
	_sentence_after = _label("",25)
	_sentence_after.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sentence_after.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sentence_row.add_child(_sentence_after)
	_sentence_row.hide()
	_progress = _label("", 20)
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	word_column.add_child(_progress)
	_pass_through(word_panel)
	_repeat_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_build_score_and_timer(root)
	_notice = _panel(root, Control.PRESET_CENTER_TOP, Rect2(-340, 236, 680, 60))
	_notice_text = _label("", 23)
	_notice_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_child(_notice_text)
	_pass_through(_notice)
	_notice.hide()
	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.wait_time = 2.0
	_notice_timer.timeout.connect(func(): _notice.hide())
	add_child(_notice_timer)
	var hint := _label("Підійди до потрібної букви, щоб зібрати її", 20)
	_collect_hint = hint
	root.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -360
	hint.offset_right = 360
	hint.offset_top = -65
	hint.offset_bottom = -25
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_shadow_color", Color("213b31"))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 2)
	_build_result(root)
	_reward_layer = Control.new()
	root.add_child(_reward_layer)
	_reward_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reward_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_reward()


func _build_score_and_timer(root: Control) -> void:
	var score_panel := _panel(root, Control.PRESET_TOP_LEFT, Rect2(24, 180, 264, 83))
	_score_panel = score_panel
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	score_panel.add_child(row)
	_score_caption = _label("★  Очки", 25, Color("f5d89c"))
	row.add_child(_score_caption)
	_score_value = _label("0", 38, Color("ffe6a4"))
	_score_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_score_value)
	_pass_through(score_panel)
	var clock_panel := _panel(root, Control.PRESET_TOP_RIGHT, Rect2(-288, 102, 264, 194))
	_clock_panel = clock_panel
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	clock_panel.add_child(column)
	_timer_caption = _label("Час на букву", 18, Color("c0d2b8"))
	column.add_child(_timer_caption)
	_time_label = _label("5:00", 37, Color("aee9d0"))
	column.add_child(_time_label)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_bar = ProgressBar.new()
	_time_bar.custom_minimum_size.y = 10
	_time_bar.show_percentage = false
	for item in [["background", Color("132c29")], ["fill", Color("85d9b0")]]:
		var bar_style := _style(item[1], item[1], 5)
		bar_style.set_content_margin_all(0)
		bar_style.set_border_width_all(0)
		_time_bar.add_theme_stylebox_override(item[0], bar_style)
	column.add_child(_time_bar)
	_potential_points = _label("Нагорода зараз: +30", 16, Color("f5d89c"))
	column.add_child(_potential_points)
	_multiplier_label = _label("Множник: ×1,00", 16, Color("dbcbff"))
	column.add_child(_multiplier_label)
	_penalty_label = _label("Перше слово: без штрафів", 15, Color("aee9d0"))
	column.add_child(_penalty_label)
	for label in [_potential_points, _multiplier_label, _penalty_label]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pass_through(clock_panel)


func _build_result(root: Control) -> void:
	_result = ColorRect.new()
	_result.color = Color(0.04, 0.09, 0.08, 0.7)
	root.add_child(_result)
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.hide()
	var center := CenterContainer.new()
	_result.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	panel.add_theme_stylebox_override("panel", _style(Color("233f3c"), Color("d8c491"), 26))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	panel.add_child(column)
	_result_title = _label("Чудово!", 34, Color("f5d89c"))
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_title)
	_result_original = _label("", 25, Color("c8dcc5"))
	_result_original.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_original)
	_result_original.hide()
	_result_word = _label("", 42)
	_result_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_word)
	_result_summary = _label("", 23, Color("c8dcc5"))
	_result_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_summary)
	_result_repeat = _result_button("Послухати ще", "speaker")
	_result_repeat.custom_minimum_size.y = 52
	_result_repeat.add_theme_font_size_override("font_size", 21)
	column.add_child(_result_repeat)
	_result_repeat.pressed.connect(func(): repeat_pronunciation_requested.emit())
	_result_repeat.hide()
	_next_button = _result_button("Наступне слово", "next")
	column.add_child(_next_button)
	_next_button.pressed.connect(func(): next_word_requested.emit())
	_modules_button = _result_button("До рівнів", "modules")
	column.add_child(_modules_button)
	_modules_button.pressed.connect(func(): modules_requested.emit())
	_modules_button.hide()
	_exit_button = _result_button("Вийти з гри", "exit")
	column.add_child(_exit_button)
	_exit_button.pressed.connect(func(): exit_requested.emit())
	_exit_button.hide()


func _result_button(caption: String, action: String) -> Button:
	var button := UI.button(caption, false, action)
	# Keep result actions equally wide, with room for both the icon and caption.
	button.custom_minimum_size = Vector2(360, 68)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.add_theme_font_size_override("font_size", 25)
	UI.apply_button(button)
	return button


func update_lesson(lesson: Node) -> void:
	_collect_hint.visible = lesson.state == lesson.State.PLAYING
	_course = lesson.has_method("is_course") and lesson.is_course()
	_bonus = lesson.has_method("is_bonus") and lesson.is_bonus()
	_stats_panel.show()
	_word_row.visible = not _bonus
	_sentence_row.visible = _bonus
	_collect_hint.text = "Підійди до правильного слова, щоб доповнити речення" if _bonus else "Підійди до потрібної букви, щоб зібрати її"
	_score_caption.text = "★" if lesson.child_mode else "★  Модуль" if _course else "★  Очки"
	_timer_caption.text = "Час на слово" if _course else "Час на букву"
	_translation = lesson.is_translation_mode()
	_child_mode = lesson.child_mode
	_score_caption.add_theme_font_size_override("font_size", 25 if _child_mode else 22)
	_prompt_title.text = lesson.prompt_word if _translation else "Збери слово"
	_prompt_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_prompt_title.add_theme_font_size_override("font_size", 26 if _translation else 19)
	_repeat_button.visible = _translation
	_repeat_button.custom_minimum_size = Vector2(180 if _child_mode else 140, 48)
	_heading_balance.visible = _translation
	_heading_balance.custom_minimum_size.x = _repeat_button.custom_minimum_size.x
	_repeat_button.disabled = lesson.state != lesson.State.PLAYING
	_task_label.visible = _translation
	_word_panel.offset_bottom = 216.0 if _translation else 184.0
	_words_count.text = "Модуль %d · Рівень %d" % [lesson.course.module + 1, lesson.course.slot + 1] if _course else "Зібрано слів: %d / %d" % [lesson.completed_words.size(), lesson.word_count()]
	_errors.text = "Помилки: %d" % lesson.total_errors
	_word_errors.text = "У цьому слові: %d" % lesson.word_errors
	_word_errors.visible = not _child_mode
	_errors.add_theme_color_override("font_color", Color("ffc2af") if lesson.total_errors > 0 else Color("f8eed5"))
	if _reward_tween == null or not _reward_tween.is_running():
		_set_score(lesson.total_score)
	update_timer(lesson)
	if _bonus:
		_update_bonus(lesson)
		return
	if _shown_word != lesson.current_word:
		_shown_word = lesson.current_word
		for child in _word_row.get_children():
			_word_row.remove_child(child)
			child.queue_free()
		for glyph in _shown_word:
			var tile := PanelContainer.new()
			tile.custom_minimum_size = Vector2(minf(52.0, (550.0 - 6.0 * (_shown_word.length() - 1)) / _shown_word.length()), 58)
			var style := _style(Color("294d46"), Color("466b5b"), 10)
			style.content_margin_left = 3
			style.content_margin_right = 3
			style.content_margin_top = 3
			style.content_margin_bottom = 3
			tile.add_theme_stylebox_override("panel", style)
			var text := _label("?" if _translation else glyph, 34)
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tile.add_child(text)
			_word_row.add_child(tile)
			_pass_through(tile)
	for index in range(_word_row.get_child_count()):
		var collected: bool = index < lesson.letter_index
		var current: bool = index == lesson.letter_index
		var tile: PanelContainer = _word_row.get_child(index)
		var style: StyleBoxFlat = tile.get_theme_stylebox("panel")
		style.bg_color = Color("466b5b") if collected else Color("294d46")
		style.border_color = Color("d9bc77") if current else Color("7da88b") if collected else Color("466b5b")
		tile.get_child(0).text = lesson.current_word[index] if collected or not _translation else "?"
		tile.get_child(0).add_theme_color_override("font_color", Color("e2f3cd") if collected else Color("ffe2a2") if current else Color("b9caba"))
	if lesson.state == lesson.State.GAME_OVER:
		_progress.text = "Зібрано букв: %d / %d" % [lesson.letter_index, lesson.current_word.length()]
	elif lesson.expected_letter().is_empty():
		_progress.text = "Усі букви зібрано!"
	elif _translation:
		_progress.text = "Букви: %d / %d  ·  Слухай і шукай!" % [lesson.letter_index, lesson.current_word.length()]
	else:
		_progress.text = "Знайди «%s»  ·  Букви: %d / %d" % [lesson.expected_letter(), lesson.letter_index, lesson.current_word.length()]


func _update_bonus(lesson: Node) -> void:
	_repeat_button.tooltip_text = "Повторити все речення" if CONTENT_BANK.service().enabled else "Повторити все речення румунською"
	_prompt_title.add_theme_font_size_override("font_size",20)
	_prompt_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_heading_balance.hide()
	_task_label.text = "Доповни речення словом з картинки"
	_word_panel.offset_bottom = 264
	_notice.offset_top = 280
	_notice.offset_bottom = 340
	_words_count.text = "Модуль %d · Бонус" % (lesson.course.module+1)
	var parts: PackedStringArray = lesson.sentence().ro.split("{word}")
	for pair in [[_sentence_before,parts[0]],[_sentence_after,parts[1]]]:
		var label: Label = pair[0]
		label.text = pair[1]
		label.custom_minimum_size.x = minf(210,label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,25).x)
	_sentence_picture.texture = CONTENT_BANK.service().texture(lesson.speech_id) if not CONTENT_BANK.service().active.is_empty() else load("res://assets/illustrations/words/%s.svg" % lesson.speech_id)
	var compact := _root.size.x < 1160
	_stats_panel.visible = not compact
	_progress.text = "Речення: %d / %d · Помилки: %d" % [lesson.word_number,lesson.word_count(),lesson.total_errors] if compact else "Речення: %d / %d · Знайди ціле слово" % [lesson.word_number,lesson.word_count()]


func show_feedback(glyph: String, expected: String, correct: bool) -> void:
	_notice_text.text = "Так! Буква «%s»" % glyph if correct else "Ця буква не підходить. Послухай слово ще раз." if _translation else "Це «%s». Зараз шукаємо «%s»." % [glyph, expected]
	if _bonus: _notice_text.text = "Правильно!" if correct else "Це слово не підходить до картинки. Спробуй ще!"
	_notice_text.add_theme_color_override("font_color", Color("d7f0b6") if correct else Color("ffc2af"))
	_notice.show()
	_notice_timer.start()


func show_result(lesson: Node) -> void:
	_modules_button.visible = _course
	if _course:
		_show_course_result(lesson)
		return
	_notice.hide()
	_settle_reward()
	var lost: bool = lesson.state == lesson.State.GAME_OVER
	_result_original.text = lesson.prompt_word
	_result_original.visible = _translation and not lost
	_result_repeat.visible = _translation and not lost
	_result_title.text = "Гру завершено" if lost else "Усі %d слів зібрано!" % lesson.word_count() if lesson.state == lesson.State.SESSION_COMPLETE else "Чудово! Слово зібрано!"
	_result_word.text = lesson.prompt_word if lost and _translation else lesson.current_word
	_result_summary.text = "Очки за слово: %d  ·  Усього: %d\nЗібрано слів: %d / %d\nПомилок у слові: %d  ·  Усього: %d" % [lesson.word_score, lesson.total_score, lesson.completed_words.size(), lesson.word_count(), lesson.word_errors, lesson.total_errors]
	if lost:
		_result_summary.text = "Рахунок: %d\nОчки закінчилися. Спробуємо ще раз!\nЗібрано слів: %d / %d  ·  Помилок: %d" % [lesson.total_score, lesson.completed_words.size(), lesson.word_count(), lesson.total_errors]
	UI.set_action(_next_button, "Почати заново" if lost else "Грати ще" if lesson.state == lesson.State.SESSION_COMPLETE else "Наступне слово", "restart" if lost or lesson.state == lesson.State.SESSION_COMPLETE else "next")
	_exit_button.visible = lost or lesson.state == lesson.State.SESSION_COMPLETE
	_result.show()
	_next_button.grab_focus()


func _show_course_result(lesson: Node) -> void:
	_notice.hide()
	_settle_reward()
	_set_score(lesson.total_score)
	_result_title.text = "Чудово! Слово зібрано!"
	_result_original.text = lesson.prompt_word
	_result_original.show()
	_result_word.text = lesson.current_word
	_result_repeat.show()
	var earned := CourseProgress.money(lesson.word_score)
	_result_summary.text = ("★  +%s за слово\nУсього: %s ★\nПомилок: %d" if _child_mode else "★  +%s за слово\nОчки модуля: %s ★\nПомилок: %d") % [earned, CourseProgress.money(lesson.total_score), lesson.word_errors]
	if lesson.course.practice:
		_result_summary.text = "Тренування завершено!\nПомилок: %d · Рахунок залишається без змін" % lesson.word_errors
	UI.set_action(_next_button, "До рівнів" if lesson.course.practice else "Фінальний тест" if CourseProgress.completed_count(lesson.course.module) == CONTENT_BANK.word_count(lesson.course.module) else "Наступний рівень", "modules" if lesson.course.practice else "quiz" if CourseProgress.completed_count(lesson.course.module) == CONTENT_BANK.word_count(lesson.course.module) else "next")
	_modules_button.visible = not lesson.course.practice
	if lesson.is_bonus():
		var done: bool = lesson.state == lesson.State.SESSION_COMPLETE
		_result_title.get_parent().add_theme_constant_override("separation",10)
		_result_title.add_theme_font_size_override("font_size",30)
		_result_original.add_theme_font_size_override("font_size",22)
		_result_word.add_theme_font_size_override("font_size",30)
		_result_summary.add_theme_font_size_override("font_size",21)
		for label in [_result_title,_result_original,_result_word]:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.custom_minimum_size.x = 484
		_result_title.text = "Бонус пройдено!" if done else "Речення доповнено!"
		_result_word.text = lesson.sentence().ro.replace("{word}",lesson.current_word.to_lower())
		_result_word.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_result_summary.text = "Речень: %d / %d · Помилок: %d\nРахунок залишається без змін" % [lesson.word_number,lesson.word_count(),lesson.total_errors]
		var reward: String = CourseProgress.bonus_companion(lesson.course.module)
		if done and not reward.is_empty():
			var record: Dictionary = CourseProgress.profile.modules[lesson.course.module].bonus
			_result_summary.text += "\n%s: %s" % ["Новий друг" if record.get("reward_new",false) else "Твій друг",CourseProgress.COMPANIONS.entry(reward).name]
		UI.set_action(_result_repeat,"Послухати речення","speaker")
		UI.set_action(_next_button,"До рівнів" if done else "Наступне речення","modules" if done else "next")
		_modules_button.visible = not done

	_exit_button.hide()
	_result.show()
	_result_summary.modulate = Color(1, 1, 1, 0)
	var tween := create_tween()
	tween.tween_property(_result_summary, "modulate:a", 1.0, 0.5)
	_next_button.grab_focus()


func close_result() -> void:
	_result.hide()
	_notice.hide()
	_next_button.release_focus()


func focus_result() -> void:
	if _result.visible:
		_next_button.grab_focus()


func update_timer(lesson: Node) -> void:
	_child_mode = lesson.child_mode
	_clock_panel.visible = not _bonus
	_score_panel.visible = not _bonus
	_multiplier_label.visible = not _child_mode and not _course
	_penalty_label.visible = not _child_mode and not _course
	_timer_caption.visible = not _child_mode
	_score_caption.text = "★" if _child_mode else "★  Модуль" if _course else "★  Очки"
	_word_errors.visible = not _child_mode
	_stats_panel.offset_bottom = _stats_panel.offset_top + maxf(108.0 if _child_mode else 139.0, _stats_panel.get_combined_minimum_size().y)
	_score_panel.offset_top = _stats_panel.offset_bottom + 16.0
	_score_panel.offset_bottom = _score_panel.offset_top + 83.0
	_clock_panel.offset_bottom = _score_panel.offset_bottom if _child_mode else 252.0 if _course else 296.0
	var seconds := ceili(lesson.seconds_left)
	_time_bar.max_value = lesson.search_limit
	_time_bar.value = lesson.seconds_left
	_multiplier_label.text = "Множник: ×%s" % ("%.2f" % lesson.score_multiplier()).replace(".", ",")
	var penalty: int = lesson.next_penalty()
	_penalty_label.text = "Перше слово: без штрафів" if penalty == 0 else "Наступний штраф: −%d" % penalty
	_penalty_label.add_theme_color_override("font_color", Color("aee9d0") if penalty == 0 else Color("ffc2af"))
	var potential: int = lesson.available_points()
	if seconds == _timer_second and potential == _timer_points:
		return
	_timer_second = seconds
	_timer_points = potential
	_time_label.text = "%d:%02d" % [seconds / 60, seconds % 60]
	var urgent: bool = lesson.seconds_left <= minf(30.0, lesson.search_limit * 0.25)
	_time_label.add_theme_color_override("font_color", Color("ffac96") if urgent else Color("aee9d0"))
	var fill: StyleBoxFlat = _time_bar.get_theme_stylebox("fill")
	fill.bg_color = Color("ffac96") if urgent else Color("85d9b0")
	fill.border_color = fill.bg_color
	_potential_points.text = "За слово: +%s ★" % CourseProgress.money(potential) if _course else "Нагорода зараз: +%d" % potential


func show_timeout(glyph: String, penalty: int) -> void:
	_notice_text.text = "Час вийшов: −%d очок. Знову шукаємо «%s»." % [penalty, glyph] if penalty > 0 else "Час вийшов, але штрафу немає. Знову шукаємо «%s»." % glyph
	if _translation:
		_notice_text.text = "Час вийшов. Послухай слово й спробуй ще!"
	elif _child_mode:
		_notice_text.text = "Час вийшов. Спробуй знайти букву ще раз!"
	_notice_text.add_theme_color_override("font_color", Color("ffc2af"))
	_notice.show()
	_notice_timer.start()


func _set_score(value: int) -> void:
	_displayed_score = value
	_score_value.text = CourseProgress.money(value) if _course else str(value)
	_score_value.add_theme_font_size_override("font_size", clampi(44 - str(value).length() * 3, 20, 38))
	_score_value.add_theme_color_override("font_color", Color("ffc2af") if value < 0 else Color("ffe6a4"))


func _build_reward() -> void:
	_reward_popup = PanelContainer.new()
	_reward_style = _style(Color(0.13, 0.21, 0.26, 0.96), Color("ffda7c"), 22)
	_reward_popup.add_theme_stylebox_override("panel", _reward_style)
	_reward_popup.custom_minimum_size = Vector2(340, 95)
	var column := VBoxContainer.new()
	_reward_popup.add_child(column)
	_reward_amount = _label("", 36)
	_reward_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_reward_amount)
	_reward_detail = _label("", 17, Color("f2e9d1"))
	_reward_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reward_detail.custom_minimum_size.x = 300
	_reward_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_reward_detail)
	_pass_through(_reward_popup)
	for i in range(10):
		var spark := _label("★", 22, Color("ffda7c"))
		spark.add_theme_color_override("font_outline_color", Color("5c391c"))
		spark.add_theme_constant_override("outline_size", 3)
		_reward_layer.add_child(spark)
		_reward_sparks.append(spark)
	_reward_layer.add_child(_reward_popup)
	_reward_layer.hide()


func _start_reward(total: int, points: int, caption: String, headline: String = "") -> void:
	_reward_total = total
	if _reward_tween != null:
		_reward_tween.kill()
	_reward_tween = create_tween().set_parallel(true)
	var gold := Color("ffda7c") if points >= 0 else Color("ffac96")
	_reward_style.border_color = gold
	_reward_amount.text = headline if not headline.is_empty() else "★  +%d" % points if points >= 0 else "−%d очок" % absi(points)
	_reward_amount.add_theme_color_override("font_color", gold)
	_reward_detail.text = caption
	_reward_popup.position = Vector2(_root.size.x * 0.5 - 170.0, 280)
	_reward_popup.modulate = Color(1, 1, 1, 0)
	_reward_layer.show()
	_reward_tween.tween_property(_reward_popup, "modulate:a", 1.0, 0.15)
	_reward_tween.tween_property(_reward_popup, "position:y", 265.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_reward_tween.tween_property(_reward_popup, "modulate:a", 0.0, 0.3).set_delay(1.1)
	var target := _score_value.get_global_rect().get_center()
	for i in range(_reward_sparks.size()):
		var spark := _reward_sparks[i]
		spark.visible = i < mini(points, 10)
		spark.modulate = Color.WHITE
		if not spark.visible:
			continue
		spark.position = Vector2(_root.size.x * 0.5 - 80.0 + i * 16.0, 390 + sin(i * 1.7) * 20)
		_reward_tween.tween_property(spark, "position", target, 0.7).set_delay(0.2 + i * 0.035).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_reward_tween.tween_property(spark, "modulate:a", 0.0, 0.16).set_delay(0.75 + i * 0.035)
	_score_value.modulate = Color.WHITE
	_reward_tween.tween_method(_set_score, _displayed_score, total, 0.55).set_delay(0.4)
	_reward_tween.tween_property(_score_value, "modulate", gold.lightened(0.35), 0.2).set_delay(0.65)
	_reward_tween.tween_property(_score_value, "modulate", Color.WHITE, 0.35).set_delay(0.85)
	_reward_tween.tween_callback(func():
		_set_score(total)
		_reward_layer.hide()
	).set_delay(1.45)


func finish_score(total: int) -> void:
	_reward_total = total
	_settle_reward()
	_set_score(total)


func show_points(points: int, seconds_left: float, total: int, search_limit: float, multiplier: float) -> void:
	var seconds := floori(search_limit - seconds_left)
	var detail := "Пошук %d:%02d" % [seconds / 60, seconds % 60]
	if not _child_mode:
		detail += "  ·  ×%s" % ("%.2f" % multiplier).replace(".", ",")
	_start_reward(total, points, detail)


func show_penalty(amount: int, total: int, upcoming: int) -> void:
	if _child_mode:
		_start_reward(total, -amount, "У тебе все вийде!", "Спробуй ще" if amount == 0 else "")
	elif amount == 0:
		_start_reward(total, 0, "На першому слові можна тренуватися", "Без штрафу")
	else:
		_start_reward(total, -amount, "Наступна помилка в цьому слові: −%d" % upcoming)


func show_penalty_warning() -> void:
	if _child_mode:
		return
	_notice.hide()
	_settle_reward()
	_result_original.hide()
	_result_repeat.hide()
	_result_title.text = "З другого слова діють штрафи"
	_result_word.text = "Будь уважною!"
	_result_summary.text = "Перший штраф: −6 очок.\nКожен наступний зростає:\nна 2 в тому самому слові, на 1 — в іншому.\nРахунок нижче нуля — гра завершується."
	UI.set_action(_next_button, "Зрозуміло, почати!", "check")
	_exit_button.hide()
	_result.show()
	_next_button.grab_focus()


func _settle_reward() -> void:
	# Modal text must stay clear even if Next is pressed during the star flight.
	if _reward_tween != null:
		_reward_tween.kill()
		_reward_tween = null
		_set_score(_reward_total)
	_score_value.modulate = Color.WHITE
	_reward_layer.hide()


func show_scent_notice(caption: String) -> void:
	_notice_text.text = caption
	_notice_text.add_theme_color_override("font_color", Color("bff5df"))
	_notice.show()
	_notice_timer.start()
