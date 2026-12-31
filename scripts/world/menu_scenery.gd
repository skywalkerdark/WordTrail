extends RefCounted
## Ready-made menu scenery; the playable world still uses procedural generation.
const VERSION := 2
const DIRECTORY := "res://assets/world/menu"
const BUDGET = preload("res://scripts/loading/frame_budget.gd")

static func path_for(id: String, simple_shadows: bool) -> String:
	return DIRECTORY.path_join(id + ("_soft.tscn" if simple_shadows else "_dynamic.scn"))

static func clear_owner(node: Node) -> void:
	node.owner = null
	for child in node.get_children(): clear_owner(child)

static func load_into(world: Node3D) -> bool:
	var started := Time.get_ticks_usec()
	var path := path_for(world.location_id, world.simple_tree_shadows)
	if not ResourceLoader.exists(path, "PackedScene"): return false
	var loader := world.get_node_or_null("/root/SceneLoader")
	var asynchronous: bool = loader != null and loader.active
	var packed: PackedScene
	if asynchronous:
		if ResourceLoader.load_threaded_request(path, "PackedScene") != OK: return false
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await world.get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED: return false
		packed = ResourceLoader.load_threaded_get(path) as PackedScene
	else:
		# Direct editor/tool instantiation keeps its synchronous ready contract.
		packed = load(path) as PackedScene
	if packed == null: return false
	var scenery := packed.instantiate()
	var data: Dictionary = scenery.get_meta("world", {})
	if data.get("version") != VERSION or data.get("location_id") != world.location_id:
		scenery.free()
		return false
	world.generating = true
	if asynchronous:
		await world.clear_generated_async()
	else:
		for child in world.get_children(): child.free()
	world._batches.clear()
	world._reachable_points.clear()
	world.placed_counts = data.counts.duplicate(true)
	world.variant_counts = data.variants.duplicate(true)
	for key in data.parameters: world.set(key, data.parameters[key])
	world.active_seed = data.seed
	world._rng.seed = data.seed
	world._rng.state = data.rng_state
	world._obstacles.assign(data.obstacles)
	world._heights = data.heights
	world._columns = data.columns
	world._rows = data.rows
	world._step = data.step
	var budget := BUDGET.new(world.get_tree())
	var restored_instances := 0
	for child in scenery.get_children():
		if child is MultiMeshInstance3D:
			var saved: Dictionary = data.multimeshes[String(child.name)]
			var source: MultiMesh = child.multimesh
			var multimesh := MultiMesh.new()
			multimesh.transform_format = source.transform_format
			multimesh.use_colors = source.use_colors
			multimesh.mesh = source.mesh
			multimesh.instance_count = saved.transforms.size()
			for index in range(saved.transforms.size()):
				multimesh.set_instance_transform(index, saved.transforms[index])
				if multimesh.use_colors: multimesh.set_instance_color(index, saved.colors[index])
				if asynchronous and index % 128 == 0: await budget.step()
			child.multimesh = multimesh
			restored_instances += saved.transforms.size()
		clear_owner(child)
		scenery.remove_child(child)
		world.add_child(child)
		if asynchronous: await budget.step()
	scenery.free()
	if world.location_id == world.LOCATIONS.DEFAULT:
		preload("res://scripts/world/meadow_rendering.gd").configure_ranges(world)
	world._terrain_body = world.get_node("TerrainCollision")
	world._build_scent_obstacle_bins()
	world.generation_stats = {"cached_preview": true, "yields": budget.yields, "max_slice_usec": budget.max_slice_usec,
		"elapsed_usec": Time.get_ticks_usec() - started, "restored_instances": restored_instances}
	world.generating = false
	print("Menu scenery ready: ", world.location_id, " in ", snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1), " ms")
	return true
