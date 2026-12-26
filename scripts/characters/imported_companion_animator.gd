extends "res://scripts/characters/fawn_animator.gd"
## The fitted cages share terrain IK; stride and search bow follow each anatomy.
var _search_bow := 0.55
var _upright := false


func _ready() -> void:
	super._ready()
	var id: String = _actor.character_id
	_upright = id == "rat"
	_search_bow = {"doe": 1.0, "stag": 0.9, "wolf": 0.5, "mouflon": 0.55, "rat": 0.4}.get(id, 0.55)
	walk_stride = 0.48 if _upright else 0.75
	run_stride = 0.85 if _upright else 1.4
	walk_step_height = 0.035 if _upright else 0.065
	run_step_height = 0.07 if _upright else 0.14
	for leg in _legs:
		var left: bool = _skeleton.get_bone_name(leg.foot).ends_with(".L")
		if _upright:
			leg.run_offset = 0.0 if left else 0.5
			leg.offset = leg.run_offset
		else:
			leg.run_offset = (0.0 if leg.front else 0.55) + (0.0 if left else 0.10)


func _animate_body(delta: float, preparation: float, grounded: bool) -> void:
	var ground := _sniff_ground
	_sniff_ground *= _search_bow
	super._animate_body(delta, preparation * (0.4 if _upright else 1.0), grounded)
	_sniff_ground = ground
	if _upright:
		# The seated source has a low curved tail: avoid pressing it into the floor.
		var bone: int = _bones["root"]
		var pose := _skeleton.get_bone_pose_position(bone)
		pose.y += 0.03 / _model_scale
		_skeleton.set_bone_pose_position(bone, pose)


func _animate_expression(delta: float) -> void:
	var ground := _sniff_ground
	_sniff_ground *= _search_bow
	super._animate_expression(delta)
	_sniff_ground = ground


func _animate_leg(leg: Dictionary, stride: float, turn_rate: float, delta: float) -> void:
	if not _upright or not leg.front:
		super._animate_leg(leg, stride, turn_rate, delta)
		return
	# The rat carries its little hands in the air. They follow the chest and
	# swing gently, rather than becoming extra planted feet through ground IK.
	var chest: int = _bones["chest"]
	var transform := _skeleton.get_bone_global_pose(chest) * _skeleton.get_bone_global_rest(chest).affine_inverse()
	var target: Vector3 = transform * (leg.neutral as Vector3)
	var left: bool = _skeleton.get_bone_name(leg.foot).ends_with(".L")
	var phase := gait_phase * TAU + (0.0 if left else PI)
	target += Vector3(0, sin(phase) * 0.025, cos(phase) * 0.035) * movement_weight
	_solve_leg(leg, target)
	_set_global_rotation(leg.foot, (transform.basis * (leg.foot_basis as Basis)).get_rotation_quaternion())
	leg.target = _skeleton.to_global(target)
	leg.reach_error = _skeleton.to_global(_skeleton.get_bone_global_pose(leg.foot).origin).distance_to(leg.target)
