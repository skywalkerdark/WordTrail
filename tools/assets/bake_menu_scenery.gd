extends SceneTree
## Bake the fixed menu camera's view, never the actual playable levels.
const WORLD = preload("res://scripts/world/world_generator.gd")
const SCENERY = preload("res://scripts/world/menu_scenery.gd")
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
const SEED := 50195

func _initialize() -> void: bake.call_deferred()

func own_branch(node: Node, owner_node: Node) -> void:
	node.owner = owner_node
	for child in node.get_children(): own_branch(child, owner_node)

func in_view(bounds: AABB, camera: Camera3D) -> bool:
	# Keep a margin for crowns and shadow casters along the camera's edges.
	bounds = bounds.grow(4.0)
	var inside := camera.global_position - camera.global_basis.z * 10.0
	for plane in camera.get_frustum():
		var side := signf(plane.distance_to(inside))
		var outside := true
		for corner in range(8):
			if plane.distance_to(bounds.get_endpoint(corner)) * side >= 0:
				outside = false
				break
		if outside: return false
	return true

func bake() -> void:
	root.size = Vector2i(1920, 720) # Overscan for wide phones and desktop aspect ratios.
	DirAccess.make_dir_recursive_absolute(SCENERY.DIRECTORY)
	for location in LOCATIONS.ENTRIES:
		var world := WORLD.new()
		world.apply_location(location.id)
		world.generation_seed = SEED
		# Reserve room for the menu camera and the crowns around its lens.
		if location.id == LOCATIONS.DEFAULT: world.start_clearing_radius = 9.0
		root.add_child(world)
		world.generate()
		var terrain: MeshInstance3D = world.get_node("MeadowTerrain")
		var plain_mesh := terrain.mesh
		world.simple_tree_shadows = true
		world._bake_tree_shadows()
		var soft_path := SCENERY.DIRECTORY.path_join(location.id + "_shade.res")
		var error := ResourceSaver.save(terrain.mesh, soft_path, ResourceSaver.FLAG_COMPRESS)
		terrain.mesh = plain_mesh
		var camera := Camera3D.new()
		root.add_child(camera)
		camera.position = world.get_spawn_position() + Vector3(3.8, 2.15, -5.4)
		camera.look_at(world.get_spawn_position() + Vector3(1.8, 0.95, 0.0))
		camera.fov = 53.0
		camera.current = true
		var discarded := 0
		var multimeshes := {}
		for node in world.get_children():
			if node is MultiMeshInstance3D:
				# A headless rendering server cannot read instance buffers back.
				# Retain the generator's CPU transforms/colors instead of serializing
				# a GPU-only buffer that silently becomes empty during the bake.
				var batch: Dictionary = world._batches[String(node.name)]
				multimeshes[String(node.name)] = {"transforms": batch.transforms.duplicate(), "colors": batch.colors.duplicate()}
				var bounds := AABB()
				for i in range(batch.transforms.size()):
					var box: AABB = batch.transforms[i] * batch.mesh.get_aabb()
					bounds = box if i == 0 else bounds.merge(box)
				node.custom_aabb = bounds
			if not node is GeometryInstance3D or node == terrain: continue
			var bounds: AABB = node.transform * (node.custom_aabb if (node is MultiMeshInstance3D or node.has_meta("meadow_instances") or node.has_meta("meadow_lod")) else node.get_aabb())
			var distance := camera.position.distance_to(bounds.get_center())
			var radius := bounds.size.length() * 0.5
			var meadow_pair: bool = node.has_meta("meadow_instances") or node.has_meta("meadow_lod")
			var outside_range: bool = (node.visibility_range_end > 0 and distance - radius > node.visibility_range_end) or (node.visibility_range_begin > 0 and distance + radius < node.visibility_range_begin)
			if not in_view(bounds, camera) or (outside_range and not meadow_pair):
				multimeshes.erase(String(node.name))
				node.free()
				discarded += 1
		camera.free()
		var scenery := Node3D.new()
		scenery.name = "MenuScenery"
		var parameters := {}
		for key in ["world_size", "terrain_cell_size", "hill_height", "tree_count", "bush_count", "rock_count", "grass_count", "flower_count", "start_clearing_radius", "obstacle_gap"]:
			parameters[key] = world.get(key)
		scenery.set_meta("world", {"version": SCENERY.VERSION, "location_id": location.id,
			"parameters": parameters, "seed": world.active_seed, "rng_state": world._rng.state,
			"heights": world._heights, "columns": world._columns, "rows": world._rows, "step": world._step,
			"obstacles": world._obstacles, "counts": world.placed_counts, "variants": world.variant_counts,
			"multimeshes": multimeshes})
		# Keep ground physics and logical obstacles for the animated actor's circle.
		var body: StaticBody3D = world.get_node("TerrainCollision")
		for index in range(body.get_child_count() - 1, 0, -1): body.get_child(index).free()
		for child in world.get_children():
			world.remove_child(child)
			scenery.add_child(child)
			own_branch(child, scenery)
		var packed := PackedScene.new()
		if error == OK: error = packed.pack(scenery)
		if error == OK: error = ResourceSaver.save(packed, SCENERY.path_for(location.id, false), ResourceSaver.FLAG_COMPRESS)
		# The soft-shadow variant reuses all scenery and changes only the ground mesh.
		var wrapper := FileAccess.open(SCENERY.path_for(location.id, true), FileAccess.WRITE)
		if wrapper != null:
			wrapper.store_string('[gd_scene load_steps=3 format=3]\n[ext_resource type="PackedScene" path="%s" id="1"]\n[ext_resource type="ArrayMesh" path="%s" id="2"]\n[node name="MenuScenery" instance=ExtResource("1")]\n[node name="MeadowTerrain" parent="." index="0"]\nmesh = ExtResource("2")\n' % [SCENERY.path_for(location.id, false), soft_path])
			wrapper.close()
		else: error = ERR_CANT_CREATE
		scenery.free()
		world.free()
		if error != OK:
			push_error("Could not bake menu: " + location.id)
			quit(1)
			return
		print("BAKED MENU: ", location.id, " / culled batches=", discarded)
		await process_frame
	quit()
