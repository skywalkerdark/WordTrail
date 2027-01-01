extends RefCounted
## Static colored geometry in spatial tiles: the GPU can reject off-screen plants.
## Logical batches, seeded positions and collisions remain untouched.
const TILE_SIZE := 20.0
const TILES_PER_JOB := 8
const BAKE_JOB = preload("res://scripts/world/meadow_bake_job.gd")
const VARIANTS = preload("res://scripts/world/meadow_variants.gd")

static func flush(world: Node3D) -> void:
	var started := Time.get_ticks_usec()
	var groups := {}
	var data := {}
	var sources := {}
	var materials := {}
	var far_meshes := {}
	for key in world._batches:
		await world._generation_step()
		var batch: Dictionary = world._batches[key]
		if key.begins_with("Fence"):
			await world._flush_batch(key, batch)
			continue
		var plants: bool = key in ["Grass", "FlowerStems", "FlowerPetals", "FlowerCenters"] or key.begins_with("grassVariant") or key.begins_with("flowersVariant")
		var material: StandardMaterial3D = batch.material
		var family := ("plants" if plants else "solid") + str(material.cull_mode)
		if not materials.has(family):
			var shared: StandardMaterial3D = material.duplicate()
			shared.albedo_color = Color.WHITE
			shared.vertex_color_use_as_albedo = true
			materials[family] = shared
		# Source arrays are extracted once, before any worker starts. Jobs receive
		# only immutable numeric data, never Mesh/Material resources or scene nodes.
		var near_mesh: Mesh = batch.mesh
		var distant_mesh: Mesh = far_mesh(key, batch, far_meshes)
		if not sources.has(near_mesh): sources[near_mesh] = near_mesh.surface_get_arrays(0)
		if not sources.has(distant_mesh): sources[distant_mesh] = distant_mesh.surface_get_arrays(0)
		data[key] = {"near": sources[near_mesh], "far": sources[distant_mesh],
			"transforms": batch.transforms.duplicate(), "colors": batch.colors.duplicate(), "albedo": material.albedo_color}
		for i in range(batch.transforms.size()):
			if i % 64 == 0: await world._generation_step()
			var transform: Transform3D = batch.transforms[i]
			var tile := Vector2i(floori(transform.origin.x / TILE_SIZE), floori(transform.origin.z / TILE_SIZE))
			var id := "Meadow_%s_%d_%d" % [family, tile.x, tile.y]
			if not groups.has(id): groups[id] = {"parts": [], "batches": {}, "family": family, "plants": plants}
			groups[id].parts.append({"index": i, "key": key})
			groups[id].batches[key] = groups[id].batches.get(key, 0) + 1
	world.generation_stats["meadow_prepare_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	var ids := groups.keys()
	var tasks := 0
	var worker_usec := 0
	var upload_usec := 0
	for first in range(0, ids.size(), TILES_PER_JOB):
		var job := BAKE_JOB.new()
		job.batches = data
		var end := mini(first + TILES_PER_JOB, ids.size())
		for i in range(first, end): job.tiles.append(groups[ids[i]].parts)
		if world._loading_budget != null:
			var task := WorkerThreadPool.add_task(job.compute)
			tasks += 1
			while not WorkerThreadPool.is_task_completed(task): await world._generation_step(true)
			WorkerThreadPool.wait_for_task_completion(task)
		else:
			# Deterministic synchronous tools use the same numeric path.
			job.compute()
		worker_usec += job.build_usec
		var upload_started := Time.get_ticks_usec()
		for i in range(first, end):
			await world._generation_step()
			var id: String = ids[i]
			var record: Dictionary = groups[id]
			var pair: Array = job.surfaces[i - first]
			var node := MeshInstance3D.new()
			node.name = id
			node.mesh = mesh_from_arrays(pair[0])
			node.material_override = materials[record.family]
			node.set_meta("meadow_instances", record.parts.size())
			node.set_meta("meadow_batches", record.batches)
			if record.plants: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(node)
			await world._generation_step()
			var far_node := MeshInstance3D.new()
			far_node.name = id + "_LOD"
			far_node.mesh = mesh_from_arrays(pair[1])
			far_node.material_override = node.material_override
			far_node.cast_shadow = node.cast_shadow
			far_node.set_meta("meadow_lod", true)
			far_node.set_meta("meadow_lod_instances", record.parts.size())
			world.add_child(far_node)
			configure_pair(node, far_node, world.meadow_detail_distance)
		upload_usec += Time.get_ticks_usec() - upload_started
	world.generation_stats.merge({"meadow_worker_tasks": tasks, "meadow_worker_ms": worker_usec / 1000.0, "meadow_upload_ms": upload_usec / 1000.0})

static func mesh_from_arrays(arrays: Array) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

static func configure_pair(near: MeshInstance3D, far: MeshInstance3D, distance: float) -> void:
	var bounds := near.mesh.get_aabb().merge(far.mesh.get_aabb()).grow(0.1)
	near.custom_aabb = bounds
	far.custom_aabb = bounds
	# Visibility ranges use the AABB centre, not the closest plant. Keep a
	# full-detail buffer around the camera even for the nearest tile corner.
	var threshold := maxf(distance, bounds.size.length() * 0.5 + 10.0)
	near.visibility_range_end = threshold
	far.visibility_range_begin = threshold

static func configure_ranges(world: Node3D) -> void:
	for node in world.get_children():
		if not node.has_meta("meadow_instances"): continue
		var far_node := world.get_node_or_null(String(node.name) + "_LOD")
		if far_node != null: configure_pair(node, far_node, world.meadow_detail_distance)

static func far_mesh(key: String, batch: Dictionary, meshes: Dictionary) -> Mesh:
	if meshes.has(key): return meshes[key]
	var mesh: Mesh = batch.mesh
	if key.contains("Variant"):
		var pieces := key.split("Variant")
		mesh = VARIANTS.mesh(pieces[0], int(pieces[1]), 1)
	elif mesh is SphereMesh:
		var sphere: SphereMesh = mesh.duplicate()
		sphere.radial_segments = 6
		sphere.rings = 2
		mesh = sphere
	elif mesh is CylinderMesh:
		var cylinder: CylinderMesh = mesh.duplicate()
		cylinder.radial_segments = 6
		cylinder.rings = 1
		mesh = cylinder
	# Already minimal blades and irregular legacy rocks retain their silhouette.
	meshes[key] = mesh
	return mesh
