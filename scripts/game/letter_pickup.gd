extends Area3D

signal touched(pickup: Area3D)

const LETTER_COLOR := Color("7b38e8")
const GLOW_COLOR := Color("a56bff")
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
var _halo: Sprite3D
static var _ring_mesh: TorusMesh
static var _outline_material: StandardMaterial3D
static var _halo_texture: GradientTexture2D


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
	_material.albedo_color = LETTER_COLOR
	_material.metallic = 0.0
	_material.roughness = 0.32
	_material.emission_enabled = true
	_material.emission = GLOW_COLOR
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
	outline.material_override = _outline_material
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
		_material.albedo_color = LETTER_COLOR
		_material.emission = GLOW_COLOR
		_halo.modulate = Color.WHITE
		_visual.scale = Vector3.ONE
	set_process(true)
	set_deferred("monitoring", true)


func _create_halo() -> void:
	# An additive-looking soft sprite also works in the Android Compatibility renderer.
	if _halo_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.65, 1.0])
		gradient.colors = PackedColorArray([Color(0.75, 0.55, 1, 0.28), Color(0.8, 0.65, 1, 0.18), Color(0.9, 0.8, 1, 0.04), Color(1, 1, 1, 0)])
		_halo_texture = GradientTexture2D.new()
		_halo_texture.gradient = gradient
		_halo_texture.width = 128
		_halo_texture.height = 128
		_halo_texture.fill = GradientTexture2D.FILL_RADIAL
		_halo_texture.fill_from = Vector2(0.5, 0.5)
		_halo_texture.fill_to = Vector2(0.5, 0.0)
	_halo = Sprite3D.new()
	_halo.texture = _halo_texture
	_halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_halo.pixel_size = 0.018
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
	_material.albedo_color = LETTER_COLOR.lerp(Color("ff786e"), flash_weight)
	_material.emission = GLOW_COLOR.lerp(Color("ff524c"), flash_weight)
	_halo.modulate = Color.WHITE.lerp(Color("ff8880"), flash_weight)
	_visual.scale = Vector3.ONE * (1.0 + sin(flash_weight * PI) * 0.1)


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


func _mesh_for(value: String) -> Mesh:
	var library: MeshLibrary = MESH_LIBRARY
	var id := library.find_item_by_name(value)
	if id < 0:
		library = ROMANIAN_MESH_LIBRARY
		id = library.find_item_by_name(value)
	return library.get_item_mesh(id)
