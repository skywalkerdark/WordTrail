extends "res://scripts/game/letter_pickup.gd"
## Only the active module's ten words are loaded; no runtime text extrusion.
const BANK = preload("res://data/words/romanian_bank.gd")
static var _word_library: MeshLibrary
static var _loaded_module := -1
func _mesh_for(value: String) -> Mesh:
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
