extends RefCounted
const SHARED = preload("res://scripts/world/woodland_biome.gd")
const ASSETS = preload("res://scripts/world/tropical_assets.gd")
const CATALOG = preload("res://data/locations/location_catalog.gd")
const GROUND = preload("res://scripts/world/tropical_ground.gdshader")
static func floor_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GROUND
	material.set_shader_parameter("forest_floor",SHARED.FLOOR_TEXTURE)
	return material
static func populate(world: Node3D) -> void:
	await SHARED.populate(world,ASSETS,CATALOG.TROPICAL_VARIANTS,floor_material())
static func flush_batches(world: Node3D) -> void:
	await SHARED.flush_batches(world,ASSETS)
