extends SceneTree
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
const COMPANIONS = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 4) -> void:
	for i in range(count): await physics_frame
	await process_frame
func length_of(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, path.size()): total += path[i - 1].distance_to(path[i])
	return total
func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/locations.cfg"
	settings.set_option("sound_volume", 0.0)
	settings.set_option("music_volume", 0.0)
	settings.set_option("study_mode", 1)
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	course.storage_path = "res://.godot/verification/locations-course.save"
	course.persist_enabled = true
	course.reset_all()
	check(course.profile.owned_locations == [LOCATIONS.DEFAULT] and course.selected_location() == LOCATIONS.DEFAULT and course.profile.owned_companions == ["fox"], "Only the meadow and fox must be owned in a fresh profile.")
	check(not course.select_location("pine_woodland") and not course.select_location("unknown") and not course.purchase_location("unknown"), "Locked or unknown locations cannot be selected or purchased.")
	course.profile.wallet = 9999
	check(not course.purchase_location("pine_woodland") and course.profile.wallet == 9999 and not course.owns_location("pine_woodland"), "An unaffordable location must not change wallet or inventory.")
	course.profile.wallet = 12345
	check(course.purchase_location("pine_woodland") and course.profile.wallet == 2345 and course.selected_location() == "pine_woodland", "Purchasing the forest must debit exactly 100 points and select it atomically.")
	check(not course.purchase_location("pine_woodland") and course.select_location(LOCATIONS.DEFAULT) and course.select_location("pine_woodland") and course.profile.wallet == 2345, "Double purchases must not debit again; owned maps must switch for free.")
	course.flush()
	check(course.reload_saved() and course.selected_location() == "pine_woodland" and course.profile.wallet == 2345 and course.owns_location("pine_woodland"), "The bought map, selection and wallet must survive a disk reload.")
	var legacy: Dictionary = course.profile.duplicate(true)
	legacy.erase("owned_locations")
	legacy.erase("selected_location")
	var modules: Array = legacy.modules.duplicate(true)
	var file := FileAccess.open(course.storage_path, FileAccess.WRITE)
	file.store_var(legacy)
	file.close()
	check(course.reload_saved() and not course.owns_location("pine_woodland") and course.selected_location() == LOCATIONS.DEFAULT and course.profile.wallet == 2345 and course.profile.modules == modules, "A pre-location profile must migrate without changing its wallet or course.")
	for case in [0, 1, 2]:
		var bad: Dictionary = course.profile.duplicate(true)
		if case == 0: bad.selected_location = "unknown"
		elif case == 1: bad.owned_locations = [LOCATIONS.DEFAULT, LOCATIONS.DEFAULT]
		else: bad.owned_locations = ["pine_woodland"]
		check(not course.validate(bad), "Malformed location inventories must be rejected.")
	# Fund a separate real storefront purchase after testing pre-location migration.
	course.profile.wallet = 12345
	var generator = load("res://scripts/world/world_generator.gd")
	for seed_value in [42, 2026]:
		var world = generator.new()
		world.apply_location("pine_woodland")
		world.generation_seed = seed_value
		world.simple_tree_shadows = true
		root.add_child(world)
		world.generate()
		check(world.world_size == Vector2(120, 120) and world.get_node("MeadowTerrain").material_override is ShaderMaterial and world.has_node("DistantWoodlandHills"), "The forest must have its own size, textured terrain and background.")
		check(world.placed_counts == {"trees": 95, "bushes": 85, "rocks": 70, "grass": 8500, "flowers": 180}, "The forest must honor every configured object count.")
		var triangles := 0
		for batch in world._batches.values():
			triangles += batch.mesh.get_faces().size() / 3 * batch.transforms.size()
		check(world._batches.size() <= 35 and triangles < 1500000, "Natural vegetation must stay within the shared-batch geometry budget.")
		var rendered_instances := 0
		var rendered_triangles := 0
		var render_tiles := 0
		for node in world.get_children():
			if not node.has_meta("woodland_instances"): continue
			rendered_instances += node.get_meta("woodland_instances")
			rendered_triangles += node.mesh.get_faces().size() / 3
			render_tiles += 1
			var data: Array = node.mesh.surface_get_arrays(0)
			var baked_normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			var valid_normals := true
			for i in range(0, baked_normals.size(), 73):
				valid_normals = valid_normals and baked_normals[i].is_finite() and absf(baked_normals[i].length() - 1.0) < 0.002
			check(valid_normals, "Bulk transforms must preserve unit normals, including non-uniform rock scales.")
		# Each tree contributes trunk + crown; 64 distant trees remain present too.
		check(rendered_instances == 95 * 2 + 64 * 2 + 85 + 70 + 8500 + 180, "Rendering optimisation must retain every physical and decorative instance.")
		var fence_triangles := 0
		for key in ["FencePosts", "FenceRails"]:
			var batch: Dictionary = world._batches[key]
			fence_triangles += batch.mesh.get_faces().size() / 3 * batch.transforms.size()
		check(rendered_triangles == triangles - fence_triangles and render_tiles < 240, "Shared-material tiles must preserve every triangle while bounding render groups.")
		var far_triangles := 0
		var near_triangles := 0
		for node in world.get_children():
			if not node.has_meta("woodland_instances") or node.visibility_range_end == 0: continue
			var far_node: MeshInstance3D = world.get_node(str(node.name) + "_LOD")
			check(node.custom_aabb == far_node.custom_aabb and node.visibility_range_end == far_node.visibility_range_begin and node.cast_shadow == far_node.cast_shadow, "Near/far meshes must switch at identical bounds without gaps or shadow changes.")
			near_triangles += node.mesh.get_faces().size() / 3
			far_triangles += far_node.mesh.get_faces().size() / 3
		check(far_triangles < near_triangles * 0.4, "Distant geometry must be substantially lighter without deleting plants.")
		check(world._obstacles.size() == 250, "Only trees, bushes and rocks may block walking; grass and flowers must have no colliders.")
		check(world.variant_counts.keys() == ["trees", "bushes", "rocks", "grass", "flowers"], "The forest must retain the same five object categories.")
		for kind in world.variant_counts:
			check(world.variant_counts[kind].size() == {"trees": 5, "bushes": 5, "rocks": 3, "grass": 10, "flowers": 5}[kind], "The forest must expose the requested number of distinct models: " + kind)
			var sum_variants := 0
			for count in world.variant_counts[kind]: sum_variants += count
			check(sum_variants == world.placed_counts[kind], "More species must not change object density: " + kind)
			for count in world.variant_counts[kind]: check(count > 0, "Every forest must contain each vegetation/rock variant.")
		var faces: PackedVector3Array = world.get_node("MeadowTerrain").mesh.get_faces()
		var max_slope := 0.0
		for i in range(0, faces.size(), 3):
			var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
			max_slope = maxf(max_slope, acos(clampf(normal.y, -1, 1)))
		check(max_slope < deg_to_rad(40), "Forest hills must remain walkable.")
		var letters: Array[Vector3] = world.get_letter_positions(10, Vector3.ZERO, 28.8, 4.32)
		check(letters.size() == 10, "The forest must fit a complete ten-letter wave.")
		for point in letters:
			check(world._reachable_points.has(point) and Vector2(point.x, point.z).length() >= 4.32 and Vector2(point.x, point.z).length() <= 28.8, "Forest letters must preserve existing walking reachability and search distances.")
		for target in letters.slice(0, 3):
			var others := PackedVector3Array()
			for point in letters:
				if point != target: others.append(point)
			var job = world.create_scent_job(Vector3.ZERO, target, others)
			job.compute()
			check(job.full_path.size() > 1 and absf(length_of(job.points) - length_of(job.full_path) * 0.8) < 0.01, "Forest scent must reveal eighty percent of a complete route.")
			for i in range(1, job.full_path.size()):
				var a := Vector2(job.full_path[i - 1].x, job.full_path[i - 1].z)
				var b := Vector2(job.full_path[i].x, job.full_path[i].z)
				check(world.is_scent_segment_open(a, b, 0.55), "Forest scent must avoid solid vegetation and rocks.")
				for point in others:
					check(Geometry2D.get_closest_point_to_segment(Vector2(point.x, point.z), a, b).distance_to(Vector2(point.x, point.z)) >= 1.48, "Forest scent must avoid decoy letters.")
		for corner in [Vector3(-57, 0, -57), Vector3(57, 0, 57)]:
			check(world.get_letter_positions(10, corner, 28.8, 4.32).size() == 10, "Forest corners must fit complete reachable waves too.")
		await frames()
		var query := PhysicsRayQueryParameters3D.create(Vector3(0, 10, 0), Vector3(0, -10, 0))
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
		check(not hit.is_empty() and absf(hit.position.y) < 0.01, "Forest terrain must have solid collision below the spawn.")
		var heights: PackedFloat32Array = world._heights.duplicate()
		var obstacles: Array = world._obstacles.duplicate()
		world.generate()
		check(world._heights == heights and world._obstacles == obstacles, "Forest seed regeneration must be exact for save/continue.")
		world.apply_location(LOCATIONS.DEFAULT)
		check(world.world_size == Vector2(100, 100) and world.hill_height == 3.5 and world.grass_count == 6000, "Switching back must restore the original meadow's full preset.")
		world.free()
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames()
	menu._shop_button.pressed.emit()
	var shop = menu._shop_menu
	shop._tab_buttons[1].pressed.emit()
	await frames()
	check(shop._location_grid.visible and not shop._grid.visible and shop._location_cards.size() == LOCATIONS.ENTRIES.size() and shop._cards.keys() == COMPANIONS.AVAILABLE_IDS, "The shop must offer every registered location and every available companion in catalog order.")
	var base_button: Button = shop._location_cards[LOCATIONS.DEFAULT].button
	var forest_button: Button = shop._location_cards.pine_woodland.button
	check(absf(base_button.get_global_rect().position.y - forest_button.get_global_rect().position.y) < 1 and is_equal_approx(base_button.size.x, forest_button.size.x), "Free and paid location actions must have matching alignment and widths.")
	check(shop._location_cards.pine_woodland.button.text == "Придбати" and shop._location_cards.pine_woodland.status.text.contains("100,00"), "An unowned forest card must display its real price and Buy action.")
	shop._location_cards.pine_woodland.button.pressed.emit()
	check(shop._confirm.visible and not course.owns_location("pine_woodland") and course.profile.wallet == 12345, "Opening forest purchase confirmation must not debit or unlock.")
	menu._go_back()
	check(shop.visible and not shop._confirm.visible and course.profile.wallet == 12345, "Cancelling the location purchase must preserve inventory and wallet.")
	shop._activate("pine_woodland", true)
	course.profile.wallet = 0
	course._commit()
	shop._purchase()
	check(shop._buy.disabled and not course.owns_location("pine_woodland") and course.profile.wallet == 0, "A stale confirmation must recheck the shared wallet at purchase time.")
	course.profile.wallet = 12345
	course._commit()
	var meadow_environment: Environment = menu.get_node("Backdrop/WorldEnvironment").environment
	var meadow_light_rotation: Vector3 = menu.get_node("Backdrop/DirectionalLight3D").rotation
	menu._sniff_left = 5.0
	menu.get_node("Backdrop").player.set_tracking(true, 10.0)
	shop._buy.pressed.emit()
	check(course.profile.wallet == 2345 and course.owns_location("pine_woodland") and not shop._confirm.visible, "Confirmed forest purchase must unlock and debit exactly once.")
	shop._purchase()
	check(course.profile.wallet == 2345, "A stale repeat purchase callback must not charge twice.")
	check(not menu._loading.visible and menu.get_node("Backdrop").world.location_id == LOCATIONS.DEFAULT, "Selecting a location must keep the open shop static and defer terrain generation.")
	menu._go_back()
	check(menu._loading.visible, "Leaving the shop with a new location must show a loader before rebuilding terrain.")
	await menu.wait_for_loading()
	check(menu.get_node("Backdrop").world.location_id == "pine_woodland" and shop._location_cards.pine_woodland.button.disabled and not menu._loading.visible, "The selected forest must appear in the real menu backdrop.")
	check(not menu.get_node("Backdrop").player.tracking_active, "Changing locations must cancel the old sniff circle.")
	menu._shop_button.pressed.emit()
	shop._location_cards[LOCATIONS.DEFAULT].button.pressed.emit()
	check(menu.get_node("Backdrop").world.location_id == "pine_woodland", "Switching location cards may not regenerate the hidden backdrop.")
	menu._go_back()
	await menu.wait_for_loading()
	check(menu.get_node("Backdrop").world.location_id == LOCATIONS.DEFAULT and menu.get_node("Backdrop").world.world_size == Vector2(100, 100), "The original meadow must remain selectable with its original size.")
	check(menu.get_node("Backdrop/WorldEnvironment").environment == meadow_environment and menu.get_node("Backdrop/DirectionalLight3D").rotation.is_equal_approx(meadow_light_rotation), "Map switching must restore the original sky and sunlight without modifying shared resources.")
	menu.free()
	current_scene = null
	await frames()
	course.select_location("pine_woodland")
	course.start_level(0, 0)
	settings.graphics_quality = 0
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/locations-world.save"
	progress.persist_enabled = true
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await frames(20)
	check(game.world.location_id == "pine_woodland" and game.player.is_on_floor() and game.get_node("Letters").get_child_count() == 10, "An owned location must enter a real playable course level.")
	check(game.world.simple_tree_shadows and not game.get_node("DirectionalLight3D").shadow_enabled and game.has_node("FoxContactShadow"), "The forest must support the existing low-end shadow fallback.")
	game.get_node("PauseMenu").set_paused(true)
	game.checkpoint()
	progress.flush()
	var saved: Dictionary = progress._latest.duplicate(true)
	check(progress.validate(saved) and saved.world.location_id == "pine_woodland", "A checkpoint must include its biome and validate normally.")
	var old_heights: PackedFloat32Array = game.world._heights.duplicate()
	var old_obstacles: Array = game.world._obstacles.duplicate()
	var bad: Dictionary = saved.duplicate(true)
	bad.world.location_id = "unknown"
	check(not progress.validate(bad), "Unknown saved biome IDs must be rejected.")
	game.free()
	current_scene = null
	paused = false
	await frames()
	course.select_location(LOCATIONS.DEFAULT)
	progress.reload_saved()
	check(progress.prepare_resume(), "The forest checkpoint must load from disk.")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(6)
	check(game.world.location_id == "pine_woodland" and game.world.active_seed == 42 and game.world._heights == old_heights and game.world._obstacles == old_obstacles, "Continue must restore the saved forest even after another map was selected in the shop.")
	for i in range(saved.wave.letters.size()):
		var pickup = game.get_node("Letters").get_child(i)
		check(pickup.glyph == saved.wave.letters[i].glyph and pickup.position == saved.wave.letters[i].position, "Continue must keep every letter's exact position in the forest.")
	while game.lesson.state == game.RULES.State.PLAYING:
		for pickup in game.get_node("Letters").get_children():
			if pickup.active and pickup.glyph == game.lesson.expected_letter():
				pickup._on_body_entered(game.player)
				break
		await frames()
	while game.celebration.active: await physics_frame
	var terrain_instance: int = game.world.get_node("MeadowTerrain").get_instance_id()
	game.hud._next_button.pressed.emit()
	await frames()
	check(game.lesson.course.slot == 1 and game.world.active_seed == 42 and game.world.get_node("MeadowTerrain").get_instance_id() == terrain_instance, "Next level must keep the same forest terrain instead of regenerating it.")
	game.free()
	current_scene = null
	await frames()
	# A pre-biome meadow checkpoint must remain a meadow even if the shop now selects forest.
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await frames(8)
	game.checkpoint()
	progress.flush()
	var meadow_save: Dictionary = progress._latest.duplicate(true)
	var meadow_heights: PackedFloat32Array = game.world._heights.duplicate()
	meadow_save.world.erase("location_id")
	check(progress.validate(meadow_save), "Pre-biome checkpoints must stay valid without an ID.")
	game.free()
	current_scene = null
	await frames()
	course.select_location("pine_woodland")
	progress._latest = meadow_save
	progress.prepare_resume()
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(8)
	check(game.world.location_id == LOCATIONS.DEFAULT and game.world._heights == meadow_heights, "Legacy Continue must restore the original meadow regardless of shop selection.")
	game.free()
	current_scene = null
	await frames()
	course.restart_module(0)
	check(course.owns_location("pine_woodland") and course.profile.wallet == 2345, "Module reset must preserve locations and the wallet.")
	course.reset_all()
	check(course.profile.owned_locations == [LOCATIONS.DEFAULT] and course.selected_location() == LOCATIONS.DEFAULT and course.profile.owned_companions == ["fox"] and course.profile.wallet == 0, "Full reset must restore only free starters and clear the wallet.")
	course.flush()
	progress.flush()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames()
	print("LOCATIONS TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
