extends SceneTree
## Run with --headless --fixed-fps 60 --path . --script res://tests/fox_animation_test.gd

var _checks := 0
var _failures := 0
var _game: Node3D
var _fox: CharacterBody3D
var _animator: Node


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


func _run() -> void:
	_game = load("res://scenes/main.tscn").instantiate()
	var original_actor := _game.get_node("Fox")
	_game.remove_child(original_actor)
	original_actor.free()
	_game.add_child(load("res://scenes/characters/fox.tscn").instantiate())
	_game.get_node("World").generation_seed = 42
	_game.get_node("WordGame").lesson_seed = 42
	root.add_child(_game)
	current_scene = _game
	_fox = _game.get_node("Fox")
	_animator = _fox.get_node("FoxAnimator")
	await _frames(90)
	_check(_fox.running_enabled, "New games must start in running mode.")
	_fox.toggle_running_mode()
	_check(_fox.is_on_floor() and _animator.state == &"idle", "Fox must settle into idle on the meadow.")
	_check(not _fox.animation_player.active, "Imported playback must not overwrite the new skeletal animation.")
	await _frames(350)
	_check(_animator.state == &"bored", "Bored animation must start after the inactivity delay.")
	var head: int = _animator._bones["head"]
	var before: Quaternion = _animator._skeleton.get_bone_pose_rotation(head)
	await _frames(50)
	var after: Quaternion = _animator._skeleton.get_bone_pose_rotation(head)
	_check(before.angle_to(after) > 0.03, "Bored fox must actually move its head.")
	var menu = _game.get_node("PauseMenu")
	menu.set_paused(true)
	var old_idle: float = _animator.idle_time
	var old_pose: Transform3D = _animator._skeleton.get_bone_pose(head)
	await _frames(30)
	_check(is_equal_approx(_animator.idle_time, old_idle), "Pause must freeze the boredom timer.")
	_check(_animator._skeleton.get_bone_pose(head).is_equal_approx(old_pose), "Pause must freeze skeletal animation.")
	menu.set_paused(false)

	Input.action_press("ui_up")
	await _frames(2)
	_check(_animator.state != &"bored" and _animator.idle_time == 0.0, "Movement must immediately cancel boredom.")
	await _frames(35)
	_check(_animator.state == &"walk", "Forward motion must use the walking gait.")
	await _check_gait("forward")
	Input.action_release("ui_up")
	await _frames(30)
	_check(_animator.state == &"idle" and _animator.movement_weight < 0.01, "Stopping must end the gait promptly.")
	var stop_position := _fox.global_position
	await _frames(30)
	_check(_fox.global_position.distance_to(stop_position) < 0.005, "Stopped fox must not drift.")

	Input.action_press("ui_down")
	await _frames(35)
	var backward_start := _fox.position.z
	await _check_gait("backward")
	_check(_fox.position.z > backward_start + 1.0, "Backing up must move in the correct direction.")
	Input.action_release("ui_down")
	await _frames(30)
	Input.action_press("ui_right")
	await _frames(15)
	_check(_animator.state == &"turn", "Turning in place must use stepping instead of idle.")
	await _frames(45)
	Input.action_release("ui_right")
	await _frames(30)

	# Return to the clear, flat starting glade for measuring takeoff and landing.
	_fox.position = Vector3(0.0, 0.15, 0.0)
	_fox.rotation.y = 0.0
	_fox.velocity = Vector3.ZERO
	await _frames(30)
	var hips: int = _animator._bones["hips"]
	var standing_height: float = _animator._skeleton.get_bone_pose_position(hips).y
	Input.action_press("ui_accept")
	await _frames(3)
	_check(_animator.state == &"anticipation", "Jump must begin with a short anticipation pose.")
	_check(_animator._skeleton.get_bone_pose_position(hips).y < standing_height - 0.003, "Fox must crouch before takeoff.")
	Input.action_release("ui_accept")
	await _frames(7)
	_check(_animator.state == &"jump_rise" and _fox.velocity.y > 0.0, "Anticipation must lead to a real jump.")
	var air_phase: float = _animator.gait_phase
	var seen_fall := false
	var seen_landing := false
	var top := _fox.position.y
	var landing_crouch := standing_height
	for frame in range(85):
		await _frames(1)
		top = maxf(top, _fox.position.y)
		if not _fox.is_on_floor():
			_check(is_equal_approx(air_phase, _animator.gait_phase), "Walking cycle must not continue in midair.")
		if _animator.state == &"jump_fall":
			seen_fall = true
		if _animator.state == &"landing":
			seen_landing = true
			landing_crouch = minf(landing_crouch, _animator._skeleton.get_bone_pose_position(hips).y)
	_check(top > 0.8, "Jump must retain its intended height.")
	_check(seen_fall and seen_landing, "Jump must pass through falling and landing poses.")
	_check(landing_crouch < standing_height - 0.005, "Landing must visibly absorb the impact.")
	_check(_fox.is_on_floor() and _animator.state == &"idle", "Landing must recover to standing.")

	# Select running without holding a keyboard sprint action.
	_check(not _fox.running_enabled, "Walking mode must persist throughout movement and jumping.")
	_check(InputMap.action_get_events("run")[0].physical_keycode == KEY_SHIFT, "The movement mode shortcut must use Shift.")
	_fox.toggle_running_mode()
	Input.action_press("ui_up")
	await _frames(50)
	_check(_animator.state == &"run" and absf(_fox.velocity.z) > 3.5, "Enabling running must select a faster gait.")
	await _check_gait("running")
	Input.action_release("ui_up")
	await _frames(35)
	_check(_animator.state == &"idle", "Running must also recover to idle.")

	# Actual collision, not held input, determines whether feet should be walking.
	_fox.position = Vector3(0.0, _game.world.get_height_at(0.0, -48.0) + 0.2, -48.0)
	_fox.velocity = Vector3.ZERO
	Input.action_press("ui_up")
	await _frames(160)
	_check(_animator.state == &"idle" and _animator.movement_weight < 0.01, "Fox blocked by the fence must stop walking in place.")
	_check(_animator.idle_time == 0.0, "Held movement input must prevent boredom even at a wall.")
	Input.action_release("ui_up")
	print("FOX ANIMATION TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_gait(label: String) -> void:
	var previous: Array[Vector3] = []
	var previous_stance: Array[bool] = []
	for leg in _animator._legs:
		previous.append(_animator._skeleton.to_global(_animator._skeleton.get_bone_global_pose(leg["foot"]).origin))
		previous_stance.append(not leg["was_swinging"])
	var max_slip := 0.0
	var max_error := 0.0
	var worst_leg := ""
	var stance_samples := 0
	var lifted_samples := 0
	for frame in range(120):
		await _frames(1)
		for i in range(_animator._legs.size()):
			var leg: Dictionary = _animator._legs[i]
			var foot: Vector3 = _animator._skeleton.to_global(_animator._skeleton.get_bone_global_pose(leg["foot"]).origin)
			var stance: bool = not leg["was_swinging"]
			if stance and previous_stance[i]:
				max_slip = maxf(max_slip, Vector2(foot.x - previous[i].x, foot.z - previous[i].z).length())
				stance_samples += 1
			if not stance:
				lifted_samples += 1
			if leg["reach_error"] > max_error:
				max_error = leg["reach_error"]
				worst_leg = "%s target=%s local=%s" % [_animator._skeleton.get_bone_name(leg["foot"]), leg["target"], _animator._skeleton.to_local(leg["target"])]
			previous[i] = foot
			previous_stance[i] = stance
	# Gallop has shorter contacts and a real suspension period, unlike walking.
	var minimum_stance_samples := 60 if label == "running" else 100
	_check(stance_samples > minimum_stance_samples and lifted_samples > 100, "%s: legs must alternate support and recovery." % label)
	_check(max_slip < 0.01, "%s: planted feet must not slide (maximum %.3fm/frame)." % [label, max_slip])
	_check(max_error < 0.06, "%s: foot targets must remain within natural leg reach (maximum %.3fm)." % [label, max_error])
	print("Gait ", label, ": max planted slip=", max_slip, "m, max reach error=", max_error, "m")
	print("Largest reach: ", worst_leg)
