extends SceneTree
var _checks := 0
var _failures := 0
var _game: Node3D
func _initialize() -> void:
	_run.call_deferred()
func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(message)
func _frames(count: int = 4) -> void:
	for i in range(count):
		await physics_frame
	await process_frame
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()
func _length(points: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total
func _check_path(world: Node, path: PackedVector3Array, goal: Vector3) -> void:
	_check(path.size() > 1, "A reachable letter must have a scent hint.")
	for i in range(1, path.size()):
		var a := Vector2(path[i - 1].x, path[i - 1].z)
		var b := Vector2(path[i].x, path[i].z)
		_check(world.is_scent_segment_open(a, b, 0.55) and world._is_open(b, 0.55, 0.0) and world._is_open(a.lerp(b, 0.5), 0.55, 0.0), "The visible scent route must stay clear of independently checked obstacle geometry.")
		_check(b.distance_to(Vector2(goal.x, goal.z)) > 0.001, "The hint must stop short of the letter.")
		_check(absf(path[i].y - world.get_height_at(b.x, b.y)) < 0.04, "Scent must follow hills rather than cut below terrain.")
func _finish_sniff(tracker: Node) -> void:
	await _frames(ceili((tracker.sniff_duration - tracker.elapsed) * 60.0) + 5)
	for i in range(600):
		if tracker._path_task < 0:
			break
		OS.delay_msec(1)
		await _frames(1)
	_check(tracker._path_task < 0, "The background route must finish without blocking physics.")
func _check_circle(world: Node, path: PackedVector3Array, origin: Vector3) -> void:
	_check(path.size() > 40, "An open spot must support a complete search circle.")
	if path.is_empty():
		return
	_check(path[0].distance_to(path[-1]) < 0.001, "A search circle must return to its starting point.")
	_check(Vector2(path[0].x - origin.x, path[0].z - origin.z).length() < 0.001, "A circle must begin at the fox, without a teleport.")
	for i in range(1, path.size()):
		var a := Vector2(path[i - 1].x, path[i - 1].z)
		var b := Vector2(path[i].x, path[i].z)
		_check(world.is_scent_segment_open(a, b, 0.6) and world._is_open(b, 0.6, 0.0), "A complete search circle must clear trunks, rocks, bushes and fences.")
func _right() -> Area3D:
	for pickup in _game.get_node("Letters").get_children():
		if pickup.glyph == _game.lesson.expected_letter():
			return pickup
	return null
func _run() -> void:
	root.get_node("GameSettings").study_mode = 0
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	_game.get_node("WordGame").lesson_seed = 2026
	root.add_child(_game)
	current_scene = _game
	await _frames(35)
	var tracker = _game.get_node("ScentTracker")
	var button: Button = _game.get_node("MobileControls/ScentButton")
	_check(is_equal_approx(_game.letter_spawn_radius, 28.8), "Letter radius must grow by 20 percent.")
	for pickup in _game.get_node("Letters").get_children():
		var distance := Vector2(pickup.position.x, pickup.position.z).length()
		_check(distance >= 4.32 and distance <= 28.8, "New letters must stay within the 15 to 100 percent annulus.")
	_game.lesson.advance_time(tracker.search_delay)
	await _frames()
	var at: Vector3 = _game.player.position
	var camera_yaw: float = _game.player.spring_arm.global_rotation.y
	var mode: bool = _game.player.running_enabled
	var goal: Vector3 = _right().position
	var touch := InputEventScreenTouch.new()
	touch.index = 1
	touch.pressed = true
	touch.position = button.get_global_rect().get_center()
	button._input(touch)
	_check(tracker.sniffing and _game.player.tracking_active, "A second finger on the scent button must begin sniffing.")
	_check(not tracker.request_hint(), "Repeated requests must not restart an active sniff.")
	_check(tracker._target.glyph == _game.lesson.expected_letter(), "Only the required letter may be tracked.")
	Input.action_press("ui_up")
	Input.action_press("ui_accept")
	_game.player.toggle_running_mode()
	await _frames(90)
	Input.action_release("ui_up")
	Input.action_release("ui_accept")
	_check(Vector2(_game.player.position.x - at.x, _game.player.position.z - at.z).length() < 1.81 and _game.player.is_on_floor() and not _game.player._charging_jump, "Held movement and jump inputs must not override the automatic search circle.")
	_check(_game.player.running_enabled == mode, "Sniffing must preserve the selected walk/run mode.")
	_check(_game.player.fox_animator.state == &"sniff_ground" and _game.player.fox_animator._look_pitch > 0.2, "The fox must lower and sweep her nose over the ground.")
	for leg in _game.player.fox_animator._legs:
		_check(leg.reach_error < 0.06, "Sniffing must keep the paws planted within leg reach.")
	var seconds: float = _game.lesson.seconds_left
	var elapsed: float = tracker.elapsed
	var paused_transform: Transform3D = _game.player.global_transform
	_game.get_node("PauseMenu").set_paused(true)
	await _frames(30)
	_check(_game.lesson.seconds_left == seconds and tracker.elapsed == elapsed, "Pause must freeze the lesson and the sniff animation clock.")
	_check(not tracker.request_hint(), "Pause must block new hints.")
	_check(_game.player.global_transform.is_equal_approx(paused_transform), "Pause must freeze the circle position and heading.")
	_game.get_node("PauseMenu").set_paused(false)
	_game.player.spring_arm.orbit(Vector2(200, 0))
	_check(absf(angle_difference(camera_yaw, _game.player.spring_arm.global_rotation.y)) < 0.001, "An inactive drag must not rotate the camera during tracking.")
	_game.player.spring_arm.begin_orbit()
	_game.player.spring_arm.orbit(Vector2(50, 0))
	_check(absf(angle_difference(camera_yaw, _game.player.spring_arm.global_rotation.y)) > 0.1, "Manual camera orbit must work during the search circle.")
	_game.player.spring_arm.end_orbit()
	camera_yaw = _game.player.spring_arm.global_rotation.y
	var walked := 0.0
	var turned := 0.0
	var previous: Vector3 = _game.player.position
	var previous_yaw: float = _game.player.rotation.y
	var max_reach := 0.0
	var paw_contacts := [0]
	_game.player.fox_animator.paw_landed.connect(func(_foot, _run): paw_contacts[0] += 1)
	Input.action_press("ui_right")
	while tracker.elapsed < tracker.sniff_duration * 0.95:
		await _frames(1)
		var step: float = _game.player.position.distance_to(previous)
		walked += step
		turned += absf(angle_difference(previous_yaw, _game.player.rotation.y))
		_check(step < 0.04 and _game.player.is_on_floor(), "The fox must walk the loop through physics without teleporting or hopping.")
		_check(absf(angle_difference(camera_yaw, _game.player.spring_arm.global_rotation.y)) < 0.001, "The camera must hold its direction rather than orbit with the searching fox.")
		for leg in _game.player.fox_animator._legs:
			max_reach = maxf(max_reach, leg.reach_error)
		previous = _game.player.position
		previous_yaw = _game.player.rotation.y
	Input.action_release("ui_right")
	_check(walked > 4.5 and turned > 5.5, "The fox must actually walk and turn around a full search loop.")
	_check(max_reach < 0.08 and paw_contacts[0] >= 8, "Short walking steps must keep paws within reach and generate real contacts.")
	_check(Vector2(_game.player.position.x - at.x, _game.player.position.z - at.z).length() < 0.04 and absf(angle_difference(tracker._start_yaw, _game.player.rotation.y)) < 0.01, "The loop must finish at its original position and heading.")
	_check(_game.player.fox_animator.state == &"sniff_air" and _game.player.fox_animator._look_pitch < 0.1, "The fox must lift her nose to sniff the air.")
	await _finish_sniff(tracker)
	_check(not tracker.sniffing and not _game.player.tracking_active and _game.player.controls_enabled, "A finished sniff must restore movement.")
	_check(tracker.trail.visible, "The scent must appear after sniffing.")
	var vertices: PackedVector3Array = tracker.trail._mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(vertices[0].distance_to(vertices[1]) > 0.8, "The rendered ribbon must actually be wider, not merely expose a new setting.")
	_check(tracker.trail._duration >= _length(tracker.trail.points) / _game.player.walk_speed + 3.9, "A long trail must remain visible long enough to follow at walking speed.")
	var before_orbit: float = _game.player.spring_arm.global_rotation.y
	_game.player.spring_arm.begin_orbit()
	_game.player.spring_arm.orbit(Vector2(50, 0))
	_check(absf(angle_difference(before_orbit, _game.player.spring_arm.global_rotation.y)) > 0.1, "Manual camera orbit must remain available after a search circle.")
	_game.player.spring_arm.end_orbit()
	_check_path(_game.world, tracker.trail.points, goal)
	_check(absf(_length(tracker.trail.points) - tracker.full_route_length * 0.8) < 0.02, "The hint must reveal exactly eighty percent of the full navigable route.")
	var chord: float = tracker.trail.points[0].distance_to(tracker.trail.points[-1])
	_check(_length(tracker.trail.points) > chord * 1.01, "The scent must bend rather than form a shortest straight pointer.")
	var age: float = tracker.trail.age
	_game.get_node("PauseMenu").set_paused(true)
	await _frames(20)
	_check(tracker.trail.age == age, "Pause must freeze the visible trail lifetime.")
	_game.get_node("PauseMenu").set_paused(false)
	var retained: Array = tracker.trail.get_children().map(func(node): return node.get_instance_id())
	var mesh_id: int = tracker.trail._mesh.get_instance_id()
	_right()._on_body_entered(_game.player)
	_check(not tracker.trail.visible and not _game.player.tracking_active, "Picking a letter must clear the previous wave's scent immediately.")
	await _frames()
	_check(not tracker.request_hint(), "A new letter must restart the thinking delay.")
	_game.lesson.advance_time(tracker.search_delay)
	await _frames()
	_check(tracker.request_hint(), "The next letter must support a hint after its delay.")
	await _frames(210)
	tracker._start_path()
	_check(tracker._path_task >= 0, "Cancellation must also handle a submitted worker job.")
	var cancel_yaw: float = _game.player.spring_arm.global_rotation.y
	_game.lesson.advance_time(301.0)
	_check(not tracker.sniffing and not _game.player.tracking_active, "Timeout must cancel an unfinished sniff.")
	for i in range(4):
		await _frames(1)
		var yaw: float = _game.player.spring_arm.global_rotation.y
		_check(absf(angle_difference(cancel_yaw, yaw)) < 0.12, "Cancelling a half-complete circle must resume the camera without an instant angle snap.")
		cancel_yaw = yaw
	await _frames()
	for i in range(4):
		_check(tracker.request_hint(), "A fresh wave must allow a hint.")
		await _finish_sniff(tracker)
		_check(tracker.trail.get_children().map(func(node): return node.get_instance_id()) == retained and tracker.trail._mesh.get_instance_id() == mesh_id, "Repeated hints must reuse their visual nodes and mesh.")
		tracker.cancel()
	_check(not tracker.trail.visible and not _game.player.tracking_active, "Cancellation must clear both pose and visuals.")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	key.pressed = true
	button.disabled = false
	button._input(key)
	_check(tracker.sniffing, "The physical F key must start the same hint as touch.")
	await _finish_sniff(tracker)
	await _frames(ceili(tracker.trail._duration * 60.0) + 5)
	_check(not tracker.trail.visible and tracker.trail.points.is_empty(), "Scent must disappear after its finite lifetime.")

	# Exercise navigation at multiple map sizes and seeds, including obstacles.
	for map_seed in [42, 2026, 73019]:
		_game.world.generation_seed = map_seed
		_game.world.generate()
		for goal_point in _game.world.get_letter_positions(10, Vector3.ZERO, 28.8, 4.32):
			_check_path(_game.world, _game.world.get_scent_path(Vector3.ZERO, goal_point), goal_point)
	var world = load("res://scripts/world/world_generator.gd").new()
	world.world_size = Vector2(60, 80)
	world.generation_seed = 734
	world.tree_count = 48
	world.bush_count = 60
	world.rock_count = 40
	root.add_child(world)
	world.generate()
	for corner in [Vector3(25, 0, 35), Vector3(-25, 0, -35)]:
		var positions: Array[Vector3] = world.get_letter_positions(10, corner, 28.8, 4.32)
		_check(positions.size() == 10, "Corners on resized maps must still fit a full wave.")
		for point in positions:
			var distance := Vector2(point.x - corner.x, point.z - corner.z).length()
			_check(distance >= 4.32 and distance <= 28.8, "Crowded-corner fallbacks must retain the radius and exclusion zone.")
	_check_circle(world, world.get_sniff_circle(Vector3.ZERO, 0.0), Vector3.ZERO)
	# Force a right-hand obstruction; the full left-hand loop should be chosen.
	world._obstacles.append(Vector3(1.2, 0, 0.45))
	world._build_scent_obstacle_bins()
	var detour: PackedVector3Array = world.get_sniff_circle(Vector3.ZERO, 0.0)
	_check_circle(world, detour, Vector3.ZERO)
	_check(not detour.is_empty() and detour[detour.size() / 2].x < -1.5, "An obstructed right loop must select the open left loop.")
	var fence_origin := Vector3(29, 0, 0)
	_check_circle(world, world.get_sniff_circle(fence_origin, 0.0), fence_origin)
	var nearby_letters := PackedVector3Array()
	for i in range(8):
		nearby_letters.append(Vector3(sin(TAU * i / 8.0), 1.0, cos(TAU * i / 8.0)))
	_check(world.get_sniff_circle(Vector3.ZERO, 0.0, 0.9, nearby_letters).is_empty(), "A cramped search must stay in place instead of accidentally touching a letter.")
	world.free()
	# A result modal must cancel the pose and keep hints unavailable.
	tracker.cancel()
	while _game.lesson.state == _game.RULES.State.PLAYING:
		_right()._on_body_entered(_game.player)
		await _frames()
	_check(not tracker.request_hint() and not tracker.trail.visible, "Word results must hide and disable tracking.")
	_game.free()
	await _frames()
	print("SCENT TRACKING TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)
