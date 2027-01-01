extends HBoxContainer
## A centered course fills its row; only actual actions reserve horizontal space.
const UI = preload("res://scripts/ui/menu_theme.gd")
const FLAGS := {"ro": "romania", "en": "united_kingdom"}
var course_button: Button
var action_button: Button
var delete_button: Button
var _width_owner: WeakRef

func setup(item: Dictionary, ready: bool, downloadable: bool, latest: int, open_course: Callable, download: Callable, remove: Callable) -> void:
	set_meta("course_id", item.id)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("separation", 12)
	var flag: String = FLAGS.get(str(item.get("target_language", "")).to_lower().split("-")[0], "language_flag")
	course_button = UI.button(item.title, ready, flag)
	course_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	course_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	course_button.custom_minimum_size.y = 88
	course_button.disabled = not ready or item.get("required_update", false)
	if item.get("required_update", false): course_button.tooltip_text = "Потрібне обов’язкове оновлення курсу"
	course_button.pressed.connect(open_course)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		course_button.add_theme_color_override("icon_" + state + "_color", Color.WHITE)
	add_child(course_button)
	if (not ready and downloadable) or (ready and latest > int(item.get("installed_revision", 0))):
		action_button = _action("Оновити" if ready else "Завантажити", "download", download)
	if ready:
		delete_button = _action("", "delete", remove)
		delete_button.set_action("", UI.icon("delete"), "Видалити курс")
		delete_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resized.connect(_fit)

func _action(caption: String, icon_name: String, callback: Callable) -> Button:
	var button := UI.button(caption, false, icon_name)
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.custom_minimum_size.y = 88
	UI.apply_button(button, false, 18, Vector2(12, 12))
	button.add_theme_constant_override("icon_max_width", 24)
	button.pressed.connect(callback)
	add_child(button)
	return button

func _ready() -> void:
	_width_owner = weakref(get_parent())
	get_parent().resized.connect(fit_width)
	fit_width.call_deferred()

func _exit_tree() -> void:
	var owner: Control = _width_owner.get_ref() if _width_owner != null else null
	if owner != null and owner.resized.is_connected(fit_width): owner.resized.disconnect(fit_width)

func fit_width() -> void:
	if not is_inside_tree() or get_parent() == null: return
	custom_minimum_size.x = floorf(minf(820.0, minf(get_parent().size.x, get_viewport_rect().size.x * 0.88)))

func _fit() -> void:
	course_button.add_theme_font_size_override("font_size", 22 if size.x < 750 else 26)
	for button in [action_button, delete_button]:
		if button == null: continue
		button.add_theme_font_size_override("font_size", 18 if size.x < 750 else 20)
		var font: Font = button.get_theme_font("font")
		var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
		button.custom_minimum_size.x = 64 if button == delete_button else ceilf(text_width + 24 + 12 + 24 + 4)
