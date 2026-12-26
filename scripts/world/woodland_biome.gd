extends RefCounted
const ASSETS = preload("res://scripts/world/woodland_assets.gd")
const FLOOR_SHADER = preload("res://scripts/world/woodland_ground.gdshader")
const FOLIAGE_SHADER = preload("res://scripts/world/woodland_foliage.gdshader")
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

static func populate(world: Node3D) -> void:
	for kind in ["trees", "bushes", "rocks", "grass", "flowers"]:
		world.variant_counts[kind] = [0, 0, 0]
	for variant in range(3):
		var bark = world._material(Color.WHITE)
		world._batch("WoodlandTrunk%d" % variant, ASSETS.mesh("trunks", variant), bark)
		world._batch("WoodlandLeaves%d" % variant, ASSETS.mesh("leaves", variant), foliage_material(0.06))
		for kind in ["bushes", "rocks", "grass", "flowers"]:
			var material: Material = world._material(Color.WHITE) if kind == "rocks" else foliage_material(0.025)
			world._batch("%sVariant%d" % [kind, variant], ASSETS.mesh(kind, variant), material)
	var actual := 0
	for i in range(maxi(world.tree_count, 0)):
		var size: float = world._rng.randf_range(0.85, 1.3)
		var at: Vector3 = world._find_obstacle_position(0.34 * size)
		if not at.is_finite(): break
		var variant: int = world._variant_rng.randi_range(0, 2)
		var yaw: float = world._variant_rng.randf_range(0, TAU)
		for prefix in ["WoodlandTrunk", "WoodlandLeaves"]:
			world._instance(prefix + str(variant), at, Vector3.ONE * size, Color.WHITE, yaw)
		world.variant_counts.trees[variant] += 1
		world._add_round_collision(at, 0.34 * size, 3.2 * size)
		actual += 1
	world._record_count("trees", actual, world.tree_count)
	for kind in ["bushes", "rocks", "grass", "flowers"]:
		actual = 0
		var requested: int = world.get({"bushes": "bush_count", "rocks": "rock_count", "grass": "grass_count", "flowers": "flower_count"}[kind])
		for i in range(maxi(requested, 0)):
			var solid: bool = kind in ["bushes", "rocks"]
			var size: float = world._rng.randf_range(0.65, 1.0) if kind == "bushes" else world._rng.randf_range(0.4, 0.85) if kind == "rocks" else world._rng.randf_range(0.65, 1.25)
			var radius: float = size * (0.75 if kind == "bushes" else 1.0)
			var at: Vector3 = world._find_obstacle_position(radius) if solid else world._decoration_position()
			if not at.is_finite(): continue
			var variant: int = world._variant_rng.randi_range(0, 2)
			var scale_value := Vector3.ONE * size
			if kind == "rocks":
				scale_value.y = size * 0.65
				at.y += scale_value.y * 0.35
			world._instance("%sVariant%d" % [kind, variant], at, scale_value, Color.WHITE, world._variant_rng.randf_range(0, TAU))
			world.variant_counts[kind][variant] += 1
			if solid: world._add_round_collision(at - Vector3.UP * (scale_value.y * 0.35 if kind == "rocks" else 0.0), radius, size * (0.88 if kind == "rocks" else 0.9))
			actual += 1
		world._record_count(kind, actual, requested)
	_background(world)

static func _outer_height(world: Node3D, point: Vector2) -> float:
	var boundary := Vector2(clampf(point.x, -world.world_size.x * 0.5, world.world_size.x * 0.5), clampf(point.y, -world.world_size.y * 0.5, world.world_size.y * 0.5))
	var distance := point.distance_to(boundary)
	return world.get_height_at(boundary.x, boundary.y) + smoothstep(0, 45, distance) * (5.0 + sin(point.x * 0.04) * 2 + cos(point.y * 0.05) * 2)

static func _background(world: Node3D) -> void:
	# A distant forest beyond the visible boundary, outside the playable collisions.
	var half: Vector2 = world.world_size * 0.5
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in range(4):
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
	landscape.material_override = floor_material()
	landscape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(landscape)
	for i in range(64):
		var p := Vector2.ZERO
		for attempt in range(40):
			p = Vector2(world._variant_rng.randf_range(-half.x - 45, half.x + 45), world._variant_rng.randf_range(-half.y - 45, half.y + 45))
			if absf(p.x) > half.x + 6 or absf(p.y) > half.y + 6: break
		if absf(p.x) <= half.x + 6 and absf(p.y) <= half.y + 6: p.x = half.x + 12
		var variant: int = world._variant_rng.randi_range(0, 2)
		var size: float = world._variant_rng.randf_range(1.0, 1.5)
		var yaw: float = world._variant_rng.randf_range(0, TAU)
		for prefix in ["WoodlandTrunk", "WoodlandLeaves"]:
			world._instance(prefix + str(variant), Vector3(p.x, _outer_height(world, p), p.y), Vector3.ONE * size, Color.WHITE, yaw)