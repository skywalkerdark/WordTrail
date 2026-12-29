extends SceneTree
## Real-scene checks for delayed follow, manual orbit, pause and collisions.

var _checks := 0
var _failures := 0
var _game: Node3D
var _fox: CharacterBody3D
var _rig: SpringArm3D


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


func _lag() -> float:
	return angle_difference(_fox.global_rotation.y, _rig.global_rotation.y)


func _mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = Vector2(640, 360)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event)


func _motion(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = Vector2(640, 360)
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event)


func _run() -> void:
	var settings = root.get_node("GameSettings")
	var previous_turn_speed: float = settings.turn_speed
	settings.turn_speed = 1.0
	root.size = Vector2i(1280, 720)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	_game.get_node("WordGame").lesson_seed = 42
	root.add_child(_game)
	current_scene = _game
	_fox = _game.player
	_rig = _fox.get_node("SpringArm3D")
	await _frames(45)
	_game.get_node("PauseMenu").set_paused(false)
	_check(absf(_lag()) < 0.001, "At startup the camera must face forward behind the fox.")
	var start_yaw := _fox.global_rotation.y
	Input.action_press("ui_up")
	Input.action_press("ui_right")
	await _frames(18)
	var fox_turn := absf(angle_difference(start_yaw, _fox.global_rotation.y))
	var camera_turn := absf(angle_difference(start_yaw, _rig.global_rotation.y))
	_check(fox_turn > 0.4 and camera_turn < fox_turn * 0.6, "The fox must turn first while the camera follows more slowly.")
	await _frames(42)
	_check(rad_to_deg(_lag()) > 35.0 and rad_to_deg(_lag()) < 52.0, "A sustained turn must show the fox from the side, without orbiting in front.")
	var previous_yaw := _rig.global_rotation.y
	var largest_step := 0.0
	var largest_lag := 0.0
	for frame in range(120):
		await _frames(1)
		largest_step = maxf(largest_step, absf(angle_difference(previous_yaw, _rig.global_rotation.y)))
		largest_lag = maxf(largest_lag, absf(_lag()))
		previous_yaw = _rig.global_rotation.y
	_check(largest_step < 0.06, "Camera yaw must stay smooth when crossing the +/- PI boundary.")
	_check(rad_to_deg(largest_lag) <= 75.1, "Automatic follow must keep its configured maximum lag.")
	var camera: Camera3D = _rig.get_node("Camera3D")
	_check(camera.is_position_in_frustum(_fox.global_position + Vector3.UP * 0.8), "The fox must stay in the camera view during a turn.")
	var expected_pivot := _fox.global_position + Vector3.UP * 2.5
	_check(_rig.global_position.distance_to(expected_pivot) < 0.001, "Delayed yaw must not make the camera pivot drift away from the fox.")

	var menu = _game.get_node("PauseMenu")
	menu.set_paused(true)
	var paused_pose := _rig.global_transform
	await _frames(12)
	_check(_rig.global_transform.is_equal_approx(paused_pose), "Pause must freeze the camera without advancing the catch-up.")
	Input.action_release("ui_right")
	Input.action_release("ui_up")
	menu.set_paused(false)
	await _frames(120)
	_check(absf(_lag()) < 0.03, "After a turn the camera must settle smoothly behind the fox.")
	Input.action_press("ui_left")
	await _frames(60)
	_check(rad_to_deg(_lag()) < -35.0, "Left turns must produce the same delayed side view in the opposite direction.")
	Input.action_release("ui_left")
	await _frames(150)

	_mouse(true)
	_motion(Vector2(480, 160))
	_check(_fox.camera_dragging and absf(_lag()) > deg_to_rad(120), "Manual orbit must allow looking around beyond the automatic lag limit.")
	var manual_yaw := _rig.global_rotation.y
	Input.action_press("ui_right")
	Input.action_press("ui_up")
	await _frames(20)
	_check(absf(angle_difference(manual_yaw, _rig.global_rotation.y)) < 0.001, "Automatic follow must not fight manual orbit while the fox turns.")
	_check(_rig.global_position.distance_to(_fox.global_position + Vector3.UP * 2.5) < 0.001, "Manual orbit must still follow the moving fox's position.")
	_motion(Vector2(0, 10000))
	_check(is_equal_approx(_rig.rotation.x, deg_to_rad(-60)), "Manual orbit must retain its lower pitch limit.")
	_motion(Vector2(0, -10000))
	_check(is_equal_approx(_rig.rotation.x, deg_to_rad(20)), "Manual orbit must retain its upper pitch limit.")
	Input.action_release("ui_right")
	Input.action_release("ui_up")
	var before_release := _rig.global_rotation.y
	_mouse(false)
	await _frames(1)
	_check(not _fox.camera_dragging and absf(angle_difference(before_release, _rig.global_rotation.y)) < 0.1, "Releasing manual orbit must begin a gentle return without snapping to the lag cap.")
	await _frames(180)
	_check(absf(_lag()) < 0.01 and absf(_rig.rotation.x) < 0.01, "Manual orbit must recover its normal yaw and pitch.")

	# Preserve the spring arm's real collision avoidance while it follows in world space.
	var wall := StaticBody3D.new()
	_game.add_child(wall)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6, 6, 0.4)
	collision.shape = shape
	wall.add_child(collision)
	wall.global_basis = _rig.global_basis
	wall.global_position = _rig.global_position + _rig.global_basis.z * 2.5
	await _frames(6)
	_check(_rig.get_hit_length() > 1.0 and _rig.get_hit_length() < 3.0, "The camera must pull in before an obstacle behind the fox.")
	_check(camera.global_position.distance_to(_rig.global_position) < 3.0, "The actual camera must respect the spring arm collision distance.")
	wall.queue_free()
	await _frames(6)
	_check(_rig.get_hit_length() > 4.5, "The camera must recover its normal distance after the obstacle is removed.")

	_mouse(true)
	_motion(Vector2(80, 20))
	menu.set_paused(true)
	_check(not _fox.camera_dragging, "Opening the menu must release manual camera input.")
	menu.set_paused(false)
	await _frames(180)
	_check(absf(_lag()) < 0.01, "Resuming must recover from interrupted manual orbit.")
	menu._restart()
	await scene_changed
	_game = current_scene
	_fox = _game.player
	_rig = _fox.get_node("SpringArm3D")
	await _frames(5)
	_check(absf(_lag()) < 0.001 and not _fox.camera_dragging, "Restart must initialize a fresh centered camera.")
	settings.turn_speed = previous_turn_speed
	print("CAMERA FOLLOW TESTS: %d checks, %d failures; max turn lag %.1f degrees, max step %.2f degrees" % [_checks, _failures, rad_to_deg(largest_lag), rad_to_deg(largest_step)])
	quit(1 if _failures else 0)
