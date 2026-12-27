extends "res://scripts/characters/fawn_animator.gd"
## Fitted quadruped IK; the rat uses four planted paws and a serial tail chain.
var _search_bow := 0.55
var _rat := false
var _tail_bones: Array[int] = []
var _tail_turn := 0.0


func _ready() -> void:
	super._ready()
	var id: String = _actor.COMPANIONS.entry(_actor.character_id).get("animation_source", _actor.character_id)
	_rat = id == "rat"
	_search_bow = {"doe": 1.0, "stag": 0.9, "wolf": 0.5, "mouflon": 0.55, "rat": 0.4}.get(id, 0.55)
	walk_stride = 0.45 if _rat else 0.75
	run_stride = 0.9 if _rat else 1.4
	walk_step_height = 0.04 if _rat else 0.065
	run_step_height = 0.095 if _rat else 0.14
	for leg in _legs:
		var left: bool = _skeleton.get_bone_name(leg.foot).ends_with(".L")
		leg.run_offset = (0.0 if leg.front else 0.55) + (0.0 if left else 0.10)
	if _rat:
		_tail_bones.append(_bones["tail"])
		for i in range(1, 8): _tail_bones.append(_bones["tail_%02d" % i])


func _animate_body(delta: float, preparation: float, grounded: bool) -> void:
	var ground := _sniff_ground
	_sniff_ground *= _search_bow
	super._animate_body(delta, preparation, grounded)
	_sniff_ground = ground


func _animate_expression(delta: float) -> void:
	var ground := _sniff_ground
	_sniff_ground *= _search_bow
	super._animate_expression(delta)
	_sniff_ground = ground
	_animate_tail(delta)


func _animate_tail(delta: float, dance: bool = false) -> void:
	if not _rat: return
	# Counter the torso pitch so the long tail does not sweep through the floor.
	if not dance: _rotate_global(_tail_bones[0], Quaternion(Vector3.RIGHT, -_body_pitch - _sniff_ground * _search_bow * 0.24))
	_tail_turn = lerpf(_tail_turn, clampf(-_turn_rate * 0.035, -0.12, 0.12), 1.0 - exp(-6.0 * delta))
	var energy := maxf(movement_weight, 0.8 if dance else 0.0)
	var frequency := lerpf(2.2, 5.0, energy)
	for i in range(_tail_bones.size()):
		var along := float(i) / (_tail_bones.size() - 1)
		var wave := sin(_clock * frequency - along * 4.8) * lerpf(0.018, 0.055, energy)
		var balance := _tail_turn * (0.2 + along * 0.4)
		var lift := sin(_clock * 1.7 - along * 3.0) * 0.008 - _air_weight * 0.035
		_rotate_global(_tail_bones[i], Quaternion(Vector3.UP, wave + balance) * Quaternion(Vector3.RIGHT, lift))


func _animate_celebration() -> void:
	super._animate_celebration()
	_animate_tail(1.0 / 60.0, true)
