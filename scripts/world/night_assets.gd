extends "res://scripts/world/woodland_assets.gd"
## Reuse the original forest meshes; only five luminous ground plants are new.
const WOODLAND = preload("res://scripts/world/woodland_assets.gd")
static var _night_cache := {}
var _emissive := false

static func mesh(kind: String, variant: int, detail: int = 0) -> Mesh:
	if kind != "flowers": return WOODLAND.mesh(kind, variant, detail)
	var key := "%d_%d" % [variant, detail]
	if not _night_cache.has(key):
		_night_cache[key] = load("res://scripts/world/night_assets.gd").new().build(kind, variant, detail)
	return _night_cache[key]

func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_surface.set_color(color)
	for point in [a, c, b]:
		# UV.x is a glow mask, UV.y retains the shared wind weight.
		_surface.set_uv(Vector2(1.0 if _emissive else 0.0, smoothstep(0.02, 0.55, point.y)))
		_surface.add_vertex(point)

func mushroom(at: Vector3, height: float, radius: float, color: Color) -> void:
	tube(at, at + Vector3.UP * height, 0.024, 0.017, Color("a0b9ce"))
	var top := at + Vector3.UP * height
	_emissive = true
	var sides := 6 if _detail > 0 else 10
	for i in range(sides):
		var a := i * TAU / sides
		var b := (i + 1) * TAU / sides
		var inner_left := top + Vector3(cos(a)*radius*0.65, radius*0.30, sin(a)*radius*0.65)
		var inner_right := top + Vector3(cos(b)*radius*0.65, radius*0.30, sin(b)*radius*0.65)
		var left := top + Vector3(cos(a)*radius,0,sin(a)*radius)
		var right := top + Vector3(cos(b)*radius,0,sin(b)*radius)
		tri(top+Vector3.UP*radius*0.46,inner_left,inner_right,color.lightened(0.04))
		tri(inner_left,left,inner_right,color)
		tri(inner_right,left,right,color)
		tri(top-Vector3.UP*0.012,right,left,color.darkened(0.16))
	_emissive = false

func flower(variant: int) -> void:
	if variant in [2, 3]:
		var color := Color("b794ff") if variant == 2 else Color("63dfff")
		mushroom(Vector3(-0.12,0,0),0.44 if variant == 3 else 0.36,0.15 if variant == 3 else 0.19,color)
		mushroom(Vector3(0.16,0,0.12),0.30 if variant == 3 else 0.24,0.11 if variant == 3 else 0.13,color.lightened(0.06))
		if _detail == 0: mushroom(Vector3(0.04, 0, -0.17), 0.17, 0.10, color)
		return
	var height := 0.48 if variant == 0 else 0.32 if variant == 1 else 0.57
	tube(Vector3.ZERO, Vector3.UP * height, 0.009, 0.004, Color("538e84"))
	for i in range(2):
		var angle := i * 2.4
		leaf(Vector3.UP * height * 0.35, Vector3(cos(angle)*0.2, 0.06, sin(angle)*0.2), 0.06, Color("528e85"))
	_emissive = true
	var top := Vector3.UP * height
	if variant == 0:
		bell(top, 0.12, Color("8accff"))
		bell(top + Vector3(0.16, -0.11, 0), 0.08, Color("b8adff"))
	else:
		blossom(top, 0.15 if variant == 1 else 0.20, 7 if variant == 1 else 5,
			Color("c9e7ff") if variant == 1 else Color("8aafff"), Color("90e6ef"), 0.12 if variant == 1 else 0.65)
	_emissive = false
