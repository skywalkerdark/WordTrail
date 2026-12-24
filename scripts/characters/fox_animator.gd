extends Node
## Distance-driven quadruped animation for this fox's existing skeleton.
## Feet stay planted during stance; two-bone IK bends elbows/knees toward poles.

signal paw_landed(foot: StringName, run_weight: float)

const GALLOP_HEIGHT_KEYS: Array[Vector2] = [
	Vector2(0.0, 0.008), Vector2(0.15, -0.008), Vector2(0.36, 0.012),
	Vector2(0.48, -0.005), Vector2(0.64, 0.002), Vector2(0.74, 0.010),
	Vector2(0.86, 0.035),
	Vector2(1.0, 0.008),
]

@export_group("Gait — distances in world metres")
@export var walk_stride := 0.9
@export var run_stride := 2.0
@export var walk_step_height := 0.1
@export var run_step_height := 0.24
## Short contacts leave both gathered and extended suspension phases.
@export_range(0.18, 0.3) var run_contact_ratio := 0.24
@export var idle_delay := 6.0

var state: StringName = &"idle"
var idle_time := 0.0
var movement_weight := 0.0
var gait_phase := 0.0

var _actor: CharacterBody3D
var _skeleton: Skeleton3D
var _model: Node3D
var _base_poses: Array[Transform3D] = []
var _legs: Array[Dictionary] = []
var _bones: Dictionary = {}
var _clock := 0.0
var _air_weight := 0.0
var _run_weight := 0.0
var _turn_weight := 0.0
var _landing := 0.0
var _body_height := 0.0
var _body_pitch := 0.0
var _body_lean := 0.0
var _turn_rate := 0.0
var _spine_flex := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _bored_weight := 0.0
var _surface_rotation := Quaternion.IDENTITY
var _last_position := Vector3.ZERO
var _travel_direction := Vector3.FORWARD
var _model_scale := 3.0
var celebrating := false
var _celebration_progress := 0.0
var _celebration_base := Transform3D.IDENTITY
var sniffing := false
var _sniff_clock := 0.0
var _sniff_speed := 1.0
var _sniff_weight := 0.0
var _sniff_ground := 0.0
var _sniff_air := 0.0


func _ready() -> void:
	_actor = get_parent() as CharacterBody3D
	_model = _actor.get_node("bake3d-fox-animated")
	_skeleton = _model.get_node("Skeleton3D")
	var imported_player: AnimationPlayer = _model.get_node("AnimationPlayer")
	# Sample a skinned standing pose, then take sole ownership of bone animation.
	imported_player.play("Walk")
	imported_player.advance(0.0)
	imported_player.pause()
	imported_player.active = false
	_model_scale = _skeleton.global_basis.get_scale().y
	for bone in range(_skeleton.get_bone_count()):
		_base_poses.append(_skeleton.get_bone_pose(bone))
		_bones[_skeleton.get_bone_name(bone)] = bone
	for suffix in ["L0", "R0", "L1", "R1"]:
		var upper: int = _bones["thigh" + suffix]
		var lower: int = _bones["shin" + suffix]
		var foot: int = _bones["foot" + suffix]
		var front: bool = suffix.ends_with("0")
		var side := 1.0 if suffix.begins_with("L") else -1.0
		var foot_pose := _skeleton.get_bone_global_pose(foot)
		var neutral := foot_pose.origin
		# Symmetric paw positions under the shoulders and pelvis, rather than
		# the asymmetric mid-stride pose supplied by the imported Walk clip.
		neutral.x = side * (0.057 if front else 0.04)
		neutral.y = 0.014 if front else 0.105
		neutral.z = 0.142 if front else -0.057
		var offsets := {"L0": 0.0, "R0": 0.5, "L1": 0.75, "R1": 0.25}
		# Forefeet land in sequence, followed by hindfeet under the body.
		var run_offsets := {"L0": 0.0, "R0": 0.9, "L1": 0.6, "R1": 0.5}
		_legs.append({
			"upper": upper, "lower": lower, "foot": foot, "front": front,
			"fidget": suffix == "L0",
			"neutral": neutral, "offset": offsets[suffix], "run_offset": run_offsets[suffix],
			"upper_length": _skeleton.get_bone_pose_position(lower).length(),
			"lower_length": _skeleton.get_bone_pose_position(foot).length(),
			"pole": Vector3(side * (0.08 if front else 0.25), 0.0, -1.0 if front else 1.0),
			"foot_basis": foot_pose.basis.orthonormalized(),
			"anchor": Vector3.ZERO,
			"swing_relative_start": Vector3.ZERO,
			"phase": 0.0, "last_gait_phase": 0.0, "duty": 0.62,
			"normal": Vector3.UP, "was_swinging": false, "initialized": false,
			"target": Vector3.ZERO, "reach_error": 0.0,
		})
	_last_position = _actor.global_position


func set_sniffing(active: bool, duration: float = 10.0) -> void:
	sniffing = active
	if active:
		_sniff_speed = 1.0 / maxf(duration, 0.1)
		_sniff_clock = 0.0
		idle_time = 0.0


func begin_celebration() -> void:
	if celebrating: end_celebration()
	_celebration_base = _model.transform
	_celebration_progress = 0.0
	celebrating = true
	sniffing = false


func set_celebration_progress(progress: float) -> void:
	_celebration_progress = clampf(progress, 0.0, 1.0)


func end_celebration() -> void:
	if not celebrating: return
	celebrating = false
	if not is_instance_valid(_model): return
	_model.transform = _celebration_base
	_reset_pose()
	for leg in _legs:
		leg["initialized"] = false
	idle_time = 0.0
	movement_weight = 0.0
	_last_position = _actor.global_position


func _animate_celebration() -> void:
	var p := _celebration_progress
	var envelope := smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.82, 1.0, p))
	var beat := p * TAU * 3.0
	var sway := sin(beat) * envelope
	var hop := pow(maxf(sin(beat), 0.0), 2.0) * envelope
	# Turn only the visual rig: collision, camera and saved position stay put.
	_model.transform = _celebration_base
	_model.basis = _celebration_base.basis * Basis(Vector3.UP, PI * envelope + sway * 0.12)
	_model.position.y += hop * 0.13
	_rotate_global(_bones["hips"], Quaternion(Vector3.FORWARD, sway * 0.065))
	_rotate_global(_bones["chest"], Quaternion(Vector3.FORWARD, -sway * 0.06))
	_rotate_global(_bones["head"], Quaternion(Vector3.FORWARD, sway * 0.14))
	_rotate_global(_bones["neck"], Quaternion(Vector3.RIGHT, sin(beat * 2.0) * envelope * 0.08))
	for i in range(4):
		_rotate_global(_bones["tail%d" % i], Quaternion(Vector3.UP, sin(beat * 1.5 - i * 0.5) * envelope * 0.22))
	for name_value in ["earL", "earR"]:
		_rotate_global(_bones[name_value], Quaternion(Vector3.FORWARD, sway * 0.1))
	for leg in _legs:
		var target: Vector3 = leg["neutral"]
		var phase := beat + (0.0 if leg["fidget"] or _skeleton.get_bone_name(leg["foot"]) == "footR1" else PI)
		target.y += maxf(sin(phase), 0.0) * envelope * 0.035
		target.z += sin(phase) * envelope * 0.008
		_solve_leg(leg, target)
		_set_global_rotation(leg["foot"], (leg["foot_basis"] as Basis).get_rotation_quaternion())


func update_animation(delta: float, displacement: Vector3, yaw_delta: float,
		jump_preparation: float, landing_speed: float, input_active: bool) -> void:
	_clock += delta
	if celebrating and _actor.is_on_floor():
		state = &"celebrate"
		_reset_pose()
		_animate_celebration()
		return
	if sniffing:
		_sniff_clock += delta * _sniff_speed
	_sniff_weight = move_toward(_sniff_weight, 1.0 if sniffing else 0.0, delta * 5.0)
	_sniff_ground = smoothstep(0.0, 0.07, _sniff_clock) * (1.0 - smoothstep(0.80, 0.87, _sniff_clock)) * _sniff_weight
	_sniff_air = smoothstep(0.85, 0.91, _sniff_clock) * (1.0 - smoothstep(0.97, 1.0, _sniff_clock)) * _sniff_weight
	var grounded := _actor.is_on_floor()
	var horizontal := Vector3(displacement.x, 0.0, displacement.z)
	var speed := horizontal.length() / maxf(delta, 0.0001)
	var moving := grounded and speed > 0.08
	var turning := grounded and absf(yaw_delta) > 0.0005
	var airborne := not grounded
	if input_active or moving or airborne or sniffing:
		idle_time = 0.0
	else:
		idle_time += delta
	var running: bool = moving and speed > _actor.walk_speed + 0.35
	_run_weight = move_toward(_run_weight, 1.0 if running else 0.0, delta * 5.0)
	_turn_weight = move_toward(_turn_weight, 1.0 if turning and not moving else 0.0, delta * 9.0)
	movement_weight = move_toward(movement_weight, 1.0 if moving or turning else 0.0, delta * 7.0)
	_air_weight = move_toward(_air_weight, 1.0 if airborne else 0.0, delta * 12.0)
	_bored_weight = move_toward(_bored_weight, 1.0 if idle_time > idle_delay else 0.0, delta * 4.0)
	_landing = maxf(_landing - delta * 5.0, clampf(landing_speed / 5.0, 0.0, 1.0))
	if horizontal.length() > 0.0001:
		_travel_direction = horizontal.normalized()
	var stride := lerpf(walk_stride, run_stride, _run_weight)
	stride = lerpf(stride, walk_stride * 0.65, _sniff_weight)
	var distance := horizontal.length() + absf(yaw_delta) * 0.32 * (0.2 if moving else 1.0)
	_turn_rate = yaw_delta / maxf(delta, 0.0001)
	if grounded:
		gait_phase = fposmod(gait_phase + distance / maxf(stride, 0.1), 1.0)
	if _actor.global_position.distance_to(_last_position) > 2.0 or landing_speed > 0.0:
		for leg in _legs:
			leg["initialized"] = false
	_last_position = _actor.global_position
	_update_state(grounded, moving, turning, running, jump_preparation)
	_reset_pose()
	_animate_body(delta, jump_preparation, grounded)
	_animate_expression(delta)
	for leg in _legs:
		_animate_leg(leg, stride, yaw_delta / maxf(delta, 0.0001), delta)


func _update_state(grounded: bool, moving: bool, turning: bool, running: bool, preparing: float) -> void:
	if preparing > 0.0:
		state = &"anticipation"
	elif not grounded:
		state = &"jump_rise" if _actor.velocity.y > 0.0 else &"jump_fall"
	elif _landing > 0.15:
		state = &"landing"
	elif sniffing:
		state = &"sniff_ground" if _sniff_clock < 0.85 else &"sniff_air"
	elif moving:
		state = &"run" if running else &"walk"
	elif turning:
		state = &"turn"
	elif idle_time > idle_delay:
		state = &"bored"
	else:
		state = &"idle"


func _reset_pose() -> void:
	for bone in range(_base_poses.size()):
		_skeleton.set_bone_pose(bone, _base_poses[bone])


func _gallop_height(phase: float) -> float:
	# Foreleg load -> gathered flight -> hindleg push -> extended flight.
	for i in range(1, GALLOP_HEIGHT_KEYS.size()):
		if phase <= GALLOP_HEIGHT_KEYS[i].x:
			var weight := smoothstep(GALLOP_HEIGHT_KEYS[i - 1].x, GALLOP_HEIGHT_KEYS[i].x, phase)
			return lerpf(GALLOP_HEIGHT_KEYS[i - 1].y, GALLOP_HEIGHT_KEYS[i].y, weight)
	return GALLOP_HEIGHT_KEYS[0].y


func _animate_body(delta: float, preparation: float, grounded: bool) -> void:
	var normal := Vector3.UP
	if grounded:
		normal = (_skeleton.global_basis.inverse() * _actor.get_floor_normal()).normalized()
	var surface_target := Quaternion(Vector3.UP, normal)
	_surface_rotation = _surface_rotation.slerp(Quaternion.IDENTITY.slerp(surface_target, 0.65), 1.0 - exp(-9.0 * delta))
	_skeleton.set_bone_pose_rotation(_bones["motion_root"], _surface_rotation)
	var phase := gait_phase * TAU
	var gallop := _run_weight * movement_weight if grounded else 0.0
	var breathing := sin(_clock * 2.3) * 0.0014
	var walk_bob := cos(phase * 2.0) * 0.0025 * movement_weight
	var bob := lerpf(walk_bob, _gallop_height(gait_phase), gallop)
	var height := lerpf(-0.008, -0.02, movement_weight) + breathing + bob
	height -= preparation * 0.026 + _landing * 0.03 + _sniff_ground * lerpf(0.035, 0.022, movement_weight)
	_body_height = lerpf(_body_height, height, 1.0 - exp(-lerpf(20.0, 40.0, gallop) * delta))
	var hips: int = _bones["hips"]
	_skeleton.set_bone_pose_position(hips, _base_poses[hips].origin + Vector3.UP * _body_height)
	var pitch := 0.0
	if not grounded:
		pitch = clampf(-_actor.velocity.y * 0.025, -0.11, 0.08)
	else:
		pitch = lerpf(sin(phase) * 0.014 * movement_weight, cos(phase - 0.1 * TAU) * 0.065, gallop)
		pitch += preparation * 0.04
	_body_pitch = lerpf(_body_pitch, pitch, 1.0 - exp(-lerpf(12.0, 20.0, gallop) * delta))
	_body_lean = lerpf(_body_lean, clampf(_turn_rate * 0.035, -0.09, 0.09) * gallop, 1.0 - exp(-9.0 * delta))
	var sway := sin(phase) * 0.012 * movement_weight * (1.0 - _run_weight) + _body_lean
	_rotate_global(hips, Quaternion(Vector3.RIGHT, _body_pitch) * Quaternion(Vector3.FORWARD, sway))
	# Flex during hindleg recovery, then open the back for the extended flight.
	_spine_flex = cos(phase - 0.2 * TAU) * gallop
	_rotate_global(_bones["spine0"], Quaternion(Vector3.RIGHT, _spine_flex * 0.10))
	_rotate_global(_bones["spine1"], Quaternion(Vector3.RIGHT, -_spine_flex * 0.045))
	_rotate_global(_bones["chest"], Quaternion(Vector3.RIGHT, -_spine_flex * 0.025 + _sniff_ground * 0.18))

func _pulse(time_value: float, start: float, duration: float) -> float:
	var t := clampf((time_value - start) / duration, 0.0, 1.0)
	return sin(t * PI) * sin(t * PI)


func _animate_expression(delta: float) -> void:
	var t := fposmod(maxf(idle_time - idle_delay, 0.0), 10.0)
	var look := (_pulse(t, 0.3, 2.0) - _pulse(t, 2.6, 2.0)) * 0.48 * _bored_weight
	look += sin(_sniff_clock * TAU * 4.0) * (_sniff_ground * 0.28 + _sniff_air * 0.14)
	var sniff := _pulse(t, 4.8, 2.0) * _bored_weight
	var curious := _pulse(t, 0.0, 1.4) * _bored_weight
	var gallop := _run_weight * movement_weight * (1.0 - _air_weight)
	var head_balance := -(_body_pitch + _spine_flex * 0.03) * gallop * 0.7
	_look_yaw = lerpf(_look_yaw, look, 1.0 - exp(-7.0 * delta))
	_look_pitch = lerpf(_look_pitch, sniff * 0.42 + _sniff_ground * (1.0 + sin(_sniff_clock * TAU * 24.0) * 0.025) - _sniff_air * 0.3, 1.0 - exp(-7.0 * delta))
	_rotate_global(_bones["neck"], Quaternion(Vector3.UP, _look_yaw * 0.4) * Quaternion(Vector3.RIGHT, _look_pitch * 0.55 + head_balance))
	_rotate_global(_bones["head"], Quaternion(Vector3.UP, _look_yaw * 0.6)
		* Quaternion(Vector3.RIGHT, _look_pitch * 0.45 + sin(_clock * 2.3) * 0.008)
		* Quaternion(Vector3.FORWARD, curious * 0.1 + sin(_sniff_clock * TAU * 3.0) * _sniff_ground * 0.035))
	var tail_amplitude := lerpf(0.045, 0.08, movement_weight) + _sniff_weight * 0.025 + _bored_weight * _pulse(t, 6.8, 2.4) * 0.23
	for index in range(4):
		var wag := sin(_clock * (3.3 + _bored_weight * 1.8) - index * 0.45) * tail_amplitude * (1.0 - gallop * 0.75)
		var tail_balance := sin(gait_phase * TAU - index * 0.45 + 0.9) * 0.035 * gallop
		_rotate_global(_bones["tail" + str(index)], Quaternion(Vector3.UP, wag * 0.55)
			* Quaternion(Vector3.RIGHT, -_air_weight * 0.04 + sin(_clock * 2.0 - index * 0.3) * 0.012 + tail_balance))
	var ear_twitch := pow(maxf(sin(_clock * 2.0), 0.0), 18.0) * _bored_weight * 0.12
	_rotate_global(_bones["earL"], Quaternion(Vector3.FORWARD, ear_twitch + curious * 0.06))
	_rotate_global(_bones["earR"], Quaternion(Vector3.FORWARD, -ear_twitch * 0.6 - curious * 0.04))


func _ground_foot(position_value: Vector3, offset: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
		position_value + Vector3.UP * 1.2, position_value - Vector3.UP * 1.8)
	query.exclude = [_actor.get_rid()]
	var hit := _actor.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit["normal"].y > 0.5:
		position_value.y = hit["position"].y + offset
		return {"position": position_value, "normal": hit["normal"]}
	position_value.y = _actor.global_position.y + offset
	return {"position": position_value, "normal": Vector3.UP}


func _animate_leg(leg: Dictionary, stride: float, turn_rate: float, _delta: float) -> void:
	var neutral: Vector3 = leg["neutral"]
	var neutral_world := _skeleton.to_global(neutral)
	var ground := _ground_foot(neutral_world, neutral.y * _model_scale)
	neutral_world = ground["position"]
	var desired_duty := lerpf(0.62, run_contact_ratio, _run_weight)
	var desired_offset := lerp_angle(leg["offset"] * TAU, leg["run_offset"] * TAU, _run_weight) / TAU
	var desired_phase := fposmod(gait_phase + desired_offset, 1.0)
	if not leg["initialized"]:
		leg["phase"] = desired_phase
		leg["last_gait_phase"] = gait_phase
		leg["duty"] = desired_duty
		leg["anchor"] = neutral_world
		leg["normal"] = ground["normal"]
		leg["initialized"] = true
		leg["was_swinging"] = false
	# Retiming a gait may speed up or slow down a paw's phase, never reverse it.
	var phase_step := fposmod(gait_phase - (leg["last_gait_phase"] as float), 1.0)
	var previous_phase: float = leg["phase"]
	var predicted := fposmod(previous_phase + phase_step, 1.0)
	var correction := wrapf(desired_phase - predicted, -0.5, 0.5)
	var phase := fposmod(predicted + clampf(correction, -phase_step * 0.5, phase_step * 0.5), 1.0)
	# An airborne paw must finish its recovery instead of suddenly becoming planted
	# when a walk/run blend increases the nominal contact duration.
	if phase < previous_phase or not leg["was_swinging"]:
		leg["duty"] = desired_duty
	var duty: float = leg["duty"]
	leg["phase"] = phase
	leg["last_gait_phase"] = gait_phase
	var swinging := phase >= duty
	var target: Vector3 = leg["anchor"]
	var foot_pitch := 0.0
	if movement_weight > 0.001 and _air_weight < 0.5:
		var lead := _travel_direction * stride * desired_duty * 0.5 * (1.0 - _turn_weight)
		lead += Vector3.UP.cross(neutral_world - _actor.global_position) * clampf(turn_rate, -2.5, 2.5) * 0.16
		# During acceleration or retiming, end support before a planted paw is
		# dragged beyond its natural stride behind the moving shoulder or hip.
		var trailing := (neutral_world - (leg["anchor"] as Vector3)).dot(_travel_direction)
		if not swinging and not leg["was_swinging"] and trailing > lead.length() + 0.04:
			phase = duty
			leg["phase"] = phase
			swinging = true
		var touchdown := _ground_foot(neutral_world + lead, neutral.y * _model_scale)
		if swinging:
			if not leg["was_swinging"]:
				leg["swing_relative_start"] = (leg["anchor"] as Vector3) - neutral_world
			var swing := (phase - duty) / (1.0 - duty)
			var progress := smoothstep(0.0, 1.0, swing)
			# Carry recovering paws with the body, in either gait; only support paws
			# remain locked to the ground. This also keeps blends within leg reach.
			target = neutral_world + (leg["swing_relative_start"] as Vector3).lerp(
				touchdown["position"] - neutral_world, progress)
			target.y += sin(swing * PI) * lerpf(lerpf(walk_step_height, 0.065, _sniff_weight), run_step_height, _run_weight)
			foot_pitch = lerpf(sin(swing * TAU) * 0.15, -sin(swing * PI) * (0.55 if leg["front"] else 0.3), _run_weight)
		else:
			if leg["was_swinging"]:
				leg["anchor"] = leg["last_swing_end"]
				leg["normal"] = ground["normal"]
				if _actor.is_on_floor() and movement_weight > 0.1:
					paw_landed.emit(_skeleton.get_bone_name(leg["foot"]), _run_weight)
			target = leg["anchor"]
			foot_pitch = pow(phase / duty, 3.0) * 0.3 * _run_weight
		leg["last_swing_end"] = touchdown["position"]
		leg["was_swinging"] = swinging
		target = neutral_world.lerp(target, movement_weight)
	else:
		target = neutral_world
		leg["anchor"] = target
		leg["was_swinging"] = false
	# In the air, bend the legs toward the body, then reach down before landing.
	var tuck := clampf((_actor.velocity.y + 2.0) / 5.0, 0.15, 1.0)
	var air_position := neutral + Vector3(0.0, (0.07 if leg["front"] else 0.05) * tuck,
		(0.018 if leg["front"] else -0.018) * tuck)
	if _air_weight > 0.0:
		target = target.lerp(_skeleton.to_global(air_position), _air_weight)
		foot_pitch = lerpf(foot_pitch, -0.2 * tuck, _air_weight)
	# One curious front-paw lift during the bored sniff, not a walking cycle.
	if leg["fidget"]:
		var bored_t := fposmod(maxf(idle_time - idle_delay, 0.0), 10.0)
		target.y += _pulse(bored_t, 5.0, 1.6) * _bored_weight * 0.08
	leg["target"] = target
	var target_local := _skeleton.to_local(target)
	_solve_leg(leg, target_local)
	var normal_local := (_skeleton.global_basis.inverse() * (leg["normal"] as Vector3)).normalized()
	var ground_rotation := Quaternion(Vector3.UP, normal_local).slerp(Quaternion.IDENTITY, _air_weight)
	var foot_basis: Basis = leg["foot_basis"]
	_set_global_rotation(leg["foot"], ground_rotation * Quaternion(Vector3.RIGHT, foot_pitch) * foot_basis.get_rotation_quaternion())
	var actual := _skeleton.to_global(_skeleton.get_bone_global_pose(leg["foot"]).origin)
	leg["reach_error"] = actual.distance_to(target)


func _solve_leg(leg: Dictionary, target: Vector3) -> void:
	var upper: int = leg["upper"]
	var lower: int = leg["lower"]
	var foot: int = leg["foot"]
	var start := _skeleton.get_bone_global_pose(upper).origin
	var difference := target - start
	var first: float = leg["upper_length"]
	var second: float = leg["lower_length"]
	var distance := clampf(difference.length(), absf(first - second) + 0.0001, first + second - 0.0001)
	var direction := difference.normalized()
	var pole: Vector3 = leg["pole"]
	pole = (pole - direction * pole.dot(direction)).normalized()
	var along := (first * first - second * second + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(first * first - along * along, 0.0))
	var knee := start + direction * along + pole * height
	_aim_bone(upper, lower, knee)
	_aim_bone(lower, foot, start + direction * distance)


func _aim_bone(bone: int, child: int, target: Vector3) -> void:
	var pose := _skeleton.get_bone_global_pose(bone)
	var current := (_skeleton.get_bone_global_pose(child).origin - pose.origin).normalized()
	var desired := (target - pose.origin).normalized()
	if current.length_squared() < 0.5 or desired.length_squared() < 0.5:
		return
	_set_global_rotation(bone, Quaternion(current, desired) * pose.basis.orthonormalized().get_rotation_quaternion())


func _rotate_global(bone: int, rotation_value: Quaternion) -> void:
	var pose := _skeleton.get_bone_global_pose(bone)
	_set_global_rotation(bone, rotation_value * pose.basis.orthonormalized().get_rotation_quaternion())


func _set_global_rotation(bone: int, rotation_value: Quaternion) -> void:
	var parent := _skeleton.get_bone_parent(bone)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = _skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(bone, (parent_rotation.inverse() * rotation_value).normalized())
