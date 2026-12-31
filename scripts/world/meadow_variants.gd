extends RefCounted
## Authored meadow silhouettes, shared as batched meshes. No per-plant nodes.
## Index zero is the original model in world_generator; indices 1–3 add variety.
static var _cache: Dictionary = {}
var _surface: SurfaceTool
var _detail := 0


static func mesh(kind: String, index: int, detail: int = 0) -> Mesh:
	var key := "%s_%d_%d" % [kind, index, detail]
	if not _cache.has(key):
		var author = load("res://scripts/world/meadow_variants.gd").new()
		_cache[key] = author._build(kind, index, detail)
	return _cache[key]


func _add(mesh_value: Mesh, at: Vector3, scale_value: Vector3, tint: Color, rotation: Vector3 = Vector3.ZERO) -> void:
	var arrays := mesh_value.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var transform := Transform3D(Basis.from_euler(rotation).scaled(scale_value), at)
	var normal_basis := transform.basis.inverse().transposed()
	for i in range(indices.size() if not indices.is_empty() else vertices.size()):
		var j: int = indices[i] if not indices.is_empty() else i
		_surface.set_color(tint)
		_surface.set_normal((normal_basis * normals[j]).normalized())
		_surface.add_vertex(transform * vertices[j])


func _ball(at: Vector3, scale_value: Vector3, tint: Color) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1
	sphere.height = 2
	sphere.radial_segments = 6 if _detail else 10
	sphere.rings = 2 if _detail else 5
	_add(sphere, at, scale_value, tint)


func _cone(at: Vector3, radius: float, height: float, tint: Color, top: float = 0.0) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = top
	cone.bottom_radius = radius
	cone.height = height
	cone.radial_segments = 6 if _detail else 10
	if _detail: cone.rings = 1
	_add(cone, at, Vector3.ONE, tint)


func _blade(at: Vector3, yaw: float, height: float, width: float, bend: float, tint: Color) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var left := at + basis * Vector3(-width, 0, 0)
	var right := at + basis * Vector3(width, 0, 0)
	var middle_left := at + basis * Vector3(-width * 0.5, height * 0.6, bend * 0.3)
	var middle_right := at + basis * Vector3(width * 0.5, height * 0.6, bend * 0.3)
	var tip := at + basis * Vector3(0, height, bend)
	var points := [left, tip, right] if _detail else [left, middle_left, right, right, middle_left, middle_right, middle_left, tip, middle_right]
	for point in points:
		_surface.set_color(tint)
		_surface.set_normal(basis * Vector3.BACK)
		_surface.add_vertex(point)


func _build(kind: String, index: int, detail: int = 0) -> Mesh:
	_detail = detail
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"trees": _tree(index)
		"bushes": _bush(index)
		"rocks": _rock(index)
		"grass": _grass(index)
		"flowers": _flower(index)
	return _surface.commit()


func _tree(index: int) -> void:
	match index:
		1: # Three gently rounded conifer skirts.
			for layer in range(3):
				_cone(Vector3(0, 2.65 + layer * 0.85, 0), 1.55 - layer * 0.32, 2.0 - layer * 0.2, Color("61b784").lightened(layer * 0.05), 0.12)
		2: # Tall birch-like oval, with a light tip and small side boughs.
			_ball(Vector3(0, 3.65, 0), Vector3(1.1, 1.85, 1.0), Color("a0d26b"))
			_ball(Vector3(-0.65, 3.0, 0.2), Vector3(0.8, 1.15, 0.75), Color("79c693"))
			_ball(Vector3(0.55, 4.4, 0), Vector3(0.75, 1.0, 0.7), Color("c4db80"))
		3: # A broad flowering tree, with five asymmetric boughs.
			for i in range(5):
				var a := i * TAU / 5.0
				var at := Vector3(cos(a) * 0.8, 3.35 + sin(a * 2) * 0.3, sin(a) * 0.75)
				_ball(at, Vector3(1.05, 1.0, 1.0), Color("df9aba").lightened(i * 0.025))
			_ball(Vector3(0, 4.25, 0), Vector3(1.2, 0.95, 1.1), Color("efbdcc"))


func _bush(index: int) -> void:
	match index:
		1: # Flat, wide blueberry bush.
			for i in range(5):
				var a := i * TAU / 5
				_ball(Vector3(cos(a) * 0.30, 0.37, sin(a) * 0.30), Vector3(0.44, 0.36, 0.43), Color("72bd87"))
				_ball(Vector3(cos(a) * 0.54, 0.57, sin(a) * 0.54), Vector3.ONE * 0.065, Color("7887d6"))
		2: # Compact upright hydrangea.
			_ball(Vector3(0, 0.5, 0), Vector3(0.64, 0.5, 0.64), Color("5fba8b"))
			for i in range(5):
				var a := i * TAU / 5
				_ball(Vector3(cos(a) * 0.40, 0.81, sin(a) * 0.40), Vector3(0.23, 0.22, 0.23), Color("b5a4e7").lightened(i * 0.035))
		3: # Tall, broad leaves distinguish this solid shrub from walk-through grass.
			for i in range(9):
				_blade(Vector3.ZERO, i * TAU / 9, 1.35 + sin(i) * 0.15, 0.19, 0.65, Color("4caf7e").lightened((i % 3) * 0.08))


func _rock(index: int) -> void:
	var stone := SphereMesh.new()
	stone.radius = 1
	stone.height = 2
	stone.radial_segments = 6 if _detail else 8 + index
	stone.rings = 2 if _detail else 5
	var arrays := stone.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in range(vertices.size()):
		var p := vertices[i]
		var variation := 0.82 + sin(p.x * 7 + p.z * 5 + index) * 0.10
		p.x *= variation
		p.z *= variation
		p.y = lerpf(-0.46, 0.78, clampf((p.y + 1.0) / 2.0, 0.0, 1.0))
		p.x += sin(p.y * 4.0 + index) * 0.055
		p.z += cos(p.y * 3.0 + index) * 0.055
		vertices[i] = p
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var rough := ArrayMesh.new()
	rough.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var scale_value := Vector3(0.85, 0.85, 0.80) if index == 1 else Vector3(1, 0.5, 0.85) if index == 2 else Vector3(0.75, 1.0, 0.7)
	_add(rough, Vector3.ZERO, scale_value, Color("9baeb4") if index == 1 else Color("b6b39e") if index == 2 else Color("a8a4bc"))
	# A moss patch follows the upper surface and is part of the same draw call.
	if index == 2: _ball(Vector3(0, 0.39, 0), Vector3(0.6, 0.07, 0.45), Color("82ad62"))


func _grass(index: int) -> void:
	for i in range(5 if index == 1 else 7 if index == 2 else 4):
		var a := i * 2.399
		var h := (0.35 if index == 1 else 0.65 if index == 2 else 0.48) + sin(i * 3) * 0.08
		_blade(Vector3(cos(a), 0, sin(a)) * 0.055, a, h, 0.035 if index == 2 else 0.065, 0.25 if index == 1 else 0.10, Color("82c866").lightened((i % 3) * 0.05))


func _flower(index: int) -> void:
	_cone(Vector3(0, 0.22, 0), 0.018, 0.44, Color("57965c"), 0.012)
	_blade(Vector3(0, 0.12, 0), 0.4, 0.20, 0.06, 0.20, Color("78ba69"))
	if index == 1: # White daisies.
		for i in range(9):
			var a := i * TAU / 9
			_ball(Vector3(cos(a) * 0.13, 0.45, sin(a) * 0.13), Vector3(0.095, 0.025, 0.075), Color("fff5d9"))
		_ball(Vector3(0, 0.48, 0), Vector3(0.085, 0.05, 0.085), Color("ffca54"))
	elif index == 2: # Blue bell cups.
		for i in range(3):
			var a := i * TAU / 3
			_cone(Vector3(cos(a) * 0.10, 0.43 + i * 0.045, sin(a) * 0.1), 0.095, 0.14, Color("91b2ee"), 0.045)
	else: # A small lavender spike.
		for i in range(6):
			var a := i * 2.4
			_ball(Vector3(cos(a) * 0.055, 0.33 + i * 0.055, sin(a) * 0.055), Vector3(0.055, 0.055, 0.055), Color("c48ee0").lightened(i * 0.025))
