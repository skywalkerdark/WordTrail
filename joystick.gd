extends Control

var direction = Vector2.ZERO
var is_dragging = false
var touch_index := -1

@onready var knob: Panel = $Knob


func _ready():
	_reset_knob()


func _gui_input(event):
	# Сенсорное управление
	if event is InputEventScreenTouch:
		if event.pressed and touch_index == -1:
			touch_index = event.index
			is_dragging = true
			_update_joystick(event.position)
		elif not event.pressed and event.index == touch_index:
			_release_joystick()

	elif event is InputEventScreenDrag and is_dragging and event.index == touch_index:
		_update_joystick(event.position)

	# Управление мышью для тестирования на ПК
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				is_dragging = true
				_update_joystick(event.position)
			else:
				_release_joystick()

	elif event is InputEventMouseMotion and is_dragging:
		_update_joystick(event.position)

	accept_event()


func _update_joystick(position: Vector2):
	var center = size / 2.0
	var offset = position - center

	var max_distance = (size.x - knob.size.x) / 2.0

	if offset.length() > max_distance:
		offset = offset.normalized() * max_distance

	direction = offset / max_distance

	knob.position = center + offset - knob.size / 2.0


func _release_joystick():
	touch_index = -1
	is_dragging = false
	direction = Vector2.ZERO
	_reset_knob()


func reset() -> void:
	_release_joystick()


func _reset_knob():
	knob.position = (size - knob.size) / 2.0
