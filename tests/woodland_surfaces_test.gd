extends SceneTree
const ASSETS = preload("res://scripts/world/woodland_assets.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
 checks += 1
 if not value:
  failures += 1
  push_error(message)
func run() -> void:
 for detail in [0, 1]:
  for variant in range(3):
   var arrays := ASSETS.mesh("rocks", variant, detail).surface_get_arrays(0)
   var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
   var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
   var shared := {}
   var consistent := true
   for i in range(vertices.size()):
    if shared.has(vertices[i]) and not shared[vertices[i]].is_equal_approx(colors[i]): consistent = false
    shared[vertices[i]] = colors[i]
   check(consistent and shared.size() < vertices.size(), "Rock color must agree at shared vertices, including the top cap; no triangle-shaped paint seams.")
  var birch := ASSETS.mesh("trunks", 2, detail).surface_get_arrays(0)
  var vertices: PackedVector3Array = birch[Mesh.ARRAY_VERTEX]
  var colors: PackedColorArray = birch[Mesh.ARRAY_COLOR]
  var small_marks := true
  var marks := 0
  for i in range(0, vertices.size(), 3):
   if colors[i].r > 0.6 or colors[i + 1].r > 0.6 or colors[i + 2].r > 0.6: continue
   marks += 1
   var low_y := minf(vertices[i].y, minf(vertices[i + 1].y, vertices[i + 2].y))
   var high_y := maxf(vertices[i].y, maxf(vertices[i + 1].y, vertices[i + 2].y))
   var area := (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i]).length() * 0.5
   small_marks = small_marks and high_y - low_y < 0.1 and area < 0.01
  check(marks > 0 and small_marks, "Birch must have small horizontal bark marks, never dark metre-high panels, in both detail levels.")
 print("WOODLAND SURFACES TESTS: %d checks, %d failures" % [checks, failures])
 quit(1 if failures else 0)
