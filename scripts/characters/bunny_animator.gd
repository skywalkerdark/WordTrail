extends "res://scripts/characters/fox_animator.gd"
## Bunny choreography on its own rig. Shared quadruped code supplies planted
## stance feet, ground probes, two-bone IK, pause handling and gameplay states.


func _init() -> void:
	walk_stride = 0.50
	run_stride = 1.3
	walk_step_height = 0.075
	run_step_height = 0.17
	run_contact_ratio = 0.28


func _ready() -> void:
	_actor = get_parent() as CharacterBody3D
	_model = _actor.get_node(_actor.model_path)
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	var imported_player := _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	imported_player.play("Idle")
	imported_player.advance(0.0)
	imported_player.pause()
	imported_player.active = false
	_model_scale = _skeleton.global_basis.get_scale().y
	for index in range(_skeleton.get_bone_count()):
		_base_poses.append(_skeleton.get_bone_pose(index))
		_bones[_skeleton.get_bone_name(index)] = index
	for front in [true, false]:
		for side in ["L", "R"]:
			var prefix := "front" if front else "hind"
			var upper: int = _bones[("front_upper." if front else "hind_thigh.") + side]
			var lower: int = _bones[prefix + "_shin." + side]
			var foot: int = _bones[prefix + "_foot." + side]
			var upper_at := _skeleton.get_bone_global_pose(upper).origin
			var lower_at := _skeleton.get_bone_global_pose(lower).origin
			var foot_pose := _skeleton.get_bone_global_pose(foot)
			var left: bool = side == "L"
			_legs.append({
				"upper": upper, "lower": lower, "foot": foot, "front": front,
				"fidget": front and left,
				"neutral": foot_pose.origin,
				"offset": (0.0 if left else 0.5) if front else (0.75 if left else 0.25),
				# Forepaws catch the body, hind paws push together, then a bound.
				"run_offset": (0.0 if left else 0.04) if front else (0.75 if left else 0.79),
				"upper_length": upper_at.distance_to(lower_at),
				"lower_length": lower_at.distance_to(foot_pose.origin),
				"pole": Vector3(0.06 if left else -0.06, 0, -1.0 if front else 1.0),
				"foot_basis": foot_pose.basis.orthonormalized(),
				"anchor": Vector3.ZERO, "swing_relative_start": Vector3.ZERO,
				"phase": 0.0, "last_gait_phase": 0.0, "duty": 0.62,
				"normal": Vector3.UP, "was_swinging": false, "initialized": false,
				"target": Vector3.ZERO, "reach_error": 0.0,
			})
	_last_position = _actor.global_position


func _animate_body(delta: float, preparation: float, grounded: bool) -> void:
	var normal := Vector3.UP
	if grounded:
		normal = (_skeleton.global_basis.inverse() * _actor.get_floor_normal()).normalized()
	_surface_rotation = _surface_rotation.slerp(
		Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, normal), 0.6), 1.0 - exp(-9.0 * delta))
	var phase := gait_phase * TAU
	var running := _run_weight * movement_weight * (1.0 - _sniff_weight) if grounded else 0.0
	# The one long suspension follows the paired hind-paw push.
	var flight := sin(clampf((gait_phase - 0.53) / 0.47, 0.0, 1.0) * PI)
	var height := -0.055 + sin(_clock * 2.3) * 0.002
	height += cos(phase * 2.0) * 0.006 * movement_weight * (1.0 - _run_weight)
	height += flight * flight * running * 0.10 / _model_scale
	height -= (preparation * 0.065 + _landing * 0.065 + _sniff_ground * 0.045) / _model_scale
	_body_height = lerpf(_body_height, height, 1.0 - exp(-20.0 * delta))
	var root_bone: int = _bones["root"]
	_skeleton.set_bone_pose_position(root_bone, _base_poses[root_bone].origin + Vector3.UP * _body_height)
	_skeleton.set_bone_pose_rotation(root_bone, _surface_rotation)
	var pitch := sin(phase - 0.3) * running * 0.08
	if not grounded:
		pitch = clampf(-_actor.velocity.y * 0.035, -0.14, 0.12)
	_body_pitch = lerpf(_body_pitch, pitch, 1.0 - exp(-12.0 * delta))
	_body_lean = lerpf(_body_lean, clampf(_turn_rate * 0.025, -0.08, 0.08) * movement_weight, 1.0 - exp(-9.0 * delta))
	_rotate_global(_bones["spine"], Quaternion(Vector3.RIGHT, _body_pitch + _sniff_ground * 0.15)
		* Quaternion(Vector3.FORWARD, _body_lean))
	_rotate_global(_bones["chest"], Quaternion(Vector3.RIGHT, _sniff_ground * 0.20 - pitch * 0.35))


func _animate_expression(delta: float) -> void:
	var bored_t := fposmod(maxf(idle_time - idle_delay, 0.0), 10.0)
	var curious := _pulse(bored_t, 0.0, 1.4) * _bored_weight
	var look := (_pulse(bored_t, 0.3, 2.0) - _pulse(bored_t, 2.6, 2.0)) * 0.42 * _bored_weight
	look += sin(_sniff_clock * TAU * 4.0) * _sniff_ground * 0.22
	_look_yaw = lerpf(_look_yaw, look, 1.0 - exp(-7.0 * delta))
	_look_pitch = lerpf(_look_pitch, _sniff_ground * 0.95 - _sniff_air * 0.3
		+ _pulse(bored_t, 4.8, 2.0) * _bored_weight * 0.3, 1.0 - exp(-7.0 * delta))
	_rotate_global(_bones["head"], Quaternion(Vector3.UP, _look_yaw)
		* Quaternion(Vector3.RIGHT, _look_pitch * 0.62 - _body_pitch * 0.7 + sin(_clock * 2.3) * 0.008)
		* Quaternion(Vector3.FORWARD, curious * 0.08))
	var bounce := sin(gait_phase * TAU + 0.7) * _run_weight * movement_weight * 0.16
	for side in ["L", "R"]:
		var sign_value := 1.0 if side == "L" else -1.0
		var twitch := pow(maxf(sin(_clock * 2.0 + sign_value * 0.4), 0.0), 18.0)
		twitch *= (0.04 + _bored_weight * 0.12)
		_rotate_global(_bones["ear_base." + side], Quaternion(Vector3.RIGHT, -bounce - _sniff_ground * 0.18 + twitch)
			* Quaternion(Vector3.FORWARD, sign_value * (curious * 0.07 + twitch * 0.35)))
		_rotate_global(_bones["ear_tip." + side], Quaternion(Vector3.RIGHT, bounce * 0.8 - twitch * 0.7))
	_rotate_global(_bones["tail"], Quaternion(Vector3.UP, sin(_clock * 3.3) * 0.06))


func _animate_celebration() -> void:
	var p := _celebration_progress
	var envelope := smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.82, 1.0, p))
	var beat := p * TAU * 3.0
	var sway := sin(beat) * envelope
	_model.transform = _celebration_base
	_model.basis = _celebration_base.basis * Basis(Vector3.UP, PI * envelope + sway * 0.12)
	_model.position.y += pow(maxf(sin(beat), 0.0), 2.0) * envelope * 0.13
	_rotate_global(_bones["spine"], Quaternion(Vector3.FORWARD, sway * 0.06))
	_rotate_global(_bones["head"], Quaternion(Vector3.FORWARD, sway * 0.13))
	_rotate_global(_bones["tail"], Quaternion(Vector3.UP, sin(beat * 1.5) * envelope * 0.24))
	for side in ["L", "R"]:
		_rotate_global(_bones["ear_base." + side], Quaternion(Vector3.RIGHT, sin(beat + 0.5) * envelope * 0.15))
		_rotate_global(_bones["ear_tip." + side], Quaternion(Vector3.RIGHT, -sin(beat) * envelope * 0.10))
	for leg in _legs:
		var target: Vector3 = leg["neutral"]
		target.y += maxf(sin(beat + (0.0 if leg["front"] else PI)), 0.0) * envelope * 0.035
		_solve_leg(leg, target)
		_set_global_rotation(leg["foot"], (leg["foot_basis"] as Basis).get_rotation_quaternion())
