extends SceneTree
## Real keyboard trajectories for every shop rig, speed changes and uneven ground.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0
var largest_flat_side := 0.0
var largest_hill_side := 0.0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int) -> void:
	for i in range(count): await physics_frame
	await process_frame
func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
func create_game(id: String, hills: float) -> Node3D:
	var game = load("res://scenes/main.tscn").instantiate()
	game.menu_preview = true
	var world = game.get_node("World")
	world.set_script(preload("res://tests/fixtures/procedural_preview_world.gd"))
	world.generation_seed = 42
	world.hill_height = hills
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(parameter, 0)
	game.get_node("Fox").character_override = id
	return game
func reset_actor(actor: CharacterBody3D, world: Node, at: Vector2, yaw: float) -> void:
	key(KEY_W, false)
	key(KEY_S, false)
	actor.velocity = Vector3.ZERO
	actor.position = Vector3(at.x, world.get_height_at(at.x, at.y) + 0.02, at.y)
	actor.rotation.y = yaw
	actor.controls_enabled = true
	await frames(20)
func run() -> void:
	root.size = Vector2i(1280, 720)
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/straight-settings.cfg"
	settings.set_option("sound_volume", 0.0)
	settings.set_option("music_volume", 0.0)
	root.get_node("CourseProgress").persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	for item in CATALOG.ENTRIES:
		var game = create_game(item.id, 0.0)
		root.add_child(game)
		current_scene = game
		await frames(25)
		var actor = game.player
		for speed in [0.5, 1.0, 2.0, 4.0]:
			await reset_actor(actor, game.world, Vector2.ZERO, 0.43)
			actor.running_enabled = speed > 2.0
			actor.walk_speed = minf(speed, 2.0)
			actor.run_speed = speed
			var start: Vector3 = actor.position
			var right: Vector3 = actor.global_basis.x
			var forward: Vector3 = -actor.global_basis.z
			var max_side := 0.0
			var max_yaw := 0.0
			key(KEY_W, true)
			for frame in range(70):
				await frames(1)
				max_side = maxf(max_side, absf((actor.position - start).dot(right)))
				max_yaw = maxf(max_yaw, absf(angle_difference(0.43, actor.rotation.y)))
			key(KEY_W, false)
			for frame in range(30):
				await frames(1)
				max_side = maxf(max_side, absf((actor.position - start).dot(right)))
			largest_flat_side = maxf(largest_flat_side, max_side)
			check(max_side < 0.002, "%s at %.1f m/s must accelerate, walk/run and stop on the intended line: %.4f m sideways" % [item.id, speed, max_side])
			check(max_yaw < 0.0001 and (actor.position - start).dot(forward) > speed * 0.8, "Forward keyboard input must move without a steering command.")
		# Hold W while R changes between default running and walking.
		await reset_actor(actor, game.world, Vector2.ZERO, -0.67)
		actor.walk_speed = 2.0
		actor.run_speed = 4.0
		actor.running_enabled = true
		var start: Vector3 = actor.position
		var right: Vector3 = actor.global_basis.x
		key(KEY_W, true)
		var transition_side := 0.0
		for change in range(4):
			if change > 0:
				key(KEY_R, true)
				key(KEY_R, false)
			for frame in range(65):
				await frames(1)
				transition_side = maxf(transition_side, absf((actor.position - start).dot(right)))
		check(transition_side < 0.002 and not actor.running_enabled, "R must change speed without drifting away from the held W heading: %s %.4f m" % [item.id, transition_side])
		key(KEY_W, false)
		await frames(35)
		start = actor.position
		key(KEY_S, true)
		await frames(75)
		key(KEY_S, false)
		await frames(30)
		check(absf((actor.position - start).dot(right)) < 0.002, "Reverse walking must follow the same straight line: " + item.id)
		var finite := true
		for bone in range(actor.fox_animator._skeleton.get_bone_count()):
			finite = finite and actor.fox_animator._skeleton.get_bone_pose(bone).is_finite()
		check(finite and actor.is_on_floor(), "Speed changes must leave a valid grounded animation: " + item.id)
		game.free()
		current_scene = null
		await frames(2)
	# The shared controller must also hold its heading across the generated hills.
	for id in ["fox", "rabbit"]:
		var game = create_game(id, 3.5)
		root.add_child(game)
		current_scene = game
		await frames(25)
		var actor = game.player
		for at in [Vector2(12, -9), Vector2(-14, 10)]:
			for speed in [0.5, 1.0, 2.0, 4.0]:
				await reset_actor(actor, game.world, at, 0.43)
				actor.walk_speed = minf(speed, 2.0)
				actor.run_speed = speed
				actor.running_enabled = speed > 2.0
				var start: Vector3 = actor.position
				var right: Vector3 = actor.global_basis.x
				var max_side := 0.0
				key(KEY_W, true)
				for frame in range(150):
					await frames(1)
					max_side = maxf(max_side, absf((actor.position - start).dot(right)))
				key(KEY_W, false)
				largest_hill_side = maxf(largest_hill_side, max_side)
				check(max_side < 0.02 and absf(angle_difference(0.43, actor.rotation.y)) < 0.0001, "Walkable hills must not steer the actor sideways: %s speed=%.1f side=%.4f" % [id, speed, max_side])
		game.free()
		current_scene = null
		await frames(2)
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames(8)
	print("STRAIGHT MOVEMENT TESTS: %d checks, %d failures | flat side=%.5f m, hill side=%.5f m" % [checks, failures, largest_flat_side, largest_hill_side])
	quit(1 if failures else 0)
