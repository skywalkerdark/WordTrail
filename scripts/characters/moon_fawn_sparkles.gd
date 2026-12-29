extends "res://scripts/characters/spectral_trails.gd"
## Violet spectral ribbons and four silver glints. No extra lights or bloom.
const SPARK_COUNT := 4
const VIOLET_TRAIL_SHADER = preload("res://assets/models/companions/moon_fawn/violet_trail.gdshader")
static var _texture: ImageTexture
static var _material: StandardMaterial3D
var _coat_material: ShaderMaterial
var _anchors: Array[BoneAttachment3D] = []
var _stars: Array[Dictionary] = []

static func _prepare_resources() -> void:
	if _texture != null: return
	var picture := Image.create(32,32,false,Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var p := (Vector2(x,y) + Vector2(.5,.5)) / 16.0 - Vector2.ONE
			var core := pow(maxf(0.0,1.0-p.length()),5.0)
			var vertical := exp(-absf(p.x)*32.0) * pow(maxf(0.0,1.0-absf(p.y)),2.0)
			var horizontal := exp(-absf(p.y)*32.0) * pow(maxf(0.0,1.0-absf(p.x)),2.0)
			picture.set_pixel(x,y,Color(1,1,1,clampf(core+vertical+horizontal,0,1)))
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
	# Each actor has a private clock/material; pause freezes every effect together.
	_coat_material = skin.get_active_material(0).duplicate()
	_coat_material.render_priority = 0
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.set_surface_override_material(0,_coat_material)
	var skeleton: Skeleton3D = get_parent().find_children("*", "Skeleton3D", true, false)[0]
	for bone_name in ["spine", "chest"]:
		var anchor := BoneAttachment3D.new()
		anchor.name = "MoonBackAnchor" + bone_name.capitalize()
		anchor.bone_name = bone_name
		skeleton.add_child(anchor)
		_anchors.append(anchor)
	var points := [Vector3(-.16,1.26,-.48),Vector3(.16,1.22,-.28),
		Vector3(-.10,1.25,-.07),Vector3(.09,1.23,.07)]
	for i in range(SPARK_COUNT):
		var anchor := _anchors[0 if i < 2 else 1]
		var to_bone := skeleton.get_bone_global_rest(skeleton.find_bone(anchor.bone_name)).affine_inverse()
		var star := Sprite3D.new()
		star.name = "MoonGlint%d" % i
		star.texture = _texture
		star.material_override = _material
		star.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		star.pixel_size = .12 / 32.0
		star.shaded = false
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		anchor.add_child(star)
		_stars.append({"sprite":star,"at":points[i],"to_bone":to_bone})
	_setup_trails(skeleton, "MoonFawn", Vector3(0.82, 0.48, 1.0), Vector3(0.48, 0.20, 0.88), VIOLET_TRAIL_SHADER)
	_process(0.0)

func _process(delta: float) -> void:
	_clock += delta
	_coat_material.set_shader_parameter("shimmer_time",_clock)
	for i in range(_stars.size()):
		var item: Dictionary = _stars[i]
		var phase := _clock * .85 + i * 2.399
		var pulse := pow((sin(phase*1.7)+1.0)*.5,6.0)
		var star: Sprite3D = item.sprite
		star.position = item.to_bone * (item.at + Vector3(sin(phase)*.02,sin(phase*1.3)*.035,cos(phase)*.02))
		star.modulate = Color(.86,.91,1.0,pulse*.9)
		star.scale = Vector3.ONE * (.65+pulse*.55)
	_update_trails(delta)
