extends SceneTree
## The visible rabbit must follow actual travel when a collision deflects motion.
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
func facing(actor: CharacterBody3D) -> Vector3:
	var animator = actor.fox_animator
	var skeleton: Skeleton3D = animator._skeleton
	var head := skeleton.to_global(skeleton.get_bone_global_pose(animator._bones.head).origin)
	var hips := skeleton.to_global(skeleton.get_bone_global_pose(animator._bones.spine).origin)
	return Vector3(head.x - hips.x, 0, head.z - hips.z).normalized()
func run() -> void:
	root.size = Vector2i(1280, 720)
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/rabbit-heading.cfg"
	settings.set_option("sound_volume", 0.0)
	settings.set_option("music_volume", 0.0)
	root.get_node("CourseProgress").persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	var game = load("res://scenes/main.tscn").instantiate()
	game.menu_preview = true
	var world = game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(parameter, 0)
	game.get_node("Fox").character_override = "rabbit"
	root.add_child(game)
	current_scene = game
	await frames(30)
	var actor = game.player
	actor.controls_enabled = true
	# An oblique obstacle reproduces the observed sideways motion: the physics
	# body slides along it while the movement input still points into the obstacle.
	var wall := StaticBody3D.new()
	wall.name = "HeadingTestWall"
	wall.position = Vector3(0, 1, -2)
	wall.rotation.y = PI / 4
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 2, 0.25)
	collision.shape = box
	wall.add_child(collision)
	game.add_child(wall)
	var slide_frames := 0
	var max_slide_error := 0.0
	Input.action_press("ui_up")
	for i in range(170):
		var before: Vector3 = actor.position
		await frames(1)
		var sliding := false
		for j in range(actor.get_slide_collision_count()):
			sliding = sliding or actor.get_slide_collision(j).get_collider() == wall
		var delta_position: Vector3 = actor.position - before
		var direction := Vector3(delta_position.x, 0, delta_position.z).normalized()
		if sliding and delta_position.length() > 0.005:
			slide_frames += 1
			if slide_frames > 18:
				max_slide_error = maxf(max_slide_error, facing(actor).angle_to(direction))
	check(slide_frames > 30, "The regression must exercise actual obstacle sliding.")
	check(max_slide_error < deg_to_rad(8), "Rabbit must face its travel direction while sliding past an obstacle: %.1f degrees sideways" % rad_to_deg(max_slide_error))
	Input.action_release("ui_up")
	wall.queue_free()
	await frames(45)
	for speed in [2.0, 4.0]:
		actor.running_enabled = speed > 2
		for heading in [0.0, PI / 2, PI, -PI / 2]:
			actor.position = Vector3(0, 0.02, 0)
			actor.rotation.y = heading
			actor.velocity = Vector3.ZERO
			await frames(25)
			Input.action_press("ui_up")
			await frames(45)
			var direction := Vector3(actor.velocity.x, 0, actor.velocity.z).normalized()
			check(facing(actor).dot(direction) > 0.99, "Forward walk/run must face forward at every compass heading.")
			Input.action_release("ui_up")
			await frames(25)
	# Reversing keeps a backwards walk, rather than turning the mesh around.
	actor.position = Vector3(0, .02, 0)
	actor.rotation.y = 0
	actor.velocity = Vector3.ZERO
	await frames(25)
	Input.action_press("ui_down")
	await frames(50)
	check(facing(actor).dot(-actor.global_basis.z) > 0.99 and actor.velocity.z > 1.5, "Backwards walking must retain the character's forward-facing posture.")
	Input.action_release("ui_down")
	await frames(40)
	check(absf(angle_difference(PI, actor.fox_animator._model.rotation.y)) < 0.01, "Stopping must restore the model's normal facing.")
	game.free()
	current_scene = null
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false;voice.stop();voice.stream = null
	await frames(8)
	print("RABBIT HEADING TESTS: %d checks, %d failures | slide_frames=%d max_error=%.2f degrees" % [checks, failures, slide_frames, rad_to_deg(max_slide_error)])
	quit(1 if failures else 0)