extends RefCounted
## Shared, touch-sized controls for the title screen and preferences.
const INK := Color("163c38")
const CREAM := Color("fff0cc")
const GOLD := Color("f7cf7b")
const ACTION_BUTTON = preload("res://scripts/ui/action_button.gd")
static var _icons: Dictionary = {}


static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://assets/icons/%s.svg" % name)
	return _icons[name]


static func set_action(control: Button, caption: String, name: String, hint: String = "") -> void:
	control.set_action(caption, icon(name), hint)


static func center_half_width(control: Control, screen_half: bool = false) -> void:
	# Keep buttons direct children for keyboard focus and predictable navigation.
	control.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if control is Button: control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var parent: Control = control.get_parent()
	var weak: WeakRef = weakref(control)
	var weak_parent: WeakRef = weakref(parent)
	var resize := func():
		var button: Control = weak.get_ref()
		var owner: Control = weak_parent.get_ref()
		if button == null or owner == null or not button.is_inside_tree(): return
		var width: float = button.get_viewport_rect().size.x * 0.5 if screen_half else owner.size.x * 0.5
		button.custom_minimum_size.x = maxf(56.0, floorf(minf(width, owner.size.x)))
	parent.resized.connect(resize)
	control.tree_exiting.connect(func():
		var owner: Control = weak_parent.get_ref()
		if owner != null and owner.resized.is_connected(resize): owner.resized.disconnect(resize)
	, CONNECT_ONE_SHOT)
	resize.call_deferred()


static func balance_scrollbar(scroll: ScrollContainer) -> void:
	# Mirror the scrollbar gutter so centered content stays on the screen's axis.
	var gutter := StyleBoxEmpty.new()
	scroll.add_theme_stylebox_override("panel", gutter)
	var scrollbar := scroll.get_v_scroll_bar()
	var weak_scrollbar: WeakRef = weakref(scrollbar)
	var align_gutter := func():
		# Deferred layout may run after the entire screen has already been freed.
		var bar: VScrollBar = weak_scrollbar.get_ref()
		if bar == null or not bar.is_inside_tree(): return
		gutter.content_margin_left = bar.get_combined_minimum_size().x if bar.visible else 0.0
	scrollbar.visibility_changed.connect(align_gutter)
	align_gutter.call_deferred()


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
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return text


static func apply_button(button: Button, primary: bool = false, radius: int = 18, padding: Vector2 = Vector2(24, 12)) -> void:
	# Every state keeps the same silhouette and content area, including disabled.
	button.set_meta("action_padding", padding)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, INK if primary else CREAM)
	button.add_theme_color_override("font_disabled_color", Color("a5b5a5"))
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(state, INK if primary else CREAM)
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
	if button.has_method("_refresh_action"): button._refresh_action()


static func button(caption: String, primary: bool = false, action: String = "") -> Button:
	var result := ACTION_BUTTON.new()
	result.text = caption
	result.custom_minimum_size.y = 64 if not primary else 78
	result.add_theme_font_size_override("font_size", 24 if not primary else 30)
	apply_button(result, primary)
	result.add_theme_constant_override("icon_max_width", 44 if primary else 40)
	if not action.is_empty(): set_action(result, caption, action)
	result.pressed.connect(func(): result.get_node("/root/GameAudio").play_click())
	return result
