extends SceneTree
var _checks := 0
var _failures := 0
func _initialize() -> void:
	_run.call_deferred()
func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
func _length(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total
func _check_job(world: Node, job: RefCounted) -> void:
	job.compute()
	var path: PackedVector3Array = job.full_path
	_check(path.size() > 1, "A reachable target must have a complete route: %s -> %s, seed %s" % [job.origin, job.target, world.active_seed])
	if path.size() < 2:
		return
	_check(Vector2(path[-1].x - job.target.x, path[-1].z - job.target.z).length() < 0.001, "The measured full route must actually reach the target centre.")
	_check(absf(_length(job.points) - _length(path) * 0.8) < 0.01, "Visible length must equal eighty percent after smoothing and terrain projection.")
	_check(job.points[-1].distance_to(path[-1]) > 0.001, "The last twenty percent must remain hidden.")
	for i in range(1, path.size()):
		var a := Vector2(path[i - 1].x, path[i - 1].z)
		var b := Vector2(path[i].x, path[i].z)
		_check(world.is_scent_segment_open(a, b, 0.55), "Both the visible and hidden parts must be walkable with clearance for the wider ribbon.")
		for obstacle: Vector3 in world._obstacles:
			var center := Vector2(obstacle.x, obstacle.y)
			var closest := Geometry2D.get_closest_point_to_segment(center, a, b)
			_check(closest.distance_to(center) >= obstacle.z + 0.53, "Independent geometry must keep the whole ribbon outside solid objects.")
		for letter: Vector3 in job.other_letters:
			var center := Vector2(letter.x, letter.z)
			var closest := Geometry2D.get_closest_point_to_segment(center, a, b)
			_check(closest.distance_to(center) >= 1.48, "The route must not cross another letter's collection area.")
		_check(absf(path[i].y - world.get_height_at(b.x, b.y)) < 0.02, "The route must match the actual hill triangles.")
func _run() -> void:
	var world = load("res://scripts/world/world_generator.gd").new()
	root.add_child(world)
	for map_seed in [42, 2026, 73019]:
		world.generation_seed = map_seed
		world.generate()
		var letters: Array[Vector3] = world.get_letter_positions(10, Vector3.ZERO, 28.8, 4.32)
		for target in letters:
			var others := PackedVector3Array()
			for letter in letters:
				if letter != target:
					others.append(letter)
			_check_job(world, world.create_scent_job(Vector3.ZERO, target, others))
	world.free()
	world = load("res://scripts/world/world_generator.gd").new()
	world.world_size = Vector2(40, 40)
	world.hill_height = 0.0
	world.tree_count = 0
	world.bush_count = 0
	world.rock_count = 0
	world.grass_count = 0
	world.flower_count = 0
	world.generation_seed = 734
	root.add_child(world)
	world.generate()
	world._obstacles.append_array([Vector3(0, -6, 1.1), Vector3(1.5, -10, 0.7), Vector3(-1, -13, 0.6)])
	world._build_walkable_points()
	world._build_scent_obstacle_bins()
	var decoys := PackedVector3Array([Vector3(0, 1, -3), Vector3(-2, 1, -9), Vector3(2, 1, -12)])
	var job = world.create_scent_job(Vector3.ZERO, Vector3(0, 1, -16), decoys)
	_check_job(world, job)
	_check(_length(job.points) > 15.0, "A longer detour must no longer be capped at fifteen metres.")
	_check_job(world, world.create_scent_job(Vector3.ZERO, Vector3(2, 1, 0)))
	var near_letter := Vector3(0, 1, 1.1)
	var escape = world.create_scent_job(Vector3.ZERO, Vector3(0, 1, -16), PackedVector3Array([near_letter]))
	escape.compute()
	_check(escape.full_path.size() > 1, "Starting close to a decoy must still allow a safe route away from it.")
	for i in range(1, escape.full_path.size()):
		var a := Vector2(escape.full_path[i - 1].x, escape.full_path[i - 1].z)
		var b := Vector2(escape.full_path[i].x, escape.full_path[i].z)
		_check(Geometry2D.get_closest_point_to_segment(Vector2(near_letter.x, near_letter.z), a, b).distance_to(Vector2(near_letter.x, near_letter.z)) >= 1.08, "An escape route must never move closer to an already nearby wrong letter.")
	var sealed := PackedVector3Array()
	for i in range(6):
		sealed.append(Vector3(10 + cos(TAU * i / 6.0) * 1.5, 1, sin(TAU * i / 6.0) * 1.5))
	var blocked = world.create_scent_job(Vector3.ZERO, Vector3(10, 1, 0), sealed)
	blocked.compute()
	_check(blocked.full_path.is_empty() and blocked.points.is_empty(), "An impossible approach must not expose eighty percent of an incomplete or unsafe route.")
	# A worker owns its snapshot even if the generating scene is destroyed.
	job = world.create_scent_job(Vector3.ZERO, Vector3(0, 1, -16), decoys)
	var id := WorkerThreadPool.add_task(job.compute)
	world.free()
	while not WorkerThreadPool.is_task_completed(id):
		OS.delay_msec(1)
		await process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	_check(job.points.size() > 1 and absf(_length(job.points) - job.total_length * 0.8) < 0.01, "Destroying the world must not corrupt its background navigation snapshot.")
	print("SCENT ROUTE TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)
