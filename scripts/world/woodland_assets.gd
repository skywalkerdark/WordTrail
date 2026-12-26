extends RefCounted
## Natural silhouettes built once and shared by MultiMesh; no per-leaf nodes.
static var _cache := {}
var _surface: SurfaceTool
var _rng := RandomNumberGenerator.new()

static func mesh(kind: String, variant: int) -> Mesh:
	var key := "%s_%d" % [kind, variant]
	if not _cache.has(key):
		var author = load("res://scripts/world/woodland_assets.gd").new()
		_cache[key] = author.build(kind, variant)
	return _cache[key]

func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_surface.set_color(color)
	for p in [a, c, b]: _surface.add_vertex(p)

func tube(from: Vector3, to: Vector3, radius: float, tip: float, color: Color, birch: bool = false) -> void:
	var direction := (to - from).normalized()
	var right := direction.cross(Vector3.FORWARD if absf(direction.z) < 0.9 else Vector3.RIGHT).normalized()
	var up := right.cross(direction).normalized()
	var rings: Array[PackedVector3Array] = []
	var segments := 4 if radius > 0.08 else 2
	var sides := 8 if radius > 0.08 else 5
	for j in range(segments + 1):
		var t := float(j) / segments
		var center := from.lerp(to, t) + right * sin(t * PI) * radius * 0.4
		var ring := PackedVector3Array()
		for i in range(sides):
			var angle := i * TAU / sides
			var r := lerpf(radius, tip, t) * (1 + sin(i * 2.7 + j * 0.3) * 0.07)
			ring.append(center + (right * cos(angle) + up * sin(angle)) * r)
		rings.append(ring)
	for j in range(segments):
		for i in range(sides):
			var shade := color.darkened(0.12 * (i % 3))
			if birch and (j + i * 3) % 7 == 0: shade = Color("565b50")
			var next := (i + 1) % sides
			tri(rings[j][i], rings[j + 1][i], rings[j][next], shade)
			tri(rings[j][next], rings[j + 1][i], rings[j + 1][next], shade)

func leaf(at: Vector3, direction: Vector3, width: float, color: Color) -> void:
	var side := direction.normalized().cross(Vector3.UP if absf(direction.normalized().y) < 0.85 else Vector3.FORWARD).normalized() * width
	var middle := at + direction * 0.48 + Vector3.UP * width * 0.28
	tri(at, middle - side, middle, color)
	tri(at, middle, middle + side, color.lightened(0.04))
	tri(middle - side, at + direction, middle, color)
	tri(middle, at + direction, middle + side, color.lightened(0.04))

func needles(from: Vector3, to: Vector3, spread: float, color: Color) -> void:
	var along := (to - from).normalized()
	var horizontal := along.cross(Vector3.UP).normalized()
	# Two folded fans cross along each twig: foliage has depth from ground level.
	for tilt in [-0.55, 0.8]:
		var side := horizontal.rotated(along, tilt)
		for i in range(5):
			var t := i / 5.0
			var center := from.lerp(to, t)
			var reach := spread * (1.0 - t * 0.7)
			for sign_value in [-1.0, 1.0]:
				var end: Vector3 = center + side * reach * sign_value - along * reach * 0.15 + Vector3.DOWN * reach * 0.23
				tri(center - along * 0.12, end, center + along * 0.22, color.lightened(t * 0.07))

func tree(variant: int, trunks: bool) -> void:
	var birch := variant == 2
	var height := 7.4 if birch else 7.7 if variant == 0 else 6.6
	if trunks:
		tube(Vector3(0, -0.12, 0), Vector3(0.12, height, 0.08), 0.19 if birch else 0.28, 0.025, Color("d3ceae") if birch else Color("70503a"), birch)
	var count := 24 if birch else 38
	for i in range(count):
		var t := float(i) / count
		var angle := i * 2.399 + variant * 0.8
		var y := (3.4 + t * 3.6) if birch else (2.5 + t * (height - 2.8))
		var radius := (1.8 + sin(i * 3.4) * 0.6) * (1.0 - t * 0.55) if birch else 2.25 * pow(1.0 - t, 0.65) + 0.15
		var direction := Vector3(cos(angle), 0, sin(angle))
		var start := Vector3(0.02, y, 0.02)
		var end := start + direction * radius + Vector3.UP * (0.6 if birch else -0.18)
		if trunks:
			tube(start, end, 0.052 * (1 - t * 0.65), 0.009, Color("b9b6a1") if birch else Color("75553d"), birch)
		elif birch:
			for cluster in range(3):
				var center := start.lerp(end, 0.5 + cluster * 0.24)
				for j in range(14):
					var offset := Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.25, 0.3), _rng.randf_range(-0.4, 0.4))
					leaf(center + offset, Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.2, 0.25), _rng.randf_range(-0.25, 0.25)), 0.15, Color("648344").lerp(Color("a4b45e"), _rng.randf()))
		else:
			for j in range(4):
				var center := start.lerp(end, 0.25 + j * 0.23)
				var side := direction.cross(Vector3.UP)
				for sign_value in [-1.0, 1.0]:
					needles(center, center + direction * 0.65 + side * 0.25 * sign_value, 0.35 * (1 - t * 0.45), Color("365b3d").lerp(Color("607b42"), _rng.randf()))

func shrub(variant: int) -> void:
	if variant == 0: # Arching fern fronds with paired leaflets.
		for i in range(9):
			var angle := i * 2.399
			var outward := Vector3(cos(angle), 0, sin(angle))
			for j in range(1, 8):
				var t := j / 8.0
				var at := outward * t * 0.64 + Vector3.UP * sin(t * PI * 0.75) * 0.78
				var side := outward.cross(Vector3.UP)
				for sign_value in [-1.0, 1.0]:
					leaf(at, side * sign_value * 0.22 * (1 - t * 0.7) + outward * 0.09, 0.04 * (1 - t * 0.65), Color("52783d").lightened(t * 0.12))
	else:
		for i in range(8):
			var angle := i * 2.399
			var end := Vector3(cos(angle) * 0.55, 0.55 + (i % 3) * 0.16, sin(angle) * 0.55)
			tube(Vector3.ZERO, end, 0.018, 0.006, Color("665742"))
			for j in range(8):
				var at := end * (0.35 + j * 0.08)
				var toward := Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.05, 0.22), _rng.randf_range(-0.3, 0.3))
				leaf(at, toward, 0.09, Color("567b40").lerp(Color("839951"), _rng.randf()))

func rock(variant: int) -> void:
	var rings: Array[PackedVector3Array] = []
	for j in range(5):
		var ring := PackedVector3Array()
		var y := -0.35 + j * 0.3375
		var radius := sin((j / 4.0) * PI) * 0.82 + 0.12
		for i in range(9):
			var a := i * TAU / 9
			var r := radius * (0.83 + _rng.randf() * 0.17)
			ring.append(Vector3(cos(a) * r, y + _rng.randf_range(-0.03, 0.03), sin(a) * r))
		rings.append(ring)
	for j in range(4):
		for i in range(9):
			var n := (i + 1) % 9
			var color := Color("85867b").lerp(Color("aaab9e"), _rng.randf())
			if j > 1 and (i + variant) % 3 == 0: color = Color("66744a")
			tri(rings[j][i], rings[j + 1][i], rings[j][n], color)
			tri(rings[j][n], rings[j + 1][i], rings[j + 1][n], color)
	for i in range(9): tri(rings[4][i], Vector3(0, 1, 0), rings[4][(i + 1) % 9], Color("7f895f"))

func grass(variant: int) -> void:
	for i in range(7):
		var a := i * 2.399
		var length := 0.21 + _rng.randf() * (0.25 if variant != 2 else 0.42)
		var outward := Vector3(cos(a), 0, sin(a))
		leaf(outward * 0.035, Vector3.UP * length + outward * length * 0.35, 0.012 + _rng.randf() * 0.012, Color("71894d").lerp(Color("a1a864"), _rng.randf()))

func flower(variant: int) -> void:
	var height := 0.35 + variant * 0.05
	tube(Vector3.ZERO, Vector3.UP * height, 0.008, 0.004, Color("667d41"))
	for i in range(3):
		var a := i * 2.399
		leaf(Vector3.UP * height * 0.35, Vector3(cos(a) * 0.13, 0.08, sin(a) * 0.13), 0.025, Color("708b47"))
	for i in range(6):
		var a := i * TAU / 6
		leaf(Vector3.UP * height, Vector3(cos(a) * 0.075, 0.015, sin(a) * 0.075), 0.035, [Color("e5dfc6"), Color("a4a0be"), Color("d4bc6b")][variant])

func build(kind: String, variant: int) -> Mesh:
	_rng.seed = 71243 + variant * 17
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"trunks": tree(variant, true)
		"leaves": tree(variant, false)
		"bushes": shrub(variant)
		"rocks": rock(variant)
		"grass": grass(variant)
		"flowers": flower(variant)
	_surface.generate_normals()
	return _surface.commit()