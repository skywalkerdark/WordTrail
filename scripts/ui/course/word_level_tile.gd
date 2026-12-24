extends Button
## A word picture, Ukrainian caption and completion badge share one touch target.
const UI = preload("res://scripts/ui/menu_theme.gd")
var word_id := ""
var slot := 0
var _picture: TextureRect
var _caption: Label
var _badge: Label
var _number: Label


func configure(entry: Dictionary, number: int, available: bool, completed: bool, cents: int) -> void:
	word_id = entry.id
	slot = number
	disabled = not available
	tooltip_text = "%d. %s" % [number + 1, entry.prompt]
	UI.apply_button(self, false, 22, Vector2(12, 10))
	var border: Color = Color("a4e7b5") if completed else UI.GOLD if available else Color("56746e")
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box: StyleBoxFlat = get_theme_stylebox(state)
		box.border_color = border
		box.bg_color = Color("254d43") if completed else Color("20483f") if available else Color("203b37")
	_picture = TextureRect.new()
	_picture.texture = load("res://assets/illustrations/words/%s.svg" % word_id)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.modulate = Color.WHITE if available else Color(0.7, 0.77, 0.72, 0.65)
	add_child(_picture)
	_caption = UI.label(entry.prompt, 18, UI.CREAM if available else Color("b6c9bc"))
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_caption)
	_badge = UI.label("✓ %s ★" % CourseProgress.money(cents) if completed else "●" if available else "", 16, Color("bdf3cf") if completed else UI.GOLD)
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_badge)
	_number = UI.label("%02d" % [number + 1], 15, UI.GOLD if available else Color("9bb2a6"))
	add_child(_number)
	for child in get_children(): child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()
	pressed.connect(func(): GameAudio.play_click())


func _layout() -> void:
	if not is_instance_valid(_picture): return
	_number.position = Vector2(12, 7)
	_number.size = Vector2(32, 22)
	_picture.position = Vector2(16, 26)
	_picture.size = Vector2(maxf(0, size.x - 32), maxf(24, size.y - 104))
	_caption.position = Vector2(8, size.y - 76)
	_caption.size = Vector2(maxf(0, size.x - 16), 48)
	_badge.position = Vector2(8, size.y - 29)
	_badge.size = Vector2(maxf(0, size.x - 16), 22)
