@tool
extends EditorScenePostImport
## The derivative keeps the fox's original animation/skeleton and one draw surface.
const COAT = preload("res://assets/models/companions/arctic_fox/winter_coat.gdshader")

func _post_import(scene: Node) -> Object:
	for mesh in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in range(mesh.mesh.get_surface_count()):
			var original: StandardMaterial3D = mesh.mesh.surface_get_material(surface)
			var material := ShaderMaterial.new()
			material.resource_name = "Arctic fox winter coat"
			material.shader = COAT
			material.set_shader_parameter("base_texture", original.albedo_texture)
			mesh.set_surface_override_material(surface, material)
	return scene
