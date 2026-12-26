extends RefCounted
## Prices can be enabled later; both locations are owned during this playtest.
const DEFAULT := "enchanted_meadow"
const ENTRIES := [
	{"id": DEFAULT, "name": "Зачарована галявина", "description": "Казкові дерева, квіти й лагідні пагорби", "test_owned": true},
	{"id": "pine_woodland", "name": "Сосновий бір", "description": "Сосни, берези, папороті та лісова стежка", "test_owned": true},
]
const MEADOW_PARAMETERS := {
	"world_size": Vector2(100, 100), "terrain_cell_size": 1.5, "hill_height": 3.5,
	"tree_count": 100, "bush_count": 140, "rock_count": 90,
	"grass_count": 6000, "flower_count": 500, "start_clearing_radius": 5.0, "obstacle_gap": 2.0,
}
const WOODLAND_PARAMETERS := {
	"world_size": Vector2(120, 120), "terrain_cell_size": 1.5, "hill_height": 4.8,
	"tree_count": 95, "bush_count": 85, "rock_count": 70,
	"grass_count": 8500, "flower_count": 180, "start_clearing_radius": 5.0, "obstacle_gap": 1.8,
}

static func entry(id: String) -> Dictionary:
	for item in ENTRIES:
		if item.id == id: return item
	return {}

static func initial_owned() -> Array:
	var owned: Array = []
	for item in ENTRIES:
		if item.test_owned: owned.append(item.id)
	return owned

static func portrait_path(id: String) -> String:
	return "res://assets/portraits/locations/%s.png" % id