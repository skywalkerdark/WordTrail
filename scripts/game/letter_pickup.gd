extends Area3D
const CONTENT_BANK = preload("res://data/words/course_bank.gd")

signal touched(pickup: Area3D)

const VOWELS := "AEIOUĂÂÎАЕЄИІЇОУЮЯ"
const VOWEL_COLOR := Color("ff6b16")
const VOWEL_GLOW := Color("ff9c40")
const CONSONANT_COLOR := Color("7b38e8")
const CONSONANT_GLOW := Color("b58aff")
const MESH_LIBRARY = preload("res://assets/letters/ukrainian_letters.res")
const ROMANIAN_MESH_LIBRARY = preload("res://assets/letters/romanian_letters.res")

var glyph := "А"
var wave_id := 0
var collector: CharacterBody3D
var active := true
var _inside := false
var _clock := 0.0
var _flash := 0.0
var _visual: Node3D
var _material: StandardMaterial3D
var _opacity := 1.0
var _outline_instance: StandardMaterial3D
var _halo: Sprite3D
var _letter_color := CONSONANT_COLOR
var _glow_color := CONSONANT_GLOW
static var _ring_mesh: TorusMesh
static var _outline_material: StandardMaterial3D
static var _halo_texture: GradientTexture2D
static var _halo_material: StandardMaterial3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitorable = false
	_clock = float(get_instance_id() % 1000) * 0.01
	var shape := SphereShape3D.new()
	shape.radius = 0.72
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	_visual = Node3D.new()
	_visual.name = "LetterVisual"
	add_child(_visual)
	_material = StandardMaterial3D.new()
	_letter_color = VOWEL_COLOR if is_vowel(glyph) else CONSONANT_COLOR
	_glow_color = VOWEL_GLOW if is_vowel(glyph) else CONSONANT_GLOW
	_material.albedo_color = _letter_color
	# Prepare alpha rendering once, rather than compile new shaders at collection.
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_material.metallic = 0.0
	_material.roughness = 0.32
	_material.emission_enabled = true
	_material.emission = _glow_color
	_material.emission_energy_multiplier = 0.25
	var letter := MeshInstance3D.new()
	letter.name = "Glyph"
	letter.mesh = _mesh_for(glyph)
	letter.material_override = _material
	_visual.add_child(letter)
	# An expanded back-face shell keeps the glyph readable against light foliage.
	# It uses the same extruded mesh and works with Android's Compatibility renderer.
	if _outline_material == null:
		_outline_material = StandardMaterial3D.new()
		_outline_material.albedo_color = Color("20113d")
		_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline_material.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline_material.grow = true
		_outline_material.grow_amount = 0.022
	var outline := MeshInstance3D.new()
	outline.name = "Outline"
	outline.mesh = letter.mesh
	_outline_instance = _outline_material.duplicate()
	_outline_instance.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Keep the back-face shell behind the glyph during alpha blending, too.
	_outline_instance.render_priority = -1
	outline.material_override = _outline_instance
	_visual.add_child(outline)
	var ring := MeshInstance3D.new()
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.34
		_ring_mesh.outer_radius = 0.39
		_ring_mesh.rings = 24
		_ring_mesh.ring_segments = 8
	ring.mesh = _ring_mesh
	ring.material_override = _material
	ring.position.y = -0.54
	_visual.add_child(ring)
	_create_halo()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func reset_for_wave(next_glyph: String, next_wave: int, at: Vector3) -> void:
	glyph = next_glyph
	wave_id = next_wave
	position = at
	active = true
	_inside = false
	_flash = 0.0
	if is_node_ready():
		var mesh: Mesh = _mesh_for(glyph)
		_visual.get_node("Glyph").mesh = mesh
		_visual.get_node("Outline").mesh = mesh
		_letter_color = VOWEL_COLOR if is_vowel(glyph) else CONSONANT_COLOR
		_glow_color = VOWEL_GLOW if is_vowel(glyph) else CONSONANT_GLOW
		_material.albedo_color = _letter_color
		_material.emission = _glow_color
		_halo.modulate = _glow_color
		_visual.scale = Vector3.ONE
	set_opacity(1.0)
	set_process(true)
	set_deferred("monitoring", true)


func _create_halo() -> void:
	# One additive, unshaded billboard material for all ten pooled letters.
	if _halo_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.20, 0.43, 0.72, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 0.52), Color(1, 1, 1, 0.46), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.07), Color(1, 1, 1, 0)])
		_halo_texture = GradientTexture2D.new()
		_halo_texture.gradient = gradient
		_halo_texture.width = 128
		_halo_texture.height = 128
		_halo_texture.fill = GradientTexture2D.FILL_RADIAL
		_halo_texture.fill_from = Vector2(0.5, 0.5)
		_halo_texture.fill_to = Vector2(0.5, 0.0)
	if _halo_material == null:
		_halo_material = StandardMaterial3D.new()
		_halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_halo_material.vertex_color_use_as_albedo = true
		_halo_material.albedo_texture = _halo_texture
		_halo_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_halo_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_halo_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_halo = Sprite3D.new()
	_halo.name = "Halo"
	_halo.texture = _halo_texture
	_halo.material_override = _halo_material
	_halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_halo.pixel_size = 0.025
	_halo.shaded = false
	_halo.modulate = _glow_color
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.position.z = -0.16
	_visual.add_child(_halo)


func _process(delta: float) -> void:
	_clock += delta
	_flash = maxf(_flash - delta, 0.0)
	_visual.position.y = sin(_clock * 1.8) * 0.07
	# Turn gently around the vertical axis while keeping the letter readable.
	# A full spin would show a mirrored Cyrillic glyph for half of each turn.
	var camera := get_viewport().get_camera_3d()
	var facing := 0.0
	if camera != null:
		var direction := camera.global_position - global_position
		facing = atan2(direction.x, direction.z)
	_visual.rotation = Vector3(0.0, facing + sin(_clock * 0.9) * 0.6, sin(_clock * 1.1) * 0.025)
	var flash_weight := _flash / 0.6
	_material.albedo_color = Color(_letter_color.lerp(Color("ff786e"), flash_weight), _opacity)
	_material.emission = _glow_color.lerp(Color("ff524c"), flash_weight)
	_halo.modulate = Color(_glow_color.lerp(Color("ff8880"), flash_weight), _opacity)
	_halo.scale = Vector3.ONE * (1.0 + sin(_clock * 2.0) * 0.06)
	_visual.scale = Vector3.ONE * (1.0 + sin(flash_weight * PI) * 0.1)


func set_opacity(value: float) -> void:
	_opacity = clampf(value, 0.0, 1.0)
	if not is_node_ready(): return
	_material.albedo_color.a = _opacity
	_outline_instance.albedo_color.a = _opacity
	_halo.modulate.a = _opacity
	# Hide the fully transparent shell as well as its shadow.
	_visual.visible = _opacity > 0.0


func activate() -> void:
	active = true
	set_deferred("monitoring", true)


func _on_body_entered(body: Node3D) -> void:
	if body != collector or not active or _inside:
		return
	_inside = true
	touched.emit(self)


func _on_body_exited(body: Node3D) -> void:
	if body == collector:
		_inside = false


func reject() -> void:
	_flash = 0.6


func deactivate() -> void:
	active = false
	set_deferred("monitoring", false)


static func is_vowel(value: String) -> bool:
	if not CONTENT_BANK.service().active.is_empty():
		for item in CONTENT_BANK.service().active.alphabet.document.glyphs:
			if item.symbol == value: return item.kind == "vowel"
		return false
	return value.length() == 1 and VOWELS.contains(value.to_upper())


func _mesh_for(value: String) -> Mesh:
	if not CONTENT_BANK.service().active.is_empty():
		var downloaded: MeshLibrary = CONTENT_BANK.service().mesh_library(CONTENT_BANK.service().active.alphabet.document.mesh_asset_id)
		if downloaded == null: return null
		var item := downloaded.find_item_by_name(value)
		return downloaded.get_item_mesh(item) if item >= 0 else null
	var library: MeshLibrary = MESH_LIBRARY
	var id := library.find_item_by_name(value)
	if id < 0:
		library = ROMANIAN_MESH_LIBRARY
		id = library.find_item_by_name(value)
	return library.get_item_mesh(id)
