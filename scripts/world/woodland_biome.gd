extends RefCounted
const CATALOG = preload("res://data/locations/location_catalog.gd")
const ASSETS = preload("res://scripts/world/woodland_assets.gd")
const FLOOR_SHADER = preload("res://scripts/world/woodland_ground.gdshader")
const FOLIAGE_SHADER = preload("res://scripts/world/woodland_foliage.gdshader")
const FAR_FOLIAGE_SHADER = preload("res://scripts/world/woodland_foliage_lod.gdshader")
const FLOOR_TEXTURE = preload("res://assets/textures/woodland/forest_floor.png")

static func floor_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FLOOR_SHADER
	material.set_shader_parameter("forest_floor", FLOOR_TEXTURE)
	return material

static func foliage_material(strength: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE_SHADER
	material.set_shader_parameter("sway", strength)
	return material

static func populate(world: Node3D, assets: Script = ASSETS, variants: Dictionary = CATALOG.WOODLAND_VARIANTS, floor_override: Material = null) -> void:
	for kind in variants:
		world.variant_counts[kind] = []
		world.variant_counts[kind].resize(variants[kind].size())
		world.variant_counts[kind].fill(0)
	for variant in range(variants.trees.size()):
		await world._generation_step()
		world._batch("WoodlandTrunk%d" % variant, assets.mesh("trunks", variant), world._material(Color.WHITE))
		world._batch("WoodlandLeaves%d" % variant, assets.mesh("leaves", variant), foliage_material(0.06))
	for kind in ["bushes", "rocks", "grass", "flowers"]:
		await world._generation_step()
		for variant in range(variants[kind].size()):
			await world._generation_step()
			var material: Material = world._material(Color.WHITE) if kind == "rocks" else foliage_material(0.025)
			world._batch("%sVariant%d" % [kind, variant], assets.mesh(kind, variant), material)
	var actual := 0
	for i in range(maxi(world.tree_count, 0)):
		if i % 16 == 0: await world._generation_step()
		var size: float = world._rng.randf_range(0.85, 1.3)
		var at: Vector3 = world._find_obstacle_position(0.34 * size)
		if not at.is_finite(): break
		var variant: int = world._variant_rng.randi_range(0, variants.trees.size() - 1)
		var yaw: float = world._variant_rng.randf_range(0, TAU)
		for prefix in ["WoodlandTrunk", "WoodlandLeaves"]:
			world._instance(prefix + str(variant), at, Vector3.ONE * size, Color.WHITE, yaw)
		world.variant_counts.trees[variant] += 1
		world._add_round_collision(at, 0.34 * size, 3.2 * size)
		actual += 1
	world._record_count("trees", actual, world.tree_count)
	for kind in ["bushes", "rocks", "grass", "flowers"]:
		await world._generation_step()
		actual = 0
		var requested: int = world.get({"bushes": "bush_count", "rocks": "rock_count", "grass": "grass_count", "flowers": "flower_count"}[kind])
		for i in range(maxi(requested, 0)):
			if i % 16 == 0: await world._generation_step()
			var solid: bool = kind in ["bushes", "rocks"]
			var size: float = world._rng.randf_range(0.65, 1.0) if kind == "bushes" else world._rng.randf_range(0.4, 0.85) if kind == "rocks" else world._rng.randf_range(0.65, 1.25)
			var radius: float = size * (0.75 if kind == "bushes" else 1.0)
			var at: Vector3 = world._find_obstacle_position(radius) if solid else world._decoration_position()
			if not at.is_finite(): continue
			var variant: int = world._variant_rng.randi_range(0, variants[kind].size() - 1)
			var scale_value := Vector3.ONE * size
			if kind == "rocks":
				scale_value.y = size * 0.72
				at.y += scale_value.y * 0.08
			world._instance("%sVariant%d" % [kind, variant], at, scale_value, Color.WHITE, world._variant_rng.randf_range(0, TAU))
			world.variant_counts[kind][variant] += 1
			if solid: world._add_round_collision(at - Vector3.UP * (scale_value.y * 0.35 if kind == "rocks" else 0.0), radius, size * (0.88 if kind == "rocks" else 0.9))
			actual += 1
		world._record_count(kind, actual, requested)
	await _background(world,variants,floor_override)

static func _outer_height(world: Node3D, point: Vector2) -> float:
	var boundary := Vector2(clampf(point.x, -world.world_size.x * 0.5, world.world_size.x * 0.5), clampf(point.y, -world.world_size.y * 0.5, world.world_size.y * 0.5))
	var distance := point.distance_to(boundary)
	return world.get_height_at(boundary.x, boundary.y) + smoothstep(0, 45, distance) * (5.0 + sin(point.x * 0.04) * 2 + cos(point.y * 0.05) * 2)

static func _background(world: Node3D, variants: Dictionary, floor_override: Material) -> void:
	# A distant forest beyond the visible boundary, outside the playable collisions.
	var half: Vector2 = world.world_size * 0.5
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in range(4):
		await world._generation_step()
		for a in range(24):
			for r in range(5):
				var points: Array[Vector3] = []
				for corner in [Vector2(a, r), Vector2(a + 1, r), Vector2(a, r + 1), Vector2(a + 1, r + 1)]:
					var t: float = corner.x / 24.0
					var width: float = half.x + corner.y * 10
					var depth: float = half.y + corner.y * 10
					var p := Vector2(lerpf(-width, width, t), -depth) if side == 0 else Vector2(width, lerpf(-depth, depth, t)) if side == 1 else Vector2(lerpf(width, -width, t), depth) if side == 2 else Vector2(-width, lerpf(depth, -depth, t))
					points.append(Vector3(p.x, _outer_height(world, p), p.y))
				for index in [0, 2, 1, 1, 2, 3]:
					surface.set_color(Color(1, 1, 1, 0))
					surface.add_vertex(points[index])
	surface.generate_normals()
	var landscape := MeshInstance3D.new()
	landscape.name = "DistantWoodlandHills"
	landscape.mesh = surface.commit()
	landscape.material_override = floor_material() if floor_override == null else floor_override
	landscape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(landscape)
	for i in range(64):
		var p := Vector2.ZERO
		for attempt in range(40):
			p = Vector2(world._variant_rng.randf_range(-half.x - 45, half.x + 45), world._variant_rng.randf_range(-half.y - 45, half.y + 45))
			if absf(p.x) > half.x + 6 or absf(p.y) > half.y + 6: break
		if absf(p.x) <= half.x + 6 and absf(p.y) <= half.y + 6: p.x = half.x + 12
		var variant: int = world._variant_rng.randi_range(0, variants.trees.size() - 1)
		var size: float = world._variant_rng.randf_range(1.0, 1.5)
		var yaw: float = world._variant_rng.randf_range(0, TAU)
		for prefix in ["WoodlandTrunk", "WoodlandLeaves"]:
			world._instance(prefix + str(variant), Vector3(p.x, _outer_height(world, p), p.y), Vector3.ONE * size, Color.WHITE, yaw)

static func _bake_parts(parts: Array, detail: int, source_arrays: Dictionary, assets: Script = ASSETS, world: Node3D = null) -> ArrayMesh:
	# Transform packed arrays in native code. Repeated SurfaceTool.append_from()
	# expands millions of rich Vertex objects and is slow on old Android CPUs.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	for part in parts:
		if world != null: await world._generation_step()
		var mesh: Mesh = assets.mesh(part.kind, part.variant, detail)
		if not source_arrays.has(mesh): source_arrays[mesh] = mesh.surface_get_arrays(0)
		var source: Array = source_arrays[mesh]
		var transform: Transform3D = part.transform
		vertices.append_array(transform * (source[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		var normal_basis := transform.basis.orthonormalized()
		if part.kind == "rocks": normal_basis = transform.basis.inverse().transposed()
		var transformed_normals := Transform3D(normal_basis, Vector3.ZERO) * (source[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		if part.kind == "rocks":
			for i in range(transformed_normals.size()): transformed_normals[i] = transformed_normals[i].normalized()
		normals.append_array(transformed_normals)
		colors.append_array(source[Mesh.ARRAY_COLOR])
		uv.append_array(source[Mesh.ARRAY_TEX_UV])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if detail > 0:
		var indexed := SurfaceTool.new()
		indexed.create_from(result, 0)
		indexed.index()
		return indexed.commit()
	return result


static func flush_batches(world: Node3D, assets: Script = ASSETS, far_materials: Dictionary = {}) -> void:
	# Static world-space tiles merge species that share a material. Unlike one
	# full-map MultiMesh, they cull off-screen geometry and avoid a draw per species.
	# The logical instance lists stay intact for shadows, counts and save checks.
	var groups := {}
	var source_arrays := {}
	var far_canopy := foliage_material(0.06)
	far_canopy.shader = FAR_FOLIAGE_SHADER
	var far_solid := foliage_material(0.0)
	far_solid.shader = FAR_FOLIAGE_SHADER
	var far_plants := foliage_material(0.025)
	far_plants.shader = FAR_FOLIAGE_SHADER
	var switch_distance: float = world.woodland_detail_distance
	for key in world._batches:
		await world._generation_step()
		if key.begins_with("Fence"):
			await world._flush_batch(key, world._batches[key])
			continue
		var batch: Dictionary = world._batches[key]
		var group := "solid"
		if key.begins_with("WoodlandLeaves"): group = "canopy"
		elif key.begins_with("bushesVariant"): group = "understory"
		elif key.begins_with("grassVariant") or key.begins_with("flowersVariant"): group = "groundcover"
		for i in range(batch.transforms.size()):
			if i % 64 == 0: await world._generation_step()
			var transform: Transform3D = batch.transforms[i]
			var tile := Vector2i(floori(transform.origin.x / 24.0), floori(transform.origin.z / 24.0))
			var id := "%s_%d_%d" % [group, tile.x, tile.y]
			if not groups.has(id):
				groups[id] = {"parts": [], "material": batch.material, "group": group}
			var kind := "trunks" if key.begins_with("WoodlandTrunk") else "rocks" if key.begins_with("rocksVariant") else "leaves" if group == "canopy" else "bushes" if group == "understory" else "grass" if key.begins_with("grassVariant") else "flowers"
			var variant: int = key.trim_prefix("WoodlandLeaves" if group == "canopy" else "WoodlandTrunk" if kind == "trunks" else kind + "Variant").to_int()
			groups[id].parts.append({"kind": kind, "variant": variant, "transform": transform})

	for id in groups:
		await world._generation_step()
		var record: Dictionary = groups[id]
		if record.material is StandardMaterial3D: record.material.vertex_color_use_as_albedo = true
		var node := MeshInstance3D.new()
		node.name = id
		node.mesh = await _bake_parts(record.parts, 0, source_arrays, assets, world)
		node.material_override = record.material
		node.set_meta("woodland_instances", record.parts.size())
		if record.group == "groundcover": node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(node)
		var far_node := MeshInstance3D.new()
		far_node.name = id + "_LOD"
		far_node.mesh = await _bake_parts(record.parts, 1, source_arrays, assets, world)
		far_node.material_override = far_materials.get(record.group, far_canopy if record.group == "canopy" else far_solid if record.group == "solid" else far_plants)
		# Identical bounds make the two visibility thresholds complementary.
		var bounds := node.mesh.get_aabb().grow(0.1)
		node.custom_aabb = bounds
		far_node.custom_aabb = bounds
		node.visibility_range_end = switch_distance
		node.visibility_range_end_margin = 0.0
		far_node.visibility_range_begin = switch_distance
		far_node.visibility_range_begin_margin = 0.0
		far_node.cast_shadow = node.cast_shadow
		world.add_child(far_node)
