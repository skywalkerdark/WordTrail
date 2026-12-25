extends SceneTree
## Keep the preserved bunny scene functional independently of the active actor.
var checks := 0
var failures := 0
var game: Node3D

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, text: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(text)

func frames(count: int) -> void:
	for i in range(count): await physics_frame
	await process_frame

func _run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/bunny-settings.cfg"
	settings.study_mode = 0
	game = load("res://scenes/main.tscn").instantiate()
	var previous := game.get_node("Fox")
	game.remove_child(previous)
	previous.free()
	var bunny: CharacterBody3D = load("res://scenes/characters/bunny.tscn").instantiate()
	bunny.name = "Fox"
	game.add_child(bunny)
	var world := game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]:
		world.set(parameter, 0)
	root.add_child(game)
	current_scene = game
	game.get_node("PauseMenu").set_paused(false)
	game.get_node("PauseMenu").enabled = false
	await frames(50)
	var actor = game.player
	var animator = actor.fox_animator
	check(actor.has_node("Model/BunnyRig"), "The active game scene must use the bunny mesh.")
	check(animator._skeleton.get_bone_count() == 21, "The playable rig must include both foreleg elbows.")
	check(not actor.animation_player.active, "Imported Idle must not overwrite gameplay animation.")
	check(actor.is_on_floor() and animator.state == &"idle", "The bunny must settle on the ground.")
	check(animator._model.global_basis.z.normalized().dot(-actor.global_basis.z.normalized()) > 0.99,
		"The bunny's face must point in the actual movement direction.")
	var contacts := [0]
	animator.paw_landed.connect(func(_foot, _run): contacts[0] += 1)
	var at: Vector3 = actor.position
	Input.action_press("ui_up")
	await frames(75)
	check(animator.state == &"run" and actor.position.distance_to(at) > 3.0, "Default running must move and animate the bunny.")
	check(contacts[0] >= 4, "The bounding gait must produce real paw contacts for audio.")
	for bone in range(animator._skeleton.get_bone_count()):
		check(animator._skeleton.get_bone_pose(bone).is_finite(), "Running poses must remain finite.")
	actor.toggle_running_mode()
	await frames(35)
	check(animator.state == &"walk" and Vector2(actor.velocity.x, actor.velocity.z).length() < 2.1, "Walking must select a slower gait.")
	Input.action_release("ui_up")
	await frames(40)
	var root_bone: int = animator._bones["root"]
	var rest_y: float = animator._skeleton.get_bone_pose_position(root_bone).y
	Input.action_press("ui_accept")
	await frames(3)
	check(animator.state == &"anticipation" and animator._skeleton.get_bone_pose_position(root_bone).y < rest_y,
		"The bunny must crouch before jumping.")
	Input.action_release("ui_accept")
	await frames(7)
	check(animator.state == &"jump_rise" and actor.velocity.y > 0, "Jumping must raise the physical actor.")
	var falling := false
	var landing := false
	for i in range(80):
		await frames(1)
		falling = falling or animator.state == &"jump_fall"
		landing = landing or animator.state == &"landing"
	check(falling and landing and actor.is_on_floor(), "The jump must fall, absorb landing and return to the floor.")
	actor.set_tracking(true, 10.0)
	await frames(90)
	check(animator.state == &"sniff_ground" and animator._look_pitch > 0.5, "The bunny must lower its nose during the ground search.")
	var head: int = animator._bones["head"]
	var pose: Transform3D = animator._skeleton.get_bone_pose(head)
	paused = true
	await frames(15)
	check(animator._skeleton.get_bone_pose(head).is_equal_approx(pose), "Pause must freeze the bunny's bones.")
	paused = false
	actor.set_tracking(false)
	await frames(40)
	animator.idle_time = animator.idle_delay + 0.5
	await frames(25)
	check(animator.state == &"bored", "The bunny must retain its curious idle behaviour.")
	print("BUNNY ANIMATION TESTS: %d checks, %d failures" % [checks, failures])
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
