extends Control
signal closed
const COURSE_MENU = preload("res://scripts/ui/course_menu.gd")
var _account_panel: Control
var _progress_panel: Control
const UI = preload("res://scripts/ui/menu_theme.gd")
var _sliders: Dictionary = {}
var _values: Dictionary = {}
var _quality: OptionButton
var _back_button: Button
var _status: Label
var _child_mode_button: Button
var _fps_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.10, 0.09, 0.72)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 660
	panel.add_theme_stylebox_override("panel", UI.style(Color("193f39"), Color("8caf8c"), 26))
	center.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	panel.add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(680, minf(520.0, get_viewport_rect().size.y - 144.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)
	UI.balance_scrollbar(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	scroll.add_child(column)
	var title := UI.label("Налаштування", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var subtitle := UI.label("Налаштуй пригоду під себе", 18, Color("bfd5c0"))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	_child_mode_button = UI.button("Дитячий режим", false, "child")
	_child_mode_button.toggle_mode = true
	_child_mode_button.custom_minimum_size.y = 48
	_child_mode_button.add_theme_font_size_override("font_size", 21)
	_child_mode_button.tooltip_text = "Спрощує пояснення правил і допомагає підказками під час пошуку."
	column.add_child(_child_mode_button)
	_center_action(_child_mode_button)
	_child_mode_button.pressed.connect(func(): GameSettings.set_option("child_mode", _child_mode_button.button_pressed))
	_slider(column, "sound_volume", "Звуки", 0.0, 1.0, 0.01)
	_slider(column, "voice_volume", "Голос", 0.0, 1.0, 0.01)
	_slider(column, "music_volume", "Музика", 0.0, 1.0, 0.01)
	_slider(column, "turn_speed", "Швидкість повороту", 0.5, 2.0, 0.1)
	_slider(column, "camera_sensitivity", "Чутливість камери", 0.4, 2.0, 0.1)
	var quality_row := HBoxContainer.new()
	quality_row.add_theme_constant_override("separation", 16)
	column.add_child(quality_row)
	var quality_label := UI.label("Якість графіки", 21)
	quality_label.custom_minimum_size.x = 220
	quality_row.add_child(quality_label)
	_quality = OptionButton.new()
	_quality.custom_minimum_size = Vector2(0, 48)
	_quality.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quality.add_theme_font_size_override("font_size", 21)
	_quality.add_theme_constant_override("arrow_margin", 20)
	UI.apply_button(_quality)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var style := _quality.get_theme_stylebox(state) as StyleBoxFlat
		style.content_margin_right = 52
	for caption in ["Економна", "Збалансована", "Висока"]:
		_quality.add_item(caption)
	_quality.get_popup().add_theme_stylebox_override("panel", UI.style(Color("254e43"), Color("8caf8c"), 14))
	_quality.get_popup().add_theme_stylebox_override("hover", UI.style(Color("3d705c"), UI.GOLD, 10))
	_quality.get_popup().add_theme_color_override("font_color", UI.CREAM)
	_quality.get_popup().add_theme_color_override("font_hover_color", UI.CREAM)
	_quality.get_popup().add_theme_font_size_override("font_size", 22)
	_quality.get_popup().add_theme_constant_override("v_separation", 20)
	quality_row.add_child(_quality)
	_quality.item_selected.connect(func(index): GameAudio.play_click(); GameSettings.set_option("graphics_quality", index))
	_status = UI.label("Якість графіки застосовується з нової гри.", 17, Color("bfd5c0"))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_status)
	_fps_button = UI.button("Показувати FPS", false, "settings")
	_fps_button.toggle_mode = true
	_fps_button.custom_minimum_size.y = 48
	_fps_button.add_theme_font_size_override("font_size", 21)
	column.add_child(_fps_button)
	_center_action(_fps_button)
	_fps_button.pressed.connect(func(): GameSettings.set_option("show_fps", _fps_button.button_pressed))
	var reset := UI.button("Повернути стандартні", false, "restart")
	reset.custom_minimum_size.y = 52
	column.add_child(reset)
	_center_action(reset)
	reset.pressed.connect(GameSettings.reset_defaults)
	var progress_button := UI.button("Прогрес навчання та скидання", false, "modules")
	progress_button.custom_minimum_size.y = 52
	column.add_child(progress_button)
	_center_action(progress_button)
	column.move_child(progress_button, column.get_child_count() - 2)
	_progress_panel = COURSE_MENU.new()
	add_child(_progress_panel)
	progress_button.pressed.connect(func(): layout.hide(); _progress_panel.open(-1, true))
	_progress_panel.closed.connect(func(): layout.show(); progress_button.grab_focus())
	var account_button := UI.button("Для батьків: обліковий запис", false, "child")
	account_button.custom_minimum_size.y = 52
	column.add_child(account_button)
	_center_action(account_button)
	_account_panel = load("res://scripts/ui/account_menu.gd").new()
	add_child(_account_panel)
	account_button.pressed.connect(func(): layout.hide(); _account_panel.open())
	_account_panel.closed.connect(func(): layout.show(); account_button.grab_focus())
	_back_button = UI.button("Готово", true, "check")
	_back_button.custom_minimum_size.y = 64
	layout.add_child(_back_button)
	_center_action(_back_button)
	_back_button.pressed.connect(close)
	GameSettings.changed.connect(_sync)
	GameSettings.save_failed.connect(_on_save_failed)
	_sync()
	hide()


func _center_action(button: Button) -> void:
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size.x = 520
	button.autowrap_mode = TextServer.AUTOWRAP_OFF


func _slider(parent: Control, option: String, caption: String, minimum: float, maximum: float, step: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)
	var title := UI.label(caption, 21)
	title.custom_minimum_size.x = 220
	row.add_child(title)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.custom_minimum_size = Vector2(220, 48)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.add_theme_stylebox_override("slider", UI.style(Color("102d29"), Color("799a80"), 5))
	slider.add_theme_stylebox_override("grabber_area", UI.style(UI.GOLD, UI.GOLD, 5))
	slider.add_theme_stylebox_override("grabber_area_highlight", UI.style(UI.CREAM, UI.CREAM, 5))
	row.add_child(slider)
	var value := UI.label("", 20, UI.GOLD)
	value.custom_minimum_size.x = 64
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	_sliders[option] = slider
	_values[option] = value
	slider.value_changed.connect(func(next: float): GameSettings.set_option(option, next))
	slider.drag_ended.connect(func(was_changed: bool):
		if was_changed: GameAudio.play_click()
	)


func _sync() -> void:
	for option in _sliders:
		var value: float = GameSettings.get(option)
		_sliders[option].set_value_no_signal(value)
		_values[option].text = "%d%%" % roundi(value * 100.0)
	_fps_button.set_pressed_no_signal(GameSettings.show_fps)
	UI.set_action(_fps_button, "Показувати FPS: увімкнено" if GameSettings.show_fps else "Показувати FPS: вимкнено", "settings")
	_quality.select(GameSettings.graphics_quality)
	_child_mode_button.set_pressed_no_signal(GameSettings.child_mode)
	UI.set_action(_child_mode_button, "Дитячий режим: увімкнено" if GameSettings.child_mode else "Дитячий режим: вимкнено", "child")


func open() -> void:
	_sync()
	show()
	_back_button.grab_focus()


func close() -> void:
	if GameSettings.save_settings() != OK:
		return
	_quality.get_popup().hide()
	hide()
	closed.emit()


func go_back() -> void:
	if _account_panel.visible:
		_account_panel.go_back()
	elif _progress_panel.visible:
		_progress_panel.go_back()
	elif _quality.get_popup().visible:
		_quality.get_popup().hide()
		_quality.grab_focus()
	else:
		close()


func _on_save_failed(_error: int) -> void:
	_status.text = "Не вдалося зберегти. Перевір вільне місце."
	_status.add_theme_color_override("font_color", Color("ffb9a2"))
