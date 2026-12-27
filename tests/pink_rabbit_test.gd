extends "res://tests/rabbit_animation_test.gd"
## Apply the same skinning, gait, jump, sniff, pause and dance checks to the coat variant.
func subject_id() -> String: return "pink_rabbit"

func check_skin(mesh: MeshInstance3D, skeleton: Skeleton3D) -> void:
	super.check_skin(mesh, skeleton)
	check(FileAccess.get_sha256(CATALOG.model_path("rabbit")) == "dbf0ebdd27df248e57cba5411b3eca63a9f35c115613b0ff419ef7d1c3e04534", "The approved original rabbit must stay byte-for-byte intact.")
	var original = load(CATALOG.model_path("rabbit")).instantiate()
	var source: MeshInstance3D = original.find_children("*", "MeshInstance3D", true, false)[0]
	# Adding COLOR_0 lets the importer reorder optimized vertices. Compare the
	# source attributes exactly, independently of that harmless GPU ordering.
	var original_asset := glb_data(CATALOG.model_path("rabbit"))
	var pink_asset := glb_data(CATALOG.model_path("pink_rabbit"))
	var a: Dictionary = original_asset.doc.meshes[0].primitives[0]
	var b: Dictionary = pink_asset.doc.meshes[0].primitives[0]
	for attribute in ["POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"]:
		check(accessor_data(original_asset, a.attributes[attribute]) == accessor_data(pink_asset, b.attributes[attribute]), "Pink coat may not change a source attribute: " + attribute)
	check(accessor_data(original_asset, a.indices) == accessor_data(pink_asset, b.indices) and mesh.mesh.get_faces().size() == source.mesh.get_faces().size(), "Pink coat may not change source triangles or the rendered face count.")
	check(original_asset.doc.nodes == pink_asset.doc.nodes and original_asset.doc.skins == pink_asset.doc.skins and original_asset.doc.animations == pink_asset.doc.animations, "Skeleton hierarchy and imported animation channels must stay exact.")
	var coat := mesh.get_active_material(0) as ShaderMaterial
	check(coat != null and coat.shader.resource_path.ends_with("pink_coat.gdshader"), "The fantasy material must be applied to the variant only.")
	if coat != null:
		for pair in [["base_texture", "albedo_texture"], ["normal_texture", "normal_texture"], ["roughness_texture", "roughness_texture"]]:
			check(coat.get_shader_parameter(pair[0]) == source.mesh.surface_get_material(0).get(pair[1]), "Both rabbits must share the same original texture resources.")
	var portrait: Texture2D = load(CATALOG.portrait_path("pink_rabbit"))
	check(portrait != null and portrait.get_size() == Vector2(512,512), "The fantasy rabbit must have its own rendered shop portrait.")
	check(CATALOG.entry("pink_rabbit").price == 0 and CATALOG.entry("rabbit").price == 1500, "The trial coat must be free without changing the original rabbit's price.")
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
