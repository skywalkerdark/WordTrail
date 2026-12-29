extends SceneTree
const CATALOG = preload("res://data/locations/location_catalog.gd")
const ASSETS = preload("res://scripts/world/night_assets.gd")
const WOODLAND = preload("res://scripts/world/woodland_assets.gd")
const ENVIRONMENT = preload("res://data/locations/night_forest_environment.tres")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func frames(count: int = 3) -> void:
	for i in range(count): await physics_frame
	await process_frame

func run() -> void:
	# Compile the fixture after autoloads exist, matching normal scene loading.
	var legacy_main := GDScript.new()
	legacy_main.source_code = 'extends "res://scripts/game/main.gd"\nfunc _legacy_graphics_driver() -> bool: return true\n'
	check(legacy_main.reload() == OK, "The legacy driver fixture must compile after engine startup.")
	check(ENVIRONMENT.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED and ENVIRONMENT.sky.radiance_size == Sky.RADIANCE_SIZE_32 and ENVIRONMENT.sky.sky_material is PanoramaSkyMaterial, "Night ambience must use the baked panorama without unused sky reflection convolution on legacy mobile GPUs.")
	check(CATALOG.entry("night_forest").name == "Нічний ліс" and CATALOG.entry("night_forest").price == 10000, "The new forest must be a separate normally priced location.")
	for kind in ["trunks", "leaves", "bushes", "rocks", "grass"]:
		check(ASSETS.mesh(kind,0) == WOODLAND.mesh(kind,0), "Night scenery must share existing forest meshes and caches: " + kind)
	var flower_shapes := {}
	for variant in range(5):
		var mesh: Mesh = ASSETS.mesh("flowers",variant)
		var far_mesh: Mesh = ASSETS.mesh("flowers",variant,1)
		var arrays := mesh.surface_get_arrays(0)
		check(mesh == ASSETS.mesh("flowers",variant) and mesh.get_surface_count() == 1, "Night plants must share one cached surface per species.")
		check(not flower_shapes.has(hash(arrays[Mesh.ARRAY_VERTEX])), "All five night plants must have distinct shapes.")
		flower_shapes[hash(arrays[Mesh.ARRAY_VERTEX])] = true
		check(far_mesh.get_faces().size() < mesh.get_faces().size(), "Distant glow plants must retain cheaper geometry.")
		var finite := true
		var luminous := false
		var opaque_stem := false
		for i in range(arrays[Mesh.ARRAY_VERTEX].size()):
			finite = finite and arrays[Mesh.ARRAY_VERTEX][i].is_finite() and arrays[Mesh.ARRAY_NORMAL][i].length() > 0.9
			luminous = luminous or arrays[Mesh.ARRAY_TEX_UV][i].x > 0.99
			opaque_stem = opaque_stem or arrays[Mesh.ARRAY_TEX_UV][i].x < 0.01
		check(finite and luminous and opaque_stem, "Glow masks must light the caps and petals while retaining valid stems and normals.")
	for spec in [[42,Vector2(120,120)],[2026,Vector2(96,144)]]:
		var world = load("res://scripts/world/world_generator.gd").new()
		world.apply_location("night_forest")
		world.world_size = spec[1]
		world.generation_seed = spec[0]
		world.simple_tree_shadows = true
		root.add_child(world)
		world.generate()
		check(world.placed_counts == {"trees":95,"bushes":85,"rocks":70,"grass":8500,"flowers":180}, "Night forest must preserve every woodland object count.")
		for kind in CATALOG.NIGHT_VARIANTS:
			check(world.variant_counts[kind].size() == CATALOG.NIGHT_VARIANTS[kind].size() and world.variant_counts[kind].all(func(count): return count > 0), "Every registered night species must appear: " + kind)
		check(world.get_node("TerrainCollision").get_child_count() == 255 and world._obstacles.size() == 250, "Only terrain, boundary fences, trees, rocks and bushes may collide; plants and mushrooms must be walk-through.")
		for z in [-35.0, -15.0, 0.0, 15.0, 35.0]:
			var x := sin(z*0.08)*4.0
			check(world.is_scent_segment_open(Vector2(x-0.6,z),Vector2(x+0.6,z),0.32), "The central moonlit path must remain clear of solid obstacles.")
		for origin in [Vector3.ZERO, Vector3(35,0,35),Vector3(-35,0,-35)]:
			var positions: Array[Vector3] = world.get_letter_positions(10,origin,28.8,4.32)
			check(positions.size() == 10, "Every area of the night forest must provide a complete reachable letter wave.")
			for point in positions: check(point.is_finite() and absf(point.y-world.get_height_at(point.x,point.z)) < 1.5, "Every night letter must stay on reachable terrain.")
		var ambience = world.get_node("NightAmbience")
		check(ambience.get_child_count() == 2 and ambience.get_node("Fireflies").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == 96*4 and ambience.get_node("PlantHalos").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == 180*4, "All ambience must use exactly two cheap merged billboard batches.")
		check(world.find_children("*", "Light3D", true, false).is_empty(), "Night plants and fireflies must never create extra scene lights.")
		var first_fly: Vector3 = ambience.get_node("Fireflies").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][0]
		var clock: float = ambience._clock
		await frames(5)
		check(ambience._clock > clock and float(ambience._materials[0].get_shader_parameter("phase")) > 0, "Firefly motion must use a live shared shader clock.")
		clock = ambience._clock
		paused = true
		await frames(5)
		check(ambience._clock == clock, "Pausing must freeze fireflies and glow animation.")
		paused = false
		var instances := 0
		var triangles := 0
		var far_triangles := 0
		var tiles := 0
		for node in world.get_children():
			if node.has_meta("woodland_instances"):
				instances += node.get_meta("woodland_instances")
				triangles += node.mesh.get_faces().size()/3
				tiles += 1
			elif node is MeshInstance3D and node.visibility_range_begin > 0:
				far_triangles += node.mesh.get_faces().size()/3
				check(node.material_override.shader.resource_path.contains("night_foliage_lod"), "Every far tile must retain night lighting, including solid trunks and rocks.")
		check(instances == 95*2+64*2+85+70+8500+180 and tiles < 240 and triangles < 1500000 and far_triangles < triangles*0.65, "Night woods must preserve spatial batching, object counts and the woodland geometry budget.")
		var heights: PackedFloat32Array = world._heights.duplicate()
		var obstacles: Array = world._obstacles.duplicate()
		world.generate()
		check(world._heights == heights and world._obstacles == obstacles and world.get_node("NightAmbience/Fireflies").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][0] == first_fly, "Terrain, obstacles and ambient placement must regenerate deterministically.")
		world.free()
		await frames()
	# Actual purchase, gameplay, environment transitions and exact checkpoint resume.
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/night-test.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",0.0)
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	course.storage_path = "res://.godot/verification/night-test-course.save"
	course.persist_enabled = true
	course.reset_all()
	course.profile.wallet = 20000
	check(not course.select_location("night_forest") and course.purchase_location("night_forest") and course.profile.wallet == 10000, "Night forest must require a normal purchase and debit its exact price.")
	course.flush()
	check(course.reload_saved() and course.selected_location() == "night_forest", "Night ownership and selection must survive a reload.")
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/night-test-world.save"
	progress.persist_enabled = true
	course.start_level(0,0)
	var game = load("res://scenes/main.tscn").instantiate()
	game.set_script(legacy_main)
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	check(game._night_environment_pending and game.get_node("WorldEnvironment").environment == game.WOODLAND_ENVIRONMENT, "Legacy devices must warm the known-safe sky before activating night ambience.")
	await game.wait_for_loading()
	await frames(25)
	check(game.world.location_id == "night_forest" and game.player.is_on_floor() and game.get_node("Letters").get_child_count() == 10, "An owned night map must start a playable word level.")
	check(game.get_node("WorldEnvironment").environment == ENVIRONMENT and game.get_node("DirectionalLight3D").light_energy < 0.8, "The actual scene must use the persistent moonlit environment.")
	var positions: Array[Vector3] = []
	for letter in game.get_node("Letters").get_children(): positions.append(letter.position)
	game.checkpoint()
	var saved: Dictionary = progress._latest.duplicate(true)
	check(progress.validate(saved) and saved.world.location_id == "night_forest", "A night checkpoint must pass the existing save validation.")
	progress.flush()
	game.free()
	current_scene = null
	await frames()
	course.select_location(CATALOG.DEFAULT)
	check(progress.prepare_resume(), "A saved night hunt must remain available after changing the selected shop map.")
	game = load("res://scenes/main.tscn").instantiate()
	game.set_script(legacy_main)
	root.add_child(game)
	current_scene = game
	check(game._night_environment_pending and game.get_node("WorldEnvironment").environment == game.WOODLAND_ENVIRONMENT, "Legacy devices must warm the known-safe sky before activating night ambience.")
	await game.wait_for_loading()
	await frames(25)
	var restored: Array[Vector3] = []
	for letter in game.get_node("Letters").get_children(): restored.append(letter.position)
	check(game.world.location_id == "night_forest" and game.world.active_seed == 42 and restored == positions, "Continue must restore the exact night seed and letter positions.")
	game._night_environment_pending = true
	game._finish_night_environment.call_deferred(game._environment_revision)
	game.world.apply_location(CATALOG.DEFAULT)
	game._configure_location_environment()
	await frames(8)
	check(not game._night_environment_pending, "Changing location must cancel an unfinished night warmup.")
	check(game.get_node("WorldEnvironment").environment != ENVIRONMENT and is_equal_approx(game.get_node("DirectionalLight3D").light_energy,game._default_sun_energy), "Leaving night woods must restore normal daytime lighting.")
	game.free()
	current_scene = null
	course.flush()
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("NIGHT FOREST TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
