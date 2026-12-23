extends SceneTree
## Bake extrusion once on the development machine, never during a pickup.
const BANK = preload("res://data/words/word_bank.gd")
const OUTPUT := "res://assets/letters/ukrainian_letters.res"


func _initialize() -> void:
	var error := _bake(BANK.ALPHABET, OUTPUT)
	if error == OK:
		error = _bake(BANK.ROMANIAN.ALPHABET, "res://assets/letters/romanian_letters.res")
	quit(0 if error == OK else 1)


func _bake(alphabet: String, output: String) -> Error:
	var library := MeshLibrary.new()
	for index in range(alphabet.length()):
		var glyph := alphabet.substr(index, 1)
		var source := TextMesh.new()
		source.text = glyph
		source.font = ThemeDB.fallback_font
		source.font_size = 96
		source.pixel_size = 0.012
		source.depth = 0.18
		source.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		source.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var mesh := ArrayMesh.new()
		mesh.resource_name = glyph
		for surface in range(source.get_surface_count()):
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(surface))
		if mesh.get_surface_count() == 0:
			push_error("No geometry for " + glyph)
			return ERR_CANT_CREATE
		library.create_item(index)
		library.set_item_name(index, glyph)
		library.set_item_mesh(index, mesh)
	DirAccess.make_dir_recursive_absolute("res://assets/letters")
	var error := ResourceSaver.save(library, output, ResourceSaver.FLAG_COMPRESS)
	print("Baked %d letter meshes: %s (error %d)" % [library.get_item_list().size(), output, error])
	return error
