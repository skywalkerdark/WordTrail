extends SceneTree
const WORLD = preload("res://scripts/world/world_generator.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func run() -> void:
	var world := WORLD.new()
	world.generation_seed = 42
	root.add_child(world)
	world.generate()
	var before := 0
	var after := 0
	var instances := {}
	var tiles := 0
	for key in world._batches:
		if key.begins_with("Fence"): continue
		var batch: Dictionary = world._batches[key]
		before += batch.mesh.get_faces().size() / 3 * batch.transforms.size()
	for node in world.get_children():
		if not node.has_meta("meadow_instances"): continue
		tiles += 1
		after += node.mesh.get_faces().size() / 3
		for key in node.get_meta("meadow_batches"): instances[key] = instances.get(key, 0) + node.get_meta("meadow_batches")[key]
		var data: Array = node.mesh.surface_get_arrays(0)
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var valid := true
		for i in range(0, normals.size(), 41): valid = valid and normals[i].is_finite() and absf(normals[i].length() - 1.0) < 0.002
		check(valid, "World-space tile normals must stay normalized under all object scales.")
		check(node.mesh.get_aabb().size.x < 31 and node.mesh.get_aabb().size.z < 31, "Each render tile must be bounded for spatial culling.")
		if String(node.name).contains("plants"): check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Grass and flowers must not gain shadow passes.")
	for key in world._batches:
		if key.begins_with("Fence"): continue
		check(instances.get(key,0) == world._batches[key].transforms.size(), "All original instances must survive batching: " + key)
	check(before == after, "Optimization must retain every original triangle, without reducing plant density or model quality.")
	check(tiles > 4 and tiles < 180, "The meadow must be spatially partitioned while bounding draw submissions.")
	check(world.placed_counts == {"trees":100,"bushes":140,"rocks":90,"grass":6000,"flowers":500}, "All configured object counts must remain unchanged.")
	check(world._obstacles.size() == 330, "Grass and flowers must not acquire collisions.")
	world.free()
	await process_frame
	print("MEADOW RENDERING TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
