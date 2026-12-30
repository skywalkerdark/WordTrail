extends "res://tests/imported_companions_test.gd"
## Pairwise transitions through the real player, plus jump and interruption paths.
const MODES := ["idle", "walk", "run", "reverse", "turn", "bored", "sniff", "circle", "party"]
var _game: Node3D
var _actor: CharacterBody3D
var _animator: Node
var _party_time := 0.0
var _diagnostic := false
var _results: Array[Dictionary] = []

func snapshot() -> Dictionary:
	var skeleton: Skeleton3D = _animator._skeleton
	var rotations: Array[Quaternion] = []
	for i in range(skeleton.get_bone_count()): rotations.append(skeleton.get_bone_pose_rotation(i))
	var points: Array[Vector3] = []
	for name_value in ["chest", "head", "nose"]:
		points.append(_actor.to_local(skeleton.to_global(skeleton.get_bone_global_pose(_animator._bones[name_value]).origin)))
	for leg in _animator._legs:
		points.append(_actor.to_local(skeleton.to_global(skeleton.get_bone_global_pose(leg.sole).origin)))
	return {"rotations": rotations, "points": points, "model": _animator._model.transform}

func accumulate(result: Dictionary, before: Dictionary, after: Dictionary) -> void:
	for i in range(before.rotations.size()):
		var old: Quaternion = before.rotations[i]
		var next: Quaternion = after.rotations[i]
		var angle := 0.0 if old.is_equal_approx(next) else old.normalized().angle_to(next.normalized())
		if angle > result.joint:
			result.joint = angle
			result.bone = _animator._skeleton.get_bone_name(i)
		if i in [_animator._bones.spine, _animator._bones.chest, _animator._bones.neck, _animator._bones.head]: result.body = maxf(result.body, angle)
	for i in range(before.points.size()):
		var old: Vector3 = before.points[i]
		result.point = maxf(result.point, old.distance_to(after.points[i]))
	result.model = maxf(result.model, (before.model as Transform3D).basis.get_rotation_quaternion().angle_to((after.model as Transform3D).basis.get_rotation_quaternion()))

func steps(count: int, result: Dictionary = {}) -> void:
	var before := snapshot()
	for i in range(count):
		if _animator.celebrating:
			_party_time += 1.0 / 60.0
			_animator.set_celebration_progress(minf(_party_time / 3.0, 1.0))
		await frames(1)
		if _actor.camera_dragging: _actor.camera_dragging = false
		if not result.is_empty():
			var after := snapshot()
			accumulate(result, before, after)
			before = after

func clear_actions() -> void:
	for action in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]: Input.action_release(action)
	_game.get_node("ScentTracker").cancel()
	_animator.end_celebration()
	_actor.camera_dragging = false
	_actor.controls_enabled = true

func activate(mode: String, phase: int = 0) -> void:
	clear_actions()
	match mode:
		"idle": _actor.camera_dragging = true
		"walk", "run":
			_actor.running_enabled = mode == "run"
			Input.action_press("ui_up")
		"reverse": Input.action_press("ui_down")
		"turn": Input.action_press("ui_right")
		"bored": _animator.idle_time = _animator.idle_delay + 0.2 + phase * 0.9
		"sniff":
			_actor.set_tracking(true, 10.0)
			_animator._sniff_clock = 0.12 + phase * 0.27
		"circle":
			_game.lesson.search_active = true
			_game.lesson.letter_search_elapsed = 30.0
			check(_game.get_node("ScentTracker").request_hint(), "A circle fixture must start through the real tracker.")
			_game.lesson.search_active = false
		"party":
			_actor.controls_enabled = false
			_party_time = 0.0
			_animator.begin_celebration()
		"jump": Input.action_press("ui_accept")

func reset_actor() -> void:
	clear_actions()
	_actor.camera_dragging = true
	_actor.position = _game.world.get_spawn_position()
	_actor.rotation.y = 0.0
	_actor.velocity = Vector3.ZERO
	await steps(40)

func preparation_frames(mode: String, phase: int) -> int:
	return 180 if mode == "circle" else 45 + phase * 9

func observation_frames(mode: String) -> int:
	return 110 if mode == "jump" else 150 if mode == "circle" else 48

func report_name() -> String:
	return "wolf-transitions"

func verify(result: Dictionary) -> void:
	_results.append(result)
	if _diagnostic: return
	check(result.api_joint < 0.001 and result.api_model < 0.001, "%s must preserve the displayed pose when the action is requested." % result.case)
	check(result.body < deg_to_rad(5.0), "%s must not snap its torso/head: %.2f degrees/frame." % [result.case, rad_to_deg(result.body)])
	check(result.joint < deg_to_rad(24.0), "%s must not snap a limb: %s %.2f degrees/frame." % [result.case, result.bone, rad_to_deg(result.joint)])
	check(result.point < 0.18 and result.model < deg_to_rad(12.0), "%s must keep the skin and model transform continuous: %.3f m, %.2f degrees/frame." % [result.case, result.point, rad_to_deg(result.model)])

func measure(source: String, target: String, phase: int) -> void:
	var selected := Array(OS.get_cmdline_user_args()).filter(func(arg): return arg.begins_with("--case="))
	if not selected.is_empty() and not selected.has("--case=" + source + ":" + target): return
	await reset_actor()
	activate(source, phase)
	await steps(preparation_frames(source, phase))
	var result := {"case": source + "->" + target, "phase": phase, "joint": 0.0, "body": 0.0, "point": 0.0, "model": 0.0, "bone": "", "api_joint": 0.0, "api_model": 0.0}
	var before := snapshot()
	activate(target)
	accumulate(result, before, snapshot())
	result.api_joint = result.joint
	result.api_model = result.model
	await steps(observation_frames(target), result)
	verify(result)

func run_scenarios() -> void:
	var number := 0
	for source in MODES:
		for target in MODES:
			if source == target: continue
			await measure(source, target, number % 3)
			number += 1
	for source in ["idle", "walk", "run", "reverse", "bored", "sniff", "party"]:
		await measure(source, "jump", number % 3)
		number += 1

func run() -> void:
	_diagnostic = OS.get_cmdline_user_args().has("--diagnostic")
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/wolf-transitions.cfg"
	for option in ["music_volume", "sound_volume", "voice_volume"]: settings.set_option(option, 0.0)
	settings.study_mode = 0
	root.get_node("CourseProgress").persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	root.get_node("GameProgress")._resume = {}
	root.get_node("CourseProgress").reset_all()
	root.get_node("CourseProgress").select_companion("wolf")
	_game = load("res://scenes/main.tscn").instantiate()
	var world = _game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(parameter, 0)
	root.add_child(_game)
	current_scene = _game
	await _game.wait_for_loading()
	await _game.wait_for_wave()
	_game.lesson.search_active = false
	for pickup in _game.get_node("Letters").get_children(): pickup.monitoring = false
	_actor = _game.player
	_animator = _actor.fox_animator
	await steps(35)
	await run_scenarios()
	var label := "diagnostic" if _diagnostic else "verified"
	var file := FileAccess.open("res://.godot/verification/" + report_name() + "-" + label + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(_results, "  "))
	file.close()
	clear_actions()
	_game.free()
	current_scene = null
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	OS.delay_msec(80)
	await frames(8)
	print("WOLF TRANSITION TESTS: %d checks, %d failures, %d transition scenarios" % [checks, failures, _results.size()])
	quit(1 if failures else 0)
