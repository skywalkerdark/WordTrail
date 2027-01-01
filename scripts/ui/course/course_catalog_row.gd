extends HBoxContainer
## One consistent slot for a course and its download action or current status.
const UI = preload("res://scripts/ui/menu_theme.gd")
const FLAGS := {"ro": "romania", "en": "united_kingdom"}
var course_button: Button
var action_button: Button
var status_label: Label
var _aside: MarginContainer
var _width_owner: WeakRef

func setup(item: Dictionary, ready: bool, downloadable: bool, latest: int, open_course: Callable, download: Callable) -> void:
	set_meta("course_id", item.id)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("separation", 16)
	var flag: String = FLAGS.get(str(item.get("target_language", "")).to_lower().split("-")[0], "language_flag")
	course_button = UI.button(item.title, ready, flag)
	course_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	course_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	course_button.custom_minimum_size.y = 78
	course_button.disabled = not ready
	course_button.pressed.connect(open_course)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		course_button.add_theme_color_override("icon_" + state + "_color", Color.WHITE)
	add_child(course_button)
	_aside = MarginContainer.new()
	add_child(_aside)
	if (not ready and downloadable) or (ready and latest > int(item.get("installed_revision", 0))):
		action_button = UI.button("Завантажити оновлення" if ready else "Завантажити", false, "download")
		action_button.autowrap_mode = TextServer.AUTOWRAP_OFF
		action_button.custom_minimum_size.y = 78
		UI.apply_button(action_button, false, 18, Vector2(12, 12))
		action_button.add_theme_constant_override("icon_max_width", 28)
		action_button.pressed.connect(download)
		_aside.add_child(action_button)
	elif ready and latest > 0:
		var state := HBoxContainer.new()
		state.alignment = BoxContainer.ALIGNMENT_CENTER
		state.add_theme_constant_override("separation", 10)
		_aside.add_child(state)
		var checkmark := TextureRect.new()
		checkmark.texture = UI.icon("check")
		checkmark.custom_minimum_size = Vector2(26, 26)
		checkmark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		checkmark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		checkmark.modulate = Color("a6e2b6")
		state.add_child(checkmark)
		status_label = UI.label("Оновлено", 22, Color("a6e2b6"))
		state.add_child(status_label)
	resized.connect(_fit)

func _ready() -> void:
	_width_owner = weakref(get_parent())
	get_parent().resized.connect(fit_width)
	fit_width.call_deferred()

func _exit_tree() -> void:
	var owner: Control = _width_owner.get_ref() if _width_owner != null else null
	if owner != null and owner.resized.is_connected(fit_width): owner.resized.disconnect(fit_width)

func fit_width() -> void:
	if not is_inside_tree() or get_parent() == null: return
	custom_minimum_size.x = floorf(minf(1100.0, minf(get_parent().size.x, get_viewport_rect().size.x * 0.88)))

func _fit() -> void:
	if _aside == null: return
	course_button.add_theme_font_size_override("font_size", 24 if size.x < 850 else 28)
	var side_width := maxf(260.0, size.x * 0.39)
	if action_button != null:
		action_button.add_theme_font_size_override("font_size", 18 if size.x < 850 else 22)
		var font: Font = action_button.get_theme_font("font")
		var text_width := font.get_string_size(action_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, action_button.get_theme_font_size("font_size")).x
		side_width = maxf(side_width, text_width + 28 + 12 + 24 + 4)
	_aside.custom_minimum_size.x = ceilf(side_width)
