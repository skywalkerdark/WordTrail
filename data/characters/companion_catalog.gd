extends RefCounted
## Prices are integer cents, like the earned course wallet. Fox is the free starter.
const STARTER := "fox"
const ENTRIES := [
	{"id": "fox", "name": "Лисичка", "price": 0, "scale": 3.0},
	{"id": "bunny", "name": "Зайчик", "price": 1500, "scale": 0.85},
	{"id": "rabbit", "name": "Кролик", "price": 1500, "scale": 0.85},
	{"id": "fawn", "name": "Оленятко", "price": 2500, "scale": 0.8},
	{"id": "squirrel", "name": "Білочка", "price": 3500, "scale": 0.9},
	{"id": "capybara", "name": "Капібара", "price": 4500, "scale": 1.1},
	{"id": "wolf", "name": "Вовченя", "price": 5500, "scale": 1.0},
	{"id": "bear_cub", "name": "Ведмежатко", "price": 6500, "scale": 1.0},
	{"id": "monkey", "name": "Мавпеня", "price": 7500, "scale": 0.95},
	{"id": "panda", "name": "Панденя", "price": 8500, "scale": 1.0},
	{"id": "jaguar", "name": "Ягуарчик", "price": 10000, "scale": 1.05},
]


static func entry(id: String) -> Dictionary:
	for item in ENTRIES:
		if item.id == id: return item
	return {}


static func model_path(id: String) -> String:
	if id == "fox": return "res://assets/models/fox/bake3d-fox-animated.glb"
	return "res://assets/models/fawn_organic/fawn_rigged.glb" if id == "fawn" else "res://assets/models/companions/%s/%s.glb" % [id, id]


static func portrait_path(id: String) -> String:
	return "res://assets/portraits/companions/%s.png" % id
