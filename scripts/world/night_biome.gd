extends RefCounted
const SHARED = preload("res://scripts/world/woodland_biome.gd")
const ASSETS = preload("res://scripts/world/night_assets.gd")
const CATALOG = preload("res://data/locations/location_catalog.gd")
const GROUND = preload("res://scripts/world/night_ground.gdshader")
const FOLIAGE = preload("res://scripts/world/night_foliage.gdshader")
const FAR_FOLIAGE = preload("res://scripts/world/night_foliage_lod.gdshader")
const AMBIENCE = preload("res://scripts/world/night_ambience.gd")

static func floor_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GROUND
	material.set_shader_parameter("forest_floor",SHARED.FLOOR_TEXTURE)
	return material

static func _foliage(far: bool, sway: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FAR_FOLIAGE if far else FOLIAGE
	material.set_shader_parameter("sway",sway)
	return material

static func populate(world: Node3D) -> void:
	await SHARED.populate(world,ASSETS,CATALOG.NIGHT_VARIANTS,floor_material())
	var canopy := _foliage(false,0.06)
	var plants := _foliage(false,0.025)
	for key in world._batches:
		if key.begins_with("WoodlandLeaves"): world._batches[key].material = canopy
		elif not key.begins_with("WoodlandTrunk") and not key.begins_with("rocksVariant"):
			world._batches[key].material = plants
	var ambience = AMBIENCE.new()
	world.add_child(ambience)
	ambience.create(world)

static func flush_batches(world: Node3D) -> void:
	await SHARED.flush_batches(world,ASSETS,{
		"solid":_foliage(true,0.0), "canopy":_foliage(true,0.06),
		"understory":_foliage(true,0.025), "groundcover":_foliage(true,0.025)})
