extends Button
## Keeps action labels, tooltips and icons in sync with the live child preference.
var stack_icon := false
var show_icon_with_text := true
var _action_caption := ""
var _action_hint := ""
var _action_icon: Texture2D
var _has_action := false


func _ready() -> void:
	GameSettings.changed.connect(_refresh_action)
	_refresh_action()


func set_action(caption: String, texture: Texture2D, hint: String = "") -> void:
	var next_hint := hint if not hint.is_empty() else caption
	# The scent button polls every frame; unchanged presentation needs no layout work.
	if _has_action and _action_caption == caption and _action_icon == texture and _action_hint == next_hint:
		return
	_has_action = true
	_action_caption = caption
	_action_icon = texture
	_action_hint = next_hint
	_refresh_action()


func _refresh_action() -> void:
	if not _has_action:
		return
	var child: bool = GameSettings.child_mode and _action_icon != null
	text = "" if child else _action_caption
	icon = _action_icon if child or show_icon_with_text else null
	tooltip_text = _action_hint
	expand_icon = true
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if child or stack_icon else HORIZONTAL_ALIGNMENT_LEFT
	vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP if stack_icon and not child else VERTICAL_ALIGNMENT_CENTER
	# Small icon buttons need the same usable padding in every visual state.
	var padding: Vector2 = get_meta("action_padding", Vector2(24, 12))
	if child: padding = Vector2(minf(padding.x, 12), minf(padding.y, 12))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		if not has_theme_stylebox_override(state): continue
		var box: StyleBoxFlat = get_theme_stylebox(state)
		if box.content_margin_left != padding.x: box.content_margin_left = padding.x
		if box.content_margin_right != padding.x: box.content_margin_right = padding.x
		if box.content_margin_top != padding.y: box.content_margin_top = padding.y
		if box.content_margin_bottom != padding.y: box.content_margin_bottom = padding.y
