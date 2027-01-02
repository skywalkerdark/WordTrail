extends Control
signal closed
const UI = preload("res://scripts/ui/menu_theme.gd")
var _column: VBoxContainer
var _allowed := false
var _expected := 0
var _answer: LineEdit
var _gate_error: Label
var _confirm_action := ""
var _busy_label: Label
var _dot_time := 0.0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.10, 0.09, 0.96)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 680
	panel.add_theme_stylebox_override("panel", UI.style(Color("193f39"), Color("8caf8c"), 26))
	center.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(680, minf(540, get_viewport_rect().size.y - 100))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)
	UI.balance_scrollbar(scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_theme_constant_override("separation", 10)
	scroll.add_child(_column)
	PlayerAccount.changed.connect(_on_changed)
	get_viewport().size_changed.connect(func(): scroll.custom_minimum_size.y = minf(540, get_viewport_rect().size.y - 100))
	hide()

func _process(delta: float) -> void:
	if not visible or not is_instance_valid(_busy_label): return
	_dot_time += delta
	_busy_label.text = "З'єднуємося" + ".".repeat(1 + int(_dot_time * 2.0) % 3)

func _text(caption: String, size_value: int = 21, color: Color = UI.CREAM) -> Label:
	var label := UI.label(caption, size_value, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 580
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_column.add_child(label)
	return label

func _button(caption: String, action: Callable, icon_name: String = "check", primary: bool = false, pending: bool = false) -> Button:
	var button := UI.button(caption, primary, icon_name)
	button.custom_minimum_size = Vector2(540, 52)
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.add_theme_font_size_override("font_size", 23)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.disabled = pending
	_column.add_child(button)
	button.pressed.connect(action)
	return button

func _clear() -> void:
	_busy_label = null
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()

func open() -> void:
	_allowed = false
	_confirm_action = ""
	show()
	_show_gate()

func _show_gate() -> void:
	_clear()
	_text("Керування акаунтом", 32, UI.GOLD)
	_text("Щоб відкрити цей розділ, розв'яжіть приклад.")
	var first := randi_range(12, 29)
	var second := randi_range(7, 18)
	_expected = first + second
	_text("%d + %d = ?" % [first, second], 34)
	_answer = LineEdit.new()
	_answer.custom_minimum_size = Vector2(260, 54)
	_answer.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_answer.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_answer.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_answer.max_length = 3
	_answer.add_theme_font_size_override("font_size", 26)
	_column.add_child(_answer)
	_answer.text_submitted.connect(func(_value): _check_answer())
	_gate_error = _text("", 18, Color("ffb9a2"))
	_button("Відкрити", _check_answer, "check", true)
	_button("Назад", go_back, "back")
	_answer.grab_focus()

func _check_answer() -> void:
	if not _answer.text.is_valid_int() or int(_answer.text) != _expected:
		_gate_error.text = "Спробуйте ще раз."
		_answer.clear()
		return
	_allowed = true
	_render()
	if PlayerAccount.enabled: PlayerAccount.reconnect()

func _on_changed() -> void:
	if visible and _allowed: _render()

func _render() -> void:
	if not _allowed: return
	_clear()
	_text("Обліковий запис", 32, UI.GOLD)
	if not _confirm_action.is_empty():
		var deleting := _confirm_action == "delete"
		if _confirm_action.begins_with("device:"):
			_text("Від'єднати цей пристрій?")
			_text("На ньому потрібно буде знову ввійти. Локальний прогрес залишиться.", 20)
			_button("Так, від'єднати", _perform_confirm, "check", true, PlayerAccount.busy)
			_button("Скасувати", func(): _confirm_action = ""; _render(), "back")
			return
		_text("Видалити обліковий запис?" if deleting else "Вийти з облікового запису?")
		_text("Сеанси на всіх пристроях буде завершено. Локальний прогрес у грі залишиться." if deleting else "Локальний прогрес залишиться на цьому пристрої.", 20)
		_button("Так, видалити" if deleting else "Так, вийти", _perform_confirm, "check", true, PlayerAccount.busy)
		_button("Скасувати", func(): _confirm_action = ""; _render(), "back")
		return
	var signed_in: bool = PlayerAccount.is_registered()
	_text("Ваш обліковий запис" if signed_in else "Гостьовий профіль", 26)
	_text("Прогрес зберігається на цьому пристрої. Синхронізація ще не ввімкнена.", 18, Color("bfd5c0"))
	if PlayerAccount.busy: _busy_label = _text("З'єднуємося…", 20, UI.GOLD)
	if not PlayerAccount.last_error.is_empty(): _text(PlayerAccount.last_error, 19, Color("ffb9a2"))
	if PlayerAccount.login_status in ["pending", "processing", "verified"]:
		if PlayerAccount.login_status == "verified":
			_text("Вхід у браузері підтверджено. Продовжити з цим акаунтом?")
			_button("Підтвердити вхід", PlayerAccount.confirm_login, "check", true, PlayerAccount.busy)
		else:
			_text("Завершіть вхід у браузері та поверніться до гри.")
		_button("Скасувати вхід", PlayerAccount.cancel_login, "back", false, PlayerAccount.busy)
	else:
		for provider in PlayerAccount.providers:
			var caption := "Увійти через Google" if provider == "google" else "Увійти через Apple"
			_button(caption, _sign_in.bind(provider), "check", true, PlayerAccount.busy)
		if PlayerAccount.providers.is_empty() and PlayerAccount.online:
			_text("Вхід через Google або Apple стане доступним пізніше.", 20)
		if not PlayerAccount.online:
			_button("Спробувати з'єднатися", PlayerAccount.reconnect, "restart", false, PlayerAccount.busy)
		if PlayerAccount.needs_new_guest:
			_button("Новий гостьовий профіль", _new_guest, "child", false, PlayerAccount.busy)
		if signed_in and PlayerAccount.online:
			_text("Пристрої", 24, UI.GOLD)
			for device in PlayerAccount.devices:
				_text(str(device.get("label", "WordTrail")) + (" · цей пристрій" if device.get("current", false) else ""), 19)
				if not device.get("current", false):
					_button("Від'єднати пристрій", _ask_revoke.bind(str(device.id)), "close", false, PlayerAccount.busy)
			_button("Вийти з акаунта", func(): _confirm_action = "logout"; _render(), "back", false, PlayerAccount.busy)
			_button("Видалити акаунт", func(): _confirm_action = "delete"; _render(), "delete", false, PlayerAccount.busy)
	_button("Готово", go_back, "check")

func _sign_in(provider: String) -> void:
	var url: String = await PlayerAccount.start_login(provider)
	if not url.is_empty() and OS.shell_open(url) != OK:
		await PlayerAccount.cancel_login()
		PlayerAccount.last_error = "Не вдалося відкрити браузер. Спробуйте ще раз."
		_render()

func _ask_revoke(identifier: String) -> void:
	_confirm_action = "device:" + identifier
	_render()

func _perform_confirm() -> void:
	if _confirm_action.begins_with("device:"):
		var identifier := _confirm_action.trim_prefix("device:")
		_confirm_action = ""
		await PlayerAccount.revoke_device(identifier)
		_render()
		return
	var deleting := _confirm_action == "delete"
	_confirm_action = ""
	await PlayerAccount.leave_account(deleting)
	_render()

func _new_guest() -> void:
	await PlayerAccount.new_guest()
	_render()

func go_back() -> void:
	if not _confirm_action.is_empty():
		_confirm_action = ""
		_render()
		return
	_allowed = false
	hide()
	closed.emit()
