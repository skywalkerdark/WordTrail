extends "res://tests/imported_companions_test.gd"
## Exercise the native skin and the real controller/tracker together.

func glb_document(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	file.seek(12)
	var size := file.get_32()
	file.get_32()
	return JSON.parse_string(file.get_buffer(size).get_string_from_utf8())

func run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/fantasy-wolf.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	settings.study_mode = 0
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	root.get_node("GameProgress")._resume = {}
	course.reset_all()
	check(course.shop_test_access_enabled and CATALOG.is_available("wolf") and course.owns_companion("wolf"), "The native wolf must be test-opened in the shop.")
	var balance: int = course.profile.wallet
	check(course.select_companion("wolf") and course.profile.wallet == balance, "Selecting the test wolf must be free.")
	var source := glb_document("res://assets/models/companions/wolf/source/fantasy_wolf_animation.glb")
	var active := glb_document(CATALOG.model_path("wolf"))
	check(source.animations == active.animations and source.meshes == active.meshes and source.skins == active.skins, "Preserve every original animation, mesh accessor and skin binding.")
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
	check(actor.character_id == "wolf" and skeleton.get_bone_count() == 48 and animator._legs.size() == 4, "The selected wolf must load its complete original rig in a real level.")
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
	check(animator._sniff_weight > 0.9 and animator.state == &"sniff_ground" and minimum_nose < upright.y - 0.12, "Idle01 must visibly lower the actual textured muzzle while searching.")
	check(minimum_nose > 0.025 and maximum_nose - minimum_nose > 0.15, "The searching muzzle must move without going through the ground.")
	check(travelled > 3.0 and maximum_yaw - minimum_yaw > PI and leg_turn > 1.0, "The wolf must walk around the circle with animated legs, rather than slide in its stationary Idle01.")
	var paused_at: Transform3D = actor.transform
	var paused_pose := skeleton.get_bone_pose(animator._bones.head)
	var paused_time: float = animator._search_time
	paused = true
	await frames(20)
	check(actor.transform.is_equal_approx(paused_at) and skeleton.get_bone_pose(animator._bones.head).is_equal_approx(paused_pose) and animator._search_time == paused_time, "Pause must freeze both the circle and the layered sniff clip.")
	paused = false
	await frames(260)
	check(not tracker.sniffing and not actor.tracking_active and actor.controls_enabled and actor.global_position.distance_to(start) < 0.10, "After ten seconds the circle must end at its start and restore control.")
	tracker.cancel()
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
	check(absf(angle_difference(animator._model.rotation.y, PI)) < 0.001 and animator._model.position.is_equal_approx(Vector3.ZERO), "Celebration must restore the forward-facing model transform.")
	print("WOLF SEARCH nose=", minimum_nose, "..", maximum_nose, " travelled=", travelled, " paws=", contacts)
	game.free()
	current_scene = null
	await frames(3)
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames(3)
	print("FANTASY WOLF TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
