@tool
extends EditorScenePostImport
const COAT = preload("res://assets/models/companions/moon_wolf/moon_wolf_coat.gdshader")
const AURA = preload("res://scripts/characters/moon_wolf_sparkles.gd")
func _post_import(scene: Node) -> Object:
	for mesh in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in range(mesh.mesh.get_surface_count()):
			var original := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			var material := ShaderMaterial.new()
			material.resource_name = "Moon wolf spectral coat"
			material.shader = COAT
			material.set_shader_parameter("ghost_alpha", 0.54)
			material.set_shader_parameter("base_texture", original.albedo_texture)
			mesh.set_surface_override_material(surface, material)
	var effect := Node3D.new()
	effect.name = "MoonWolfAura"
	effect.set_script(AURA)
	scene.add_child(effect)
	effect.owner = scene
	return scene
