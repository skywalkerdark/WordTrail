extends "res://scripts/characters/fawn_animator.gd"
## Shared planted-foot IK with strides fitted to each companion's shorter limbs.

func _init() -> void:
	walk_stride = 0.55
	run_stride = 1.15
	walk_step_height = 0.055
	run_step_height = 0.105
	run_contact_ratio = 0.30


func _ready() -> void:
	super._ready()
	for leg in _legs:
		leg["run_offset"] = (0.0 if leg["front"] else 0.55) + (0.0 if leg["fidget"] else 0.08)


func _animate_body(delta: float, preparation: float, grounded: bool) -> void:
	# The fawn has a long neck. Compact animals need a shallower bow to keep
	# their broad muzzle above the ground while sniffing.
	var ground := _sniff_ground
	_sniff_ground *= 0.5
	super._animate_body(delta, preparation * 0.65, grounded)
	_sniff_ground = ground


func _animate_expression(delta: float) -> void:
	var ground := _sniff_ground
	_sniff_ground *= 0.5
	super._animate_expression(delta)
	_sniff_ground = ground
