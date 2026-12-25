extends "res://scripts/characters/bunny_animator.gd"
## Organic fawn on the shared quadruped IK. Its longer legs and articulated
## neck have their own gait, sniff, idle and celebration choreography.

# Two suspension peaks, a front-foot load and the hind-leg push, in gait phase.
const RUN_LIFT: Array[Vector2] = [
	Vector2(0.0, -0.012), Vector2(0.15, -0.025), Vector2(0.30, 0.020),
	Vector2(0.50, -0.010), Vector2(0.65, -0.020), Vector2(0.85, 0.045),
	Vector2(1.0, -0.012),
]
var _gallop_weight := 0.0
var _neck_spring := 0.0
var _head_spring := 0.0

func _run_lift(phase: float) -> float:
	for i in range(1, RUN_LIFT.size()):
		if phase <= RUN_LIFT[i].x:
			var t := inverse_lerp(RUN_LIFT[i - 1].x, RUN_LIFT[i].x, phase)
			return lerpf(RUN_LIFT[i - 1].y, RUN_LIFT[i].y, smoothstep(0.0, 1.0, t))
	return RUN_LIFT[-1].y

func _init() -> void:
	walk_stride = 0.85
	run_stride = 1.60
	walk_step_height = 0.09
	run_step_height = 0.18
	run_contact_ratio = 0.30

func _ready() -> void:
	super._ready()
	for leg in _legs:
		var left := _skeleton.get_bone_name(leg["foot"]).ends_with(".L")
		leg["run_offset"] = (0.0 if left else 0.10) if leg["front"] else (0.55 if left else 0.65)

func _animate_body(delta: float, preparation: float, grounded: bool) -> void:
	var normal := Vector3.UP
	if grounded:
		normal = (_skeleton.global_basis.inverse() * _actor.get_floor_normal()).normalized()
	_surface_rotation = _surface_rotation.slerp(
		Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, normal), 0.6), 1.0 - exp(-9.0 * delta))
	var phase := gait_phase * TAU
	var running := _run_weight * movement_weight * (1.0 - _sniff_weight) if grounded else 0.0
	_gallop_weight = move_toward(_gallop_weight, running, delta * 6.0)
	var gallop := _gallop_weight
	var height := lerpf(-0.03, -0.045, gallop) + sin(_clock * 2.3) * 0.002
	height += cos(phase * 2.0) * 0.005 * movement_weight * (1.0 - _run_weight)
	height += _run_lift(gait_phase) * gallop
	height -= preparation * 0.07 + _landing * 0.07 + _sniff_ground * 0.10
	_body_height = lerpf(_body_height, height / _model_scale, 1.0 - exp(-20.0 * delta))
	var root_bone: int = _bones["root"]
	_skeleton.set_bone_pose_position(root_bone, _base_poses[root_bone].origin + Vector3.UP * _body_height)
	_skeleton.set_bone_pose_rotation(root_bone, _surface_rotation)
	var pitch := sin(phase + 0.65) * gallop * 0.14
	if not grounded:
		pitch = clampf(-_actor.velocity.y * 0.028, -0.12, 0.10)
	_body_pitch = lerpf(_body_pitch, pitch, 1.0 - exp(-12.0 * delta))
	_body_lean = lerpf(_body_lean, clampf(_turn_rate * 0.025, -0.08, 0.08) * movement_weight, 1.0 - exp(-9.0 * delta))
	_rotate_global(_bones["spine"], Quaternion(Vector3.RIGHT, _body_pitch + _sniff_ground * 0.24)
		* Quaternion(Vector3.FORWARD, _body_lean + sin(phase * 2.0) * gallop * 0.012))
	_rotate_global(_bones["chest"], Quaternion(Vector3.RIGHT, _sniff_ground * 0.20
		+ sin(phase + 0.15) * gallop * 0.065 - _body_pitch * 0.25))
	# Neck and head trail the shoulders; damped springs avoid a rigid shared nod.
	_neck_spring = lerpf(_neck_spring, (0.075 + sin(phase - 0.65) * 0.10) * gallop
		- _body_pitch * 0.25, 1.0 - exp(-16.0 * delta))
	_head_spring = lerpf(_head_spring, sin(phase - 1.25) * gallop * 0.075
		- _body_pitch * 0.35, 1.0 - exp(-13.0 * delta))

func _animate_expression(delta: float) -> void:
	var t := fposmod(maxf(idle_time - idle_delay, 0.0), 10.0)
	var curious := _pulse(t, 0.0, 1.4) * _bored_weight
	var look := (_pulse(t, 0.3, 2.0) - _pulse(t, 2.6, 2.0)) * 0.30 * _bored_weight
	look += sin(_sniff_clock * TAU * 4.0) * _sniff_ground * 0.14
	_look_yaw = lerpf(_look_yaw, look, 1.0 - exp(-7.0 * delta))
	_look_pitch = lerpf(_look_pitch, _sniff_ground - _sniff_air * 0.25
		+ _pulse(t, 4.8, 2.0) * _bored_weight * 0.2, 1.0 - exp(-7.0 * delta))
	_rotate_global(_bones["neck"], Quaternion(Vector3.RIGHT, _sniff_ground * 1.16 - _sniff_air * 0.12 + _neck_spring)
		* Quaternion(Vector3.UP, _look_yaw * 0.3))
	_rotate_global(_bones["head"], Quaternion(Vector3.UP, _look_yaw * 0.7)
		* Quaternion(Vector3.RIGHT, _look_pitch * 0.43 + _head_spring + sin(_clock * 2.3) * 0.006)
		* Quaternion(Vector3.FORWARD, curious * 0.06))
	var bounce := sin(gait_phase * TAU + 0.7) * _run_weight * movement_weight * 0.09
	for side in ["L", "R"]:
		var sign_value := 1.0 if side == "L" else -1.0
		var twitch := pow(maxf(sin(_clock * 2.0 + sign_value * 0.4), 0.0), 18.0)
		twitch *= 0.035 + _bored_weight * 0.11
		_rotate_global(_bones["ear_base." + side], Quaternion(Vector3.RIGHT, -bounce - _sniff_ground * 0.10 + twitch)
			* Quaternion(Vector3.FORWARD, sign_value * (curious * 0.07 + twitch * 0.35)))
		_rotate_global(_bones["ear_tip." + side], Quaternion(Vector3.RIGHT, bounce * 0.65 - twitch * 0.6))
	_rotate_global(_bones["tail"], Quaternion(Vector3.UP, sin(_clock * 3.3) * 0.045 + sin(gait_phase * TAU - 0.8) * _gallop_weight * 0.055))

func _animate_celebration() -> void:
	var p := _celebration_progress
	var envelope := smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.82, 1.0, p))
	var beat := p * TAU * 3.0
	var sway := sin(beat) * envelope
	_model.transform = _celebration_base
	_model.basis = _celebration_base.basis * Basis(Vector3.UP, PI * envelope + sway * 0.12)
	_model.position.y += pow(maxf(sin(beat), 0.0), 2.0) * envelope * 0.10
	_rotate_global(_bones["spine"], Quaternion(Vector3.FORWARD, sway * 0.04))
	_rotate_global(_bones["neck"], Quaternion(Vector3.FORWARD, -sway * 0.025))
	_rotate_global(_bones["head"], Quaternion(Vector3.FORWARD, sway * 0.10))
	_rotate_global(_bones["tail"], Quaternion(Vector3.UP, sin(beat * 1.5) * envelope * 0.18))
	for side in ["L", "R"]:
		_rotate_global(_bones["ear_base." + side], Quaternion(Vector3.RIGHT, sin(beat + 0.5) * envelope * 0.10))
		_rotate_global(_bones["ear_tip." + side], Quaternion(Vector3.RIGHT, -sin(beat) * envelope * 0.07))
	for leg in _legs:
		var target: Vector3 = leg["neutral"]
		target.y += maxf(sin(beat + (0.0 if leg["front"] else PI)), 0.0) * envelope * 0.035
		_solve_leg(leg, target)
		_set_global_rotation(leg["foot"], (leg["foot_basis"] as Basis).get_rotation_quaternion())