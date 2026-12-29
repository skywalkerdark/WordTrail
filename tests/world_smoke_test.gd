extends SceneTree
## Run: Godot --headless --path . --script res://tests/world_smoke_test.gd

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _run() -> void:
	var generator_script = load("res://scripts/world/world_generator.gd")
	for map_seed in [42, 2026, 73019]:
		var world = generator_script.new()
		root.add_child(world)
		world.generation_seed = map_seed
		world.generate()
		_check(world.placed_counts == {"trees": world.tree_count, "bushes": world.bush_count, "rocks": world.rock_count, "grass": world.grass_count, "flowers": world.flower_count}, "Default counts must be placed in full.")
		_check(world.get_spawn_position().is_equal_approx(Vector3(0, 0.25, 0)), "Start glade must be level and clear.")
		for kind in world.variant_counts:
			var variants: Array = world.variant_counts[kind]
			var total := 0
			for count in variants:
				total += count
				_check(count > 0, "Each meadow must include all four " + kind + " silhouettes at normal density.")
			_check(total == world.placed_counts[kind], "Variants must preserve the configured aggregate count.")
		var old_variants: Dictionary = world.variant_counts.duplicate(true)
		_check_spacing(world)
		_check_slopes(world)
		var letters: Array[Vector3] = world.get_letter_positions(10, Vector3.ZERO, 24.0)
		_check(letters.size() == 10, "Every generated meadow must fit ten reachable letters.")
		for point in letters:
			_check(world._reachable_points.has(point) and Vector2(point.x, point.z).length() <= 24.0, "Letters must belong to the connected region and the configured search radius.")
		for i in range(100):
			var point: Vector3 = world.get_collectible_position()
			_check(absf(point.x) <= 47.0 and absf(point.z) <= 47.0, "Collectible must remain inside the fence.")
			_check(world._is_open(Vector2(point.x, point.z), 1.0, 0.5), "Collectible must have walking clearance.")
		await physics_frame
		await physics_frame
		_check_ground_collision(world)
		var old_heights: PackedFloat32Array = world._heights.duplicate()
		var old_obstacles: Array = world._obstacles.duplicate()
		world.generate()
		_check(world._heights == old_heights and world._obstacles == old_obstacles, "Fixed seed must reproduce the location.")
		_check(world.variant_counts == old_variants, "Fixed seeds must also reproduce the chosen decoration variants.")
		world.free()

	var resized = generator_script.new()
	root.add_child(resized)
	resized.world_size = Vector2(160, 120)
	resized.generation_seed = 11
	resized.generate()
	_check(resized.placed_counts["trees"] == 100 and resized.placed_counts["flowers"] == 500, "Object counts must not scale with map area.")
	_check(resized.get_letter_positions(10, Vector3.ZERO).size() == 10, "Larger maps must still fit a complete reachable letter wave.")
	for corner in [Vector3(-77, 0, -57), Vector3(-77, 0, 57), Vector3(77, 0, -57), Vector3(77, 0, 57)]:
		_check(resized.get_letter_positions(10, corner, 24.0).size() == 10, "A complete letter wave must also fit near every map corner.")
	_check_slopes(resized)
	resized.free()

	var empty = generator_script.new()
	root.add_child(empty)
	empty.world_size = Vector2(30, 40)
	empty.tree_count = 0
	empty.bush_count = 0
	empty.rock_count = 0
	empty.grass_count = 0
	empty.flower_count = 0
	empty.generate()
	_check(empty._obstacles.is_empty() and empty.get_child_count() == 4, "Zero counts must create only terrain and fence.")
	empty.free()

	await _check_game()
	print("WORLD TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_spacing(world: Node3D) -> void:
	var obstacles: Array = world._obstacles
	var valid := true
	for i in range(obstacles.size()):
		var a: Vector3 = obstacles[i]
		if Vector2(a.x, a.y).length() < world.start_clearing_radius + a.z:
			valid = false
		for j in range(i):
			var b: Vector3 = obstacles[j]
			if Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y)) < a.z + b.z + world.obstacle_gap - 0.001:
				valid = false
	_check(valid, "Obstacles must leave a clear start and connected walking gaps.")


func _check_slopes(world: Node3D) -> void:
	var faces: PackedVector3Array = world.get_node("MeadowTerrain").mesh.get_faces()
	var steepest := 0.0
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var normal := (c - a).cross(b - a).normalized()
		steepest = maxf(steepest, acos(clampf(normal.y, -1.0, 1.0)))
	_check(steepest < deg_to_rad(40.0), "Every terrain triangle must be walkable; steepest: %.2f degrees" % rad_to_deg(steepest))


func _check_ground_collision(world: Node3D) -> void:
	var space := world.get_world_3d().direct_space_state
	for i in range(30):
		var point: Vector3 = world.get_collectible_position()
		var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 10.0, point - Vector3.UP * 10.0)
		var hit := space.intersect_ray(query)
		_check(not hit.is_empty(), "Terrain must have solid collision below a collectible.")
		if not hit.is_empty():
			_check(absf(hit["position"].y - (point.y - 1.0)) < 0.015, "Terrain collision and sampled height must agree.")


func _check_game() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for frame in range(90):
		await physics_frame
	_check(game.player.is_on_floor(), "Fox must land on the generated terrain.")
	var menu = game.get_node("PauseMenu")
	game.get_node("MobileControls/Joystick").direction = Vector2.ONE
	menu._menu_button.pressed.emit()
	_check(paused and menu._overlay.visible, "Menu button must pause the game.")
	_check(not game.get_node("MobileControls").visible, "Game controls must hide under the menu.")
	_check(game.get_node("MobileControls/Joystick").direction == Vector2.ZERO, "Pausing must release joystick input.")
	var position_before: Vector3 = game.player.position
	for frame in range(10):
		await physics_frame
	_check(game.player.position == position_before, "Fox must remain frozen while paused.")
	menu._resume_button.pressed.emit()
	_check(not paused and not menu._overlay.visible, "Resume must close the menu and unpause.")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	menu._unhandled_input(cancel)
	_check(paused, "Escape/Back action must open the menu.")
	var old_seed: int = game.world.active_seed
	game.lesson.submit_letter(game.lesson.expected_letter())
	_check(game.lesson.letter_index == 1, "Letter progress must be tracked.")
	menu._restart()
	await scene_changed
	await root.get_node("SceneLoader").wait_until_idle()
	game = current_scene
	_check(not paused, "Restart must unpause the new game.")
	_check(game.world.active_seed != old_seed, "Restart must generate a fresh random location.")
	_check(game.lesson.letter_index == 0 and game.lesson.total_errors == 0, "Restart must reset game progress.")
	for frame in range(5):
		await physics_frame
	# Walk along the reserved path, exercising movement on the generated collision.
	Input.action_press("ui_up")
	var walk_start: Vector3 = game.player.position
	for frame in range(120):
		await physics_frame
	Input.action_release("ui_up")
	_check(game.player.position.z < walk_start.z - 2.0, "Fox must be able to walk across generated terrain.")
	_check(game.player.position.y > -5.0, "Fox must not fall through the terrain.")
	# A random downhill step can leave the actor briefly airborne after walking.
	# Request a grounded jump rather than depending on the random slope phase.
	for frame in range(30):
		if game.player.is_on_floor(): break
		await physics_frame
	_check(game.player.is_on_floor(), "Fox must settle before the grounded jump check.")
	Input.action_press("ui_accept")
	# A short crouch precedes takeoff.
	for frame in range(10):
		await physics_frame
	Input.action_release("ui_accept")
	_check(game.player.velocity.y > 0.0, "Fox must be able to jump on the generated terrain.")
	game.player.position = Vector3(0.0, game.world.get_height_at(0.0, -48.0) + 0.3, -48.0)
	game.player.velocity = Vector3.ZERO
	Input.action_press("ui_up")
	for frame in range(120):
		await physics_frame
	Input.action_release("ui_up")
	_check(game.player.position.z > -49.5, "Fence collision must keep the fox inside the location.")
	_check(game.player.is_on_floor(), "Fox must stay on terrain at the location boundary.")
	menu = game.get_node("PauseMenu")
	menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(paused and not quit_on_go_back, "Android Back must pause instead of quitting.")
	menu.set_paused(false)
	root.remove_child(game)
	game.free()
