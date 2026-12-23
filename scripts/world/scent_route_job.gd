extends RefCounted
## An owned navigation snapshot: no scene nodes, physics or rendering on the worker.
var world_size := Vector2.ZERO
var step := Vector2.ZERO
var columns := 0
var rows := 0
var heights := PackedFloat32Array()
var reachable := PackedVector3Array()
var obstacle_bins: Dictionary = {}
var origin := Vector3.ZERO
var target := Vector3.ZERO
var other_letters := PackedVector3Array()
var fraction := 0.8
var width := 0.85
var seed_value := 1
var full_path := PackedVector3Array()
var points := PackedVector3Array()
var total_length := 0.0
var build_usec := 0
var _grid := AStarGrid2D.new()
var _rng := RandomNumberGenerator.new()
var _letter_discs: Array[Vector3] = []
var _clearance := 0.55

func compute() -> void:
	var started := Time.get_ticks_usec()
	full_path = _build_route()
	total_length = 0.0
	for i in range(1, full_path.size()):
		total_length += full_path[i - 1].distance_to(full_path[i])
	points = prefix(full_path, total_length * clampf(fraction, 0.1, 0.95))
	build_usec = Time.get_ticks_usec() - started

static func prefix(path: PackedVector3Array, length: float) -> PackedVector3Array:
	if path.size() < 2:
		return PackedVector3Array()
	var result := PackedVector3Array([path[0]])
	var remaining := length
	for i in range(1, path.size()):
		var distance := path[i - 1].distance_to(path[i])
		if distance < 0.00001:
			continue
		if distance >= remaining:
			result.append(path[i - 1].lerp(path[i], remaining / distance))
			break
		result.append(path[i])
		remaining -= distance
	return result

func _height(at: Vector2) -> float:
	var grid := ((at + world_size * 0.5) / step).clamp(Vector2.ZERO, Vector2(columns, rows))
	var x := mini(int(grid.x), columns - 1)
	var z := mini(int(grid.y), rows - 1)
	var u := grid.x - x
	var v := grid.y - z
	var a := heights[z * (columns + 1) + x]
	var b := heights[z * (columns + 1) + x + 1]
	var c := heights[(z + 1) * (columns + 1) + x]
	var d := heights[(z + 1) * (columns + 1) + x + 1]
	return a + (b - a) * u + (c - a) * v if u + v <= 1.0 else d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)

func _cell(at: Vector2) -> Vector2i:
	return Vector2i(((at + world_size * 0.5) / step).round())

func _prepare() -> void:
	_letter_discs.clear()
	_rng.seed = seed_value
	_clearance = maxf(0.55, width * 0.5 + 0.1)
	_grid.region = Rect2i(0, 0, columns + 1, rows + 1)
	_grid.cell_size = step
	_grid.offset = -world_size * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_grid.update()
	_grid.fill_solid_region(_grid.region)
	for at in reachable:
		_grid.set_point_solid(_cell(Vector2(at.x, at.z)), false)
	var start := Vector2(origin.x, origin.z)
	for letter in other_letters:
		var center := Vector2(letter.x, letter.z)
		# If already beside a letter, allow retreat without moving any closer.
		var radius := minf(maxf(1.5, 0.72 + 0.3 + width * 0.5 + 0.05), maxf(0.01, start.distance_to(center) - 0.01))
		_letter_discs.append(Vector3(center.x, center.y, radius))
		# Inflate for whole cardinal grid edges, not only their endpoints.
		var inflated := sqrt(radius * radius + pow(maxf(step.x, step.y) * 0.5, 2))
		var minimum := _cell(center - Vector2.ONE * (inflated + maxf(step.x, step.y)))
		var maximum := _cell(center + Vector2.ONE * (inflated + maxf(step.x, step.y)))
		for x in range(maxi(0, minimum.x), mini(columns, maximum.x) + 1):
			for y in range(maxi(0, minimum.y), mini(rows, maximum.y) + 1):
				var id := Vector2i(x, y)
				if _grid.get_point_position(id).distance_to(center) < inflated:
					_grid.set_point_solid(id, true)

func _segment_open(from: Vector2, to: Vector2) -> bool:
	for letter in _letter_discs:
		var center := Vector2(letter.x, letter.y)
		if Geometry2D.get_closest_point_to_segment(center, from, to).distance_squared_to(center) < letter.z * letter.z:
			return false
	var count := maxi(1, ceili(from.distance_to(to) / 0.2))
	var previous_height := _height(from)
	var start := Vector2(origin.x, origin.z)
	for i in range(1, count + 1):
		var at := from.lerp(to, float(i) / count)
		if absf(at.x) > world_size.x * 0.5 - 0.7 or absf(at.y) > world_size.y * 0.5 - 0.7:
			return false
		var bin_id := Vector2i((at / 4.0).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				for obstacle: Vector3 in obstacle_bins.get(bin_id + Vector2i(x, y), []):
					var center := Vector2(obstacle.x, obstacle.y)
					var radius := minf(obstacle.z + _clearance, maxf(obstacle.z, start.distance_to(center) - 0.01))
					if at.distance_squared_to(center) < radius * radius:
						return false
		var height := _height(at)
		if absf(height - previous_height) > from.distance_to(to) / count * 0.8 + 0.015:
			return false
		previous_height = height
	return true

func _nearest_cell(at: Vector2, connect: bool = true) -> Vector2i:
	var direct := _cell(at)
	if _grid.is_in_boundsv(direct) and not _grid.is_point_solid(direct) and (not connect or _segment_open(at, _grid.get_point_position(direct))):
		return direct
	var nearest := Vector2i(-1, -1)
	var distance := 36.0
	for candidate in reachable:
		var id := _cell(Vector2(candidate.x, candidate.z))
		if _grid.is_point_solid(id):
			continue
		var point := Vector2(candidate.x, candidate.z)
		var squared := at.distance_squared_to(point)
		if squared < distance and (not connect or _segment_open(at, point)):
			distance = squared
			nearest = id
	return nearest

func _build_route() -> PackedVector3Array:
	if reachable.is_empty() or Vector2(origin.x - target.x, origin.z - target.z).length() < 0.05:
		return PackedVector3Array()
	_prepare()
	var start := Vector2(origin.x, origin.z)
	var goal := Vector2(target.x, target.z)
	var start_id := _nearest_cell(start)
	var goal_id := _nearest_cell(goal)
	if start_id.x < 0 or goal_id.x < 0:
		return PackedVector3Array()
	var forward := start.direction_to(goal)
	var side := Vector2(-forward.y, forward.x)
	var route := PackedVector2Array()
	var sign_value := -1.0 if _rng.randf() < 0.5 else 1.0
	for sign_offset in [sign_value, -sign_value]:
		var waypoint: Vector2 = start + forward * minf(4.0, start.distance_to(goal) * 0.35) + side * sign_offset * minf(_rng.randf_range(2.2, 3.5), start.distance_to(goal) * 0.45)
		var via := _nearest_cell(waypoint, false)
		if via.x < 0:
			continue
		var first := _grid.get_point_path(start_id, via)
		if first.size() < 2:
			continue
		var passes_goal := false
		for point in first:
			if _cell(point) == goal_id and via != goal_id:
				passes_goal = true
		if passes_goal:
			continue
		var blocked: Array[Vector2i] = []
		for point in first:
			var cell := _cell(point)
			if cell != via and cell != goal_id:
				_grid.set_point_solid(cell, true)
				blocked.append(cell)
		var second := _grid.get_point_path(via, goal_id)
		for cell in blocked:
			_grid.set_point_solid(cell, false)
		if second.size() > 1:
			route = first
			for i in range(1, second.size()):
				route.append(second[i])
			break
	if route.is_empty():
		route = _grid.get_point_path(start_id, goal_id)
	if route.is_empty():
		return PackedVector3Array()
	route.insert(0, start)
	route.append(goal)
	for pass_index in range(2):
		var rounded := PackedVector2Array([route[0]])
		for i in range(1, route.size() - 1):
			var before := route[i].lerp(route[i - 1], 0.22)
			var after := route[i].lerp(route[i + 1], 0.22)
			if _segment_open(rounded[-1], before) and _segment_open(before, after) and _segment_open(after, route[i + 1]):
				rounded.append(before)
				rounded.append(after)
			else:
				rounded.append(route[i])
		rounded.append(route[-1])
		route = rounded
	var result := PackedVector3Array([Vector3(start.x, _height(start), start.y)])
	var travelled := 0.0
	for i in range(1, route.size()):
		var count := maxi(1, ceili(route[i - 1].distance_to(route[i]) / 0.25))
		for j in range(1, count + 1):
			var at := route[i - 1].lerp(route[i], float(j) / count)
			var previous := Vector2(result[-1].x, result[-1].z)
			var direction := route[i - 1].direction_to(route[i])
			var drift := Vector2(-direction.y, direction.x) * sin(travelled * 1.6) * 0.14 * smoothstep(0.0, 0.8, travelled) * smoothstep(0.0, 1.0, at.distance_to(goal))
			if _segment_open(previous, at + drift):
				at += drift
			if not _segment_open(previous, at):
				# Never truncate a blocked route and mislabel 80 percent of it as valid.
				return PackedVector3Array()
			var next := Vector3(at.x, _height(at), at.y)
			var length := result[-1].distance_to(next)
			if length > 0.00001:
				result.append(next)
				travelled += length
	return result
