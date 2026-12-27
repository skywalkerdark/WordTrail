extends Node3D
## Cheap bloom-independent glow for Compatibility and older Android GPUs.
## Four soft billboards plus eight shared-texture glints; no lights/shadows.
const SPARK_COUNT := 8
static var _halo_texture: GradientTexture2D
static var _star_texture: ImageTexture
static var _halo_material: StandardMaterial3D
static var _star_material: StandardMaterial3D
static var _antler_material: StandardMaterial3D
var _clock := 0.0
var _coat_material: ShaderMaterial
var _body_halo: Sprite3D
var _crown_halo: Sprite3D
var _antler_halos: Array[Sprite3D] = []
var _head_attachment: BoneAttachment3D
var _root_attachment: BoneAttachment3D
var _stars: Array[Dictionary] = []

static func _material(texture: Texture2D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return material

static func _prepare_resources() -> void:
	if _halo_texture != null: return
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.15, 0.4, 0.75, 1.0])
	gradient.colors = PackedColorArray([Color(1,1,1,1), Color(1,1,1,.6), Color(1,1,1,.22), Color(1,1,1,.035), Color(1,1,1,0)])
	_halo_texture = GradientTexture2D.new()
	_halo_texture.gradient = gradient
	_halo_texture.width = 64
	_halo_texture.height = 64
	_halo_texture.fill = GradientTexture2D.FILL_RADIAL
	_halo_texture.fill_from = Vector2(.5,.5)
	_halo_texture.fill_to = Vector2(.5,0)
	_halo_material = _material(_halo_texture)
	# Alpha blending keeps the warm halo visible on bright grass and sky, where
	# additive bloom alone washes out. Retain depth testing behind world objects.
	_antler_material = _material(_halo_texture)
	_antler_material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	# A tiny procedural four-point glint, generated once for all scene instances.
	var picture := Image.create(32,32,false,Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var p := (Vector2(x,y) + Vector2(.5,.5)) / 16.0 - Vector2.ONE
			var core := pow(maxf(0.0, 1.0 - p.length()), 5.0)
			var vertical := exp(-absf(p.x)*36.0) * pow(maxf(0.0,1.0-absf(p.y)),2.0)
			var horizontal := exp(-absf(p.y)*36.0) * pow(maxf(0.0,1.0-absf(p.x)),2.0)
			picture.set_pixel(x,y,Color(1,1,1,clampf(core + vertical + horizontal,0,1)))
	_star_texture = ImageTexture.create_from_image(picture)
	_star_material = _material(_star_texture)

func _sprite(texture: Texture2D, material: Material, diameter: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.material_override = material
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = diameter / texture.get_width()
	sprite.shaded = false
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sprite

func _ready() -> void:
	_prepare_resources()
	var skin: MeshInstance3D = get_parent().find_children("*", "MeshInstance3D", true, false)[0]
	# Keep each actor's shimmer independent and freeze it with the scene on pause.
	_coat_material = skin.get_active_material(0).duplicate()
	skin.set_surface_override_material(0, _coat_material)
	var skeleton: Skeleton3D = get_parent().find_children("*", "Skeleton3D", true, false)[0]
	_head_attachment = BoneAttachment3D.new()
	_head_attachment.name = "GoldenCrownAnchor"
	_head_attachment.bone_name = "head"
	skeleton.add_child(_head_attachment)
	_root_attachment = BoneAttachment3D.new()
	_root_attachment.name = "GoldenCoatAnchor"
	_root_attachment.bone_name = "root"
	skeleton.add_child(_root_attachment)
	var head_inverse := skeleton.get_bone_global_rest(skeleton.find_bone("head")).affine_inverse()
	var root_inverse := skeleton.get_bone_global_rest(skeleton.find_bone("root")).affine_inverse()
	_body_halo = _sprite(_halo_texture,_halo_material,1.9)
	_body_halo.name = "CoatHalo"
	_body_halo.position = root_inverse * Vector3(0,.88,-.05)
	_root_attachment.add_child(_body_halo)
	_crown_halo = _sprite(_halo_texture,_halo_material,1.35)
	_crown_halo.name = "CrownHalo"
	_crown_halo.position = head_inverse * Vector3(0,1.73,.30)
	_head_attachment.add_child(_crown_halo)
	for side in [-1.0, 1.0]:
		var halo := _sprite(_halo_texture,_antler_material,.65)
		halo.name = "AntlerHaloLeft" if side < 0 else "AntlerHaloRight"
		halo.position = head_inverse * Vector3(side*.23,1.76,.35)
		_head_attachment.add_child(halo)
		_antler_halos.append(halo)
	var points := [Vector3(-.32,1.85,.25), Vector3(.32,1.91,.25),
		Vector3(-.20,1.64,.40), Vector3(.21,1.69,.42),
		Vector3(-.09,2.01,.25), Vector3(.13,1.99,.30),
		Vector3(-.29,.98,-.27), Vector3(.27,1.02,.12)]
	for i in range(SPARK_COUNT):
		var star := _sprite(_star_texture,_star_material,.18 if i < 6 else .085)
		star.name = "GoldenGlint%d" % i
		var to_bone := head_inverse if i < 6 else root_inverse
		var anchor := _head_attachment if i < 6 else _root_attachment
		anchor.add_child(star)
		_stars.append({"sprite":star,"at":points[i],"to_bone":to_bone})
	_process(0.0)

func _process(delta: float) -> void:
	_clock += delta
	_coat_material.set_shader_parameter("shimmer_time", _clock)
	_body_halo.modulate = Color(1,.70,.20,.065 + sin(_clock*.8)*.015)
	_crown_halo.modulate = Color(1,.74,.16,.36 + sin(_clock*1.1)*.045)
	for halo in _antler_halos:
		halo.modulate = Color(1,.49,.045,.56 + sin(_clock*1.1)*.04)
	for i in range(_stars.size()):
		var item: Dictionary = _stars[i]
		var phase := _clock * (.7 + i*.03) + i * 2.399
		var offset := Vector3(sin(phase)*.035,sin(phase*1.4)*.04,cos(phase)*.025)
		var star: Sprite3D = item.sprite
		star.position = item.to_bone * (item.at + offset)
		var pulse := pow((sin(phase*2.3)+1.0)*.5,4.0)
		star.modulate = Color(1,.88,.48,(.32 + pulse*.68) if i < 6 else (.14 + pulse*.86))
		star.scale = Vector3.ONE * (.70 + pulse*.45)
