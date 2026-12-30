extends "res://tests/imported_companions_test.gd"
## Exercise the native skin and the real controller/tracker together.

func subject_id() -> String: return "wolf"

func check_source_asset(source: Dictionary, active: Dictionary) -> void:
	check(source.animations == active.animations and source.meshes == active.meshes and source.skins == active.skins, "Preserve every original animation, mesh accessor and skin binding.")

func glb_document(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	file.seek(12)
	var size := file.get_32()
	file.get_32()
	return JSON.parse_string(file.get_buffer(size).get_string_from_utf8())

func search_pose_metrics(actor: CharacterBody3D) -> Vector2:
	var animator = actor.fox_animator
	var skeleton: Skeleton3D = animator._skeleton
	var head := skeleton.to_global(skeleton.get_bone_global_pose(animator._bones.head).origin)
	var nose := skeleton.to_global(skeleton.get_bone_global_pose(animator._bones.nose).origin)
	var direction := Vector2(nose.x - head.x, nose.z - head.z).normalized()
	var forward := Vector2(-actor.global_basis.z.x, -actor.global_basis.z.z).normalized()
	var maximum_height := 0.0
	for leg in animator._legs:
		if leg.front:
			var sole := skeleton.to_global(skeleton.get_bone_global_pose(leg.sole).origin)
			maximum_height = maxf(maximum_height, sole.y - actor.global_position.y)
	return Vector2(absf(direction.angle_to(forward)), maximum_height)

func record_search_settle(actor: CharacterBody3D, tracker: Node, samples: Array[Dictionary]) -> void:
	if tracker.elapsed < 7.4 or tracker.elapsed > 9.5: return
	var animator = actor.fox_animator
	var skeleton: Skeleton3D = animator._skeleton
	var rotations: Array[Quaternion] = []
	for name_value in ["chest", "neck", "head"]:
		rotations.append(skeleton.get_bone_pose_rotation(animator._bones[name_value]))
	var muzzle := actor.to_local(skeleton.to_global(skeleton.get_bone_global_pose(animator._bones.nose).origin))
	samples.append({"rotations": rotations, "muzzle": muzzle})

func check_search_settle(samples: Array[Dictionary], label: String) -> void:
	var maximum_angle := 0.0
	var maximum_shift := 0.0
	for i in range(1, samples.size()):
		for bone in range(3):
			var previous: Quaternion = samples[i - 1].rotations[bone]
			maximum_angle = maxf(maximum_angle, previous.angle_to(samples[i].rotations[bone]))
		var previous_muzzle: Vector3 = samples[i - 1].muzzle
		maximum_shift = maxf(maximum_shift, previous_muzzle.distance_to(samples[i].muzzle))
	# Fixed-60-Hz playback: the old overlay changed the neck by 5.5 degrees and
	# displaced the muzzle by 5.7 cm per tick when it switched back to Idle01.
	check(samples.size() > 100 and maximum_angle < deg_to_rad(2.25), "%s search must settle its torso, neck and head smoothly: %.2f degrees/frame." % [label, rad_to_deg(maximum_angle)])
	check(maximum_shift < 0.025, "%s search must not snap the muzzle into the stationary sniff pose: %.4f m/frame." % [label, maximum_shift])
	print("WOLF SETTLE ", label, " angle=", rad_to_deg(maximum_angle), " muzzle step=", maximum_shift)

func check_opposite_and_blocked_search(game: Node3D) -> void:
	var actor = game.player
	var animator = actor.fox_animator
	var skeleton: Skeleton3D = animator._skeleton
	var world = game.world
	var tracker = game.get_node("ScentTracker")
	actor.rotation.y = 0.0
	actor.position = world.get_spawn_position()
	actor.velocity = Vector3.ZERO
	await frames(35)
	# A real right-hand navigation obstruction must select the opposite loop.
	world._obstacles.append(Vector3(1.2, 0, 0.45))
	world._build_scent_obstacle_bins()
	check(tracker.request_hint() and tracker._circle_direction == -1.0 and tracker._circle.size() == 49, "An obstructed clockwise circle must use the counterclockwise loop.")
	var maximum_yaw := 0.0
	var maximum_paw_height := 0.0
	var samples := 0
	var settling: Array[Dictionary] = []
	for tick in range(610):
		await frames(1)
		record_search_settle(actor, tracker, settling)
		if tracker.elapsed > 2.0 and tracker.elapsed < 7.5 and animator._search_walk_weight > 0.99:
			var metrics := search_pose_metrics(actor)
			maximum_yaw = maxf(maximum_yaw, metrics.x)
			maximum_paw_height = maxf(maximum_paw_height, metrics.y)
			samples += 1
	check_search_settle(settling, "Counterclockwise")
	check(samples > 200 and maximum_yaw < deg_to_rad(18.0), "Counterclockwise sniffing must keep the lowered muzzle facing along the walk, not outside the circle: %.1f degrees." % rad_to_deg(maximum_yaw))
	check(maximum_paw_height < 0.27, "Counterclockwise sniffing must retain the walk's grounded shoulders and paws: %.3f m." % maximum_paw_height)
	tracker.cancel()
	actor.rotation.y = 0.0
	actor.position = world.get_spawn_position()
	actor.velocity = Vector3.ZERO
	await frames(35)
	# Block both loops. The actual tracker must hold position and play Idle01.
	world._obstacles.append(Vector3(-1.2, 0, 0.45))
	world._build_scent_obstacle_bins()
	check(tracker.request_hint() and tracker._circle.is_empty(), "When neither loop fits, the real search must start in place.")
	var start: Vector3 = actor.global_position
	var maximum_motion := 0.0
	var pose_error := 0.0
	var body_motion := 0.0
	var previous := skeleton.get_bone_pose_rotation(animator._bones.chest)
	for tick in range(300):
		await frames(1)
		maximum_motion = maxf(maximum_motion, actor.global_position.distance_to(start))
		if tick > 45:
			for name_value in ["spine", "chest", "neck", "head", "upperarm_L_07", "upperarm_R_013"]:
				var bone: int = animator._bones[name_value]
				var expected: Quaternion = animator._search_pose[bone].basis.orthonormalized().get_rotation_quaternion()
				pose_error = maxf(pose_error, skeleton.get_bone_pose_rotation(bone).angle_to(expected))
			var current := skeleton.get_bone_pose_rotation(animator._bones.chest)
			body_motion += previous.angle_to(current)
			previous = current
	check(maximum_motion < 0.01 and animator._search_walk_weight < 0.01, "A blocked search must remain stationary without cycling the walking legs.")
	check(pose_error < 0.08 and body_motion > 0.05, "A blocked search must use the complete moving torso, shoulders and head from Idle01: pose error %.4f rad." % pose_error)
	tracker.cancel()
	world._obstacles.clear()
	world._build_scent_obstacle_bins()
	await frames(35)

func run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/fantasy-wolf.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	settings.set_option("voice_volume", 0.0)
	settings.study_mode = 0
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	root.get_node("GameProgress")._resume = {}
	course.reset_all()
	check(course.shop_test_access_enabled and CATALOG.is_available(subject_id()) and course.owns_companion(subject_id()), "The native wolf must be test-opened in the shop.")
	var balance: int = course.profile.wallet
	check(course.select_companion(subject_id()) and course.profile.wallet == balance, "Selecting the test wolf must be free.")
	var source := glb_document("res://assets/models/companions/wolf/source/fantasy_wolf_animation.glb")
	var active := glb_document(CATALOG.model_path(subject_id()))
	check_source_asset(source, active)
	var game = load("res://scenes/main.tscn").instantiate()
	var world = game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(parameter, 0)
	root.add_child(game)
	current_scene = game
	await game.wait_for_loading()
	await game.wait_for_wave()
	await frames(35)
	var actor = game.player
	var animator = actor.fox_animator
	var skeleton: Skeleton3D = animator._skeleton
	check(actor.character_id == subject_id() and skeleton.get_bone_count() == 48 and animator._legs.size() == 4, "The selected wolf must load its complete original rig in a real level.")
	check(animator._clips.has("Idle01") and animator._clips.has("walk") and animator._clips.has("run") and not actor.animation_player.active, "The gameplay sampler must own the native clips without a competing mixer.")
	var mesh: MeshInstance3D = animator._model.find_children("*", "MeshInstance3D", true, false)[0]
	var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var nose_index := 0
	var nearest := INF
	var nose_rest := Vector3(0, 1.440383, 1.478901)
	for i in range(vertices.size()):
		var distance := vertices[i].distance_squared_to(nose_rest)
		if distance < nearest: nearest = distance; nose_index = i
	var upright := skeleton.to_global(skin_point(mesh, skeleton, nose_index))
	check(mesh.mesh.get_faces().size() / 3 == 3176 and upright.y > 0.5 and upright.y < 1.6, "Keep the source silhouette at the game's metre scale.")
	var contacts := {}
	animator.paw_landed.connect(func(paw, _weight): contacts[paw] = contacts.get(paw, 0) + 1)
	actor.controls_enabled = true
	actor.running_enabled = false
	Input.action_press("ui_up")
	await frames(100)
	check(animator.state == &"walk" and animator.movement_weight > 0.9 and animator._run_weight < 0.1, "Walking must use the source walk clip.")
	actor.running_enabled = true
	await frames(100)
	Input.action_release("ui_up")
	check(animator.state == &"run" and animator._run_weight > 0.9 and contacts.size() == 4, "Running must use the source run clip and keep all four paw sound events.")
	await frames(35)
	# Put the actor in an unobstructed area and request the actual gameplay hint.
	actor.position = world.get_spawn_position()
	actor.velocity = Vector3.ZERO
	await frames(10)
	var tracker = game.get_node("ScentTracker")
	game.lesson.advance_time(tracker.search_delay)
	await frames(2)
	check(tracker.request_hint() and tracker._circle.size() > 40, "The real tracker must start a complete search circle for the wolf.")
	var start: Vector3 = actor.global_position
	var yaw: float = actor.rotation.y
	var travelled := 0.0
	var previous: Vector3 = start
	var minimum_nose := INF
	var maximum_nose := -INF
	var minimum_yaw := yaw
	var maximum_yaw := yaw
	var leg_turn := 0.0
	var maximum_head_yaw := 0.0
	var maximum_front_paw := 0.0
	var moving_samples := 0
	var previous_paw := skeleton.get_bone_pose_rotation(animator._legs[0].upper)
	for tick in range(360):
		await frames(1)
		travelled += actor.global_position.distance_to(previous)
		previous = actor.global_position
		var nose := skeleton.to_global(skin_point(mesh, skeleton, nose_index))
		minimum_nose = minf(minimum_nose, nose.y)
		maximum_nose = maxf(maximum_nose, nose.y)
		minimum_yaw = minf(minimum_yaw, actor.rotation.y)
		maximum_yaw = maxf(maximum_yaw, actor.rotation.y)
		var paw := skeleton.get_bone_pose_rotation(animator._legs[0].upper)
		leg_turn += previous_paw.angle_to(paw)
		previous_paw = paw
		if tracker.elapsed > 2.0 and animator._search_walk_weight > 0.99:
			var metrics := search_pose_metrics(actor)
			maximum_head_yaw = maxf(maximum_head_yaw, metrics.x)
			maximum_front_paw = maxf(maximum_front_paw, metrics.y)
			moving_samples += 1
	check(animator._sniff_weight > 0.9 and animator.state == &"sniff_ground" and minimum_nose < upright.y - 0.12, "Idle01 must visibly lower the actual textured muzzle while searching.")
	check(minimum_nose > 0.025 and maximum_nose - minimum_nose > 0.15, "The searching muzzle must move without going through the ground.")
	check(travelled > 3.0 and maximum_yaw - minimum_yaw > PI and leg_turn > 1.0, "The wolf must walk around the circle with animated legs, rather than slide in its stationary Idle01.")
	check(moving_samples > 200 and maximum_head_yaw < deg_to_rad(18.0), "Clockwise sniffing must borrow only downward pitch without the source's outward head sweep: %.1f degrees." % rad_to_deg(maximum_head_yaw))
	check(maximum_front_paw < 0.27, "The stationary sniff torso must not lift the walking front paws into the air: %.3f m." % maximum_front_paw)
	var paused_at: Transform3D = actor.transform
	var paused_pose := skeleton.get_bone_pose(animator._bones.head)
	var paused_time: float = animator._search_time
	paused = true
	await frames(20)
	check(actor.transform.is_equal_approx(paused_at) and skeleton.get_bone_pose(animator._bones.head).is_equal_approx(paused_pose) and animator._search_time == paused_time, "Pause must freeze both the circle and the layered sniff clip.")
	paused = false
	var settling: Array[Dictionary] = []
	for tick in range(260):
		await frames(1)
		record_search_settle(actor, tracker, settling)
	check_search_settle(settling, "Clockwise")
	check(not tracker.sniffing and not actor.tracking_active and actor.controls_enabled and actor.global_position.distance_to(start) < 0.10, "After ten seconds the circle must end at its start and restore control.")
	tracker.cancel()
	await check_opposite_and_blocked_search(game)
	actor.set_tracking(true, 10.0)
	await frames(60)
	actor.set_tracking(false)
	await frames(30)
	check(animator._sniff_weight < 0.01 and animator.state == &"idle", "Cancelling a sniff must restore the native idle pose.")
	Input.action_press("ui_accept")
	await frames(18)
	Input.action_release("ui_accept")
	check(not actor.is_on_floor() and animator.state == &"jump_rise" and actor.position.y > start.y + 0.3, "The native wolf must retain the gameplay jump and tucked paws.")
	await frames(80)
	var finite := true
	for bone in range(skeleton.get_bone_count()): finite = finite and skeleton.get_bone_pose(bone).is_finite()
	check(finite and actor.is_on_floor(), "All source bones must remain finite after locomotion, searching and landing.")
	animator.begin_celebration()
	animator.set_celebration_progress(0.45)
	await frames(3)
	check(animator.state == &"celebrate", "The replacement wolf must support the existing word-complete celebration.")
	animator.end_celebration()
	await frames(45)
	check(absf(angle_difference(animator._model.rotation.y, PI)) < 0.001 and animator._model.position.is_equal_approx(Vector3.ZERO), "Celebration must restore the forward-facing model transform.")
	print("WOLF SEARCH nose=", minimum_nose, "..", maximum_nose, " travelled=", travelled, " paws=", contacts)
	game.free()
	current_scene = null
	await frames(3)
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	OS.delay_msec(80)
	await frames(8)
	print("FANTASY WOLF TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
