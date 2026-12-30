extends "res://scripts/characters/spectral_trails.gd"
## Native wolf glints and retracting tail/ear ribbons, with private coat state.
const GLINT_COUNT := 5
const WOLF_TRAIL_SHADER = preload("res://assets/models/companions/moon_wolf/blue_trail.gdshader")
static var _texture: ImageTexture
static var _material: StandardMaterial3D
var _coat_material: ShaderMaterial
var _anchors: Array[BoneAttachment3D] = []
var _glints: Array[Dictionary] = []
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
	_material.render_priority = 2


func _ready() -> void:
	_prepare_resources()
	var skin: MeshInstance3D = get_parent().find_children("*", "MeshInstance3D", true, false)[0]
	_coat_material = skin.get_active_material(0).duplicate()
	# Transparent fur must not write depth over the additive ribbons.
	_coat_material.render_priority = 0
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.set_surface_override_material(0, _coat_material)
	var skeleton: Skeleton3D = get_parent().find_children("*", "Skeleton3D", true, false)[0]
	for bone_name in ["spine_01_03", "spine_03_05"]:
		var anchor := BoneAttachment3D.new()
		anchor.name = "MoonBackAnchor" + bone_name.capitalize()
		anchor.bone_name = bone_name
		skeleton.add_child(anchor)
		_anchors.append(anchor)
	var points := [Vector3(-0.20, 1.45, -0.80), Vector3(0.18, 1.42, -0.40),
		Vector3(-0.10, 1.52, 0.0), Vector3(0.18, 1.45, 0.35), Vector3(-0.16, 1.52, 0.65)]
	for i in range(GLINT_COUNT):
		var anchor := _anchors[0 if i < 3 else 1]
		var rest := skeleton.get_bone_global_rest(skeleton.find_bone(anchor.bone_name)).affine_inverse()
		var glint := Sprite3D.new()
		glint.name = "MoonWolfGlint%d" % i
		glint.texture = _texture
		glint.material_override = _material
		glint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glint.pixel_size = 0.16 / 32.0
		glint.shaded = false
		glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		anchor.add_child(glint)
		_glints.append({"sprite": glint, "at": points[i], "to_bone": rest})
	_setup_trails(skeleton, "MoonWolf", Vector3(0.36, 0.85, 1.0), Vector3(0.30, 0.52, 0.96), WOLF_TRAIL_SHADER,
		["tail_05_036", "ear_02_L_021", "ear_02_R_023"], [Vector3(0.3142, -0.0010, 0.0017), Vector3(0.1508, -0.0046, 0.0130), Vector3(0.1508, -0.0046, -0.0130)])
	_process(0.0)

func _process(delta: float) -> void:
	_clock += delta
	_coat_material.set_shader_parameter("shimmer_time", _clock)
	for i in range(_glints.size()):
		var item: Dictionary = _glints[i]
		var phase := _clock * 0.72 + i * 2.399
		var pulse := pow((sin(phase * 1.55) + 1.0) * 0.5, 7.0)
		var glint: Sprite3D = item.sprite
		glint.position = item.to_bone * (item.at + Vector3(sin(phase) * 0.018, sin(phase * 1.2) * 0.024, cos(phase) * 0.018))
		glint.modulate = Color(0.72, 0.84, 1.0, pulse * 0.72)
		glint.scale = Vector3.ONE * (0.58 + pulse * 0.52)
	_update_trails(delta)
