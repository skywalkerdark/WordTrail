extends "res://scripts/ui/action_button.gd"
## Persistent movement mode, independent of held joystick and jump input.

const RUN_ICON = preload("res://assets/icons/run.svg")
const WALK_ICON = preload("res://assets/icons/walk.svg")

@onready var _player = get_node("../../Fox")


func _ready() -> void:
	super._ready()
	pressed.connect(_player.toggle_running_mode)
	_player.running_mode_changed.connect(_update_mode)
	_update_mode(_player.running_enabled)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or disabled or not _player.controls_enabled:
		return
	# Handle every finger directly so a held joystick cannot occupy this button.
	if event is InputEventScreenTouch and event.pressed and get_global_rect().has_point(event.position):
		_player.toggle_running_mode()
		get_viewport().set_input_as_handled()
	# A touch also produces mouse events on some devices; do not toggle twice.
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()


func _update_mode(is_running: bool) -> void:
	set_pressed_no_signal(is_running)
	set_action("Біг" if is_running else "Крок", RUN_ICON if is_running else WALK_ICON, ("Перейти на крок" if is_running else "Перейти на біг") + " (R)")
