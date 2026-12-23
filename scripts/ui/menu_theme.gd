extends RefCounted
## Shared, touch-sized controls for the title screen and preferences.
const INK := Color("163c38")
const CREAM := Color("fff0cc")
const GOLD := Color("f7cf7b")


static func style(background: Color, border: Color, radius: int = 18) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 24
	box.content_margin_right = 24
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	return box


static func label(caption: String, font_size: int, color: Color = CREAM) -> Label:
	var text := Label.new()
	text.text = caption
	text.add_theme_font_size_override("font_size", font_size)
	text.add_theme_color_override("font_color", color)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return text


static func apply_button(button: Button, primary: bool = false, radius: int = 18, padding: Vector2 = Vector2(24, 12)) -> void:
	# Every state keeps the same silhouette and content area, including disabled.
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, INK if primary else CREAM)
	button.add_theme_color_override("font_disabled_color", Color("a5b5a5"))
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("icon_disabled_color", Color(0.68, 0.75, 0.69, 0.85))
	var states := {
		"normal": [GOLD if primary else Color(0.12, 0.24, 0.22, 0.94), GOLD if primary else Color("799b81")],
		"hover": [Color("ffe3a4") if primary else Color("376e5d"), CREAM],
		"pressed": [Color("deb76a") if primary else Color("3b725c"), GOLD],
		"hover_pressed": [Color("deb76a") if primary else Color("3b725c"), GOLD],
		"disabled": [Color(0.12, 0.20, 0.19, 0.94), Color("587469")],
		"focus": [Color(0, 0, 0, 0), GOLD],
	}
	for state in states:
		var box := style(states[state][0], states[state][1], radius)
		box.content_margin_left = padding.x
		box.content_margin_right = padding.x
		box.content_margin_top = padding.y
		box.content_margin_bottom = padding.y
		button.add_theme_stylebox_override(state, box)
	button.add_theme_constant_override("h_separation", 12)


static func button(caption: String, primary: bool = false) -> Button:
	var result := Button.new()
	result.text = caption
	result.custom_minimum_size.y = 64 if not primary else 78
	result.add_theme_font_size_override("font_size", 24 if not primary else 30)
	apply_button(result, primary)
	result.pressed.connect(func(): result.get_node("/root/GameAudio").play_click())
	return result
