extends "res://tests/fantasy_wolf_test.gd"
## The derivative must retain the approved native wolf and actual gameplay flow.
func subject_id() -> String: return "moon_wolf"
func check_source_asset(source: Dictionary, active: Dictionary) -> void:
	var meshes: Array = active.meshes.duplicate(true)
	for mesh in meshes:
		for primitive in mesh.primitives: primitive.attributes.erase("COLOR_0")
	check(source.animations == active.animations and source.skins == active.skins and source.meshes == meshes, "Spectral colour masks must not change native wolf geometry, skin or clips.")
	check(FileAccess.get_sha256(CATALOG.model_path("wolf")) == "18b9d3c5644ebbfaceca48b4abdcbd0088d337cb12fcb6f52b73338eecddbab3", "The original approved wolf must remain byte-for-byte unchanged.")
	var original := glb_document(CATALOG.model_path("wolf"))
	check(original.nodes == active.nodes and original.animations == active.animations, "The spectral wolf must keep every native transform and animation channel.")
	var model: Node3D = load(CATALOG.model_path(subject_id())).instantiate()
	root.add_child(model)
	var aura := model.get_node("MoonWolfAura")
	var meshes_3d := model.find_children("*", "MeshInstance3D", true, false)
	var skin: MeshInstance3D
	for item in meshes_3d:
		if item.skin != null: skin = item
	var source_model: Node3D = load(CATALOG.model_path("wolf")).instantiate()
	var source_skin: MeshInstance3D = source_model.find_children("*", "MeshInstance3D", true, false)[0]
	var source_arrays := source_skin.mesh.surface_get_arrays(0)
	var variant_arrays := skin.mesh.surface_get_arrays(0)
	for attribute in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
		check(source_arrays[attribute] == variant_arrays[attribute], "The imported spectral skin must preserve source mesh data: %d." % attribute)
	source_model.free()
	var coat := skin.get_active_material(0) as ShaderMaterial
	check(coat != null and coat.shader.resource_path.ends_with("moon_wolf_coat.gdshader") and coat.get_shader_parameter("ghost_alpha") > 0.45 and coat.get_shader_parameter("ghost_alpha") < 0.7, "The spectral coat must be translucent and retain a readable silhouette.")
	check(coat.get_shader_parameter("base_texture").resource_path == "res://assets/models/companions/wolf/wolf_0.png", "The spectral wolf must share the original texture.")
	check(aura._glints.size() == 5 and aura._trail_ribbons.size() == 3 and model.find_children("*", "Light3D", true, false).is_empty(), "The wolf aura must reuse five glints and three mist emitters without extra lights.")
	check(CATALOG.entry(subject_id()).native_wolf_rig and CATALOG.is_available(subject_id()), "The spectral variant must be selectable with the same native animator.")
	var portrait: Texture2D = load(CATALOG.portrait_path(subject_id()))
	check(portrait != null and portrait.get_size() == Vector2(512, 512), "The shop needs a separate baked 512 px spectral-wolf portrait.")
	model.free()
