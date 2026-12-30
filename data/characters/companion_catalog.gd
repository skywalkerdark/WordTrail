extends RefCounted
## Prices are integer cents, like the earned course wallet. Fox is the free starter.
const STARTER := "fox"
# Keep the full registry for old inventories and retained model assets.
const AVAILABLE_IDS := ["fox", "rabbit", "fawn", "stag", "arctic_fox", "pink_rabbit", "moon_rabbit", "moon_fawn", "golden_stag", "wolf", "moon_wolf"]
const ENTRIES := [
	{"id": "fox", "name": "Лисичка", "price": 0, "scale": 3.0},
	{"id": "arctic_fox", "name": "Песець", "price": 0, "scale": 3.0, "fox_rig": true},
	{"id": "bunny", "name": "Зайчик", "price": 1500, "scale": 0.85},
	{"id": "rabbit", "name": "Кролик", "price": 1500, "scale": 0.85},
	{"id": "pink_rabbit", "name": "Рожевий кролик", "price": 0, "scale": 0.85, "rabbit_rig": true},
	{"id": "moon_rabbit", "name": "Місячний кролик", "price": 0, "scale": 0.85, "rabbit_rig": true},
	{"id": "fawn", "name": "Оленятко", "price": 2500, "scale": 0.8, "imported": true},
	{"id": "moon_fawn", "name": "Місячне оленятко", "price": 0, "scale": 0.8, "imported": true, "fawn_rig": true},
	{"id": "doe", "name": "Олениця", "price": 3000, "scale": 0.85, "imported": true},
	{"id": "stag", "name": "Олень", "price": 6000, "scale": 0.85, "imported": true},
	{"id": "golden_stag", "name": "Сонячний олень", "price": 0, "scale": 0.85, "imported": true, "animation_source": "stag"},
	{"id": "rat", "name": "Щурик", "price": 2000, "scale": 1.0, "imported": true},
	{"id": "mouflon", "name": "Муфлон", "price": 5000, "scale": 1.0, "imported": true},
	{"id": "squirrel", "name": "Білочка", "price": 3500, "scale": 0.9},
	{"id": "capybara", "name": "Капібара", "price": 4500, "scale": 1.1},
	{"id": "wolf", "name": "Вовченя", "price": 5500, "scale": 1.0, "imported": true, "native_wolf_rig": true},
	{"id": "moon_wolf", "name": "Місячний вовк", "price": 0, "scale": 1.0, "imported": true, "native_wolf_rig": true},
	{"id": "bear_cub", "name": "Ведмежатко", "price": 6500, "scale": 1.0},
	{"id": "monkey", "name": "Мавпеня", "price": 7500, "scale": 0.95},
	{"id": "panda", "name": "Панденя", "price": 8500, "scale": 1.0},
	{"id": "jaguar", "name": "Ягуарчик", "price": 10000, "scale": 1.05},
]


static func entry(id: String) -> Dictionary:
	for item in ENTRIES:
		if item.id == id: return item
	return {}


static func is_available(id: String) -> bool:
	return AVAILABLE_IDS.has(id)


static func shop_entries() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for id in AVAILABLE_IDS: items.append(entry(id))
	return items


static func model_path(id: String) -> String:
	if id == "fox": return "res://assets/models/fox/bake3d-fox-animated.glb"
	return "res://assets/models/companions/%s/%s.glb" % [id, id]


static func portrait_path(id: String) -> String:
	return "res://assets/portraits/companions/%s.png" % id
