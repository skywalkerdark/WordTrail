extends SceneTree
## Observable gallop mechanics, based on the user's half-second video reference.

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


func _feet() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for leg in _animator._legs:
		positions.append(_animator._skeleton.to_global(_animator._skeleton.get_bone_global_pose(leg.foot).origin))
	return positions


func _run() -> void:
	_game = load("res://scenes/main.tscn").instantiate()
	var original_actor := _game.get_node("Fox")
	_game.remove_child(original_actor)
	original_actor.free()
	_game.add_child(load("res://scenes/characters/fox.tscn").instantiate())
	var world = _game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]:
		world.set(parameter, 0)
	root.add_child(_game)
	current_scene = _game
	_fox = _game.player
	_animator = _fox.fox_animator
	await _frames(40)
	Input.action_press("ui_up")
	await _frames(60)
	var previous: Array[Vector3] = _feet()
	var previous_stance: Array[bool] = []
	for leg in _animator._legs:
		previous_stance.append(not leg.was_swinging)
	var contacts: Array[int] = [0, 0, 0, 0]
	var recoveries: Array[int] = [0, 0, 0, 0]
	var footfalls: Array[int] = []
	var flight_frames := 0
	var best_flight_clearance := 0.0
	var largest_slip := 0.0
	var largest_reach_error := 0.0
	var min_hips_height := INF
	var max_hips_height := -INF
	var max_hips_rotation := 0.0
	var max_head_rotation := 0.0
	var skeleton: Skeleton3D = _animator._skeleton
	var hips: int = _animator._bones.hips
	var head: int = _animator._bones.head
	var starting_hips := skeleton.get_bone_global_pose(hips).basis.get_rotation_quaternion()
	var starting_head := skeleton.get_bone_global_pose(head).basis.get_rotation_quaternion()
	var cycle_frames: Array[int] = []
	var last_cycle := -1
	var previous_phase: float = _animator.gait_phase
	for frame in range(180):
		await _frames(1)
		var feet := _feet()
		var all_in_recovery := true
		var minimum_clearance := INF
		for i in range(4):
			var leg: Dictionary = _animator._legs[i]
			var stance: bool = not leg.was_swinging
			if stance:
				contacts[i] += 1
				all_in_recovery = false
				if not previous_stance[i]:
					footfalls.append(i)
				else:
					largest_slip = maxf(largest_slip, feet[i].distance_to(previous[i]))
			else:
				recoveries[i] += 1
			largest_reach_error = maxf(largest_reach_error, leg.reach_error)
			var foot_height: float = feet[i].y - leg.neutral.y * _animator._model_scale
			minimum_clearance = minf(minimum_clearance, foot_height)
			previous_stance[i] = stance
		if all_in_recovery:
			flight_frames += 1
			best_flight_clearance = maxf(best_flight_clearance, minimum_clearance)
		var hip_pose := skeleton.get_bone_global_pose(hips)
		var hip_height := skeleton.to_global(hip_pose.origin).y
		min_hips_height = minf(min_hips_height, hip_height)
		max_hips_height = maxf(max_hips_height, hip_height)
		max_hips_rotation = maxf(max_hips_rotation, starting_hips.angle_to(hip_pose.basis.get_rotation_quaternion()))
		max_head_rotation = maxf(max_head_rotation, starting_head.angle_to(skeleton.get_bone_global_pose(head).basis.get_rotation_quaternion()))
		if _animator.gait_phase < previous_phase:
			if last_cycle >= 0:
				cycle_frames.append(frame - last_cycle)
			last_cycle = frame
		previous_phase = _animator.gait_phase
		previous = feet
	_check(_animator.state == &"run" and _fox.is_on_floor(), "Gallop suspension must animate the model without triggering gameplay jumps.")
	_check(cycle_frames.size() >= 4 and cycle_frames.all(func(frames: int): return frames >= 28 and frames <= 32), "At default speed the full gallop must repeat about every half second.")
	_check(flight_frames >= 30 and best_flight_clearance > 0.025, "Gallop must visibly lift all four paws during suspension.")
	_check(contacts.all(func(count: int): return count > 25 and count < 60), "Each paw must have a brief, repeatable support phase.")
	_check(recoveries.all(func(count: int): return count > 120), "Paws must fold and recover for most of the cycle.")
	var ordered := footfalls.size() >= 16
	for i in range(1, footfalls.size()):
		ordered = ordered and footfalls[i] == (footfalls[i - 1] + 1) % 4
	_check(ordered, "Forefeet must land in sequence before the paired hindleg push, rather than moving as a trot.")
	_check(largest_slip < 0.01, "Weight-bearing paws must stay planted through body compression.")
	_check(largest_reach_error < 0.06, "Neither suspension nor spine flex may overextend the legs.")
	_check(max_hips_height - min_hips_height > 0.075, "The body must rise for flight and compress into support.")
	_check(max_hips_rotation > 0.06 and max_head_rotation < max_hips_rotation * 0.85, "The head must stay steadier than the pitching body.")

	var largest_transition_step := 0.0
	var largest_transition_reach := 0.0
	var transition_context := ""
	for change in range(4):
		_fox.toggle_running_mode()
		previous = _feet()
		for frame in range(40):
			await _frames(1)
			var feet := _feet()
			for i in range(4):
				largest_transition_reach = maxf(largest_transition_reach, _animator._legs[i].reach_error)
				var step := feet[i].distance_to(previous[i])
				if step > largest_transition_step:
					largest_transition_step = step
					var leg: Dictionary = _animator._legs[i]
					transition_context = "change=%d frame=%d foot=%s phase=%.3f duty=%.3f run=%.2f swing=%s from=%s to=%s" % [change, frame, skeleton.get_bone_name(leg.foot), leg.phase, leg.duty, _animator._run_weight, leg.was_swinging, previous[i], feet[i]]
			previous = feet
	print("Largest gait transition: ", transition_context, " | reach=", largest_transition_reach)
	_check(largest_transition_step < 0.28, "Walk/run transitions must not snap a paw across its full reach.")
	_check(largest_transition_reach < 0.08, "Paws must also stay within natural reach during a gait transition.")
	Input.action_release("ui_up")
	await _frames(35)
	_check(_animator.state == &"idle" and _animator.movement_weight < 0.01, "The gallop must settle naturally into idle.")
	print("GALLOP TESTS: %d checks, %d failures | flight frames=%d, clearance=%.3fm, slip=%.3fm, reach=%.3fm, hip lift=%.3fm, transition=%.3fm, head/body=%.3f/%.3frad" % [_checks, _failures, flight_frames, best_flight_clearance, largest_slip, largest_reach_error, max_hips_height - min_hips_height, largest_transition_step, max_head_rotation, max_hips_rotation])
	quit(1 if _failures else 0)
