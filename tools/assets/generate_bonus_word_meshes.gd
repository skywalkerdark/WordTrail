extends SceneTree
const BANK = preload("res://data/words/romanian_bank.gd")
const LETTERS = preload("res://assets/letters/romanian_letters.res")
func _initialize() -> void:
	var library: MeshLibrary
	var error := OK
	DirAccess.make_dir_recursive_absolute("res://assets/letters/bonus")
	for index in range(BANK.ENTRIES.size()):
		if index % 10 == 0: library = MeshLibrary.new()
		var word: String = BANK.ENTRIES[index].answer
		var width := 0.0
		for glyph in word:
			var mesh: Mesh = LETTERS.get_item_mesh(LETTERS.find_item_by_name(glyph))
			width += mesh.get_aabb().size.x + .12
		width -= .12
		var size_scale := minf(.72,4.0/width)
		var cursor := -width*.5
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for glyph in word:
			var mesh: Mesh = LETTERS.get_item_mesh(LETTERS.find_item_by_name(glyph))
			var bounds := mesh.get_aabb()
			var transform := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size_scale),Vector3((cursor-bounds.position.x)*size_scale,0,0))
			for surface in range(mesh.get_surface_count()): builder.append_from(mesh,surface,transform)
			cursor += bounds.size.x + .12
		var combined := builder.commit()
		combined.resource_name = word
		library.create_item(index % 10)
		library.set_item_name(index % 10,word)
		library.set_item_mesh(index % 10,combined)
		if index % 10 == 9:
			error = ResourceSaver.save(library,"res://assets/letters/bonus/module_%02d.res" % (index / 10 + 1),ResourceSaver.FLAG_COMPRESS)
			if error != OK: break
	print("BONUS WORD MESHES: 10 module libraries, error %d" % error)
	quit(0 if error == OK else 1)
