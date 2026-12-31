extends RefCounted
## Static colored geometry in spatial tiles: the GPU can reject off-screen plants.
## Logical batches, seeded positions and collisions remain untouched.
const TILE_SIZE := 20.0
const VARIANTS = preload("res://scripts/world/meadow_variants.gd")

static func flush(world: Node3D) -> void:
	var groups := {}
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
		for i in range(batch.transforms.size()):
			if i % 64 == 0: await world._generation_step()
			var transform: Transform3D = batch.transforms[i]
			var tile := Vector2i(floori(transform.origin.x / TILE_SIZE), floori(transform.origin.z / TILE_SIZE))
			var id := "Meadow_%s_%d_%d" % [family, tile.x, tile.y]
			if not groups.has(id): groups[id] = {"parts": [], "batches": {}, "family": family, "plants": plants}
			groups[id].parts.append({"batch": batch, "index": i, "key": key})
			groups[id].batches[key] = groups[id].batches.get(key, 0) + 1
	for id in groups:
		await world._generation_step()
		var record: Dictionary = groups[id]
		var node := MeshInstance3D.new()
		node.name = id
		node.mesh = await bake(record.parts, sources, world)
		node.material_override = materials[record.family]
		node.set_meta("meadow_instances", record.parts.size())
		node.set_meta("meadow_batches", record.batches)
		if record.plants: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(node)
		var far_node := MeshInstance3D.new()
		far_node.name = id + "_LOD"
		far_node.mesh = await bake(record.parts, sources, world, far_meshes, true)
		far_node.material_override = node.material_override
		far_node.cast_shadow = node.cast_shadow
		far_node.set_meta("meadow_lod", true)
		far_node.set_meta("meadow_lod_instances", record.parts.size())
		world.add_child(far_node)
		configure_pair(node, far_node, world.meadow_detail_distance)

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

static func bake(parts: Array, sources: Dictionary, world: Node3D, meshes: Dictionary = {}, low_detail: bool = false) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for part in parts:
		await world._generation_step()
		var batch: Dictionary = part.batch
		var mesh: Mesh = far_mesh(part.key, batch, meshes) if low_detail else batch.mesh
		if not sources.has(mesh): sources[mesh] = mesh.surface_get_arrays(0)
		var source: Array = sources[mesh]
		var transform: Transform3D = batch.transforms[part.index]
		var offset := vertices.size()
		var source_vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		vertices.append_array(transform * source_vertices)
		var uniform := transform.basis.is_conformal()
		var normal_basis := transform.basis.orthonormalized() if uniform else transform.basis.inverse().transposed()
		var transformed := Transform3D(normal_basis, Vector3.ZERO) * (source[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		if not uniform:
			for i in range(transformed.size()): transformed[i] = transformed[i].normalized()
		normals.append_array(transformed)
		var tint: Color = batch.colors[part.index] * batch.material.albedo_color
		var tinted := PackedColorArray()
		tinted.resize(source_vertices.size())
		if source[Mesh.ARRAY_COLOR] != null and not source[Mesh.ARRAY_COLOR].is_empty():
			if tint == Color.WHITE: tinted = source[Mesh.ARRAY_COLOR]
			else:
				for i in range(tinted.size()): tinted[i] = source[Mesh.ARRAY_COLOR][i] * tint
		else: tinted.fill(tint)
		colors.append_array(tinted)
		var shifted := PackedInt32Array()
		if source[Mesh.ARRAY_INDEX] != null and not source[Mesh.ARRAY_INDEX].is_empty():
			shifted = source[Mesh.ARRAY_INDEX].duplicate()
			for i in range(shifted.size()): shifted[i] += offset
		else:
			shifted.resize(source_vertices.size())
			for i in range(shifted.size()): shifted[i] = offset + i
		indices.append_array(shifted)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
