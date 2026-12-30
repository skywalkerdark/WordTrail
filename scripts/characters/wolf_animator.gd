extends "res://scripts/characters/fox_animator.gd"
## Native fantasy-wolf clips; moving search keeps the gait and borrows only
## Idle01 neck/head pitch. A blocked search plays the complete original Idle01.
## Sampling in the controller's physics tick keeps pause, distance and IK in sync.
const SEARCH_WALK_BLEND_IN := 0.30
const SEARCH_WALK_BLEND_OUT := 0.70
const MODEL_RETURN_DURATION := 0.65
const POSE_BLEND_DURATION := 0.28
var _clips: Dictionary = {}
var _clip_tracks: Dictionary = {}
var _bone_parents: Array[int] = []
var _sniff_reference: Array[Transform3D] = []
var _search_walk_weight := 0.0
var _idle_pose: Array[Transform3D] = []
var _walk_pose: Array[Transform3D] = []
var _run_pose: Array[Transform3D] = []
var _search_pose: Array[Transform3D] = []
var _last_pose: Array[Transform3D] = []
var _idle_clock := 0.0
var _search_time := 0.0
var _bored_clock := 0.0
var _bored_pose: Array[Transform3D] = []
var _neutral_model := Transform3D.IDENTITY
var _model_return_from := Transform3D.IDENTITY
var _model_return_time := MODEL_RETURN_DURATION
var _celebration_entry := Transform3D.IDENTITY
var _celebration_entry_time := 0.0
var _blend_celebration_entry := false
var _celebration_entry_yaw := 0.0
var _sniff_restart_pose: Array[Transform3D] = []
var _sniff_restart_time := 0.4
var _state_blend_time := POSE_BLEND_DURATION

func _init() -> void:
	walk_stride = 1.35
	run_stride = 2.8

func _ready() -> void:
	_actor = get_parent() as CharacterBody3D
	_model = _actor.get_node(_actor.model_path)
	_neutral_model = _model.transform
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	_model_scale = _skeleton.global_basis.get_scale().y
	var player := _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	player.stop()
	player.active = false
	for i in range(_skeleton.get_bone_count()):
		_base_poses.append(_skeleton.get_bone_rest(i))
		_bones[_skeleton.get_bone_name(i)] = i
		_bone_parents.append(_skeleton.get_bone_parent(i))
	var aliases := {"root": "_rootJoint", "spine": "spine_01_03", "chest": "spine_03_05", "neck": "neck_01_018", "head": "head_019", "nose": "nose_030", "tail": "tail_01_032"}
	for alias in aliases: _bones[alias] = _bones[aliases[alias]]
	for name_value in ["idle", "walk", "run", "Idle01"]:
		var animation := player.get_animation(name_value)
		_clips[name_value] = animation
		var tracks: Array[Dictionary] = []
		for track in range(animation.get_track_count()):
			var path := animation.track_get_path(track)
			if path.get_subname_count() != 1: continue
			var bone := _skeleton.find_bone(path.get_subname(0))
			if bone >= 0:
				tracks.append({"index": track, "bone": bone, "type": animation.track_get_type(track)})
		_clip_tracks[name_value] = tracks
	_idle_pose = _base_poses.duplicate()
	_walk_pose = _base_poses.duplicate()
	_run_pose = _base_poses.duplicate()
	_search_pose = _base_poses.duplicate()
	_bored_pose = _base_poses.duplicate()
	_sample("idle", 0.0, _idle_pose)
	_sniff_reference = _global_poses(_idle_pose)
	_apply_pose(_idle_pose)
	_last_pose = _idle_pose.duplicate()
	# Preserve the complete original paw chains, including fingers and long hocks.
	for front in [true, false]:
		for left in [true, false]:
			var upper: int = _bones[("upperarm_L_07" if left else "upperarm_R_013") if front else ("thigh_L_037" if left else "thigh_R_042")]
			var lower: int = _bones[("lowerarm_L_08" if left else "lowerarm_R_014") if front else ("cafl_L_038" if left else "cafl_R_043")]
			var foot: int = _bones[("hand_L_09" if left else "hand_R_015") if front else ("foot_L_039" if left else "foot_R_044")]
			var sole: int = _bones[("fingers_02_L_011" if left else "fingers_02_R_017") if front else ("Toe_L_041" if left else "Toe_R_046")]
			_legs.append({"upper": upper, "lower": lower, "foot": foot, "sole": sole,
				"front": front, "neutral": _skeleton.get_bone_global_pose(foot).origin,
				"upper_length": _skeleton.get_bone_global_pose(upper).origin.distance_to(_skeleton.get_bone_global_pose(lower).origin),
				"lower_length": _skeleton.get_bone_global_pose(lower).origin.distance_to(_skeleton.get_bone_global_pose(foot).origin),
				"pole": Vector3(0.1 if left else -0.1, 0, -1.0 if front else 1.0),
				"contact": false, "target": Vector3.ZERO})
	_last_position = _actor.global_position

func set_sniffing(active: bool, duration: float = 10.0) -> void:
	if active and _sniff_weight > 0.1:
		_sniff_restart_pose.clear()
		for i in range(_skeleton.get_bone_count()): _sniff_restart_pose.append(_skeleton.get_bone_pose(i))
		_sniff_restart_time = 0.0
	super.set_sniffing(active, duration)

func begin_celebration() -> void:
	# A restart or a new celebration can interrupt the previous visual turn.
	# Capture its displayed transform, but keep the actual forward-facing base.
	_celebration_entry = _model.transform
	var entry_basis := _neutral_model.basis.inverse() * _celebration_entry.basis
	_celebration_entry_yaw = atan2(entry_basis.z.x, entry_basis.z.z)
	if _celebration_entry_yaw < -PI * 0.5: _celebration_entry_yaw += TAU
	_blend_celebration_entry = not _actor.is_on_floor() or not _celebration_entry.is_equal_approx(_neutral_model)
	_celebration_entry_time = 0.0
	_celebration_base = _neutral_model
	_model_return_time = MODEL_RETURN_DURATION
	_celebration_progress = 0.0
	celebrating = true
	sniffing = false
	idle_time = 0.0

func end_celebration() -> void:
	if not celebrating: return
	celebrating = false
	# Do not reset to the imported rest pose or teleport a half-turned model.
	# The next target is composed normally and fades from the displayed bones.
	_model_return_from = _model.transform
	_model_return_time = 0.0
	if _model.transform.is_equal_approx(_neutral_model):
		_model.transform = _neutral_model
		_model_return_time = MODEL_RETURN_DURATION
	idle_time = 0.0

func _update_model_return(delta: float) -> void:
	if celebrating or _model_return_time >= MODEL_RETURN_DURATION: return
	_model_return_time = minf(_model_return_time + delta, MODEL_RETURN_DURATION)
	_model.transform = _model_return_from.interpolate_with(_neutral_model,
		smoothstep(0.0, MODEL_RETURN_DURATION, _model_return_time))
	if _model_return_time >= MODEL_RETURN_DURATION: _model.transform = _neutral_model

func _sample(name_value: String, time: float, pose: Array[Transform3D]) -> void:
	var animation: Animation = _clips[name_value]
	for i in range(pose.size()): pose[i] = _base_poses[i]
	for track in _clip_tracks[name_value]:
		var value: Transform3D = pose[track.bone]
		match track.type:
			Animation.TYPE_POSITION_3D:
				value.origin = animation.position_track_interpolate(track.index, time)
			Animation.TYPE_ROTATION_3D:
				value.basis = Basis(animation.rotation_track_interpolate(track.index, time)).scaled(value.basis.get_scale())
			Animation.TYPE_SCALE_3D:
				value.basis = value.basis.orthonormalized().scaled(animation.scale_track_interpolate(track.index, time))
		pose[track.bone] = value

func _apply_pose(pose: Array[Transform3D]) -> void:
	for i in range(pose.size()): _skeleton.set_bone_pose(i, pose[i])

func update_animation(delta: float, displacement: Vector3, yaw_delta: float,
		jump_preparation: float, landing_speed: float, input_active: bool) -> void:
	_clock += delta
	var grounded := _actor.is_on_floor()
	var distance := Vector2(displacement.x, displacement.z).length()
	var speed := distance / maxf(delta, 0.0001)
	var moving := grounded and speed > 0.08
	var turning := grounded and absf(yaw_delta) > 0.0005
	if moving or input_active or sniffing or not grounded:
		idle_time = 0.0
	else:
		idle_time += delta
	_idle_clock += delta
	if sniffing: _sniff_clock = minf(_sniff_clock + delta * _sniff_speed, 1.0)
	_sniff_weight = move_toward(_sniff_weight, 1.0 if sniffing else 0.0, delta * 2.0)
	_sniff_ground = smoothstep(0.0, 0.08, _sniff_clock) * (1.0 - smoothstep(0.80, 0.90, _sniff_clock)) * _sniff_weight
	_sniff_air = smoothstep(0.85, 0.95, _sniff_clock) * _sniff_weight
	_look_pitch = _sniff_ground
	var running: bool = moving and speed > _actor.walk_speed + 0.35 and not sniffing
	_run_weight = move_toward(_run_weight, 1.0 if running else 0.0, delta * 5.0)
	movement_weight = move_toward(movement_weight, 1.0 if moving or turning else 0.0, delta * 7.0)
	_air_weight = move_toward(_air_weight, 0.0 if grounded else 1.0, delta * 10.0)
	_landing = maxf(_landing - delta * 5.0, clampf(landing_speed / 7.0, 0.0, 1.0))
	var previous_state := state
	_update_state(grounded, moving, turning, running, jump_preparation)
	if celebrating and grounded: state = &"celebrate"
	if state != previous_state: _state_blend_time = 0.0
	_state_blend_time = minf(_state_blend_time + delta, POSE_BLEND_DURATION)
	if grounded:
		var direction := -1.0 if not sniffing and _actor.global_basis.z.dot(displacement) > delta * 0.05 else 1.0
		# On a curve, distance already includes the travelled arc. Counting the
		# turn again makes the feet hurry and slide underneath a slow search.
		var turn_distance := absf(yaw_delta) * 0.24 if not moving and not sniffing else 0.0
		gait_phase = fposmod(gait_phase + direction * (distance + turn_distance) / lerpf(walk_stride, run_stride, _run_weight), 1.0)
	_sample("idle", fposmod(_idle_clock, _clips.idle.length), _idle_pose)
	_sample("walk", gait_phase * _clips.walk.length, _walk_pose)
	_sample("run", gait_phase * _clips.run.length, _run_pose)
	# Retime Idle01 to the ten-second search. At rest use its complete pose;
	# during locomotion keep the authored walk and layer only head/neck pitch.
	# Idle01 is an action, not a seamless loop. Fade out before its endpoint
	# and leave an idle interval, so wrapping or waking up never restarts a
	# lowered head at frame zero while it is still fully visible.
	var bored := idle_time > idle_delay and not sniffing and not celebrating
	_bored_weight = move_toward(_bored_weight, 1.0 if bored else 0.0, delta * 2.5)
	if bored or _bored_weight > 0.0: _bored_clock += delta
	else: _bored_clock = 0.0
	var bored_at := fposmod(_bored_clock, _clips.Idle01.length + 2.0)
	var bored_envelope := smoothstep(0.0, 0.45, bored_at) * (1.0 - smoothstep(_clips.Idle01.length - 0.65, _clips.Idle01.length, bored_at))
	_sample("Idle01", minf(bored_at, _clips.Idle01.length), _bored_pose)
	var search_blend := _sniff_weight
	var search_walking := sniffing and moving
	var blend_duration := SEARCH_WALK_BLEND_IN if search_walking else SEARCH_WALK_BLEND_OUT
	_search_walk_weight = move_toward(_search_walk_weight, 1.0 if search_walking else 0.0, delta / blend_duration)
	# Keep the sniff cursor during cancellation instead of jumping to frame zero.
	_search_time = _sniff_clock * _clips.Idle01.length
	_sample("Idle01", _search_time, _search_pose)
	# Compose a complete walking-search target first. In particular, keep the
	# last walking pose while decelerating instead of briefly switching to idle
	# before Idle01 takes over. Its legs and torso settle together over 0.7 s.
	_apply_pose(_walk_pose)
	_apply_moving_sniff()
	var walking_blend := smoothstep(0.0, 1.0, _search_walk_weight)
	for i in range(_base_poses.size()):
		var motion := _walk_pose[i].interpolate_with(_run_pose[i], _run_weight)
		var pose := _idle_pose[i].interpolate_with(motion, movement_weight)
		pose = pose.interpolate_with(_bored_pose[i], _bored_weight * bored_envelope)
		# Blend complete search poses, including the downward head pitch. Adding
		# that pitch after filtering made it disappear abruptly at the stop and
		# also added it twice while blending back into the full authored Idle01.
		var search := _search_pose[i].interpolate_with(_skeleton.get_bone_pose(i), walking_blend)
		pose = pose.interpolate_with(search, search_blend)
		_skeleton.set_bone_pose(i, pose)
	_apply_ground_and_jump(delta, jump_preparation, grounded)
	_update_model_return(delta)
	if celebrating and grounded:
		_celebration_entry_time += delta
		_animate_celebration()
	_correct_ground_paws(grounded)
	_sniff_restart_time = minf(_sniff_restart_time + delta, 0.4)
	# All procedural layers belong to the same filter: jump/landing, neck
	# pitch and celebration must not bypass it or disappear between frames.
	# Ease into a new state; full-speed clip playback keeps its normal response.
	var response := lerpf(12.0, 22.0, smoothstep(0.0, POSE_BLEND_DURATION, _state_blend_time))
	var smoothing := 1.0 - exp(-response * delta)
	for i in range(_base_poses.size()):
		var target := _skeleton.get_bone_pose(i)
		if _sniff_restart_time < 0.4:
			target = _sniff_restart_pose[i].interpolate_with(target, smoothstep(0.0, 0.4, _sniff_restart_time))
		_skeleton.set_bone_pose(i, _last_pose[i].interpolate_with(target, smoothing))
	_update_paws(grounded, moving)
	for i in range(_base_poses.size()): _last_pose[i] = _skeleton.get_bone_pose(i)
	_last_position = _actor.global_position

func _global_poses(pose: Array[Transform3D]) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	result.resize(pose.size())
	for i in range(pose.size()):
		var parent := _bone_parents[i]
		result[i] = result[parent] * pose[i] if parent >= 0 else pose[i]
	return result

func _apply_moving_sniff() -> void:
	if _search_walk_weight < 0.001: return
	var source := _global_poses(_search_pose)
	# Save both targets before moving the neck, so its pitch is not applied to
	# the head a second time. Extract model-X twist, discarding source yaw/roll:
	# its side-to-side sweep otherwise points outside a clockwise search circle.
	var targets: Array[Quaternion] = []
	for name_value in ["neck", "head"]:
		var bone: int = _bones[name_value]
		var base := _sniff_reference[bone].basis.orthonormalized().get_rotation_quaternion()
		var from_source := source[bone].basis.orthonormalized().get_rotation_quaternion()
		var difference := from_source * base.inverse()
		var pitch := wrapf(2.0 * atan2(difference.x, difference.w), -PI, PI)
		pitch = clampf(pitch, -0.08, 1.1 if name_value == "neck" else 1.25)
		var current := _skeleton.get_bone_global_pose(bone).basis.orthonormalized().get_rotation_quaternion()
		# This target is built before the ground tilt and final pose filtering.
		targets.append(Quaternion(Vector3.RIGHT, pitch) * current)
	_set_global_rotation(_bones.neck, targets[0])
	_set_global_rotation(_bones.head, targets[1])

func _apply_ground_and_jump(delta: float, preparation: float, grounded: bool) -> void:
	var normal := Vector3.UP
	if grounded: normal = (_skeleton.global_basis.inverse() * _actor.get_floor_normal()).normalized()
	_surface_rotation = _surface_rotation.slerp(Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, normal), 0.65), 1.0 - exp(-9.0 * delta))
	var root: int = _bones.root
	_rotate_global(root, _surface_rotation)
	var position_value := _skeleton.get_bone_pose_position(root)
	position_value.y -= (preparation * 0.10 + _landing * 0.075) / _model_scale
	_skeleton.set_bone_pose_position(root, position_value)
	if _air_weight > 0.001:
		_rotate_global(root, Quaternion(Vector3.RIGHT, clampf(-_actor.velocity.y * 0.035, -0.15, 0.15) * _air_weight))
		var tuck := clampf((_actor.velocity.y + 2.0) / 5.0, 0.15, 1.0) * _air_weight
		for leg in _legs:
			var foot: Transform3D = _skeleton.get_bone_global_pose(leg.foot)
			_solve_leg(leg, foot.origin + Vector3(0, 0.16 * tuck, (0.08 if leg.front else -0.08) * tuck))
			_set_global_rotation(leg.foot, foot.basis.orthonormalized().get_rotation_quaternion())

func _update_paws(grounded: bool, moving: bool) -> void:
	for leg in _legs:
		var sole := _skeleton.to_global(_skeleton.get_bone_global_pose(leg.sole).origin)
		var ground := _ground_foot(sole, 0.0)
		var height: float = sole.y - (ground.position as Vector3).y
		var contact := grounded and height < 0.15
		if contact and not leg.contact and moving:
			paw_landed.emit(_skeleton.get_bone_name(leg.foot), _run_weight)
		leg.contact = contact
		leg.target = _skeleton.to_global(_skeleton.get_bone_global_pose(leg.foot).origin)

func _correct_ground_paws(grounded: bool) -> void:
	if not grounded: return
	for leg in _legs:
		var sole := _skeleton.to_global(_skeleton.get_bone_global_pose(leg.sole).origin)
		var ground := _ground_foot(sole, 0.0)
		var height: float = sole.y - (ground.position as Vector3).y
		# IK is a target layer too. Applying it after filtering caused a second
		# unfiltered knee/ankle pose at takeoff and touchdown.
		if height < 0.06:
			var foot := _skeleton.get_bone_global_pose(leg.foot)
			var target := _skeleton.to_global(foot.origin) + Vector3.UP * minf(0.06 - height, 0.18)
			_solve_leg(leg, _skeleton.to_local(target))
			_set_global_rotation(leg.foot, foot.basis.orthonormalized().get_rotation_quaternion())

func _animate_celebration() -> void:
	var p := _celebration_progress
	var envelope := smoothstep(0.0, 0.22, p) * (1.0 - smoothstep(0.78, 1.0, p))
	var beat := p * TAU * 3.0
	var yaw := PI * envelope + sin(beat) * envelope * 0.10
	var target_position := _celebration_base.origin + Vector3.UP * pow(maxf(sin(beat), 0.0), 2.0) * envelope * 0.10
	var entry_weight := smoothstep(0.0, MODEL_RETURN_DURATION, _celebration_entry_time) if _blend_celebration_entry else 1.0
	# Use the authored, continuous yaw rather than shortest-arc slerp to a
	# moving target. Crossing 180 degrees during an airborne entry otherwise
	# flips the interpolation direction in the middle of the blend.
	_model.basis = _celebration_base.basis * Basis(Vector3.UP, lerpf(_celebration_entry_yaw, yaw, entry_weight))
	_model.position = _celebration_entry.origin.lerp(target_position, entry_weight)
	_rotate_global(_bones.head, Quaternion(Vector3.FORWARD, sin(beat) * envelope * 0.10))
	_rotate_global(_bones.tail, Quaternion(Vector3.UP, sin(beat * 1.5) * envelope * 0.25))
