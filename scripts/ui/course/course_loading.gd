extends ColorRect
## Actual tile preparation progress; the caller yields between small build batches.
signal cancel_requested
const UI = preload("res://scripts/ui/menu_theme.gd")
const DOTS = preload("res://scripts/ui/loading_dots.gd")
var _activity: Control
var progress: ProgressBar
var detail: Label
var title: Label
var cancel_button: Button


func _ready() -> void:
	color = Color(0.025, 0.09, 0.08, 0.98)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	z_index = 50
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 220)
	panel.add_theme_stylebox_override("panel", UI.style(Color("193f39"), UI.GOLD, 24))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	title = UI.label("Готуємо слова…", 32, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_activity = DOTS.new()
	column.add_child(_activity)
	progress = ProgressBar.new()
	progress.custom_minimum_size = Vector2(440, 16)
	progress.show_percentage = false
	progress.max_value = 100
	for name_value in ["background", "fill"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("102d26") if name_value == "background" else UI.GOLD
		style.set_corner_radius_all(8)
		progress.add_theme_stylebox_override(name_value, style)
	column.add_child(progress)
	detail = UI.label("", 20, UI.CREAM)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(detail)
	cancel_button = UI.button("Скасувати", false, "close")
	cancel_button.pressed.connect(func(): cancel_requested.emit())
	column.add_child(cancel_button)
	cancel_button.hide()
	set_progress(0, 100)
	hide()


func set_progress(completed: int, total: int) -> void:
	progress.max_value = total
	progress.value = completed
	detail.text = "%d / %d слів" % [completed, total]



func _gui_input(event: InputEvent) -> void:
	# Preserve Esc/Back cancellation while keeping keyboard focus off partial tiles.
	if not event.is_action_pressed("ui_cancel"): accept_event()


func set_network(active: bool) -> void:
	title.text = "Завантажуємо курс…" if active else "Готуємо слова…"
	cancel_button.visible = active

func set_transfer(completed: int, total: int, message: String) -> void:
	progress.max_value = maxi(1, total)
	progress.value = completed
	detail.text = message
