extends SpringArm3D
## Follow position immediately, but let the fox turn ahead of the camera.

@export_group("Following")
## At full turn input this gives a side view before the camera catches up.
@export_range(0.1, 10.0) var follow_speed := 2.0
@export_range(0.0, 90.0) var max_turn_lag_degrees := 75.0

@export_group("Manual orbit")
@export var orbit_sensitivity := 0.005
@export_range(-89.0, 0.0) var min_pitch_degrees := -60.0
@export_range(0.0, 89.0) var max_pitch_degrees := 20.0

var _actor: CharacterBody3D
var _pivot_offset := Vector3.ZERO
var _home_rotation := Vector3.ZERO
var _world_yaw := 0.0
var _pitch := 0.0
var _orbiting := false
var _returning_from_orbit := false
var _was_tracking := false


func _ready() -> void:
	_actor = get_parent() as CharacterBody3D
	_pivot_offset = position
	_home_rotation = rotation
	_world_yaw = _actor.global_rotation.y + _home_rotation.y
	_pitch = _home_rotation.x
	# Keep yaw in world space so the parent's turn cannot rotate the camera first.
	top_level = true
	process_physics_priority = 1
	add_excluded_object(_actor.get_rid())
	_apply_pose()


func _physics_process(delta: float) -> void:
	if _was_tracking and not _actor.tracking_active:
		# A timeout may interrupt the loop at any heading. Recover without a yaw snap.
		_returning_from_orbit = true
	_was_tracking = _actor.tracking_active
	# Hold the view while the fox circles, instead of revolving around her.
	if not _orbiting and not _actor.tracking_active:
		var target_yaw := _actor.global_rotation.y + _home_rotation.y
		var blend := 1.0 - exp(-follow_speed * delta)
		_world_yaw = lerp_angle(_world_yaw, target_yaw, blend)
		_pitch = lerp_angle(_pitch, _home_rotation.x, blend)
		var lag := angle_difference(target_yaw, _world_yaw)
		if not _returning_from_orbit:
			var limit := deg_to_rad(max_turn_lag_degrees)
			_world_yaw = target_yaw + clampf(lag, -limit, limit)
		elif absf(lag) < 0.001 and absf(_pitch - _home_rotation.x) < 0.001:
			_returning_from_orbit = false
	# Position stays attached to the character even during jumping or manual orbit.
	_apply_pose()


func begin_orbit() -> void:
	_orbiting = true
	_returning_from_orbit = false


func orbit(relative_motion: Vector2) -> void:
	if not _orbiting:
		return
	_world_yaw = wrapf(_world_yaw - relative_motion.x * orbit_sensitivity, -PI, PI)
	_pitch = clampf(_pitch - relative_motion.y * orbit_sensitivity,
		deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))
	_apply_pose()


func end_orbit() -> void:
	if _orbiting:
		_returning_from_orbit = true
	_orbiting = false


func _apply_pose() -> void:
	global_position = _actor.to_global(_pivot_offset)
	rotation = Vector3(_pitch, _world_yaw, 0.0)
