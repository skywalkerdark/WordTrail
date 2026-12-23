extends Button
@onready var _tracker = get_node("../../ScentTracker")

func _ready() -> void:
	pressed.connect(_request)
	tooltip_text = "Вистежити потрібну букву (F)"

func _process(_delta: float) -> void:
	disabled = not _tracker.can_request()
	text = "Шукаю сліди" if _tracker.sniffing else "Вистежити"

func _request() -> void:
	if _tracker.request_hint():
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
