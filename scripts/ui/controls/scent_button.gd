extends "res://scripts/ui/action_button.gd"

const HINT_DELAY := 20.0
const HINT_DURATION := 20.0

@onready var _tracker = get_node("../../ScentTracker")

var _hint_panel: PanelContainer
var _hint_label: Label
var _hint_pulse: Tween
var _next_hint_at := HINT_DELAY
var _last_search_elapsed := 0.0
var _tracked_word := ""
var _hint_until := 0.0
var _hint_visible := false
var _hint_used := false
var _tracked_letter := -1


func _ready() -> void:
	super._ready()
	pressed.connect(_request)
	tooltip_text = "Вистежити потрібну букву (F)"
	_create_hint_prompt()


func _process(_delta: float) -> void:
	visible = not _tracker.get_parent().lesson.is_bonus()
	if not visible:
		disabled = true
		_set_hint_visible(false)
		return
	disabled = not _tracker.can_request()
	var remaining := ceili(_tracker.wait_seconds())
	var caption := "Шукаю сліди" if _tracker.sniffing else "Нюхати · %d с" % remaining if remaining > 0 else "Вистежити"
	var hint := "Шукаю сліди" if _tracker.sniffing else "Спробуй знайти букву сама. Принюхування через %d с (F)" % remaining if remaining > 0 else "Вистежити потрібну букву (F)"
	set_action(caption, icon, hint)
	var game = _tracker.get_parent()
	var lesson = game.lesson
	var settings = get_node_or_null("/root/GameSettings")
	var eligible: bool = settings != null and settings.child_mode and not get_tree().paused and lesson.state == game.RULES.State.PLAYING and lesson.search_active and game.player.controls_enabled
	if not eligible:
		_set_hint_visible(false)
		return
	if lesson.letter_index != _tracked_letter or lesson.current_word != _tracked_word or lesson.letter_search_elapsed < _last_search_elapsed:
		_tracked_letter = lesson.letter_index
		_tracked_word = lesson.current_word
		_next_hint_at = maxf(HINT_DELAY, _tracker.search_delay)
		_hint_until = 0.0
		_hint_used = false
		_set_hint_visible(false)
	_last_search_elapsed = lesson.letter_search_elapsed
	if _tracker.sniffing:
		_hint_used = true
		_set_hint_visible(false)
		return
	if _hint_used:
		return
	if _hint_visible:
		if lesson.letter_search_elapsed >= _hint_until:
			_next_hint_at = lesson.letter_search_elapsed + HINT_DELAY
			_hint_until = 0.0
			_set_hint_visible(false)
	elif lesson.letter_search_elapsed >= _next_hint_at and _tracker.can_request():
		_hint_until = lesson.letter_search_elapsed + HINT_DURATION
		_set_hint_visible(true)


func _create_hint_prompt() -> void:
	_hint_panel = PanelContainer.new()
	_hint_panel.name = "SniffHint"
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.z_index = 20
	_hint_panel.custom_minimum_size = Vector2(250.0, 44.0)
	_hint_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hint_panel.offset_left = -125.0
	_hint_panel.offset_top = -54.0
	_hint_panel.offset_right = 125.0
	_hint_panel.offset_bottom = -8.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f6d18a")
	style.border_color = Color("fff0c7")
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	_hint_panel.add_theme_stylebox_override("panel", style)
	_hint_label = Label.new()
	_hint_label.text = "Спробуй принюхатися!"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 18)
	_hint_label.add_theme_color_override("font_color", Color("173d35"))
	_hint_panel.add_child(_hint_label)
	add_child(_hint_panel)
	_hint_panel.hide()


func _set_hint_visible(value: bool) -> void:
	if _hint_visible == value:
		return
	_hint_visible = value
	_hint_panel.visible = value
	if value:
		_hint_panel.pivot_offset = _hint_panel.size * 0.5
		_hint_pulse = create_tween().set_loops()
		_hint_pulse.tween_property(_hint_panel, "scale", Vector2(1.045, 1.045), 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_hint_pulse.tween_property(_hint_panel, "scale", Vector2.ONE, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		if _hint_pulse != null and _hint_pulse.is_running():
			_hint_pulse.kill()
		_hint_panel.scale = Vector2.ONE


func _request() -> void:
	if _tracker.request_hint():
		_hint_used = true
		_hint_until = 0.0
		_set_hint_visible(false)
		GameAudio.play_click()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or disabled:
		return
	if event is InputEventScreenTouch and event.pressed and get_global_rect().has_point(event.position):
		_request()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F or event.keycode == KEY_F):
		_request()
		get_viewport().set_input_as_handled()
