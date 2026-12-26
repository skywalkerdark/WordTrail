extends SceneTree
## Rabbit is a separate shop appearance with a fox-like gallop fitted to its rig.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int) -> void:
	for i in range(count): await physics_frame
	await process_frame

func run() -> void:
	root.size = Vector2i(1280, 720)
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/rabbit-settings.cfg"
	settings.set_option("sound_volume", 0.0)
	settings.set_option("music_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.storage_path = "res://.godot/verification/rabbit-course.save"
	course.persist_enabled = false
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/rabbit-world.save"
	progress.persist_enabled = false
	course.reset_all()
	check(course.selected_companion() == "fox", "Rabbit must not replace the original free fox.")
	course.profile.wallet = CATALOG.entry("rabbit").price
	check(course.purchase_companion("rabbit") and course.profile.wallet == 0 and course.selected_companion() == "rabbit", "Rabbit must be purchasable and selectable as a separate friend.")
	check(not course.owns_companion("bunny") and CATALOG.model_path("rabbit") != CATALOG.model_path("bunny"), "Rabbit and Bunny must keep independent models and ownership.")
	var game = load("res://scenes/main.tscn").instantiate()
	game.menu_preview = true
	var world = game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]:
		world.set(parameter, 0)
	root.add_child(game)
	current_scene = game
	await frames(40)
	var actor = game.player
	var animator = actor.fox_animator
	var skeleton: Skeleton3D = animator._skeleton
	check(actor.character_id == "rabbit" and animator.get_script().resource_path.ends_with("rabbit_animator.gd"), "A purchased Rabbit must use its own gameplay animator.")
	check(skeleton.get_bone_count() == 22 and animator._legs.size() == 4 and not actor.animation_player.active, "Rabbit must have a complete runtime rig without a conflicting imported clip.")
	actor.controls_enabled = true
	var contacts := [0]
	animator.paw_landed.connect(func(_paw, _running): contacts[0] += 1)
	Input.action_press("ui_up")
	await frames(65)
	var previous: Array[Vector3] = []
	var stance: Array[bool] = []
	for leg in animator._legs:
		previous.append(skeleton.to_global(skeleton.get_bone_global_pose(leg.foot).origin))
		stance.append(not leg.was_swinging)
	var slip := 0.0
	var reach := 0.0
	var flight := 0
	var min_height := INF
	var max_height := -INF
	var body_rotation := 0.0
	var head_rotation := 0.0
	var ear_rotation := 0.0
	var finite := true
	for frame in range(180):
		await frames(1)
		var all_swing := true
		for i in range(4):
			var leg: Dictionary = animator._legs[i]
			var foot := skeleton.to_global(skeleton.get_bone_global_pose(leg.foot).origin)
			if not leg.was_swinging:
				all_swing = false
				if stance[i]: slip = maxf(slip, previous[i].distance_to(foot))
			stance[i] = not leg.was_swinging
			previous[i] = foot
			reach = maxf(reach, leg.reach_error)
		if all_swing: flight += 1
		var height := skeleton.to_global(skeleton.get_bone_global_pose(animator._bones.root).origin).y
		min_height = minf(min_height, height)
		max_height = maxf(max_height, height)
		body_rotation = maxf(body_rotation, skeleton.get_bone_pose_rotation(animator._bones.spine).get_angle())
		head_rotation = maxf(head_rotation, absf(animator._neck_balance))
		ear_rotation = maxf(ear_rotation, absf(animator._ear_spring))
		for bone in range(skeleton.get_bone_count()): finite = finite and skeleton.get_bone_pose(bone).is_finite()
	check(animator.state == &"run" and actor.is_on_floor() and contacts[0] >= 12 and finite, "Running must move safely with physical paw contacts.")
	check(flight >= 20 and max_height - min_height > 0.025 and body_rotation > 0.04, "The fox-like gallop must include suspension, body lift and spine flex.")
	check(slip < 0.018 and reach < 0.08, "Supporting paws must stay planted and legs within reach: slip=%.3f reach=%.3f" % [slip, reach])
	check(head_rotation > 0.005 and ear_rotation > 0.05, "Head counterbalance and long-ear lag must animate during the gallop.")
	var transition_step := 0.0
	var transition_reach := 0.0
	for change in range(4):
		actor.toggle_running_mode()
		for frame in range(40):
			await frames(1)
			for i in range(4):
				var leg: Dictionary = animator._legs[i]
				var foot := skeleton.to_global(skeleton.get_bone_global_pose(leg.foot).origin)
				transition_step = maxf(transition_step, previous[i].distance_to(foot))
				transition_reach = maxf(transition_reach, leg.reach_error)
				previous[i] = foot
	check(transition_step < 0.28 and transition_reach < 0.08, "Walk/run blends must stay smooth and within leg reach: step=%.3f reach=%.3f" % [transition_step, transition_reach])
	actor.toggle_running_mode()
	await frames(40)
	check(animator.state == &"walk", "Rabbit must also support the existing walking mode.")
	Input.action_release("ui_up")
	await frames(40)
	check(animator.state == &"idle", "Rabbit must settle smoothly after movement.")
	var rest_height: float = skeleton.get_bone_pose_position(animator._bones.root).y
	Input.action_press("ui_accept")
	await frames(3)
	check(animator.state == &"anticipation" and skeleton.get_bone_pose_position(animator._bones.root).y < rest_height, "Jumping must start with a visible crouch.")
	Input.action_release("ui_accept")
	await frames(7)
	check(actor.velocity.y > 0 and animator.state == &"jump_rise", "The crouch must lead into a physical jump.")
	var fell := false
	var landed := false
	for i in range(80):
		await frames(1)
		fell = fell or animator.state == &"jump_fall"
		landed = landed or animator.state == &"landing"
	check(fell and landed and actor.is_on_floor(), "Jumping must include descent and a soft landing.")
	actor.set_tracking(true, 10.0)
	await frames(90)
	check(animator.state == &"sniff_ground" and animator._look_pitch > 0.5, "Rabbit must lower its head for the existing scent search.")
	var pose := skeleton.get_bone_pose(animator._bones.head)
	paused = true
	await frames(15)
	check(skeleton.get_bone_pose(animator._bones.head).is_equal_approx(pose), "Pause must freeze Rabbit's animation.")
	paused = false
	actor.set_tracking(false)
	await frames(40)
	animator.idle_time = animator.idle_delay + 0.5
	await frames(25)
	check(animator.state == &"bored", "Rabbit must retain curious idle motion.")
	var original_transform: Transform3D = animator._model.transform
	animator.begin_celebration()
	animator.set_celebration_progress(0.3)
	await frames(2)
	check(animator.state == &"celebrate" and not animator._model.transform.is_equal_approx(original_transform), "Rabbit must join the existing level celebration.")
	animator.end_celebration()
	check(animator._model.transform.is_equal_approx(original_transform), "Celebration must restore the model's normal transform.")
	print("RABBIT ANIMATION TESTS: %d checks, %d failures | flight=%d lift=%.3f slip=%.3f reach=%.3f ears=%.3f" % [checks, failures, flight, max_height - min_height, slip, reach, ear_rotation])
	game.free()
	current_scene = null
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames(8)
	quit(1 if failures else 0)