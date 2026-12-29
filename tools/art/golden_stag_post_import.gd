@tool
extends EditorScenePostImport
const COAT = preload("res://assets/models/companions/golden_stag/gold_coat.gdshader")
const AURA = preload("res://scripts/characters/golden_stag_aura.gd")

func _post_import(scene: Node) -> Object:
	for mesh in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in range(mesh.mesh.get_surface_count()):
			var original: StandardMaterial3D = mesh.mesh.surface_get_material(surface)
			var material := ShaderMaterial.new()
			material.resource_name = "Sun stag luminous gold coat"
			material.shader = COAT
			material.set_shader_parameter("base_texture", original.albedo_texture)
			mesh.set_surface_override_material(surface, material)
	var effect := Node3D.new()
	effect.name = "GoldenAura"
	effect.set_script(AURA)
	scene.add_child(effect)
	effect.owner = scene
	return scene
