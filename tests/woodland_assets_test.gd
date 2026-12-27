extends SceneTree
const ASSETS = preload("res://scripts/world/woodland_assets.gd")
const CATALOG = preload("res://data/locations/location_catalog.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func run() -> void:
	check(CATALOG.WOODLAND_VARIANTS.trees.size() == 5 and CATALOG.WOODLAND_VARIANTS.bushes.size() == 5 and CATALOG.WOODLAND_VARIANTS.grass.size() == 10 and CATALOG.WOODLAND_VARIANTS.flowers.size() == 5 and CATALOG.WOODLAND_VARIANTS.rocks.size() == 3, "The forest must offer exactly the requested species counts.")
	for kind in ["trunks", "leaves", "bushes", "rocks", "grass", "flowers"]:
		var catalog_kind: String = "trees" if kind in ["trunks", "leaves"] else kind
		var shapes := {}
		for variant in range(CATALOG.WOODLAND_VARIANTS[catalog_kind].size()):
			var mesh: Mesh = ASSETS.mesh(kind, variant)
			check(mesh == ASSETS.mesh(kind, variant), "Repeated plants must share one cached mesh.")
			check(mesh.get_surface_count() == 1, "Each species must use a single batched surface.")
			var arrays := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var wind_weights: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			check(vertices.size() >= 12 and vertices.size() % 3 == 0 and normals.size() == vertices.size() and colors.size() == vertices.size() and wind_weights.size() == vertices.size(), "Every model must contain complete triangles, normals and vertex colors.")
			var finite := true
			var fits := true
			for i in range(vertices.size()):
				finite = finite and vertices[i].is_finite() and normals[i].is_finite() and normals[i].length() > 0.9 and colors[i].a > 0.999 and wind_weights[i].is_finite() and wind_weights[i].y >= 0.0 and wind_weights[i].y <= 1.0
				if kind == "trunks" and vertices[i].y < 2.0: fits = fits and Vector2(vertices[i].x, vertices[i].z).length() <= 0.34
				if kind == "bushes": fits = fits and Vector2(vertices[i].x, vertices[i].z).length() <= 1.05
			check(finite, "Species geometry must be finite, opaque and correctly normalised: %s/%d" % [kind, variant])
			check(fits, "New plants must retain the existing walking/obstacle clearance: %s/%d" % [kind, variant])
			var fingerprint := hash(vertices)
			check(not shapes.has(fingerprint), "Different species must have different shapes, not just recolors: %s/%d" % [kind, variant])
			shapes[fingerprint] = true
			if kind == "bushes":
				# Even the smallest solid bush must rise above the tallest walk-through grass.
				check(mesh.get_aabb().end.y * 0.65 > 1.1 and minf(mesh.get_aabb().size.x, mesh.get_aabb().size.z) > 1.25, "Solid undergrowth must clearly show both its height and obstacle footprint: %d" % variant)
			if kind == "grass": check(mesh.get_aabb().end.y < 0.82 and vertices.size() / 3 <= 80, "Grass must remain low and inexpensive enough to batch thousands of tufts.")
			if kind == "flowers": check(mesh.get_aabb().end.y <= 0.7 and vertices.size() / 3 < 220, "Flowers must remain below letters and use a compact opaque mesh.")
			if kind != "rocks":
				var distant: Mesh = ASSETS.mesh(kind, variant, 1)
				check(distant == ASSETS.mesh(kind, variant, 1) and distant != mesh, "LOD must be cached independently from the detailed source.")
				check(distant.get_faces().size() < mesh.get_faces().size() and distant.get_aabb().end.y <= mesh.get_aabb().end.y + 0.2, "LOD must simplify geometry while retaining the species height.")
			var fresh: Mesh = ASSETS.new().build(kind, variant)
			check(fresh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == vertices, "The same species must rebuild deterministically across launches.")
	print("WOODLAND ASSETS TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
