extends "res://scripts/characters/bunny_animator.gd"
## Original textured Wild Rabbit with an anatomical rig and procedural movement.
var _ear_spring := 0.0
var _neck_balance := 0.0
var _base_model_yaw := PI
var _travel_yaw := 0.0


func _init() -> void:
	walk_stride = 0.50
	run_stride = 1.10
	walk_step_height = 0.055
	run_step_height = 0.13
	run_contact_ratio = 0.24


func _ready() -> void:
	super._ready()
	_base_model_yaw = _model.rotation.y
	for leg in _legs:
		var left := _skeleton.get_bone_name(leg.foot).ends_with(".L")
		leg.run_offset = (0.0 if left else 0.9) if leg.front else (0.6 if left else 0.5)
		# Keep the new mesh's ankle positions: long hind feet extend ahead of the hocks.


func update_animation(delta: float, displacement: Vector3, yaw_delta: float,
		jump_preparation: float, landing_speed: float, input_active: bool) -> void:
	if celebrating:
		super.update_animation(delta, displacement, yaw_delta, jump_preparation, landing_speed, input_active)
		return
	# move_and_slide can deflect the real path along a rock, tree or bush even
	# while input still points into it. Turn the whole visual rig towards that
	# path before solving the feet, without steering the controller or camera.
	var target_yaw := 0.0
	if not _actor.is_on_floor():
		target_yaw = _travel_yaw
	elif not _actor.tracking_active:
		var horizontal := Vector3(displacement.x, 0, displacement.z)
		if horizontal.length() > delta * 0.15:
			var local_travel := _actor.global_basis.inverse() * horizontal
			# Preserve backwards walking: face opposite the backwards travel,
			# instead of flipping the mesh by 180 degrees on the reverse key.
			if local_travel.z > 0.0: local_travel = -local_travel
			target_yaw = atan2(-local_travel.x, -local_travel.z)
	var previous_yaw := _travel_yaw
	_travel_yaw = lerp_angle(_travel_yaw, target_yaw, 1.0 - exp(-16.0 * delta))
	_model.rotation.y = _base_model_yaw + _travel_yaw
	# The shared gait must see the visual turn as well, for planted paws and lean.
	var visual_turn := yaw_delta + angle_difference(previous_yaw, _travel_yaw)
	super.update_animation(delta, displacement, visual_turn, jump_preparation, landing_speed, input_active)

func _animate_body(delta: float, preparation: float, grounded: bool) -> void:
	var normal := Vector3.UP
	if grounded: normal = (_skeleton.global_basis.inverse() * _actor.get_floor_normal()).normalized()
	_surface_rotation = _surface_rotation.slerp(
		Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, normal), 0.65), 1.0 - exp(-9.0 * delta))
	var phase := gait_phase * TAU
	var gallop := _run_weight * movement_weight * (1.0 - _sniff_weight) if grounded else 0.0
	# The fox's gathered/extended suspension curve, scaled into rabbit metres.
	var lift := _gallop_height(gait_phase) * 1.4 * gallop
	var height := -0.035 + sin(_clock * 2.3) * 0.002 + lift
	height += cos(phase * 2.0) * 0.006 * movement_weight * (1.0 - _run_weight)
	height -= preparation * 0.035 + _landing * 0.035 + _sniff_ground * 0.025
	_body_height = lerpf(_body_height, height / _model_scale, 1.0 - exp(-30.0 * delta))
	var root: int = _bones.root
	_skeleton.set_bone_pose_position(root, _base_poses[root].origin + Vector3.UP * _body_height)
	_skeleton.set_bone_pose_rotation(root, _surface_rotation)
	var pitch := cos(phase - 0.1 * TAU) * 0.065 * gallop
	if not grounded: pitch = clampf(-_actor.velocity.y * 0.025, -0.11, 0.08)
	_body_pitch = lerpf(_body_pitch, pitch + preparation * 0.04, 1.0 - exp(-20.0 * delta))
	_body_lean = lerpf(_body_lean, clampf(_turn_rate * 0.035, -0.09, 0.09) * movement_weight, 1.0 - exp(-9.0 * delta))
	_spine_flex = cos(phase - 0.2 * TAU) * gallop
	_rotate_global(_bones.spine, Quaternion(Vector3.RIGHT, _body_pitch + _spine_flex * 0.065 + _sniff_ground * 0.13)
		* Quaternion(Vector3.FORWARD, _body_lean + sin(phase) * 0.012 * movement_weight * (1.0 - _run_weight)))
	_rotate_global(_bones.chest, Quaternion(Vector3.RIGHT, -_spine_flex * 0.04 + _sniff_ground * 0.15))
	_neck_balance = lerpf(_neck_balance, -(_body_pitch + _spine_flex * 0.03) * gallop * 0.7, 1.0 - exp(-16.0 * delta))


func _animate_expression(delta: float) -> void:
	var t := fposmod(maxf(idle_time - idle_delay, 0.0), 10.0)
	var curious := _pulse(t, 0.0, 1.4) * _bored_weight
	var look := (_pulse(t, 0.3, 2.0) - _pulse(t, 2.6, 2.0)) * 0.48 * _bored_weight
	look += sin(_sniff_clock * TAU * 4.0) * (_sniff_ground * 0.22 + _sniff_air * 0.12)
	_look_yaw = lerpf(_look_yaw, look, 1.0 - exp(-7.0 * delta))
	_look_pitch = lerpf(_look_pitch, _pulse(t, 4.8, 2.0) * _bored_weight * 0.42
		+ _sniff_ground * 0.90 - _sniff_air * 0.3, 1.0 - exp(-7.0 * delta))
	_rotate_global(_bones.neck, Quaternion(Vector3.UP, _look_yaw * 0.4)
		* Quaternion(Vector3.RIGHT, _look_pitch * 0.55 + _neck_balance))
	_rotate_global(_bones.head, Quaternion(Vector3.UP, _look_yaw * 0.6)
		* Quaternion(Vector3.RIGHT, _look_pitch * 0.45 + sin(_clock * 2.3) * 0.008)
		* Quaternion(Vector3.FORWARD, curious * 0.1))
	var target := (0.10 + sin(gait_phase * TAU - 0.7) * 0.075) * _run_weight * movement_weight
	target += _landing * 0.12 - _sniff_ground * 0.06
	_ear_spring = lerpf(_ear_spring, target, 1.0 - exp(-10.0 * delta))
	for side in ["L", "R"]:
		var sign_value := 1.0 if side == "L" else -1.0
		var twitch := pow(maxf(sin(_clock * 2.0 + sign_value * 0.4), 0.0), 18.0) * (0.025 + _bored_weight * 0.12)
		_rotate_global(_bones["ear_base." + side], Quaternion(Vector3.RIGHT, -_ear_spring + twitch)
			* Quaternion(Vector3.FORWARD, sign_value * curious * 0.07))
		_rotate_global(_bones["ear_tip." + side], Quaternion(Vector3.RIGHT, _ear_spring * 0.65 - twitch * 0.5))
	_rotate_global(_bones.tail, Quaternion(Vector3.UP, sin(_clock * 3.3) * (0.045 + _bored_weight * 0.08)))


func _animate_celebration() -> void:
	super._animate_celebration()
	var p := _celebration_progress
	var envelope := smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.82, 1.0, p))
	_rotate_global(_bones.neck, Quaternion(Vector3.FORWARD, -sin(p * TAU * 3.0) * envelope * 0.05))
