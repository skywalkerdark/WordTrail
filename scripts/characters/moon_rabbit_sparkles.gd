extends Node3D
## A restrained spectral halo and a lightweight 32-point tail ribbon.
const GLINT_COUNT := 5
const TRAIL_POINTS := 32
const TRAIL_SHADER = preload("res://assets/models/companions/moon_rabbit/moon_rabbit_trail.gdshader")
static var _texture: ImageTexture
static var _material: StandardMaterial3D
var _clock := 0.0
var _coat_material: ShaderMaterial
var _anchors: Array[BoneAttachment3D] = []
var _glints: Array[Dictionary] = []
var _trail_anchor: BoneAttachment3D
var _trail_ribbon: MeshInstance3D
var _trail_mesh := ArrayMesh.new()
var _trail_material := ShaderMaterial.new()
var _trail_history: PackedVector3Array = PackedVector3Array()
var _trail_last: Vector3
var _trail_initialized := false

static func _prepare_resources() -> void:
	if _texture != null:
		return
	var picture := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / 16.0 - Vector2.ONE
			var core := pow(maxf(0.0, 1.0 - p.length()), 5.0)
			var vertical := exp(-absf(p.x) * 28.0) * pow(maxf(0.0, 1.0 - absf(p.y)), 2.0)
			var horizontal := exp(-absf(p.y) * 28.0) * pow(maxf(0.0, 1.0 - absf(p.x)), 2.0)
			picture.set_pixel(x, y, Color(0.72, 0.84, 1.0, clampf(core + vertical + horizontal, 0.0, 1.0)))
	_texture = ImageTexture.create_from_image(picture)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_material.vertex_color_use_as_albedo = true
	_material.albedo_texture = _texture
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

func _ready() -> void:
	_prepare_resources()
	var skin: MeshInstance3D = get_parent().find_children("*", "MeshInstance3D", true, false)[0]
	_coat_material = skin.get_active_material(0).duplicate()
	skin.set_surface_override_material(0, _coat_material)
	var skeleton: Skeleton3D = get_parent().find_children("*", "Skeleton3D", true, false)[0]
	for bone_name in ["spine", "chest"]:
		var anchor := BoneAttachment3D.new()
		anchor.name = "MoonBackAnchor" + bone_name.capitalize()
		anchor.bone_name = bone_name
		skeleton.add_child(anchor)
		_anchors.append(anchor)
	_trail_anchor = BoneAttachment3D.new()
	_trail_anchor.name = "MoonRabbitTailAnchor"
	_trail_anchor.bone_name = "tail"
	skeleton.add_child(_trail_anchor)
	var points := [
		Vector3(-0.15, 0.58, -0.32),
		Vector3(0.16, 0.62, -0.20),
		Vector3(-0.05, 0.72, 0.02),
		Vector3(0.12, 0.54, 0.18),
		Vector3(-0.16, 0.48, 0.30),
	]
	for i in range(GLINT_COUNT):
		var anchor := _anchors[0 if i < 3 else 1]
		var rest := skeleton.get_bone_global_rest(skeleton.find_bone(anchor.bone_name)).affine_inverse()
		var glint := Sprite3D.new()
		glint.name = "MoonRabbitGlint%d" % i
		glint.texture = _texture
		glint.material_override = _material
		glint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glint.pixel_size = 0.12 / 32.0
		glint.shaded = false
		glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		anchor.add_child(glint)
		_glints.append({"sprite": glint, "at": points[i], "to_bone": rest})
	_trail_material.shader = TRAIL_SHADER
	_trail_material.set_shader_parameter("phase", 0.0)
	_trail_ribbon = MeshInstance3D.new()
	_trail_ribbon.name = "MoonRabbitTrail"
	_trail_ribbon.mesh = _trail_mesh
	_trail_ribbon.material_override = _trail_material
	_trail_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_ribbon.top_level = true
	add_child(_trail_ribbon)
	_process(0.0)

func _build_trail() -> void:
	_trail_mesh.clear_surfaces()
	if _trail_history.size() < 2:
		_trail_ribbon.visible = false
		return
	_trail_ribbon.visible = true
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(_trail_history.size()):
		var fraction := float(i) / float(_trail_history.size() - 1)
		var previous_index := maxi(i - 1, 0)
		var next_index := mini(i + 1, _trail_history.size() - 1)
		var tangent := (_trail_history[next_index] - _trail_history[previous_index]).normalized()
		var side := Vector3.UP.cross(tangent).normalized()
		if side.is_zero_approx():
			side = Vector3.RIGHT
		var width := lerpf(0.035, 0.30, fraction) * (1.0 - 0.18 * sin(fraction * PI))
		for sign_value in [-1.0, 1.0]:
			vertices.append(_trail_history[i] + side * width * sign_value)
			uv.append(Vector2(fraction, (sign_value + 1.0) * 0.5))
		if i > 0:
			var base := (i - 1) * 2
			indices.append_array(PackedInt32Array([base, base + 1, base + 2,
				base + 1, base + 3, base + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	_trail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _process(delta: float) -> void:
	_clock += delta
	_coat_material.set_shader_parameter("shimmer_time", _clock)
	_trail_material.set_shader_parameter("phase", _clock)
	for i in range(_glints.size()):
		var item: Dictionary = _glints[i]
		var phase := _clock * 0.72 + i * 2.399
		var pulse := pow((sin(phase * 1.55) + 1.0) * 0.5, 7.0)
		var glint: Sprite3D = item.sprite
		glint.position = item.to_bone * (item.at + Vector3(sin(phase) * 0.018, sin(phase * 1.2) * 0.024, cos(phase) * 0.018))
		glint.modulate = Color(0.72, 0.84, 1.0, pulse * 0.72)
		glint.scale = Vector3.ONE * (0.58 + pulse * 0.52)
	var tail_at := _trail_anchor.global_position
	if not _trail_initialized:
		_trail_history.resize(TRAIL_POINTS)
		for i in range(TRAIL_POINTS):
			_trail_history[i] = tail_at
		_trail_last = tail_at
		_trail_initialized = true
	elif tail_at.distance_squared_to(_trail_last) > 0.0004:
		_trail_history.remove_at(0)
		_trail_history.append(tail_at)
		_trail_last = tail_at
	_build_trail()
