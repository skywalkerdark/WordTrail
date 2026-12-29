extends SceneTree
const CATALOG = preload("res://data/locations/location_catalog.gd")
const ASSETS = preload("res://scripts/world/tropical_assets.gd")
const RIVER = preload("res://scripts/world/tropical_river.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 3) -> void:
	for i in range(count): await physics_frame
	await process_frame
func run() -> void:
	check(CATALOG.TROPICAL_VARIANTS.trees.size() == 5 and CATALOG.TROPICAL_VARIANTS.bushes.size() == 5 and CATALOG.TROPICAL_VARIANTS.grass.size() == 10 and CATALOG.TROPICAL_VARIANTS.flowers.size() == 5 and CATALOG.TROPICAL_VARIANTS.rocks.size() == 3,"Tropics must match the woodland species counts.")
	for kind in ["trunks","leaves","bushes","rocks","grass","flowers"]:
		var catalog_kind: String = "trees" if kind in ["trunks","leaves"] else kind
		var shapes := {}
		for variant in range(CATALOG.TROPICAL_VARIANTS[catalog_kind].size()):
			var mesh: Mesh = ASSETS.mesh(kind,variant)
			var distant: Mesh = ASSETS.mesh(kind,variant,1)
			var arrays := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			check(mesh == ASSETS.mesh(kind,variant) and mesh.get_surface_count() == 1,"Tropical species must share a cached, single-surface mesh.")
			check(not shapes.has(hash(vertices)),"Species must have genuinely different geometry: %s/%d"%[kind,variant])
			shapes[hash(vertices)] = true
			var valid := true
			for i in range(vertices.size()): valid = valid and vertices[i].is_finite() and arrays[Mesh.ARRAY_NORMAL][i].is_finite() and arrays[Mesh.ARRAY_NORMAL][i].length() > 0.9 and arrays[Mesh.ARRAY_COLOR][i].a > 0.999
			check(valid,"Plant positions, normals and opaque colors must be valid.")
			check(distant.get_faces().size() <= mesh.get_faces().size() and (kind == "rocks" or distant.get_faces().size() < mesh.get_faces().size()),"LOD must retain all instances with simpler source geometry.")
			if kind == "grass": check(vertices.size()/3 <= 80 and mesh.get_aabb().end.y < 0.82,"Thousands of groundcover tufts must stay low and within the woodland geometry budget.")
			if kind == "bushes": check(mesh.get_aabb().end.y*0.65 > 1.1,"Solid shrubs must be visibly taller than walk-through grass.")
	for spec in [[42,Vector2(120,120)],[2026,Vector2(120,120)],[42,Vector2(96,144)]]:
		var seed_value: int = spec[0]
		var world = load("res://scripts/world/world_generator.gd").new()
		world.apply_location("tropical_forest")
		world.world_size = spec[1]
		world.generation_seed = seed_value
		world.simple_tree_shadows = true
		root.add_child(world)
		world.generate()
		check(world.placed_counts == {"trees":95,"bushes":85,"rocks":70,"grass":8500,"flowers":180},"Tropics must preserve the woodland object counts.")
		check(world.has_node("TropicalRiver") and world.get_node("TropicalRiver").get_child_count() == 0,"The river must be one inexpensive surface with no per-segment nodes.")
		check(world.get_node("TropicalRiver").mesh.get_faces().size()/3 <= 200,"River geometry must remain small.")
		check(RIVER.is_dry(world,Vector2.ZERO,5.0) and world.get_spawn_position().y > -0.05,"The starting glade must stay dry and level.")
		for kind in CATALOG.TROPICAL_VARIANTS:
			check(world.variant_counts[kind].size() == CATALOG.TROPICAL_VARIANTS[kind].size() and world.variant_counts[kind].all(func(count): return count > 0),"Every species must appear on a full tropical map: "+kind)
		for obstacle in world._obstacles: check(RIVER.is_dry(world,Vector2(obstacle.x,obstacle.y),obstacle.z),"Solid plants and rocks may not block the river channel.")
		var west := false
		var east := false
		for point in world._reachable_points:
			west = west or point.x < RIVER.center_x(world,point.z)-6.0
			east = east or point.x > RIVER.center_x(world,point.z)+6.0
		check(west and east,"Flood fill from the start must reach both riverbanks.")
		for z in [-35.0,-15.0,0.0,15.0,35.0]:
			var x := RIVER.center_x(world,z)
			var from := Vector2(x-RIVER.half_width(world)-0.5,z)
			var to := Vector2(x+RIVER.half_width(world)+0.5,z)
			check(world.is_scent_segment_open(from,to,0.32),"The shallow river must permit walking and scent routing between banks.")
			check(world.get_height_at(x,z) >= RIVER.WATER_LEVEL-0.31,"The river must never require swimming or hide a deep pit.")
		for origin in [Vector3.ZERO,Vector3(45,0,40),Vector3(-50,0,-50)]:
			var letters: Array[Vector3] = world.get_letter_positions(10,origin,28.8,4.32)
			check(letters.size() == 10,"Both banks and map corners must fit a complete letter wave.")
			for point in letters: check(RIVER.is_dry(world,Vector2(point.x,point.z),1.0),"Every letter must be on a dry reachable bank.")
		var instances := 0
		var triangles := 0
		var far_triangles := 0
		var tiles := 0
		for node in world.get_children():
			if node.has_meta("woodland_instances"):
				instances += node.get_meta("woodland_instances")
				triangles += node.mesh.get_faces().size()/3
				tiles += 1
			elif node is MeshInstance3D and node.visibility_range_begin > 0: far_triangles += node.mesh.get_faces().size()/3
		check(instances == 95*2+64*2+85+70+8500+180,"Spatial batching must preserve every source instance, including distant trees.")
		check(tiles < 240 and triangles < 1500000 and far_triangles < triangles*0.65,"Tropics must use the same spatial batching and complementary near/far LOD budget as woodland.")
		var heights: PackedFloat32Array = world._heights.duplicate()
		var obstacles: Array = world._obstacles.duplicate()
		world.generate()
		check(world._heights == heights and world._obstacles == obstacles,"A saved seed must restore the river, terrain and obstacles exactly.")
		world.free()
		await frames()
	# Exercise real shop selection, gameplay, exact letter resume and old-map safety.
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	course.storage_path = "res://.godot/verification/tropical-course.save"
	course.persist_enabled = true
	course.reset_all()
	course.profile.wallet = 20000
	check(course.purchase_location("tropical_forest") and course.profile.wallet == 10000,"The tropical map must use the normal paid-location transaction.")
	course.flush()
	check(course.reload_saved() and course.selected_location() == "tropical_forest", "The new location must survive an inventory reload.")
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/tropical-world.save"
	progress.persist_enabled = true
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/tropical-settings.cfg"
	settings.set_option("sound_volume",0.0)
	settings.set_option("music_volume",0.0)
	course.start_level(0,0)
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await frames(30)
	check(game.world.location_id == "tropical_forest" and game.get_node("Letters").get_child_count() == 10 and game.player.is_on_floor(),"The tropical map must start a real playable word level.")
	var crossing_z := -27.6
	var crossing_x := RIVER.center_x(game.world,crossing_z)
	game.player.position = Vector3(crossing_x-RIVER.half_width(game.world)-0.5,0.2,crossing_z)
	game.player.velocity = Vector3.ZERO
	game.player.rotation.y = -PI*0.5
	await frames(20)
	Input.action_press("ui_up")
	await frames(135)
	Input.action_release("ui_up")
	await frames(10)
	check(game.player.position.x > crossing_x+RIVER.half_width(game.world) and game.player.is_on_floor() and game.player.position.y > -0.8,"The real character controller must walk through the shallow river and climb onto the opposite bank.")
	var positions: Array[Vector3] = []
	for pickup in game.get_node("Letters").get_children(): positions.append(pickup.position)
	game.checkpoint()
	var checkpoint: Dictionary = progress._latest.duplicate(true)
	check(progress.validate(checkpoint),"A tropical checkpoint must validate with existing save rules.")
	progress.flush()
	game.free()
	current_scene = null
	await frames()
	course.select_location(CATALOG.DEFAULT)
	check(progress.prepare_resume(),"A tropical save must remain resumable after selecting a different shop location.")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(30)
	var restored: Array[Vector3] = []
	for pickup in game.get_node("Letters").get_children(): restored.append(pickup.position)
	check(game.world.location_id == "tropical_forest" and game.world.active_seed == 42 and restored == positions,"Continue must restore the exact tropical map and letter positions.")
	game.free()
	current_scene = null
	course.flush()
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("TROPICAL FOREST TESTS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
