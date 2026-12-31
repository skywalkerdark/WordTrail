extends PanelContainer
## One module is a horizontally scrollable shelf of ten illustrated words.
signal level_requested(module: int, slot: int)
signal bonus_requested(module: int)
signal quiz_requested(module: int)
signal restart_requested(module: int)
signal tile_focused(module: int, slot: int)
const UI = preload("res://scripts/ui/menu_theme.gd")
const BANK = preload("res://data/words/course_bank.gd")
const TILE = preload("res://scripts/ui/course/word_level_tile.gd")
var module_index := 0
var level_buttons: Array[Button] = []
var bonus_button: Button
var quiz_button: Button
var horizontal: ScrollContainer
var _tiles: HBoxContainer
var _column: VBoxContainer
var _description: Label
var _title_label: Label


func configure(index: int, create_levels: bool = true) -> void:
	module_index = index
	var record: Dictionary = CourseProgress.profile.modules[index]
	var available: bool = CourseProgress.unlocked(index)
	set_meta("module_state", "completed" if record.finished else "open" if available else "locked")
	var box := UI.style(Color("15372f") if record.finished else Color("173a34"), Color("97cba6") if record.finished else Color("719184") if available else Color("3c5b52"), 24)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	add_theme_stylebox_override("panel", box)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 8)
	add_child(_column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 14)
	_column.add_child(heading)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(names)
	var title := UI.label("%02d  %s" % [index + 1, BANK.MODULES[index].title], 24, UI.GOLD if available else Color("b5c8b9"))
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(title)
	_title_label = title
	_description = UI.label(BANK.MODULES[index].description, 15, Color("aac6b4"))
	names.add_child(_description)
	var state_icon := TextureRect.new()
	state_icon.texture = UI.icon("check" if record.finished else "unlock" if available else "lock")
	state_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	state_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	state_icon.custom_minimum_size = Vector2(28, 28)
	state_icon.modulate = Color("bdf3cf") if record.finished else UI.GOLD if available else Color("9bb2a6")
	heading.add_child(state_icon)
	var status := "Завершено" if record.finished else "Відкрито" if available else "Зачинено"
	var badge := UI.label("%s · %d/%d" % [status, record.scores.size(), BANK.word_count(index)], 18, state_icon.modulate)
	heading.add_child(badge)
	horizontal = ScrollContainer.new()
	horizontal.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	horizontal.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	horizontal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal.follow_focus = false
	_column.add_child(horizontal)
	_tiles = HBoxContainer.new()
	_tiles.add_theme_constant_override("separation", 12)
	_tiles.size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal.add_child(_tiles)
	if create_levels:
		for slot in range(BANK.word_count(index)): append_level(slot)
		finish_levels()
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	_column.add_child(footer)
	var time := ceili(BANK.time_limit(index))
	var caption := "%d:%02d на слово · до %s ★" % [time / 60, time % 60, CourseProgress.money(roundi(BANK.max_points(index) * 100))]
	if record.finished: caption += " · Рекорд: %s ★" % CourseProgress.money(record.best_paid)
	elif not available: caption = "Пройди попередній модуль, щоб відкрити ці слова"
	else: caption += " · Зібрано: %s ★" % CourseProgress.money(CourseProgress.module_total(index))
	var info := UI.label(caption, 16, Color("b8d0bf"))
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(info)
	if available and record.scores.size() == BANK.word_count(index):
		quiz_button = _action("Результат модуля" if record.finished else "Фінальний тест", "review" if record.finished else "quiz")
		footer.add_child(quiz_button)
		quiz_button.pressed.connect(func(): quiz_requested.emit(index))
	if available and (not record.scores.is_empty() or record.active_slot >= 0):
		var restart := _action("Пройти заново", "restart")
		restart.tooltip_text = "Почати модуль спочатку. Рахунок і рекорд виплат залишаться."
		footer.add_child(restart)
		restart.pressed.connect(func(): restart_requested.emit(index))
	horizontal.resized.connect(_fit_tiles)
	_fit_tiles.call_deferred()


func append_level(slot: int) -> void:
	var index := module_index
	var record: Dictionary = CourseProgress.profile.modules[index]
	var id: String = record.order[slot]
	var tile := TILE.new()
	_tiles.add_child(tile)
	tile.configure(BANK.entry(id), slot, CourseProgress.can_start(index, slot), record.scores.has(id), record.scores.get(id, 0))
	tile.pressed.connect(func(): level_requested.emit(index, slot))
	tile.focus_entered.connect(func(): tile_focused.emit(index, slot))
	level_buttons.append(tile)


func finish_levels() -> void:
	if not BANK.MODULES[module_index].get("bonus_enabled", true): return
	if bonus_button == null:
		var available: bool = CourseProgress.can_start_bonus(module_index)
		var completed: bool = CourseProgress.bonus_completed(module_index)
		var tile := TILE.new()
		_tiles.add_child(tile)
		tile.configure(BANK.entry(CourseProgress.profile.modules[module_index].order[0]),BANK.word_count(module_index),available,completed,0)
		tile._picture.texture = load("res://assets/illustrations/bonus_sentence.svg")
		var reward: String = CourseProgress.bonus_companion(module_index)
		if not reward.is_empty():
			tile._picture.texture = load(CourseProgress.COMPANIONS.portrait_path(reward))
			tile._picture.modulate = Color.WHITE
			tile._caption.text = CourseProgress.COMPANIONS.entry(reward).name
			tile._caption.add_theme_font_size_override("font_size",16)
			tile._caption.custom_minimum_size.y = 24
			tile._badge.text = "✓ Нагороду отримано" if completed else "Нагорода за бонус"
			tile._badge.add_theme_font_size_override("font_size",14)
			tile._badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tile._badge.max_lines_visible = 2
			tile._number.text = "БОНУС"
			tile._number.add_theme_font_size_override("font_size",13)
			tile._number.size.x = 76
		else:
			tile._caption.text = "БОНУС · Речення"
			tile._number.text = "★"
			tile._badge.text = "✓ Пройдено" if completed else "Відкрито" if available else "Після тесту"
		tile.tooltip_text = "Доповни речення словами з помилок тесту. За 10/10 — одне випадкове слово модуля." if available else "Заверши фінальний тест модуля, щоб відкрити бонус."
		if not reward.is_empty(): tile.tooltip_text += "\nГраєш за: %s. Після всіх речень цей друг — твій!" % CourseProgress.COMPANIONS.entry(reward).name
		tile.pressed.connect(func(): bonus_requested.emit(module_index))
		tile.focus_entered.connect(func(): tile_focused.emit(module_index,BANK.word_count(module_index)))
		var badge := TextureRect.new()
		badge.texture = UI.icon("check" if completed else "unlock" if available else "lock")
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -36
		badge.offset_right = -12
		badge.offset_top = 8
		badge.offset_bottom = 32
		badge.modulate = Color("bdf3cf") if completed else UI.GOLD
		bonus_button = tile
	var all_tiles: Array = level_buttons + [bonus_button]
	for slot in range(all_tiles.size()):
		if slot > 0: all_tiles[slot].focus_neighbor_left = all_tiles[slot-1].get_path()
		if slot+1 < all_tiles.size(): all_tiles[slot].focus_neighbor_right = all_tiles[slot+1].get_path()
	_fit_tiles.call_deferred()


func _action(caption: String, icon_name: String) -> Button:
	var button := UI.button(caption, false, icon_name)
	button.custom_minimum_size = Vector2(190, 36)
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_constant_override("icon_max_width", 24)
	UI.apply_button(button, false, 12, Vector2(12, 6))
	var text_width := button.get_theme_font("font").get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	button.custom_minimum_size.x = maxf(232, ceilf(text_width + 84))
	return button


func _fit_tiles() -> void:
	# Five complete tiles fit inside the horizontal viewport in every window size.
	var available := maxi(200, floori(horizontal.size.x) - 4 * 12)
	var width := available / 5
	var extra := available % 5
	var height := maxf(128, horizontal.size.y - horizontal.get_h_scroll_bar().get_combined_minimum_size().y)
	var all_tiles: Array = level_buttons + ([bonus_button] if bonus_button != null else [])
	for slot in range(all_tiles.size()):
		var tile_width := width + (1 if slot % 5 < extra else 0)
		all_tiles[slot].custom_minimum_size = Vector2(tile_width, height)
		if all_tiles[slot] == bonus_button:
			var caption: Label = bonus_button._caption
			var font: Font = caption.get_theme_font("font")
			var font_size := caption.get_theme_font_size("font")
			var text_width := font.get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
			var lines := 2 if text_width > tile_width - 20 else 1
			caption.custom_minimum_size.y = maxi(caption.get_line_height(), ceili(font.get_height(font_size))) * lines + caption.get_theme_constant("line_spacing") * (lines - 1)


func set_row_height(height: float) -> void:
	for tile in level_buttons + ([bonus_button] if bonus_button != null else []): tile.custom_minimum_size.y = 128
	custom_minimum_size.y = height
	_description.visible = height >= 300
	_title_label.add_theme_font_size_override("font_size", 24 if height >= 300 else 21)
