@tool
extends EditorScenePostImport
## Reuse the rabbit's maps and rig; only this variant gets the fantasy material.
const COAT = preload("res://assets/models/companions/pink_rabbit/pink_coat.gdshader")

func _post_import(scene: Node) -> Object:
	for mesh in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in range(mesh.mesh.get_surface_count()):
			var original: StandardMaterial3D = mesh.mesh.surface_get_material(surface)
			var material := ShaderMaterial.new()
			material.resource_name = "Fantasy pink rabbit coat"
			material.shader = COAT
			material.set_shader_parameter("base_texture", original.albedo_texture)
			material.set_shader_parameter("normal_texture", original.normal_texture)
			material.set_shader_parameter("roughness_texture", original.roughness_texture)
			mesh.set_surface_override_material(surface, material)
	return scene
