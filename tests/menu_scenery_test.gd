extends SceneTree
## Cached menus keep scenery and actor physics, without generating a playable map.
const WORLD = preload("res://scripts/world/world_generator.gd")
const SCENERY = preload("res://scripts/world/menu_scenery.gd")
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func run() -> void:
	for location in LOCATIONS.ENTRIES:
		for simple in [false, true]:
			var world := WORLD.new()
			world.apply_location(location.id)
			world.simple_tree_shadows = simple
			world.meadow_detail_distance = 44.0 if simple else 20.0
			root.add_child(world)
			await world.load_menu_preview_async()
			check(world.generation_stats.get("cached_preview", false), "All menu locations and shadow settings use prepared scenery.")
			check(world._reachable_points.is_empty() and not world.generating, "Menus do not build collectible pathfinding grids.")
			check(world.get_node("MeadowTerrain").mesh.get_surface_count() == 1, "The prepared terrain must remain visible.")
			check(world.get_node("TerrainCollision").get_child_count() == 1, "The menu only registers ground physics.")
			check(world._heights.size() == (world._rows + 1) * (world._columns + 1), "The menu keeps terrain heights for the actor and shadow.")
			check(world._obstacles.size() == world.placed_counts.trees + world.placed_counts.bushes + world.placed_counts.rocks, "Logical obstacles still protect the sniffing circle.")
			for key in ["trees", "bushes", "rocks", "grass", "flowers"]:
				check(world.placed_counts[key] == world.get({"trees": "tree_count", "bushes": "bush_count", "rocks": "rock_count", "grass": "grass_count", "flowers": "flower_count"}[key]), "Scenery is authored at the existing object density: " + key)
			# Counts alone do not prove the GPU has actual trees/plants. Check that
			# each rendered batch has saved, non-degenerate placements and colors.
			var packed: PackedScene = load(SCENERY.path_for(location.id, simple))
			var authored := packed.instantiate()
			var data: Dictionary = authored.get_meta("world")
			var restored := 0
			for node in world.get_children():
				if not node is MultiMeshInstance3D: continue
				check(data.multimeshes.has(String(node.name)), "Every MultiMesh must retain CPU instance data: " + String(node.name))
				var instances: Dictionary = data.multimeshes[String(node.name)]
				check(instances.transforms.size() == node.multimesh.instance_count and instances.transforms.size() == instances.colors.size(), "Transforms and colors must survive scene serialization.")
				var dispersed := false
				for transform: Transform3D in instances.transforms:
					if Vector2(transform.origin.x, transform.origin.z).length() > 5.0: dispersed = true
				check(dispersed and node.custom_aabb.size.length() > 5.0, "Batch placements and bounds must not collapse at the origin.")
				restored += instances.transforms.size()
			check(restored == world.generation_stats.restored_instances and restored > 0, "The loader must upload saved instance placements for every biome.")
			if location.id == LOCATIONS.DEFAULT:
				var visible_batches := {}
				for node in world.get_children():
					if not node.has_meta("meadow_batches"): continue
					check(node.mesh.get_surface_count() == 1, "Prepared meadow tiles must have visible geometry.")
					check(node.visibility_range_end >= world.meadow_detail_distance, "Loading menu scenery must apply the requested LOD quality.")
					var far := world.get_node_or_null(String(node.name) + "_LOD")
					check(far != null and far.has_meta("meadow_lod"), "Baking must retain both meadow LOD partners for every graphics quality.")
					if far != null: check(node.custom_aabb == far.custom_aabb and node.visibility_range_end == far.visibility_range_begin, "Cached LOD ranges must remain complementary.")
					for key in node.get_meta("meadow_batches"):
						visible_batches[key] = visible_batches.get(key, 0) + node.get_meta("meadow_batches")[key]
				check(visible_batches.get("TreeTrunks", 0) > 0, "The meadow must contain visible trees.")
				check(visible_batches.get("Grass", 0) > 0, "The meadow must contain visible grass.")
				var camera_space_clear := true
				for i in range(world.tree_count):
					var obstacle: Vector3 = data.obstacles[i]
					if Vector2(obstacle.x, obstacle.y).length() < 9.0: camera_space_clear = false
				check(camera_space_clear, "Meadow trees must leave space around the fixed menu camera, including their crowns.")
			authored.free()
			var at := world.get_spawn_position()
			check(at.is_equal_approx(Vector3(0, 0.25, 0)), "The actor keeps its clear starting glade.")
			check(world.get_sniff_circle(at, -0.2).size() == 49, "The menu actor can still sniff while circling.")
			if location.id == "night_forest":
				var ambience = world.get_node("NightAmbience")
				check(ambience._materials.size() == 2, "Cached night scenery restores both animated glow materials.")
				ambience._process(0.5)
				check(is_equal_approx(float(ambience._materials[0].get_shader_parameter("phase")), ambience._clock), "Night fireflies animate after loading a packed backdrop.")
			world.free()
			await process_frame
	# A real game must still build a fresh location, complete with collision and routing.
	var game_world := WORLD.new()
	game_world.tree_count = 0
	game_world.bush_count = 0
	game_world.rock_count = 0
	game_world.grass_count = 0
	game_world.flower_count = 0
	game_world.world_size = Vector2(30, 30)
	root.add_child(game_world)
	game_world.generate()
	check(not game_world._reachable_points.is_empty(), "Playable worlds still generate their walkable grid.")
	check(not game_world.generation_stats.get("cached_preview", false), "Prepared scenery is exclusive to the menu.")
	game_world.free()
	await process_frame
	print("MENU SCENERY TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
