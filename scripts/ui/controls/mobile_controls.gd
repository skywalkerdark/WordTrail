extends CanvasLayer
## Common in-game button skin; geometry stays in the scene for easy tuning.
const UI = preload("res://scripts/ui/menu_theme.gd")

func _ready() -> void:
	for button in [$RunButton, $JumpButton]:
		UI.apply_button(button, false, 56, Vector2(12, 14))
		button.add_theme_font_size_override("font_size", 20)
		button.add_theme_constant_override("icon_max_width", 40)
		button.add_theme_constant_override("h_separation", 6)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	UI.apply_button($ScentButton, false, 32, Vector2(18, 12))
	$ScentButton.add_theme_font_size_override("font_size", 23)
	$ScentButton.add_theme_constant_override("icon_max_width", 32)
	$Joystick/Base.add_theme_stylebox_override("panel", UI.style(Color(0.12, 0.24, 0.22, 0.68), Color("799b81"), 80))
	$Joystick/Knob.add_theme_stylebox_override("panel", UI.style(Color("f7cf7b"), UI.CREAM, 30))
