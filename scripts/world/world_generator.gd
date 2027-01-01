extends Node3D
## Procedural meadow. Counts are totals for the whole location, not per square metre.
## All distances are in Godot metres. Settings are also exposed in the Inspector.

const FRAME_BUDGET = preload("res://scripts/loading/frame_budget.gd")
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
const WOODLAND = preload("res://scripts/world/woodland_biome.gd")
const TROPICAL = preload("res://scripts/world/tropical_biome.gd")
const NIGHT = preload("res://scripts/world/night_biome.gd")
const RIVER = preload("res://scripts/world/tropical_river.gd")

@export_group("Location")
@export var location_id: String = LOCATIONS.DEFAULT
@export var world_size := Vector2(100.0, 100.0)
@export_range(0.5, 4.0) var terrain_cell_size := 1.5
@export_range(0.0, 6.0) var hill_height := 3.5
## Zero creates a new random location; a nonzero seed reproduces the same location.
@export var generation_seed: int = 0

@export_group("Object counts — whole location")
@export_range(0, 10000) var tree_count: int = 100
@export_range(0, 10000) var bush_count: int = 140
@export_range(0, 10000) var rock_count: int = 90
@export_range(0, 50000) var grass_count: int = 6000
@export_range(0, 20000) var flower_count: int = 500

@export_group("Walkable space")
@export var start_clearing_radius := 5.0
## Extra open space between the collision shapes of large objects.
@export var obstacle_gap := 2.0

@export_group("Woodland rendering")
## Near and far meshes use the same instances and switch complementary ranges.
@export_range(8.0, 60.0) var woodland_detail_distance := 20.0

@export_group("Meadow rendering")
## Tile bounds keep the closest simplified object at least 10 metres away.
@export_range(16.0, 60.0) var meadow_detail_distance := 28.0

@export_group("Compatibility shadows")
@export var simple_tree_shadows := false
@export_range(0.0, 0.6) var tree_shadow_strength := 0.3

const VARIANTS = preload("res://scripts/world/meadow_variants.gd")
var variant_counts: Dictionary = {}
var _variant_rng := RandomNumberGenerator.new()
var active_seed: int
var placed_counts: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _detail_noise := FastNoiseLite.new()
var _obstacles: Array[Vector3] = [] # x, z, collision radius
const PLACEMENT_CELL_SIZE := 8.0
# Temporary broad phase; gameplay keeps accepting direct obstacle-list edits.
var _placement_bins := {}
var _placement_max_radius := 0.0
var _batches: Dictionary = {}
var _heights := PackedFloat32Array()
var _columns: int
var _rows: int
var _step := Vector2.ZERO
var _terrain_body: StaticBody3D
var _reachable_points: Array[Vector3] = []
var _scent_obstacle_bins: Dictionary = {}
var _loading_budget: RefCounted
var generating := false
var generation_stats: Dictionary = {}


func apply_location(id: String) -> void:
	location_id = id if not LOCATIONS.entry(id).is_empty() else LOCATIONS.DEFAULT
	var parameters: Dictionary = LOCATIONS.NIGHT_PARAMETERS if location_id == "night_forest" else LOCATIONS.TROPICAL_PARAMETERS if location_id == "tropical_forest" else LOCATIONS.WOODLAND_PARAMETERS if location_id == "pine_woodland" else LOCATIONS.MEADOW_PARAMETERS
	for key in parameters: set(key, parameters[key])


func load_menu_preview_async() -> void:
	var scenery = preload("res://scripts/world/menu_scenery.gd")
	if not await scenery.load_into(self): await generate_async()


func generate_async() -> void:
	# Explicit opt-in keeps synchronous tools and deterministic fixtures usable.
	if generating:
		while generating: await get_tree().process_frame
		return
	_loading_budget = FRAME_BUDGET.new(get_tree())
	# Partially built scenery must not consume GPU time beneath the loader.
	var was_visible := visible
	visible = false
	await generate()
	visible = was_visible
	generation_stats.merge({"yields": _loading_budget.yields, "max_slice_usec": _loading_budget.max_slice_usec})
	_loading_budget = null


func _generation_step(force: bool = false) -> void:
	if _loading_budget != null: await _loading_budget.step(force)


func clear_generated_async() -> void:
	var budget = FRAME_BUDGET.new(get_tree())
	for child in get_children():
		remove_child(child)
		child.free()
		await budget.step()


func generate() -> void:
	generating = true
	generation_stats.clear()
	await _generation_step(true)
	for child in get_children():
		await _generation_step()
		remove_child(child)
		child.free()
	_obstacles.clear()
	_placement_bins.clear()
	_placement_max_radius = 0.0
	_batches.clear()
	placed_counts.clear()
	variant_counts.clear()
	world_size.x = maxf(world_size.x, 20.0)
	world_size.y = maxf(world_size.y, 20.0)
	if generation_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = generation_seed
	active_seed = _rng.seed
	_variant_rng.seed = active_seed ^ 0x574F5244
	_noise.seed = _rng.randi()
	_noise.frequency = 0.018 if LOCATIONS.is_forest(location_id) else 0.025
	_noise.fractal_octaves = 2
	_detail_noise.seed = _rng.randi()
	_detail_noise.frequency = 0.065
	_detail_noise.fractal_octaves = 1
	await _create_terrain()
	if location_id == "tropical_forest":
		await TROPICAL.populate(self)
		RIVER.create(self)
	elif location_id == "night_forest":
		await NIGHT.populate(self)
	elif location_id == "pine_woodland":
		await WOODLAND.populate(self)
	else:
		await _create_trees()
		await _create_bushes()
		await _create_rocks()
		await _create_grass()
		await _create_flowers()
	await _create_fence()
	await _flush_batches()
	await _bake_tree_shadows()
	await _build_walkable_points()
	_build_scent_obstacle_bins()
	_placement_bins.clear()
	print("Meadow seed: ", active_seed, " | objects: ", placed_counts)
	generating = false


func _height_function(x: float, z: float) -> float:
	# Flatten the starting glade; low-frequency hills remain gentle enough to walk.
	var clearing := smoothstep(2.0, start_clearing_radius + 4.0, Vector2(x, z).length())
	var base := (_noise.get_noise_2d(x, z) * hill_height
		+ _detail_noise.get_noise_2d(x, z) * hill_height * 0.1) * clearing
	return RIVER.height(self,x,z,base) if location_id == "tropical_forest" else base


func _bake_tree_shadows() -> void:
	if not simple_tree_shadows:
		return
	# Bake broad, feathered crown silhouettes into terrain vertex colours.
	# This follows every hill and costs no extra draw calls or shadow maps.
	var shade := PackedFloat32Array()
	shade.resize(_heights.size())
	var trunks: Array = []
	for key in _batches:
		if key == "TreeTrunks" or key.begins_with("WoodlandTrunk"): trunks.append_array(_batches[key].transforms)
	for transform: Transform3D in trunks:
		await _generation_step()
		var scale_factor := transform.basis.get_scale().x
		var center := Vector2(transform.origin.x, transform.origin.z) + Vector2(-0.75, 0.35) * scale_factor
		var radius := Vector2(2.7, 2.2) * scale_factor
		var grid_min := (center - radius + world_size * 0.5) / _step
		var grid_max := (center + radius + world_size * 0.5) / _step
		for z in range(maxi(0, floori(grid_min.y)), mini(_rows, ceili(grid_max.y)) + 1):
			for x in range(maxi(0, floori(grid_min.x)), mini(_columns, ceili(grid_max.x)) + 1):
				var point := Vector2(x * _step.x, z * _step.y) - world_size * 0.5
				var distance := ((point - center) / radius).length_squared()
				var strength := pow(maxf(0.0, 1.0 - distance), 1.3) * tree_shadow_strength
				var index := z * (_columns + 1) + x
				shade[index] = maxf(shade[index], strength)
	var ground: MeshInstance3D = get_node("MeadowTerrain")
	var arrays: Array = ground.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in range(vertices.size()):
		if i % 256 == 0: await _generation_step()
		var grid := (Vector2(vertices[i].x, vertices[i].z) + world_size * 0.5) / _step
		var index := clampi(roundi(grid.y), 0, _rows) * (_columns + 1) + clampi(roundi(grid.x), 0, _columns)
		colors[i] = colors[i].darkened(shade[index])
	arrays[Mesh.ARRAY_COLOR] = colors
	var baked := ArrayMesh.new()
	baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ground.mesh = baked


func get_height_at(x: float, z: float) -> float:
	# Interpolate the actual mesh triangles, so objects do not float above the ground.
	var gx := clampf((x + world_size.x * 0.5) / _step.x, 0.0, float(_columns))
	var gz := clampf((z + world_size.y * 0.5) / _step.y, 0.0, float(_rows))
	var ix := mini(int(gx), _columns - 1)
	var iz := mini(int(gz), _rows - 1)
	var u := gx - ix
	var v := gz - iz
	var a := _heights[iz * (_columns + 1) + ix]
	var b := _heights[iz * (_columns + 1) + ix + 1]
	var c := _heights[(iz + 1) * (_columns + 1) + ix]
	var d := _heights[(iz + 1) * (_columns + 1) + ix + 1]
	if u + v <= 1.0:
		return a + (b - a) * u + (c - a) * v
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)


func get_spawn_position() -> Vector3:
	return Vector3(0.0, get_height_at(0.0, 0.0) + 0.25, 0.0)


func get_collectible_position() -> Vector3:
	# All terrain is walkable. Reserve clearance from trunks, shrubs, rocks and fence.
	for attempt in range(500):
		var point := _random_point(3.0)
		if point.length() > 3.0 and _is_open(point, 1.0, 0.5):
			return Vector3(point.x, get_height_at(point.x, point.y) + 1.0, point.y)
	# The start glade is always kept free, even with excessive requested counts.
	return Vector3(2.0, get_height_at(2.0, 0.0) + 1.0, 0.0)


func _build_walkable_points() -> void:
	# Flood-fill terrain vertices from the starting glade. Only connected,
	# gently sloped ground with clearance for the fox can host a letter.
	_reachable_points.clear()
	var width := _columns + 1
	var open := PackedByteArray()
	open.resize(_heights.size())
	open.fill(1)
	for z in range(_rows + 1):
		await _generation_step()
		for x in range(_columns + 1):
			var point := Vector2(x * _step.x, z * _step.y) - world_size * 0.5
			if absf(point.x) > world_size.x * 0.5 - 2.0 or absf(point.y) > world_size.y * 0.5 - 2.0:
				open[z * width + x] = 0
	var max_gradient := tan(deg_to_rad(38.0))
	for z in range(_rows):
		await _generation_step()
		for x in range(_columns):
			var a := z * width + x
			var b := a + 1
			var c := a + width
			var d := c + 1
			var slope_a := Vector2((_heights[b] - _heights[a]) / _step.x, (_heights[c] - _heights[a]) / _step.y).length()
			var slope_b := Vector2((_heights[d] - _heights[c]) / _step.x, (_heights[d] - _heights[b]) / _step.y).length()
			if maxf(slope_a, slope_b) > max_gradient:
				for index in [a, b, c, d]:
					open[index] = 0
	for obstacle in _obstacles:
		await _generation_step()
		# This inflation protects the whole straight edge between neighbouring
		# vertices, not just its endpoints, even with a coarser terrain grid.
		var radius := sqrt(pow(obstacle.z + 0.65, 2) + pow(maxf(_step.x, _step.y) * 0.5, 2))
		var center := Vector2(obstacle.x, obstacle.y) + world_size * 0.5
		var min_x := maxi(0, floori((center.x - radius) / _step.x))
		var max_x := mini(_columns, ceili((center.x + radius) / _step.x))
		var min_z := maxi(0, floori((center.y - radius) / _step.y))
		var max_z := mini(_rows, ceili((center.y + radius) / _step.y))
		for z in range(min_z, max_z + 1):
			for x in range(min_x, max_x + 1):
				if Vector2(x * _step.x, z * _step.y).distance_to(center) < radius:
					open[z * width + x] = 0
	var start_x := clampi(roundi(_columns * 0.5), 1, _columns - 1)
	var start_z := clampi(roundi(_rows * 0.5), 1, _rows - 1)
	var start := start_z * width + start_x
	if open[start] == 0:
		push_error("The starting glade is blocked; increase its radius or terrain detail.")
		return
	var queue := PackedInt32Array([start])
	open[start] = 0
	var cursor := 0
	while cursor < queue.size():
		if cursor % 128 == 0: await _generation_step()
		var index := queue[cursor]
		cursor += 1
		var x := index % width
		var z := index / width
		_reachable_points.append(Vector3(x * _step.x - world_size.x * 0.5, _heights[index] + 1.0, z * _step.y - world_size.y * 0.5))
		for offset in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			var nx: int = x + offset.x
			var nz: int = z + offset.y
			if nx < 0 or nx > _columns or nz < 0 or nz > _rows:
				continue
			var neighbour := nz * width + nx
			if open[neighbour] == 1:
				open[neighbour] = 0
				queue.append(neighbour)


func get_letter_positions(count: int, avoid_position: Vector3, max_radius: float = 0.0, min_radius: float = -1.0) -> Array[Vector3]:
	if count <= 0:
		return []
	var positions: Array[Vector3] = []
	var minimum := maxf(2.5, max_radius * 0.15 if min_radius < 0.0 else min_radius)
	# Relax letter spacing in crowded corners, retaining the requested annulus.
	for settings in [Vector2(max_radius, 3.5), Vector2(max_radius, 2.2), Vector2(max_radius, 1.5)]:
		var search_radius: float = settings.x
		var spacing: float = settings.y
		# Lazy Fisher-Yates: stop as soon as ten valid positions are found.
		# Do not copy/shuffle the entire map after each collected letter.
		var swaps: Dictionary = {}
		for i in range(_reachable_points.size()):
			var j := _rng.randi_range(i, _reachable_points.size() - 1)
			var index: int = swaps.get(j, j)
			swaps[j] = swaps.get(i, i)
			var point := _reachable_points[index]
			var distance := Vector2(point.x - avoid_position.x, point.z - avoid_position.z).length()
			if distance < minimum or (search_radius > 0.0 and distance > search_radius):
				continue
			if not _is_open(Vector2(point.x, point.z), 0.8, 0.25):
				continue
			var separate := true
			for previous in positions:
				if Vector2(point.x - previous.x, point.z - previous.z).length() < spacing:
					separate = false
					break
			if separate:
				positions.append(point)
				if positions.size() == count:
					return positions
	push_error("Not enough reachable space for %d letters; found %d." % [count, positions.size()])
	return positions


func _build_scent_obstacle_bins() -> void:
	_scent_obstacle_bins.clear()
	for obstacle in _obstacles:
		var cell := Vector2i((Vector2(obstacle.x, obstacle.y) / 4.0).floor())
		if not _scent_obstacle_bins.has(cell):
			_scent_obstacle_bins[cell] = []
		_scent_obstacle_bins[cell].append(obstacle)


func _scent_is_open(point: Vector2, clearance: float = 0.32) -> bool:
	var cell := Vector2i((point / 4.0).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			var key := cell + Vector2i(x, y)
			if not _scent_obstacle_bins.has(key):
				continue
			for obstacle: Vector3 in _scent_obstacle_bins[key]:
				if point.distance_squared_to(Vector2(obstacle.x, obstacle.y)) < pow(obstacle.z + clearance, 2):
					return false
	return true


func is_scent_segment_open(from: Vector2, to: Vector2, clearance: float = 0.32) -> bool:
	var count := maxi(1, ceili(from.distance_to(to) / 0.2))
	var previous_height := get_height_at(from.x, from.y)
	for i in range(1, count + 1):
		var at := from.lerp(to, float(i) / count)
		if absf(at.x) > world_size.x * 0.5 - 0.7 or absf(at.y) > world_size.y * 0.5 - 0.7 or not _scent_is_open(at, clearance):
			return false
		var height := get_height_at(at.x, at.y)
		if absf(height - previous_height) > from.distance_to(to) / count * 0.8 + 0.015:
			return false
		previous_height = height
	return true


func get_sniff_circle(origin: Vector3, yaw: float, radius: float = 0.9, letters: PackedVector3Array = PackedVector3Array()) -> PackedVector3Array:
	var start := Vector2(origin.x, origin.z)
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	# Try both directions before reducing the circle; never push through an object.
	for scale_factor in [1.0, 0.75, 0.5]:
		for direction in [1.0, -1.0]:
			var path := PackedVector3Array()
			var previous := start
			for i in range(49):
				var angle := TAU * i / 48.0
				var at: Vector2 = start + (right * direction * (1.0 - cos(angle)) + forward * sin(angle)) * clampf(radius, 0.45, 1.5) * scale_factor
				var safe := is_scent_segment_open(previous, at, 0.6)
				for letter in letters:
					if at.distance_to(Vector2(letter.x, letter.z)) < 1.35:
						safe = false
						break
				if not safe:
					break
				path.append(Vector3(at.x, get_height_at(at.x, at.y), at.y))
				previous = at
			if path.size() == 49:
				return path
	return PackedVector3Array()


func create_scent_job(origin: Vector3, target: Vector3, other_letters: PackedVector3Array = PackedVector3Array(), fraction: float = 0.8, width: float = 0.85) -> RefCounted:
	var job = preload("res://scripts/world/scent_route_job.gd").new()
	job.world_size = world_size
	job.step = _step
	job.columns = _columns
	job.rows = _rows
	job.heights = _heights.duplicate()
	job.reachable = PackedVector3Array(_reachable_points)
	job.obstacle_bins = _scent_obstacle_bins.duplicate(true)
	job.origin = origin
	job.target = target
	job.other_letters = other_letters.duplicate()
	job.fraction = fraction
	job.width = width
	job.seed_value = _rng.randi()
	return job


func get_scent_path(origin: Vector3, target: Vector3, other_letters: PackedVector3Array = PackedVector3Array(), fraction: float = 0.8, width: float = 0.85) -> PackedVector3Array:
	# Synchronous entry for offline tools; gameplay computes the same job on a worker.
	var job = create_scent_job(origin, target, other_letters, fraction, width)
	job.compute()
	return job.points


func _create_terrain() -> void:
	_columns = maxi(2, ceili(world_size.x / maxf(terrain_cell_size, 0.5)))
	_rows = maxi(2, ceili(world_size.y / maxf(terrain_cell_size, 0.5)))
	_step = world_size / Vector2(_columns, _rows)
	_heights.resize((_columns + 1) * (_rows + 1))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(_rows + 1):
		await _generation_step()
		for x in range(_columns + 1):
			var px := x * _step.x - world_size.x * 0.5
			var pz := z * _step.y - world_size.y * 0.5
			var height := _height_function(px, pz)
			_heights[z * (_columns + 1) + x] = height
			var blend := clampf((_detail_noise.get_noise_2d(px, pz) + 1.0) * 0.5, 0.0, 1.0)
			var color := Color("54ad57").lerp(Color("a5d85c"), blend)
			# A lighter, winding meadow path through the glade.
			var path_distance := absf(px - sin(pz * 0.08) * 4.0)
			color = color.lerp(Color("dfce81"), (1.0 - smoothstep(1.2, 2.6, path_distance)) * 0.6)
			if LOCATIONS.is_forest(location_id): color = Color(1, 1, 1, (1.0 - smoothstep(1.0, 2.6, path_distance)) * 0.95)
			if location_id == "tropical_forest":
				var bank := 1.0-smoothstep(RIVER.half_width(self),RIVER.half_width(self)+3.0,absf(px-RIVER.center_x(self,pz)))
				color = Color(1,1,1,maxf(color.a,bank*0.90))
			surface.set_color(color)
			surface.add_vertex(Vector3(px, height, pz))
	for z in range(_rows):
		await _generation_step()
		for x in range(_columns):
			var a := z * (_columns + 1) + x
			var b := a + 1
			var c := a + _columns + 1
			var d := c + 1
			for index in [a, b, c, b, d, c]:
				surface.add_index(index)
	surface.generate_normals()
	var mesh := surface.commit()
	var material := _material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	var ground := MeshInstance3D.new()
	ground.name = "MeadowTerrain"
	ground.mesh = mesh
	ground.material_override = NIGHT.floor_material() if location_id == "night_forest" else TROPICAL.floor_material() if location_id == "tropical_forest" else WOODLAND.floor_material() if location_id == "pine_woodland" else material
	add_child(ground)
	_terrain_body = StaticBody3D.new()
	_terrain_body.name = "TerrainCollision"
	add_child(_terrain_body)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	_terrain_body.add_child(collision)


func _random_point(margin: float) -> Vector2:
	return Vector2(
		_rng.randf_range(-world_size.x * 0.5 + margin, world_size.x * 0.5 - margin),
		_rng.randf_range(-world_size.y * 0.5 + margin, world_size.y * 0.5 - margin))


func _is_open(point: Vector2, radius: float, gap: float) -> bool:
	if location_id == "tropical_forest" and not RIVER.is_dry(self,point,radius+gap+0.4): return false
	if generating:
		# Index centres, then expand the query by the largest registered radius.
		# Keep the original exact distance predicate so seeded layouts do not change.
		var extent := radius + gap + _placement_max_radius
		var low := Vector2i(((point - Vector2.ONE * extent) / PLACEMENT_CELL_SIZE).floor())
		var high := Vector2i(((point + Vector2.ONE * extent) / PLACEMENT_CELL_SIZE).floor())
		for z in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				for obstacle: Vector3 in _placement_bins.get(Vector2i(x, z), []):
					if point.distance_to(Vector2(obstacle.x, obstacle.y)) < radius + obstacle.z + gap: return false
		return true
	for obstacle in _obstacles:
		if point.distance_to(Vector2(obstacle.x, obstacle.y)) < radius + obstacle.z + gap:
			return false
	return true


func _find_obstacle_position(radius: float) -> Vector3:
	for attempt in range(250):
		var point := _random_point(3.0)
		if point.length() < start_clearing_radius + radius:
			continue
		# Keep the winding central path open along the full length of the location.
		if absf(point.x - sin(point.y * 0.08) * 4.0) < 2.0 + radius:
			continue
		if _is_open(point, radius, maxf(obstacle_gap, 1.5)):
			var obstacle := Vector3(point.x, point.y, radius)
			_obstacles.append(obstacle)
			var cell := Vector2i((point / PLACEMENT_CELL_SIZE).floor())
			if not _placement_bins.has(cell): _placement_bins[cell] = []
			_placement_bins[cell].append(obstacle)
			_placement_max_radius = maxf(_placement_max_radius, radius)
			return Vector3(point.x, get_height_at(point.x, point.y), point.y)
	return Vector3(INF, INF, INF)


func _record_count(kind: String, actual: int, requested: int) -> void:
	placed_counts[kind] = actual
	if actual < requested:
		push_warning("%s: placed %d of %d; remaining space is reserved for walking." % [kind, actual, requested])


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


func _sphere() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 10
	mesh.rings = 4
	return mesh


func _rock_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	var ring_y: Array = [-0.48, -0.32, -0.04, 0.36, 0.72]
	var ring_radius: Array = [0.48, 0.82, 0.96, 0.72, 0.38]
	var segments := 9
	for j in range(ring_y.size()):
		var ring := PackedVector3Array()
		for i in range(segments):
			var angle := i * TAU / segments
			var noise := 0.82 + sin(i * 2.37 + j * 1.91) * 0.09 + cos(i * 1.13 - j) * 0.07
			ring.append(Vector3(cos(angle) * ring_radius[j] * noise,
				ring_y[j] + sin(i * 1.71 + j) * 0.025,
				sin(angle) * ring_radius[j] * (0.88 + cos(i * 1.31 + j) * 0.07)))
		rings.append(ring)
	for j in range(ring_y.size() - 1):
		for i in range(segments):
			var n := (i + 1) % segments
			surface.set_color(Color.WHITE)
			surface.add_vertex(rings[j][i])
			surface.add_vertex(rings[j + 1][i])
			surface.add_vertex(rings[j][n])
			surface.add_vertex(rings[j][n])
			surface.add_vertex(rings[j + 1][i])
			surface.add_vertex(rings[j + 1][n])
	var top := Vector3(0.02, 0.92, -0.03)
	for i in range(segments):
		var n := (i + 1) % segments
		surface.add_vertex(rings[4][i])
		surface.add_vertex(top)
		surface.add_vertex(rings[4][n])
	surface.generate_normals()
	return surface.commit()


func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	return mesh


func _batch(key: String, mesh: Mesh, material: Material) -> void:
	_batches[key] = {"mesh": mesh, "material": material, "transforms": [], "colors": []}


func _instance(key: String, at: Vector3, size: Vector3, color: Color, yaw: float = 0.0) -> void:
	var transform := Transform3D(Basis(Vector3.UP, yaw).scaled(size), at)
	_batches[key]["transforms"].append(transform)
	_batches[key]["colors"].append(color)


func _flush_batches() -> void:
	if location_id == "night_forest":
		await NIGHT.flush_batches(self)
		return
	if location_id == "tropical_forest":
		await TROPICAL.flush_batches(self)
		return
	if location_id == "pine_woodland":
		await WOODLAND.flush_batches(self)
		return
	await preload("res://scripts/world/meadow_rendering.gd").flush(self)


func _flush_batch(key: String, batch: Dictionary) -> void:
	if batch["material"] is StandardMaterial3D: batch["material"].vertex_color_use_as_albedo = true
	var transforms: Array = batch["transforms"]
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = batch["mesh"]
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		if i % 64 == 0: await _generation_step()
		multimesh.set_instance_transform(i, transforms[i])
		multimesh.set_instance_color(i, batch["colors"][i])
	var node := MultiMeshInstance3D.new()
	node.name = key
	node.multimesh = multimesh
	node.material_override = batch["material"]
	if key in ["Grass", "FlowerStems", "FlowerPetals", "FlowerCenters"] or key.begins_with("grassVariant") or key.begins_with("flowersVariant"):
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _add_round_collision(at: Vector3, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = at + Vector3(0.0, height * 0.5 - 0.15, 0.0)
	_terrain_body.add_child(collision)


func _variant_batches(kind: String) -> void:
	variant_counts[kind] = [0, 0, 0, 0]
	for index in range(1, 4):
		await _generation_step()
		var material := _material(Color.WHITE)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED if kind in ["grass", "bushes", "flowers"] else BaseMaterial3D.CULL_BACK
		_batch("%sVariant%d" % [kind, index], VARIANTS.mesh(kind, index), material)


func _choose_variant(kind: String) -> int:
	var index := _variant_rng.randi_range(0, 3)
	variant_counts[kind][index] += 1
	return index


func _variant_instance(kind: String, index: int, at: Vector3, scale_value: Vector3, yaw: float) -> void:
	_instance("%sVariant%d" % [kind, index], at, scale_value, Color.WHITE, yaw)


func _discard_variant_source(key: String, count: int) -> void:
	var batch: Dictionary = _batches[key]
	batch.transforms.resize(batch.transforms.size() - count)
	batch.colors.resize(batch.colors.size() - count)


func _create_trees() -> void:
	await _variant_batches("trees")
	_batch("TreeTrunks", _cylinder(0.19, 0.3, 3.0), _material(Color.WHITE))
	_batch("TreeCrowns", _sphere(), _material(Color.WHITE))
	var palette := [Color("48c79a"), Color("87ce59"), Color("a18ae2"), Color("e28ebd")]
	var actual := 0
	for i in range(maxi(tree_count, 0)):
		if i % 16 == 0: await _generation_step()
		var scale_factor := _rng.randf_range(0.85, 1.3)
		var at := _find_obstacle_position(0.32 * scale_factor)
		if not at.is_finite():
			break
		_instance("TreeTrunks", at + Vector3.UP * 1.4 * scale_factor,
			Vector3.ONE * scale_factor, Color("a27b56"))
		var tint: Color = palette[_rng.randi_range(0, palette.size() - 1)]
		for offset in [Vector3(-0.7, 3.1, 0.0), Vector3(0.7, 3.5, 0.2), Vector3(0.0, 4.2, -0.1)]:
			_instance("TreeCrowns", at + offset * scale_factor,
				Vector3(1.35, 1.2, 1.2) * scale_factor, tint.lightened(_rng.randf_range(0.0, 0.12)))
		var variant := _choose_variant("trees")
		if variant > 0:
			_discard_variant_source("TreeCrowns", 3)
			_variant_instance("trees", variant, at, Vector3.ONE * scale_factor, _variant_rng.randf_range(0, TAU))
		_add_round_collision(at, 0.32 * scale_factor, 2.9 * scale_factor)
		actual += 1
	_record_count("trees", actual, tree_count)


func _create_bushes() -> void:
	await _variant_batches("bushes")
	_batch("BushLeaves", _sphere(), _material(Color.WHITE))
	_batch("BushBerries", _sphere(), _material(Color.WHITE))
	var actual := 0
	for i in range(maxi(bush_count, 0)):
		if i % 16 == 0: await _generation_step()
		var scale_factor := _rng.randf_range(0.65, 1.0)
		var at := _find_obstacle_position(0.75 * scale_factor)
		if not at.is_finite():
			break
		for offset in [Vector3(-0.3, 0.45, 0.0), Vector3(0.3, 0.5, 0.1), Vector3(0.0, 0.75, 0.0)]:
			_instance("BushLeaves", at + offset * scale_factor,
				Vector3(0.65, 0.6, 0.6) * scale_factor, Color("339c72").lightened(_rng.randf_range(0.0, 0.15)))
		for berry in range(4):
			var offset := Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.7, 1.1), -0.4)
			_instance("BushBerries", at + offset * scale_factor, Vector3.ONE * 0.065, Color("f26b9f"))
		var variant := _choose_variant("bushes")
		if variant > 0:
			_discard_variant_source("BushLeaves", 3)
			_discard_variant_source("BushBerries", 4)
			_variant_instance("bushes", variant, at, Vector3.ONE * scale_factor, _variant_rng.randf_range(0, TAU))
		_add_round_collision(at, 0.75 * scale_factor, 0.9 * scale_factor)
		actual += 1
	_record_count("bushes", actual, bush_count)


func _create_rocks() -> void:
	await _variant_batches("rocks")
	_batch("Rocks", _rock_mesh(), _material(Color.WHITE))
	var actual := 0
	for i in range(maxi(rock_count, 0)):
		if i % 16 == 0: await _generation_step()
		var radius := _rng.randf_range(0.35, 0.8)
		var at := _find_obstacle_position(radius)
		if not at.is_finite():
			break
		var height := _rng.randf_range(0.45, 0.82)
		_instance("Rocks", at + Vector3.UP * height * 0.08, Vector3(radius, height, radius * 0.82),
			Color("a4b5b2").lightened(_rng.randf_range(0.0, 0.2)), _rng.randf_range(0.0, TAU))
		var variant := _choose_variant("rocks")
		if variant > 0:
			var transform: Transform3D = _batches["Rocks"].transforms.back()
			_discard_variant_source("Rocks", 1)
			_batches["rocksVariant%d" % variant].transforms.append(transform)
			_batches["rocksVariant%d" % variant].colors.append(Color.WHITE)
		_add_round_collision(at, radius, height * 1.35)
		actual += 1
	_record_count("rocks", actual, rock_count)


func _decoration_position() -> Vector3:
	for attempt in range(60):
		var point := _random_point(1.5)
		if LOCATIONS.is_forest(location_id) and absf(point.x - sin(point.y * 0.08) * 4.0) < 1.25: continue
		if _is_open(point, 0.15, 0.05):
			return Vector3(point.x, get_height_at(point.x, point.y) - 0.02, point.y)
	return Vector3(INF, INF, INF)


func _create_grass() -> void:
	await _variant_batches("grass")
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in range(3):
		var basis := Basis(Vector3.UP, blade * PI / 3.0)
		surface.add_vertex(basis * Vector3(-0.13, 0.0, 0.0))
		surface.add_vertex(basis * Vector3(0.08, 0.55, 0.04))
		surface.add_vertex(basis * Vector3(0.13, 0.0, 0.0))
	surface.generate_normals()
	var material := _material(Color.WHITE)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_batch("Grass", surface.commit(), material)
	var actual := 0
	for i in range(maxi(grass_count, 0)):
		if i % 16 == 0: await _generation_step()
		var at := _decoration_position()
		if not at.is_finite():
			continue
		_instance("Grass", at, Vector3.ONE * _rng.randf_range(0.55, 1.15),
			Color("46a451").lerp(Color("a0cb57"), _rng.randf()), _rng.randf_range(0.0, TAU))
		var variant := _choose_variant("grass")
		if variant > 0:
			var transform: Transform3D = _batches["Grass"].transforms.back()
			_discard_variant_source("Grass", 1)
			_batches["grassVariant%d" % variant].transforms.append(transform)
			_batches["grassVariant%d" % variant].colors.append(Color.WHITE)
		actual += 1
	_record_count("grass", actual, grass_count)


func _create_flowers() -> void:
	await _variant_batches("flowers")
	_batch("FlowerStems", _cylinder(0.018, 0.023, 0.4), _material(Color("54885d")))
	_batch("FlowerPetals", _sphere(), _material(Color.WHITE))
	_batch("FlowerCenters", _sphere(), _material(Color("ffe29b")))
	var palette := [Color("ff78b5"), Color("b48aff"), Color("ffdb59"), Color("63d5ee")]
	var actual := 0
	for i in range(maxi(flower_count, 0)):
		if i % 16 == 0: await _generation_step()
		var at := _decoration_position()
		if not at.is_finite():
			continue
		var scale_factor := _rng.randf_range(0.7, 1.3)
		_instance("FlowerStems", at + Vector3.UP * 0.2 * scale_factor, Vector3.ONE * scale_factor, Color.WHITE)
		var tint: Color = palette[_rng.randi_range(0, palette.size() - 1)]
		for petal in range(5):
			var angle := petal * TAU / 5.0
			var offset := Vector3(cos(angle) * 0.12, 0.42, sin(angle) * 0.12) * scale_factor
			_instance("FlowerPetals", at + offset, Vector3(0.12, 0.045, 0.08) * scale_factor, tint, -angle)
		_instance("FlowerCenters", at + Vector3.UP * 0.45 * scale_factor,
			Vector3(0.07, 0.045, 0.07) * scale_factor, Color.WHITE)
		var variant := _choose_variant("flowers")
		if variant > 0:
			_discard_variant_source("FlowerStems", 1)
			_discard_variant_source("FlowerPetals", 5)
			_discard_variant_source("FlowerCenters", 1)
			_variant_instance("flowers", variant, at, Vector3.ONE * scale_factor, _variant_rng.randf_range(0, TAU))
		actual += 1
	_record_count("flowers", actual, flower_count)


func _create_fence() -> void:
	# A visible garden fence marks the edge; tall collision keeps jumps inside.
	_batch("FencePosts", _cylinder(0.09, 0.12, 1.15), _material(Color("786950") if LOCATIONS.is_forest(location_id) else Color("c7ac86")))
	var rail := BoxMesh.new()
	rail.size = Vector3(1.0, 0.12, 0.1)
	_batch("FenceRails", rail, _material(Color("98866a") if LOCATIONS.is_forest(location_id) else Color("dec39a")))
	for side in range(4):
		await _generation_step()
		var along_x := side < 2
		var length := world_size.x if along_x else world_size.y
		var across := world_size.y if along_x else world_size.x
		var sign_value := -1.0 if side % 2 == 0 else 1.0
		var segment_count := ceili(length / 2.5)
		var spacing := length / segment_count
		for i in range(segment_count + 1):
			var t := -length * 0.5 + i * spacing
			var point := Vector2(t, sign_value * across * 0.5) if along_x else Vector2(sign_value * across * 0.5, t)
			var at := Vector3(point.x, get_height_at(point.x, point.y), point.y)
			_instance("FencePosts", at + Vector3.UP * 0.5, Vector3.ONE, Color.WHITE)
			if i < segment_count:
				var next := point + (Vector2(spacing, 0.0) if along_x else Vector2(0.0, spacing))
				var end := Vector3(next.x, get_height_at(next.x, next.y), next.y)
				var direction := end - at
				var x_axis := direction.normalized()
				var z_axis := x_axis.cross(Vector3.UP).normalized()
				var rail_basis := Basis(x_axis, z_axis.cross(x_axis), z_axis).scaled(Vector3(direction.length(), 1.0, 1.0))
				for height in [0.4, 0.85]:
					_batches["FenceRails"]["transforms"].append(Transform3D(rail_basis, (at + end) * 0.5 + Vector3.UP * height))
					_batches["FenceRails"]["colors"].append(Color.WHITE)
		var wall := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(length + 0.5, 30.0, 0.4) if along_x else Vector3(0.4, 30.0, length + 0.5)
		wall.shape = shape
		wall.position = Vector3(0.0, 8.0, sign_value * across * 0.5) if along_x else Vector3(sign_value * across * 0.5, 8.0, 0.0)
		_terrain_body.add_child(wall)
