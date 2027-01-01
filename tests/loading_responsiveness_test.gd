extends SceneTree
## Equal procedural output with actual UI heartbeats during every biome build.
const WORLD = preload("res://scripts/world/world_generator.gd")
class ReferenceWorld:
	extends "res://scripts/world/world_generator.gd"
	# Previous exhaustive placement predicate, independent of the spatial index.
	func _is_open(point: Vector2, radius: float, gap: float) -> bool:
		if location_id == "tropical_forest" and not RIVER.is_dry(self,point,radius+gap+0.4): return false
		for obstacle in _obstacles:
			if point.distance_to(Vector2(obstacle.x, obstacle.y)) < radius + obstacle.z + gap: return false
		return true

var checks := 0
var failures := 0
var _building: Node3D
var _heartbeats := 0
var _phases := {}
var _visible_build_frames := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func snapshot(world: Node3D) -> int:
	var batches := {}
	for key in world._batches:
		batches[key] = {"transforms": world._batches[key].transforms, "colors": world._batches[key].colors}
	return hash(var_to_bytes({"seed": world.active_seed, "heights": world._heights,
		"obstacles": world._obstacles, "reachable": world._reachable_points,
		"counts": world.placed_counts, "variants": world.variant_counts,
		"rng": world._rng.state, "variant_rng": world._variant_rng.state, "batches": batches}))

func geometry_snapshot(world: Node3D) -> Dictionary:
	var result := {}
	for node in world.get_children():
		if not node.has_meta("meadow_instances") and not node.has_meta("meadow_lod"): continue
		result[String(node.name)] = hash(var_to_bytes(node.mesh.surface_get_arrays(0)))
	return result

func heartbeat() -> void:
	if _building == null or not _building.generating: return
	_heartbeats += 1
	if _building.visible: _visible_build_frames += 1
	var activity = root.get_node("SceneLoader")._activity
	_phases[snappedf(activity._elapsed, 0.001)] = true

func run() -> void:
	process_frame.connect(heartbeat)
	var loader = root.get_node("SceneLoader")
	for id in ["enchanted_meadow", "pine_woodland", "tropical_forest", "night_forest"]:
		var world := WORLD.new()
		world.apply_location(id)
		world.generation_seed = 50195
		world.simple_tree_shadows = true
		root.add_child(world)
		_building = world
		_heartbeats = 0
		_visible_build_frames = 0
		var initial_visibility: bool = id != "night_forest"
		world.visible = initial_visibility
		_phases.clear()
		loader.begin("Loading test")
		# A paused old game must not stop the independent loading feedback.
		paused = id == "night_forest"
		await world.generate_async()
		paused = false
		check(_visible_build_frames == 0 and world.visible == initial_visibility, "Do not render partial worlds during loading; restore the original visibility afterward: " + id)
		var synchronous := ReferenceWorld.new()
		synchronous.apply_location(id)
		synchronous.generation_seed = 50195
		synchronous.simple_tree_shadows = true
		root.add_child(synchronous)
		synchronous.generate()
		var expected := snapshot(synchronous)
		var expected_children := synchronous.get_child_count()
		var expected_geometry := geometry_snapshot(synchronous)
		synchronous.free()
		check(snapshot(world) == expected, "Sliced generation must preserve the exact seed, RNG, counts, variants, terrain and spawn positions: " + id)
		if id == "enchanted_meadow":
			check(geometry_snapshot(world) == expected_geometry, "Worker output must exactly match synchronous positions, normals, colors and indices for every near/far tile.")
			check(world.generation_stats.get("meadow_worker_tasks", 0) > 0, "Async meadow geometry must actually use background tasks.")
		check(world._placement_bins.is_empty(), "Temporary placement bins must be released after generation: " + id)
		check(world.get_child_count() == expected_children, "Sliced generation must retain all collision and visual nodes: " + id)
		check(world.generation_stats.yields >= 5 and _heartbeats >= 5, "World generation must let UI frames advance during work: " + id)
		check(_phases.size() >= 5 and loader._activity.is_processing(), "Loading dots must actually advance through different animation phases during generation: " + id)
		check(not world.generating and loader.active, "Generation must finish under the persistent loading overlay: " + id)
		print("LOADING SLICES ", id, ": ", world.generation_stats)
		await world.clear_generated_async()
		check(world.get_child_count() == 0, "Old geometry must be released through the cooperative disposal path: " + id)
		_building = null
		world.free()
		await loader.finish()
		check(not loader._activity.is_processing(), "Completing loading must stop the animation work: " + id)
	process_frame.disconnect(heartbeat)
	await process_frame
	print("LOADING RESPONSIVENESS TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
