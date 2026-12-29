extends SceneTree
## Integration coverage for default running, touch/keyboard toggles and overlays.

var _checks := 0
var _failures := 0
var _game: Node3D
var _button: Button


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
	await process_frame
	await root.get_node("SceneLoader").wait_until_idle()


func _touch(index: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = down
	root.push_input(event)


func _key(down: bool, repeat: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_SHIFT
	event.pressed = down
	event.echo = repeat
	root.push_input(event)


func _run() -> void:
	root.get_node("GameSettings").child_mode = false
	root.get_node("GameSettings").study_mode = 0
	root.size = Vector2i(1280, 720)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	root.add_child(_game)
	current_scene = _game
	await _frames(40)
	_game.get_node("PauseMenu").set_paused(false)
	_button = _game.get_node("MobileControls/RunButton")
	var jump: Button = _game.get_node("MobileControls/JumpButton")
	var joystick: Control = _game.get_node("MobileControls/Joystick")
	var menu = _game.get_node("PauseMenu")
	_check(_game.player.running_enabled and _button.button_pressed and _button.text == "Біг", "Running must be selected and visible at startup.")
	_check(not _button.get_global_rect().intersects(jump.get_global_rect()) and _button.get_global_rect().end.x < jump.get_global_rect().position.x, "Mode switch must sit beside jump without covering it.")
	_check(not _button.get_global_rect().intersects(joystick.get_global_rect()), "Mode switch must not overlap the joystick.")

	Input.action_press("ui_up")
	await _frames(30)
	_check(_game.player.fox_animator.state == &"run" and _game.player.velocity.length() > 3.8, "Forward input must run without holding Shift.")
	_button.pressed.emit()
	await _frames(30)
	_check(not _game.player.running_enabled and _button.text == "Крок" and not _button.button_pressed, "A button press must select walking and update its label.")
	_check(_game.player.fox_animator.state == &"walk" and absf(_game.player.velocity.z) < 2.1, "The same held movement input must smoothly slow to walking.")
	Input.action_release("ui_up")
	await _frames(20)

	_key(true)
	await _frames(1)
	_check(_game.player.running_enabled and _button.text == "Біг", "Shift must toggle the mode and update the touch button.")
	_key(true, true)
	await _frames(1)
	_check(_game.player.running_enabled, "Keyboard auto-repeat must not toggle the mode again.")
	_key(false)
	await _frames(1)

	# Keep finger 0 on the joystick while finger 1 switches the mode.
	var stick_position := joystick.get_global_rect().get_center() + Vector2(0, -42)
	_touch(0, stick_position, true)
	await _frames(1)
	var direction: Vector2 = joystick.direction
	_check(direction.y < -0.5, "The joystick must accept the first finger.")
	var button_center := _button.get_global_rect().get_center()
	_touch(1, button_center, true)
	await _frames(1)
	_check(not _game.player.running_enabled and _button.text == "Крок", "A second finger must switch modes while the joystick is held.")
	_check(joystick.direction.is_equal_approx(direction), "Switching modes must leave the held joystick intact.")
	_touch(1, button_center, false)
	await _frames(1)
	_check(not _game.player.running_enabled, "Releasing the touch must not toggle twice.")
	_touch(0, stick_position, false)
	await _frames(1)
	_check(joystick.direction == Vector2.ZERO, "Releasing the joystick must still stop movement.")

	# Simulated primary touch also creates mouse input on Android/desktop.
	_touch(0, button_center, true)
	_touch(0, button_center, false)
	await _frames(1)
	_check(_game.player.running_enabled, "A primary touch must toggle exactly once.")
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.position = button_center
	emulated.pressed = true
	root.push_input(emulated)
	emulated = emulated.duplicate()
	emulated.pressed = false
	root.push_input(emulated)
	await _frames(1)
	_check(_game.player.running_enabled, "Emulated mouse events must not duplicate the touch toggle.")

	# A real mouse click must still operate the button on desktop.
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = button_center
	mouse.pressed = true
	root.push_input(mouse)
	mouse = mouse.duplicate()
	mouse.pressed = false
	root.push_input(mouse)
	await _frames(1)
	_check(not _game.player.running_enabled and _button.text == "Крок", "A real mouse click must switch to walking.")

	# Jumping still works while running, including a mode change in midair.
	_button.pressed.emit()
	Input.action_press("ui_up")
	await _frames(20)
	Input.action_press("ui_accept")
	await _frames(10)
	Input.action_release("ui_accept")
	_check(not _game.player.is_on_floor() and _game.player.velocity.y > 0.0, "Running must retain a real upward jump.")
	_button.pressed.emit()
	_check(not _game.player.running_enabled and _button.text == "Крок", "Switching mode during a jump must keep the UI in sync.")
	Input.action_release("ui_up")
	await _frames(80)
	_check(_game.player.is_on_floor(), "A running jump must land back on the terrain.")
	_check(not Input.is_action_pressed("ui_accept") and not _game.player.camera_dragging, "Mode clicks must not leave jump or camera input stuck.")

	menu.set_paused(true)
	_button.pressed.emit()
	_key(true)
	_key(false)
	_touch(1, button_center, true)
	_touch(1, button_center, false)
	await _frames(3)
	_check(not _game.player.running_enabled and not _game.get_node("MobileControls").visible, "Pause must hide and lock the selected movement mode.")
	menu.set_paused(false)
	_check(not _game.player.running_enabled and _button.text == "Крок", "Resume must preserve the selected mode.")
	while _game.lesson.state == _game.lesson.State.PLAYING:
		_game.lesson.submit_letter(_game.lesson.expected_letter())
	await _frames(2)
	_button.pressed.emit()
	_check(not _game.player.running_enabled and not _game.player.controls_enabled, "Word results must not accept movement mode changes.")
	while _game.celebration.active:
		await physics_frame
	_game.hud._next_button.pressed.emit()
	await _frames(2)
	_button.pressed.emit()
	_check(_game.lesson.state == _game.lesson.State.PENALTY_WARNING and not _game.player.running_enabled, "The penalty warning must also lock the mode.")
	_game.hud._next_button.pressed.emit()
	await _frames(3)
	_check(_game.lesson.word_number == 2 and _game.player.controls_enabled and not _game.player.running_enabled and _button.text == "Крок", "The next word must preserve walking mode.")

	# Use the actual restart action to verify the new scene's default.
	menu._restart()
	await scene_changed
	_game = current_scene
	await _frames(3)
	_button = _game.get_node("MobileControls/RunButton")
	_check(_game.player.running_enabled and _button.button_pressed and _button.text == "Біг", "Restart must restore running mode.")
	print("MOVEMENT MODE TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)
