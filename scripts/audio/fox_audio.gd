extends Node
## Contact sounds follow the same paw transitions as the skeletal animation.
var _actor: CharacterBody3D
var _step_lock := 0.0
var _landing_lock := 0.0
var _settled := false
var _last_position := Vector3.ZERO


func _ready() -> void:
	_actor = get_parent()
	_last_position = _actor.global_position
	_actor.get_node(_actor.animator_path).paw_landed.connect(_on_paw_landed)
	_actor.jumped.connect(_on_jump)
	_actor.landed.connect(_on_land)
	_actor.running_mode_changed.connect(_on_mode_changed)


func _physics_process(delta: float) -> void:
	_step_lock = maxf(0.0, _step_lock - delta)
	_landing_lock = maxf(0.0, _landing_lock - delta)
	if _actor.global_position.distance_to(_last_position) > 2.0:
		_settled = false
	elif _actor.is_on_floor():
		_settled = true
	_last_position = _actor.global_position


func _can_play() -> bool:
	return _actor.controls_enabled and not get_tree().paused and _actor.global_position.distance_to(_last_position) < 2.0


func _on_paw_landed(foot: StringName, run_weight: float) -> void:
	if not _can_play() or not _actor.is_on_floor() or _step_lock > 0.0 or _landing_lock > 0.0:
		return
	GameAudio.play_step(run_weight, String(foot).ends_with("0") or String(foot).begins_with("front_"))
	_step_lock = 0.025


func _on_jump() -> void:
	if not _can_play():
		return
	_landing_lock = 0.09
	GameAudio.play_motion(GameAudio.JUMP)


func _on_land(impact: float) -> void:
	if not _can_play() or not _settled or impact < 1.4:
		return
	# The landing recording already contains front and rear paw contacts.
	_landing_lock = 0.14
	GameAudio.play_motion(GameAudio.LAND, lerpf(-6.0, 1.0, clampf((impact - 1.4) / 5.0, 0.0, 1.0)))


func _on_mode_changed(is_running: bool) -> void:
	if _can_play():
		GameAudio.play_effect(GameAudio.CLICK, -5.0, 1.1 if is_running else 0.95, false)
