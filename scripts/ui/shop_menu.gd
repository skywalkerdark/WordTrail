extends Control
## Static portraits only; the menu applies the selected full model after closing.
signal closed
const UI = preload("res://scripts/ui/menu_theme.gd")
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var _scroll: ScrollContainer
var _pointer := -2
var _drag_origin := Vector2.ZERO
var _drag_scroll := 0
var _dragging := false
var _grid: GridContainer
var _wallet: Label
var _back: Button
var _cards: Dictionary = {}
var _confirm: ColorRect
var _confirmation: Label
var _buy: Button
var _pending_id := ""
var _pending_location := false
var _location_grid: GridContainer
var _location_cards := {}
var _tab_buttons: Array[Button] = []
var _credits: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.10, 0.09, 1.0)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 28)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title := UI.label("Крамниця", 32, UI.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_wallet = UI.label("", 25, UI.GOLD)
	heading.add_child(_wallet)
	_back = UI.button("Назад", false, "back")
	_back.custom_minimum_size = Vector2(160, 58)
	heading.add_child(_back)
	_back.pressed.connect(go_back)
	var hint := UI.label("Обирай друга та місце для нової пригоди!", 21, Color("c3d5b6"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	column.add_child(tabs)
	for caption in ["Звірята", "Локації"]:
		var button := UI.button(caption, false, "modules")
		button.custom_minimum_size = Vector2(220, 52)
		button.add_theme_font_size_override("font_size", 22)
		tabs.add_child(button)
		_tab_buttons.append(button)
	_tab_buttons[0].pressed.connect(func(): _show_section(false))
	_tab_buttons[1].pressed.connect(func(): _show_section(true))
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	UI.balance_scrollbar(scroll)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 18)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	content.add_child(_grid)
	_location_grid = GridContainer.new()
	_location_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_location_grid.add_theme_constant_override("h_separation", 20)
	_location_grid.add_theme_constant_override("v_separation", 20)
	content.add_child(_location_grid)
	for item in LOCATIONS.ENTRIES: _add_location_card(item)
	for item in CATALOG.shop_entries(): _add_card(item)
	var credits := HBoxContainer.new()
	_credits = credits
	credits.alignment = BoxContainer.ALIGNMENT_CENTER
	credits.add_theme_constant_override("separation", 12)
	column.add_child(credits)
	credits.add_child(UI.label("Автори моделей ·", 15, Color("c3d5b6")))
	var author := LinkButton.new()
	author.text = "CC BY 4.0 · Автор і ліцензія"
	author.add_theme_font_size_override("font_size", 15)
	author.tooltip_text = "Джерела моделей, автори, ліцензії та зміни WordTrail."
	credits.add_child(author)
	author.pressed.connect(_show_model_credits)
	_build_confirmation()
	resized.connect(_resize)
	CourseProgress.changed.connect(_refresh)
	_resize()
	_show_section(false)
	_refresh()
	hide()


func _add_card(item: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UI.style(Color("203f38"), Color("799b81"), 22))
	_grid.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var portrait := TextureRect.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.custom_minimum_size.y = 170
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := CATALOG.portrait_path(item.id)
	if ResourceLoader.exists(path): portrait.texture = load(path)
	column.add_child(portrait)
	var title := UI.label(item.name, 26, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var status := UI.label("", 18, Color("c8dcc5"))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.custom_minimum_size.y = 48
	column.add_child(status)
	var action := UI.button("", false, "shop")
	action.custom_minimum_size.y = 54
	action.add_theme_font_size_override("font_size", 20)
	action.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(action)
	action.pressed.connect(func(): _activate(item.id))
	_cards[item.id] = {"panel": panel, "status": status, "button": action, "portrait": portrait}


func _add_location_card(item: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UI.style(Color("203f38"), Color("799b81"), 22))
	_location_grid.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size.y = 200
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var path := LOCATIONS.portrait_path(item.id)
	if ResourceLoader.exists(path): portrait.texture = load(path)
	column.add_child(portrait)
	var title := UI.label(item.name, 27, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var description := UI.label(item.description, 18, Color("c8dcc5"))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.custom_minimum_size.y = 52
	column.add_child(description)
	var status := UI.label("", 18, Color("c8dcc5"))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(status)
	status.custom_minimum_size.y = 56
	var action := UI.button("", false, "shop")
	action.custom_minimum_size.y = 54
	column.add_child(action)
	action.autowrap_mode = TextServer.AUTOWRAP_OFF
	action.pressed.connect(func(): _activate(item.id, true))
	_location_cards[item.id] = {"panel": panel, "button": action, "status": status}


func _show_section(locations: bool) -> void:
	_grid.visible = not locations
	_location_grid.visible = locations
	_credits.visible = not locations
	_scroll.scroll_vertical = 0
	for i in range(2): UI.apply_button(_tab_buttons[i], (i == 1) == locations)


func _build_confirmation() -> void:
	_confirm = ColorRect.new()
	_confirm.color = Color(0, 0, 0, 0.72)
	add_child(_confirm)
	_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_confirm.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 560
	panel.add_theme_stylebox_override("panel", UI.style(Color("233f3c"), UI.GOLD, 24))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	_confirmation = UI.label("", 26, UI.CREAM)
	_confirmation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_confirmation)
	_buy = UI.button("Придбати й обрати", true, "shop")
	_buy.add_theme_font_size_override("font_size", 24)
	column.add_child(_buy)
	_buy.pressed.connect(_purchase)
	var cancel := UI.button("Скасувати", false, "back")
	column.add_child(cancel)
	cancel.pressed.connect(_cancel)
	_confirm.hide()


func _begin_drag(at: Vector2, pointer: int) -> void:
	if _pointer != -2 or not _scroll.get_global_rect().has_point(at): return
	if _scroll.get_v_scroll_bar().get_global_rect().has_point(at): return
	_pointer = pointer
	_drag_origin = at
	_drag_scroll = _scroll.scroll_vertical
	_dragging = false


func _move_drag(at: Vector2) -> void:
	var travel := at - _drag_origin
	if not _dragging and travel.length() < 10: return
	_dragging = true
	_scroll.scroll_vertical = roundi(_drag_scroll - travel.y)
	get_viewport().set_input_as_handled()


func _end_drag() -> void:
	_pointer = -2
	if not _dragging: return
	_dragging = false
	# A swipe over a Buy button must cancel its press, never buy or select.
	var cancel := InputEventMouseButton.new()
	cancel.button_index = MOUSE_BUTTON_LEFT
	cancel.pressed = false
	cancel.canceled = true
	get_viewport().push_input(cancel, true)
	get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _confirm.visible: return
	if event is InputEventScreenTouch:
		if event.pressed: _begin_drag(event.position, event.index)
		elif event.index == _pointer: _end_drag()
	elif event is InputEventScreenDrag and event.index == _pointer:
		_move_drag(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed: _begin_drag(event.position, -1)
		elif _pointer == -1: _end_drag()
	elif event is InputEventMouseMotion and _pointer == -1:
		_move_drag(event.position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pointer = -2
		_dragging = false


func _resize() -> void:
	if not is_instance_valid(_grid): return
	_grid.columns = maxi(1, mini(4, int((size.x - 56) / 275.0)))
	_location_grid.columns = mini(LOCATIONS.ENTRIES.size(),3 if size.x >= 1200 and LOCATIONS.ENTRIES.size() % 3 == 0 else 2 if size.x >= 860 else 1)


func _refresh() -> void:
	_wallet.text = "%s ★" % CourseProgress.money(CourseProgress.profile.wallet)
	for item in CATALOG.shop_entries():
		var card: Dictionary = _cards[item.id]
		var owned: bool = CourseProgress.owns_companion(item.id)
		var selected: bool = CourseProgress.selected_companion() == item.id
		var affordable: bool = CourseProgress.profile.wallet >= item.price
		card.status.text = "Твій друг" if owned else "Безкоштовно" if item.price == 0 else "%s ★" % CourseProgress.money(item.price) + ("\nБракує %s ★" % CourseProgress.money(item.price - CourseProgress.profile.wallet) if not affordable else "")
		UI.set_action(card.button, "Обрано" if selected else "Обрати" if owned else "Додати" if item.price == 0 else "Придбати", "check" if owned else "shop")
		card.button.disabled = selected or (not owned and not affordable)
		card.panel.get_theme_stylebox("panel").border_color = UI.GOLD if selected else Color("799b81")
	for item in LOCATIONS.ENTRIES:
		var card: Dictionary = _location_cards[item.id]
		var owned: bool = CourseProgress.owns_location(item.id)
		var selected: bool = CourseProgress.selected_location() == item.id
		var affordable: bool = CourseProgress.profile.wallet >= item.price
		UI.set_action(card.button, "Обрано" if selected else "Обрати" if owned else "Придбати", "check" if owned else "shop")
		card.button.disabled = selected or (not owned and not affordable)
		card.status.text = "Твоя локація" if owned else "%s ★" % CourseProgress.money(item.price) + ("\nБракує %s ★" % CourseProgress.money(item.price - CourseProgress.profile.wallet) if not affordable else "")
		card.panel.get_theme_stylebox("panel").border_color = UI.GOLD if selected else Color("799b81")
	if _confirm.visible:
		var item: Dictionary = LOCATIONS.entry(_pending_id) if _pending_location else CATALOG.entry(_pending_id)
		var available: bool = not item.is_empty() if _pending_location else CATALOG.is_available(_pending_id)
		var owned: bool = CourseProgress.owns_location(_pending_id) if _pending_location else CourseProgress.owns_companion(_pending_id)
		_buy.disabled = not available or item.is_empty() or owned or CourseProgress.profile.wallet < item.get("price", 0)


func _activate(id: String, location: bool = false) -> void:
	var item: Dictionary = LOCATIONS.entry(id) if location else CATALOG.entry(id)
	if item.is_empty() or (not location and not CATALOG.is_available(id)): return
	var owned: bool = CourseProgress.owns_location(id) if location else CourseProgress.owns_companion(id)
	if owned:
		if location: CourseProgress.select_location(id)
		else: CourseProgress.select_companion(id)
		return
	if CourseProgress.profile.wallet < item.price: return
	_pending_id = id
	_pending_location = location
	_confirmation.text = "%s\n\nДодати до друзів безкоштовно?" % item.name if item.price == 0 else "%s\n\nПридбати за %s ★?\nЗірочки спишуться з рахунку." % [item.name, CourseProgress.money(item.price)]
	UI.set_action(_buy, "Додати й обрати" if item.price == 0 else "Придбати й обрати", "check" if item.price == 0 else "shop")
	_confirm.show()
	_buy.grab_focus()


func _purchase() -> void:
	# Re-check the shared wallet and inventory at the transaction boundary.
	var purchased: bool = CourseProgress.purchase_location(_pending_id) if _pending_location else CourseProgress.purchase_companion(_pending_id)
	if purchased: _cancel()


func _cancel() -> void:
	_pending_id = ""
	_pending_location = false
	_confirm.hide()
	_back.grab_focus()


func open() -> void:
	_pointer = -2
	_dragging = false
	show()
	_refresh()
	_back.grab_focus()


func go_back() -> void:
	_pointer = -2
	_dragging = false
	if _confirm.visible:
		_cancel()
		return
	CourseProgress.flush()
	hide()
	closed.emit()


func _show_model_credits() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Автори моделей"
	dialog.dialog_text = "Тварини: iRahulRajput · sketchfab.com/rt699448\nВовк «fantasy wolf animation»: blam\nsketchfab.com/Blam577895 (за даними постачальника)\nМетадані GLB: hino · sketchfab.com/Slava251114\n\nCC BY 4.0 · creativecommons.org/licenses/by/4.0/\nВовки: масштаб, рідні анімації; місячний — прозорість і сяйво.\nІнші моделі: текстури, скелет, анімації та забарвлення."
	dialog.add_button("iRahulRajput", false, "source")
	dialog.add_button("blam", false, "wolf")
	dialog.add_button("Джерело вовка", false, "wolf_model")
	var sources := {"source": "https://sketchfab.com/rt699448", "wolf": "https://sketchfab.com/Blam577895", "wolf_model": "https://sketchfab.com/3d-models/fantasy-wolf-animation-11c6c9eb79d940ce90aa32cc420ca22c"}
	dialog.custom_action.connect(func(action): OS.shell_open(sources[action]))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()
