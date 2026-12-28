@tool
extends EditorScenePostImport
## Reuse the rabbit rig and textures; only the moon-patronus material and aura are new.
const COAT = preload("res://assets/models/companions/moon_rabbit/moon_rabbit_coat.gdshader")
const AURA = preload("res://scripts/characters/moon_rabbit_sparkles.gd")

func _post_import(scene: Node) -> Object:
	for mesh in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in range(mesh.mesh.get_surface_count()):
			var original: StandardMaterial3D = mesh.mesh.surface_get_material(surface)
			var material := ShaderMaterial.new()
			material.resource_name = "Moon patronus rabbit coat"
			material.shader = COAT
			material.set_shader_parameter("base_texture", original.albedo_texture)
			material.set_shader_parameter("normal_texture", original.normal_texture)
			material.set_shader_parameter("roughness_texture", original.roughness_texture)
			mesh.set_surface_override_material(surface, material)
	var effect := Node3D.new()
	effect.name = "MoonRabbitAura"
	effect.set_script(AURA)
	scene.add_child(effect)
	effect.owner = scene
	return scene
