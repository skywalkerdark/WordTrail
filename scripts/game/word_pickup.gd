extends "res://scripts/game/letter_pickup.gd"
## Only the active module's ten words are loaded; no runtime text extrusion.
const BANK = preload("res://data/words/course_bank.gd")
static var _word_library: MeshLibrary
static var _loaded_module := -1
func _mesh_for(value: String) -> Mesh:
	if BANK.remote():
		var index: int = BANK.service().get_node("/root/CourseProgress").selection.get("module", 0)
		var library: MeshLibrary = CONTENT_BANK.service().mesh_library(BANK.MODULES[index].get("word_mesh_asset_id"))
		if library != null:
			var item := library.find_item_by_name(value)
			if item >= 0: return library.get_item_mesh(item)
		return _compose_word(value)
	var module_index := -1
	for i in range(BANK.ENTRIES.size()):
		if BANK.ENTRIES[i].answer == value:
			module_index = i / 10
			break
	if module_index < 0: return null
	if _loaded_module != module_index:
		_word_library = load("res://assets/letters/bonus/module_%02d.res" % (module_index+1))
		_loaded_module = module_index
	return _word_library.get_item_mesh(_word_library.find_item_by_name(value))


func _compose_word(value: String) -> Mesh:
	var letters: MeshLibrary = CONTENT_BANK.service().mesh_library(CONTENT_BANK.service().active.alphabet.document.mesh_asset_id)
	if letters == null: return null
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cursor := 0.0
	for glyph in value:
		var item := letters.find_item_by_name(glyph)
		if item < 0: return null
		var mesh := letters.get_item_mesh(item)
		var box := mesh.get_aabb()
		for surface in range(mesh.get_surface_count()):
			tool.append_from(mesh, surface, Transform3D(Basis.IDENTITY, Vector3(cursor - box.position.x, 0, 0)))
		cursor += box.size.x + 0.12
	return tool.commit()
