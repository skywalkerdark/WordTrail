extends Node3D
## Two merged billboard batches, driven by one pause-safe shader clock.
const GLOW = preload("res://scripts/world/night_glow.gdshader")
const FIREFLY_COUNT := 96
var _clock := 0.0
var _materials: Array[ShaderMaterial] = []

func _ready() -> void:
	# Packed menu scenes already contain their billboard batches. Each instance
	# owns its animation parameters, rather than mutating a cached shared material.
	if not _materials.is_empty(): return
	for child in get_children():
		if child is MeshInstance3D and child.material_override is ShaderMaterial:
			var material: ShaderMaterial = child.material_override.duplicate()
			child.material_override = material
			_materials.append(material)


func create(world: Node3D) -> void:
	name = "NightAmbience"
	var rng := RandomNumberGenerator.new()
	rng.seed = world.active_seed ^ 0x4E494748
	var points: Array[Vector3] = []
	var colors: Array[Color] = []
	for i in range(FIREFLY_COUNT):
		var z := rng.randf_range(-world.world_size.y*0.5+2, world.world_size.y*0.5-2)
		var x := rng.randf_range(-world.world_size.x*0.5+2, world.world_size.x*0.5-2)
		if i < FIREFLY_COUNT/2:
			x = clampf(sin(z*0.08)*4.0 + rng.randf_range(-6.0, 6.0), -world.world_size.x*0.5+2, world.world_size.x*0.5-2)
		points.append(Vector3(x, world.get_height_at(x,z)+rng.randf_range(0.65,1.9), z))
		colors.append(Color(1.0,0.78,0.22,0.85))
	_cloud("Fireflies", points, colors, 0.24, true)
	points.clear()
	colors.clear()
	for variant in range(5):
		for transform: Transform3D in world._batches["flowersVariant%d" % variant].transforms:
			var height := 0.30 if variant in [2,3] else 0.45
			points.append(transform.origin + Vector3.UP*height*transform.basis.get_scale().y)
			colors.append(Color(0.65,0.40,1,0.38) if variant == 2 else Color(0.30,0.75,1,0.34))
	_cloud("PlantHalos", points, colors, 0.75, false)

func _cloud(label: String, points: Array[Vector3], colors: Array[Color], diameter: float, drifting: bool) -> void:
	# Standard vertex buffers avoid the old Adreno driver's custom MultiMesh path.
	# Four coincident vertices expand into a camera-facing quad in the shader.
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var vertex_colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in range(points.size()):
		for uv in [Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,1)]:
			vertices.append(points[i])
			uvs.append(uv)
			vertex_colors.append(colors[i])
		for index in [0,1,2,0,2,3]: indices.append(i*4+index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = vertex_colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var material := ShaderMaterial.new()
	material.shader = GLOW
	material.set_shader_parameter("drifting",drifting)
	material.set_shader_parameter("diameter",diameter)
	material.set_shader_parameter("phase",0.0)
	_materials.append(material)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.custom_aabb = mesh.get_aabb().grow(1.0)
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("billboard_count",points.size())
	add_child(node)

func _process(delta: float) -> void:
	_clock += delta
	for material in _materials: material.set_shader_parameter("phase",_clock)
