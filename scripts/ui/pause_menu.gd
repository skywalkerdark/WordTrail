extends CanvasLayer
const UI = preload("res://scripts/ui/menu_theme.gd")

signal pause_changed(is_paused: bool)

var _overlay: ColorRect
var _menu_button: Button
var _resume_button: Button
var _main_menu_button: Button
var enabled := true
var _leaving := false
var _location_label: Label
var _search_before_leaving := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	get_tree().quit_on_go_back = false
	SceneLoader.failed.connect(_on_transition_failed)
	_build_menu()
	GameSettings.changed.connect(_sync_buttons)
	_sync_buttons()


func set_location_name(caption: String) -> void:
	_location_label.text = caption + " · Пауза"


func _unhandled_input(event: InputEvent) -> void:
	if enabled and not _leaving and event.is_action_pressed("ui_cancel"):
		set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if not enabled or _leaving or not is_instance_valid(_overlay):
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		set_paused(not get_tree().paused)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		set_paused(true)


func set_paused(value: bool) -> void:
	if not enabled or _leaving:
		return
	get_tree().paused = value
	_overlay.visible = value
	_menu_button.visible = not value
	Input.action_release("ui_accept")
	pause_changed.emit(value)
	if value:
		_resume_button.grab_focus()
	else:
		_resume_button.release_focus()


func _restart() -> void:
	if not enabled or _leaving or SceneLoader.active: return
	var game := get_parent()
	var course: bool = game.lesson.is_course()
	_search_before_leaving = game.lesson.search_active
	_leaving = true
	game.lesson.search_active = false
	game.lesson.set_physics_process(false)
	game._set_controls(false)
	get_tree().paused = false
	if course:
		SceneLoader.begin("Починаємо рівень спочатку…")
		await SceneLoader.paint()
		game.restart_level()
		await SceneLoader.finish()
		_leaving = false
		set_paused(false)
		return
	GameProgress.start_new()
	SceneLoader.change_scene("res://scenes/main.tscn", "Готуємо нову локацію…")


func _return_to_main_menu() -> void:
	if not enabled or _leaving or SceneLoader.active: return
	var game := get_parent()
	if game.lesson.is_course(): CourseProgress.browser_module = game.lesson.course.module
	game.checkpoint()
	_search_before_leaving = game.lesson.search_active
	_leaving = true
	game.lesson.search_active = false
	game.lesson.set_physics_process(false)
	get_tree().paused = false
	Input.action_release("ui_accept")
	game._set_controls(false)
	var caption := "Відкриваємо список рівнів…" if game.lesson.is_course() else "Відкриваємо меню…"
	SceneLoader.change_scene("res://scenes/main_menu.tscn", caption)


func _on_transition_failed(error: int) -> void:
	if not _leaving: return
	_leaving = false
	get_parent().lesson.search_active = _search_before_leaving
	get_parent().lesson.set_physics_process(true)
	set_paused(true)
	push_error("Could not open the requested screen: " + error_string(error))


func _style(background: Color, border: Color, radius: int = 18) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	return style


func _button(text_value: String, action: String) -> Button:
	var button := UI.button(text_value, false, action)
	button.add_theme_font_size_override("font_size", 23)
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	return button


func _build_menu() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_menu_button = _button("Меню", "menu")
	_menu_button.icon = preload("res://assets/icons/menu.svg")
	_menu_button.expand_icon = true
	_menu_button.add_theme_constant_override("icon_max_width", 24)
	root.add_child(_menu_button)
	_menu_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_menu_button.offset_left = -186.0
	_menu_button.offset_right = -24.0
	_menu_button.offset_top = 20.0
	_menu_button.offset_bottom = 84.0
	_menu_button.focus_mode = Control.FOCUS_NONE
	_menu_button.pressed.connect(func(): set_paused(true))

	_overlay = ColorRect.new()
	_overlay.color = Color(0.05, 0.1, 0.13, 0.7)
	root.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	var center := CenterContainer.new()
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 0)
	panel.add_theme_stylebox_override("panel", _style(Color("233f3c"), Color("a6ba91"), 26))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)
	var title := Label.new()
	title.text = "WordTrail"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("f5dfae"))
	column.add_child(title)
	var subtitle := Label.new()
	_location_label = subtitle
	subtitle.text = "Пауза"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color("b7cebf"))
	column.add_child(subtitle)
	_resume_button = _button("Повернутися до гри", "play")
	column.add_child(_resume_button)
	_resume_button.pressed.connect(func(): set_paused(false))
	var restart := _button("Рівень спочатку", "restart")
	column.add_child(restart)
	restart.pressed.connect(_restart)
	_main_menu_button = _button("До списку рівнів", "modules")
	column.add_child(_main_menu_button)
	_main_menu_button.pressed.connect(_return_to_main_menu)
	var quit := _button("Вийти з гри", "exit")
	column.add_child(quit)
	quit.pressed.connect(get_parent()._quit_game)
	var hint := Label.new()
	hint.text = "Esc — повернутися до гри"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color("b7cebf"))
	column.add_child(hint)
	var note := Label.new()
	note.text = "Прогрес зберігається автоматично"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 16)
	note.add_theme_color_override("font_color", Color("b7cebf"))
	column.add_child(note)


func _sync_buttons() -> void:
	_menu_button.offset_left = -186.0
