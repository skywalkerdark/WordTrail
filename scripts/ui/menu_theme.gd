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


static func button(caption: String, primary: bool = false) -> Button:
	var result := Button.new()
	result.text = caption
	result.custom_minimum_size.y = 64 if not primary else 78
	result.add_theme_font_size_override("font_size", 24 if not primary else 30)
	result.add_theme_color_override("font_color", INK if primary else CREAM)
	result.add_theme_color_override("font_hover_color", INK if primary else CREAM)
	result.add_theme_color_override("font_pressed_color", INK if primary else CREAM)
	result.add_theme_color_override("font_focus_color", INK if primary else CREAM)
	result.add_theme_stylebox_override("normal", style(GOLD if primary else Color("27594f"), GOLD if primary else Color("78a48c")))
	result.add_theme_stylebox_override("hover", style(Color("ffe3a4") if primary else Color("376e5d"), CREAM))
	result.add_theme_stylebox_override("pressed", style(Color("deb76a") if primary else Color("1c453e"), GOLD))
	result.add_theme_stylebox_override("focus", style(Color(0, 0, 0, 0), Color("fff9dc")))
	result.pressed.connect(func(): result.get_node("/root/GameAudio").play_click())
	return result
