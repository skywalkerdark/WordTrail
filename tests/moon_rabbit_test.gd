extends "res://tests/rabbit_animation_test.gd"
## The moon rabbit is a separate free spectral rabbit with the original rabbit rig.

func subject_id() -> String:
	return "moon_rabbit"

func check_skin(mesh: MeshInstance3D, skeleton: Skeleton3D) -> void:
	super.check_skin(mesh, skeleton)
	check(FileAccess.get_sha256(CATALOG.model_path("rabbit")) == "dbf0ebdd27df248e57cba5411b3eca63a9f35c115613b0ff419ef7d1c3e04534", "The approved original rabbit must stay byte-for-byte intact.")
	var original = load(CATALOG.model_path("rabbit")).instantiate()
	var source: MeshInstance3D = original.find_children("*", "MeshInstance3D", true, false)[0]
	var original_asset := glb_data(CATALOG.model_path("rabbit"))
	var moon_asset := glb_data(CATALOG.model_path("moon_rabbit"))
	var a: Dictionary = original_asset.doc.meshes[0].primitives[0]
	var b: Dictionary = moon_asset.doc.meshes[0].primitives[0]
	for attribute in ["POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"]:
		check(accessor_data(original_asset, a.attributes[attribute]) == accessor_data(moon_asset, b.attributes[attribute]), "Moon rabbit may not change a source attribute: " + attribute)
	check(accessor_data(original_asset, a.indices) == accessor_data(moon_asset, b.indices) and mesh.mesh.get_faces().size() == source.mesh.get_faces().size(), "Moon rabbit may not change source triangles.")
	check(original_asset.doc.nodes == moon_asset.doc.nodes and original_asset.doc.skins == moon_asset.doc.skins and original_asset.doc.animations == moon_asset.doc.animations, "Moon rabbit must preserve all bones, bind poses and animation channels.")
	var coat := mesh.get_active_material(0) as ShaderMaterial
	check(coat != null and coat.shader.resource_path.ends_with("moon_rabbit_coat.gdshader"), "The spectral coat must be applied to the moon rabbit only.")
	if coat != null:
		for pair in [["base_texture", "albedo_texture"], ["normal_texture", "normal_texture"], ["roughness_texture", "roughness_texture"]]:
			check(coat.get_shader_parameter(pair[0]) == source.mesh.surface_get_material(0).get(pair[1]), "Moon rabbit must share the original texture: " + pair[0])
	var portrait: Texture2D = load(CATALOG.portrait_path("moon_rabbit"))
	check(portrait != null and portrait.get_size() == Vector2(512, 512), "Moon rabbit must have a separate 512 px shop portrait.")
	check(CATALOG.entry("moon_rabbit").price == 0 and CATALOG.entry("rabbit").price == 1500, "Moon rabbit must be free without changing the original rabbit price.")
	var root_node: Node = mesh.owner
	var aura := root_node.get_node_or_null("MoonRabbitAura") if root_node != null else null
	check(aura != null and aura._glints.size() == 5, "Moon rabbit must include a restrained five-glint spectral aura.")
	if aura != null:
		check(root_node.find_children("*", "Light3D", true, false).is_empty(), "The patronus aura must use no extra scene lights.")
		check(root_node.find_children("*", "Sprite3D", true, false).size() == 5, "The patronus aura must use only five billboards.")
		check(aura._trail_ribbons.size() == 3 and aura._trail_history.size() == 32, "Moon rabbit must have three 32-point spectral trail ribbons.")
		check(aura._trail_ribbons.size() == 3 and aura._trail_ribbons[0].mesh != null and aura._trail_ribbons[1].mesh != null and aura._trail_ribbons[2].mesh != null, "All three spectral trail lanes must keep usable mesh resources.")
		check(aura._trail_strength >= 0.0, "The trail fade strength must be finite and reversible.")
		check(coat.get_shader_parameter("ghost_alpha") < 1.0, "The moon rabbit coat must use intentional ghost transparency.")
		for ribbon in aura._trail_ribbons:
			check(ribbon.material_override.get_shader_parameter("visibility") <= 1.0, "Each trail lane must support smooth movement fade.")
	original.free()

func glb_data(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var size := bytes.decode_u32(12)
	return {"doc": JSON.parse_string(bytes.slice(20, 20 + size).get_string_from_utf8()), "binary": bytes.slice(28 + size)}

func accessor_data(asset: Dictionary, index: int) -> Dictionary:
	var info: Dictionary = asset.doc.accessors[index]
	var view: Dictionary = asset.doc.bufferViews[info.bufferView]
	var width: int = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[info.type]
	var component: int = {5121: 1, 5123: 2, 5126: 4}[int(info.componentType)]
	var offset: int = view.get("byteOffset", 0) + info.get("byteOffset", 0)
	return {"type": info.type, "component": info.componentType, "count": info.count,
		"bytes": asset.binary.slice(offset, offset + int(info.count) * width * component)}
