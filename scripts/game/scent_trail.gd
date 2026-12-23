extends Node3D
## Two retained draw batches: a flowing ribbon and 40 rising scent motes.
const SHADER = preload("res://assets/shaders/scent_trail.gdshader")
@export var lifetime := 12.0
@export_range(0.6, 1.4) var trail_width := 0.85
var points := PackedVector3Array()
var age := 0.0
var _duration := 12.0
var _mesh := ArrayMesh.new()
var _material := ShaderMaterial.new()
var _motes := MultiMesh.new()
var _ribbon: MeshInstance3D
var _particles: MultiMeshInstance3D

func _ready() -> void:
	_material.shader = SHADER
	_ribbon = MeshInstance3D.new()
	_ribbon.mesh = _mesh
	_ribbon.material_override = _material
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ribbon)
	var sphere := SphereMesh.new()
	sphere.radius = 0.065
	sphere.height = 0.13
	sphere.radial_segments = 8
	sphere.rings = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	sphere.material = material
	_motes.transform_format = MultiMesh.TRANSFORM_3D
	_motes.use_colors = true
	_motes.mesh = sphere
	_motes.instance_count = 40
	_particles = MultiMeshInstance3D.new()
	_particles.multimesh = _motes
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_particles)
	clear()

func clear() -> void:
	hide()
	points.clear()
	age = 0.0
	set_process(false)

func show_path(path: PackedVector3Array, walking_speed: float = 2.0) -> void:
	points = path
	age = 0.0
	_mesh.clear_surfaces()
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var distances := PackedFloat32Array([0.0])
	for i in range(1, points.size()):
		distances.append(distances[-1] + points[i - 1].distance_to(points[i]))
	_duration = maxf(lifetime, distances[-1] / maxf(walking_speed, 0.5) + 4.0)
	for i in range(points.size()):
		var tangent := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var side := Vector3(-tangent.z, 0, tangent.x).normalized() * trail_width * 0.5
		for sign_value in [-1.0, 1.0]:
			vertices.append(points[i] + Vector3.UP * 0.48 + side * sign_value)
			uv.append(Vector2(distances[i] / maxf(distances[-1], 0.01), (sign_value + 1.0) * 0.5))
		if i > 0:
			var base := (i - 1) * 2
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	show()
	set_process(true)
	_process(0.0)

func _process(delta: float) -> void:
	age += delta
	if age >= _duration or points.size() < 2:
		clear()
		return
	var fade := 1.0 - smoothstep(_duration - 2.0, _duration, age)
	var reveal := minf(1.0, age / 0.9)
	_material.set_shader_parameter("phase", age)
	_material.set_shader_parameter("opacity", fade)
	_material.set_shader_parameter("reveal", reveal)
	for i in range(_motes.instance_count):
		var fraction := fposmod(float(i) / _motes.instance_count + age * 0.025, 1.0)
		var index := fraction * (points.size() - 1)
		var lower := mini(int(index), points.size() - 2)
		var at := points[lower].lerp(points[lower + 1], index - lower)
		at += Vector3(sin(age * 1.8 + i) * 0.12, 0.5 + fposmod(age * 0.24 + i * 0.17, 0.35), cos(age + i) * 0.12)
		var color := Color("ffe4a0")
		color.a = fade * (0.45 + 0.4 * sin(i + age * 2.0) * sin(i + age * 2.0)) if fraction <= reveal else 0.0
		_motes.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		_motes.set_instance_color(i, color)
