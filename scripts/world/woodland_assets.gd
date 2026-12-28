extends RefCounted
## Cached natural silhouettes for spatial batching; no per-leaf nodes.
static var _cache := {}
var _detail := 0
var _surface: SurfaceTool
var _rng := RandomNumberGenerator.new()

static func mesh(kind: String, variant: int, detail: int = 0) -> Mesh:
	var key := "%s_%d_%d" % [kind, variant, detail]
	if not _cache.has(key):
		var author = load("res://scripts/world/woodland_assets.gd").new()
		_cache[key] = author.build(kind, variant, detail)
	return _cache[key]

func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_surface.set_color(color)
	for p in [a, c, b]:
		# Preserve local wind weight when instances are baked into world-space tiles.
		_surface.set_uv(Vector2(0.0, smoothstep(0.02, 0.55, p.y)))
		_surface.add_vertex(p)

func painted_tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	# Shared positions receive shared paint: interpolation never exposes mesh edges.
	var points := [a, b, c]
	var colors := [ca, cb, cc]
	for index in [0, 2, 1]:
		_surface.set_color(colors[index])
		_surface.set_uv(Vector2(0.0, smoothstep(0.02, 0.55, points[index].y)))
		_surface.add_vertex(points[index])


func bark_color(at: Vector3, base: Color) -> Color:
	var grain := sin(at.y * 1.7 + at.x * 3.1) * cos(at.z * 2.6 - at.y * 0.4)
	return base.darkened(0.035 * (0.5 + grain * 0.5))


func bark_point(rings: Array[PackedVector3Array], side: int, u: float, t: float) -> Vector3:
	var segments := rings.size() - 1
	var section := mini(floori(t * segments), segments - 1)
	var v := t * segments - section
	var next := (side + 1) % rings[section].size()
	var a := rings[section][side]
	var b := rings[section + 1][side]
	var c := rings[section][next]
	var d := rings[section + 1][next]
	# Follow the actual two triangles, rather than a different curved surface.
	if u + v <= 1.0: return a + (c - a) * u + (b - a) * v
	return d + (b - d) * (1.0 - u) + (c - d) * (1.0 - v)


func birch_marks(rings: Array[PackedVector3Array], right: Vector3, up: Vector3) -> void:
	var sides := rings[0].size()
	for mark in range(64):
		var side := (mark * 5 + mark / 8) % sides
		var t := 0.025 + mark / 64.0 * 0.9 + sin(mark * 2.31) * 0.003
		var half_height := 0.0012 + (0.5 + sin(mark * 1.7) * 0.5) * 0.0008
		var u := 0.14 + (1.0 + sin(mark * 3.7)) * 0.13
		var width := 0.28 + (0.5 + cos(mark * 1.9) * 0.5) * 0.16
		var angle := (side + 0.5) * TAU / sides
		var offset := (right * cos(angle) + up * sin(angle)) * 0.0015
		var a := bark_point(rings, side, u, t - half_height) + offset
		var b := bark_point(rings, side, u + 0.03, t + half_height) + offset
		var c := bark_point(rings, side, u + width, t - half_height * 0.7) + offset
		var d := bark_point(rings, side, u + width - 0.02, t + half_height * 0.65) + offset
		var color := Color("6b6d63").lightened((0.5 + sin(mark * 2.3) * 0.5) * 0.05)
		tri(a, b, c, color)
		tri(c, b, d, color)


func tube(from: Vector3, to: Vector3, radius: float, tip: float, color: Color, birch: bool = false) -> void:
	var direction := (to - from).normalized()
	var right := direction.cross(Vector3.FORWARD if absf(direction.z) < 0.9 else Vector3.RIGHT).normalized()
	var up := right.cross(direction).normalized()
	var rings: Array[PackedVector3Array] = []
	var segments := (3 if radius > 0.08 else 1) if _detail > 0 else (4 if radius > 0.08 else 2)
	var sides := (6 if radius > 0.08 else 4) if _detail > 0 else (8 if radius > 0.08 else 5)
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
			var next := (i + 1) % sides
			var a := rings[j][i]
			var b := rings[j + 1][i]
			var c := rings[j][next]
			var d := rings[j + 1][next]
			painted_tri(a, b, c, bark_color(a, color), bark_color(b, color), bark_color(c, color))
			painted_tri(c, b, d, bark_color(c, color), bark_color(b, color), bark_color(d, color))
	if birch and radius > 0.08: birch_marks(rings, right, up)

func leaf(at: Vector3, direction: Vector3, width: float, color: Color) -> void:
	var side := direction.normalized().cross(Vector3.UP if absf(direction.normalized().y) < 0.85 else Vector3.FORWARD).normalized() * width
	var middle := at + direction * 0.48 + Vector3.UP * width * 0.28
	if _detail > 0:
		# Same four outline points, two folded triangles instead of four.
		tri(at, middle - side, at + direction, color)
		tri(at, at + direction, middle + side, color.lightened(0.04))
		return
	tri(at, middle - side, middle, color)
	tri(at, middle, middle + side, color.lightened(0.04))
	tri(middle - side, at + direction, middle, color)
	tri(middle, at + direction, middle + side, color.lightened(0.04))

func needles(from: Vector3, to: Vector3, spread: float, color: Color) -> void:
	var along := (to - from).normalized()
	var horizontal := along.cross(Vector3.UP).normalized()
	if _detail > 0:
		# Keep each branch fan's outline; sub-pixel individual needles disappear.
		for tilt in [-0.55, 0.8]:
			var side := horizontal.rotated(along, tilt) * spread
			tri(from - along * 0.12, from + side + along * 0.1, to, color)
			tri(from - along * 0.12, to, from - side + along * 0.1, color.lightened(0.04))
		return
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

func berry(at: Vector3, radius: float, color: Color) -> void:
	# Eight opaque triangles: small berries and flower centres without sphere nodes.
	var rim := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	for i in range(4):
		tri(at + Vector3.UP * radius, at + rim[(i + 1) % 4] * radius, at + rim[i] * radius, color)
		tri(at - Vector3.UP * radius, at + rim[i] * radius, at + rim[(i + 1) % 4] * radius, color.darkened(0.12))

func heart_leaf(at: Vector3, direction: Vector3, width: float, color: Color) -> void:
	if _detail > 0:
		leaf(at, direction, width, color)
		return
	var side := direction.normalized().cross(Vector3.UP).normalized() * width
	var middle := at + direction * 0.46 + Vector3.UP * width * 0.22
	var outline := [at, at + direction * 0.48 - side, at + direction * 0.9 - side * 0.5, at + direction * 0.76, at + direction * 0.9 + side * 0.5, at + direction * 0.48 + side]
	for i in range(outline.size()): tri(middle, outline[i], outline[(i + 1) % outline.size()], color.lightened(0.03 * (i % 2)))

func blossom(at: Vector3, radius: float, petals: int, color: Color, centre: Color, rise: float = 0.22) -> void:
	for i in range(petals):
		var angle := i * TAU / petals
		leaf(at, Vector3(cos(angle) * radius, radius * rise, sin(angle) * radius), radius * 0.45, color)
	berry(at + Vector3.UP * radius * 0.15, radius * 0.22, centre)

func broadleaf_tree(rowan: bool, trunks: bool) -> void:
	var height := 6.3 if rowan else 7.0
	var bark := Color("8b8067") if rowan else Color("68513d")
	if trunks: tube(Vector3(0, -0.12, 0), Vector3(0.1, height, 0.06), 0.18 if rowan else 0.29, 0.03, bark)
	var count := 17 if rowan else 20
	for i in range(count):
		var t := float(i) / count
		var angle := i * 2.399
		var outward := Vector3(cos(angle), 0, sin(angle))
		var start := Vector3(0, 2.8 + t * (height - 3.0 if rowan else 2.7), 0)
		var reach := (1.8 + sin(i * 2.3) * 0.4) * (1.0 - t * 0.5) if rowan else 2.4 * (1.0 - t * 0.35) + sin(i * 2.3) * 0.25
		var end := start + outward * reach + Vector3.UP * (0.55 if rowan else 0.8)
		if trunks:
			tube(start, end, 0.045 if rowan else 0.075, 0.01, bark)
		for fork in range(3):
			var side := outward.cross(Vector3.UP)
			var tip := start.lerp(end, 0.6 + fork * 0.18) + side * (fork - 1) * 0.5 + Vector3.UP * 0.2
			if trunks:
				tube(start.lerp(end, 0.45), tip, 0.02, 0.004, bark)
			elif rowan:
				for fan in range(2):
					var axis := outward.rotated(Vector3.UP, (fan - 0.5) * 1.2) * 0.65 + Vector3.UP * 0.1
					for j in range(1, 6, 2 if _detail > 0 else 1):
						var at := tip + axis * (j / 6.0)
						for sign_value in [-1.0, 1.0]:
							leaf(at, side * sign_value * 0.29 + outward * 0.08 + Vector3.UP * 0.04, 0.08, Color("527541").lightened(j * 0.013))
				if fork == 2 and i % 2 == 0:
					for j in range(5): berry(tip + Vector3(sin(j * 2.4) * 0.09, -0.1 + (j % 2) * 0.06, cos(j * 2.4) * 0.09), 0.047, Color("bd5737"))
			else:
				for j in range(8 if _detail > 0 else 18):
					var offset := Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.25, 0.55), _rng.randf_range(-0.5, 0.5))
					var toward := Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.06, 0.16), _rng.randf_range(-0.4, 0.4))
					leaf(tip + offset, toward, 0.26 if _detail > 0 else 0.18, Color("4c6a35").lerp(Color("819447"), _rng.randf()))

func tree(variant: int, trunks: bool) -> void:
	if variant >= 3:
		broadleaf_tree(variant == 4, trunks)
		return
	var birch := variant == 2
	var height := 7.4 if birch else 7.7 if variant == 0 else 6.6
	if trunks:
		tube(Vector3(0, -0.12, 0), Vector3(0.12, height, 0.08), 0.19 if birch else 0.28, 0.025, Color("d5d3c4") if birch else Color("70503a"), birch)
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
				for j in range(7 if _detail > 0 else 14):
					var offset := Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.25, 0.3), _rng.randf_range(-0.4, 0.4))
					leaf(center + offset, Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.2, 0.25), _rng.randf_range(-0.25, 0.25)), 0.21 if _detail > 0 else 0.15, Color("648344").lerp(Color("a4b45e"), _rng.randf()))
		else:
			for j in range(4):
				var center := start.lerp(end, 0.25 + j * 0.23)
				var side := direction.cross(Vector3.UP)
				for sign_value in [-1.0, 1.0]:
					needles(center, center + direction * 0.65 + side * 0.25 * sign_value, 0.35 * (1 - t * 0.45), Color("365b3d").lerp(Color("607b42"), _rng.randf()))

func shrub(variant: int) -> void:
	# Tall, full silhouettes distinguish solid undergrowth from walk-through grass.
	# Keep the existing horizontal obstacle footprint and deterministic placement.
	if variant == 0: # Large arching fern, with broad paired leaflets and visible stems.
		for i in range(9):
			var outward := Vector3(cos(i * 2.399), 0, sin(i * 2.399))
			var arch := outward * 0.4 + Vector3.UP * 1.65
			tube(Vector3.ZERO, arch, 0.025, 0.012, Color("466b43"))
			tube(arch, outward * 0.8 + Vector3.UP * 1.27, 0.012, 0.003, Color("466b43"))
			for j in range(1, 8, 2 if _detail > 0 else 1):
				var t := j / 8.0
				var at := outward * t * 0.8 + Vector3.UP * sin(t * PI * 0.75) * 1.8
				var side := outward.cross(Vector3.UP)
				for sign_value in [-1.0, 1.0]:
					leaf(at, side * sign_value * 0.34 * (1 - t * 0.6) + outward * 0.14, 0.09 * (1 - t * 0.5), Color("2d6947").lightened(t * 0.12))
	elif variant == 3: # Dense, upright blue-green juniper, rather than a low grass-like tuft.
		for i in range(9):
			var outward := Vector3(cos(i * 2.399), 0, sin(i * 2.399))
			var end := outward * 0.57 + Vector3.UP * (1.35 + (i % 3) * 0.18)
			tube(Vector3.ZERO, end, 0.03, 0.007, Color("65533f"))
			for j in range(4):
				var at := end * (0.2 + j * 0.23)
				needles(at, at + outward * 0.26 + Vector3.UP * 0.18, 0.23, Color("315f62"))
			if i % 3 == 0: berry(end * 0.8, 0.065, Color("98b4cf"))
	else:
		var hazel := variant == 2
		var rose := variant == 4
		for i in range(6 if rose else 8):
			var outward := Vector3(cos(i * 2.399), 0, sin(i * 2.399))
			var end := outward * 0.56 + Vector3.UP * (1.5 + (i % 3) * (0.18 if hazel else 0.14))
			tube(Vector3.ZERO, end, 0.035 if hazel else 0.025, 0.007, Color("665742"))
			for j in range(6):
				var at := end * (0.22 + j * 0.15)
				var side := outward.cross(Vector3.UP)
				for sign_value in [-1.0, 1.0]:
					var color := Color("356342").lerp(Color("648b46") if hazel else Color("487c5c"), _rng.randf())
					leaf(at, side * sign_value * (0.36 if hazel else 0.3) + outward * 0.15 + Vector3.UP * 0.17, 0.2 if hazel else 0.14, color)
			if rose:
				if i % 2 == 0: blossom(end, 0.2, 5, Color("ef9abd"), Color("f3ce69"))
				else: berry(end - Vector3.UP * 0.06, 0.085, Color("d76b3f"))
			elif not hazel:
				for j in range(3): berry(end * (0.55 + j * 0.12) + Vector3(0.08, -0.02, -0.04), 0.065, Color("8198db"))

func rock_color(at: Vector3, variant: int) -> Color:
	var base: Color = [Color("85877f"), Color("878a7c"), Color("aaaca3")][variant]
	var grain := sin(at.x * 2.4 + at.y * 0.7) * cos(at.z * 2.0 - at.y * 0.6)
	var color := base.darkened((0.5 + grain * 0.5) * 0.035)
	if variant == 1:
		# One coherent, softly edged moss cap, independent of the triangulation.
		var field := at.y + at.x * 0.45 - at.z * 0.25 + sin(at.x * 2.4 + at.z * 1.8) * 0.13
		color = color.lerp(Color("758154"), smoothstep(0.27, 0.75, field) * 0.85)
	return color


func rock_tri(a: Vector3, b: Vector3, c: Vector3, variant: int) -> void:
	painted_tri(a, b, c, rock_color(a, variant), rock_color(b, variant), rock_color(c, variant))


func rock(variant: int) -> void:
	var rings: Array[PackedVector3Array] = []
	var ring_y: Array = [-0.48, -0.34, -0.08, 0.28, 0.68]
	var ring_radius: Array = [0.42, 0.70, 0.86, 0.68, 0.34]
	for j in range(ring_y.size()):
		var ring := PackedVector3Array()
		for i in range(9):
			var a := i * TAU / 9
			var r: float = ring_radius[j] * (0.84 + _rng.randf() * 0.16)
			ring.append(Vector3(cos(a) * r * (0.91 + cos(i * 1.7) * 0.08),
				ring_y[j] + _rng.randf_range(-0.035, 0.035),
				sin(a) * r * (0.88 + sin(i * 1.3) * 0.07)))
		rings.append(ring)
	for j in range(ring_y.size() - 1):
		for i in range(9):
			var n := (i + 1) % 9
			rock_tri(rings[j][i], rings[j + 1][i], rings[j][n], variant)
			rock_tri(rings[j][n], rings[j + 1][i], rings[j + 1][n], variant)
	var top := Vector3(0.02, 0.86, -0.03)
	for i in range(9):
		var n := (i + 1) % 9
		rock_tri(rings[4][i], top, rings[4][n], variant)

func grass(variant: int) -> void:
	if variant == 5 or variant == 8: # Clover and wood sorrel: two different low leaf shapes.
		for i in range(2 if _detail > 0 else 3):
			var angle := i * 2.399
			var at := Vector3(cos(angle) * 0.13, 0.14 + i * 0.025, sin(angle) * 0.13)
			leaf(Vector3.ZERO, at, 0.006, Color("738653"))
			for j in range(3):
				var a := j * TAU / 3 + angle
				var axis := Vector3(cos(a) * 0.14, 0.015, sin(a) * 0.14)
				if variant == 8: heart_leaf(at, axis, 0.065, Color("7e9b50"))
				else: leaf(at, axis, 0.075, Color("547b42"))
		return
	if variant == 9: # Creeping clubmoss, with upright evergreen shoots.
		for i in range(4):
			var outward := Vector3(cos(i * 2.399), 0, sin(i * 2.399))
			for j in range(0, 4, 3 if _detail > 0 else 1):
				var at := outward * j * 0.075 + Vector3.UP * 0.02
				leaf(at, Vector3.UP * (0.14 + j * 0.025) + outward * 0.04, 0.035, Color("4b7949").lightened(j * 0.035))
		return
	var counts := [7, 5, 4, 5, 3, 0, 3, 5]
	var heights := [0.36, 0.46, 0.72, 0.48, 0.28, 0.0, 0.26, 0.4]
	var widths := [0.012, 0.034, 0.018, 0.015, 0.014, 0.0, 0.01, 0.035]
	var colors := [Color("708c69"), Color("6c8847"), Color("728e4e"), Color("83904f"), Color("b0a16c"), Color.WHITE, Color("87916a"), Color("647a40")]
	for i in range(mini(counts[variant], 3) if _detail > 0 else counts[variant]):
		var a := i * 2.399
		var outward := Vector3(cos(a), 0, sin(a))
		var height: float = heights[variant] * _rng.randf_range(0.8, 1.1)
		var bend := 0.9 if variant == 3 else 0.16 if variant == 2 else 0.35
		leaf(outward * 0.035, Vector3.UP * height + outward * height * bend, widths[variant], colors[variant].lightened(_rng.randf() * 0.1))
	if variant in [4, 6, 7]:
		for i in range(1 if _detail > 0 else 2):
			var top := Vector3(cos(i * 2.4) * 0.1, 0.56 + i * 0.05, sin(i * 2.4) * 0.1)
			leaf(Vector3.ZERO, top, 0.005, colors[variant])
			for j in range(4):
				var side := Vector3(cos(j * 2.4), 0, sin(j * 2.4))
				var at := top - Vector3.UP * j * 0.035
				var reach := 0.12 if variant == 6 else 0.045
				leaf(at, side * reach + Vector3.UP * 0.035, 0.009 if variant == 6 else 0.02, Color("b8af83") if variant != 7 else Color("ab9568"))

func bell(at: Vector3, radius: float, color: Color) -> void:
	for layer in range(2):
		for i in range(6):
			var points: Array[Vector3] = []
			for corner in [Vector2(i, layer), Vector2(i + 1, layer), Vector2(i, layer + 1), Vector2(i + 1, layer + 1)]:
				var a: float = corner.x * TAU / 6
				var r: float = radius * (0.35 + corner.y * 0.32)
				points.append(at + Vector3(cos(a) * r, -corner.y * radius * 0.8, sin(a) * r))
			tri(points[0], points[1], points[2], color)
			tri(points[1], points[3], points[2], color.lightened(0.05))

func flower(variant: int) -> void:
	var height := [0.38, 0.22, 0.36, 0.62, 0.34][variant] as float
	tube(Vector3.ZERO, Vector3.UP * height, 0.008, 0.004, Color("667d41"))
	if variant == 1:
		for i in range(3): heart_leaf(Vector3.UP * 0.06, Vector3(cos(i * 2.399) * 0.16, 0.025, sin(i * 2.399) * 0.16), 0.07, Color("5c7f46"))
	else:
		for i in range(3):
			var a := i * 2.399
			leaf(Vector3.UP * height * 0.35, Vector3(cos(a) * 0.15, 0.08, sin(a) * 0.15), 0.065 if variant == 4 else 0.025, Color("708b47"))
	var top := Vector3.UP * height
	match variant:
		0: blossom(top, 0.12, 10, Color("eee7d4"), Color("d0ab51"))
		1:
			# The violet faces sideways, with a taller lower petal.
			for i in range(5):
				var a := i * TAU / 5 - PI * 0.5
				var axis := Vector3(cos(a) * 0.1, sin(a) * (0.11 if i == 0 else 0.08), 0)
				var side := Vector3(-sin(a), cos(a), 0) * 0.035
				var middle := top + axis * 0.5 + Vector3.BACK * 0.015
				tri(top, middle - side, middle, Color("8d81b5"))
				tri(top, middle, middle + side, Color("9b8ec4"))
				tri(middle - side, top + axis, middle, Color("8d81b5"))
				tri(middle, top + axis, middle + side, Color("9b8ec4"))
			berry(top + Vector3.BACK * 0.02, 0.02, Color("dbc580"))
		2: blossom(top, 0.09, 5, Color("d9bd55"), Color("c0a044"), 0.8)
		3:
			for i in range(3):
				var end := top + Vector3(cos(i * 2.4) * 0.13, -i * 0.1, sin(i * 2.4) * 0.13)
				tube(top - Vector3.UP * i * 0.1, end, 0.005, 0.003, Color("667d41"))
				bell(end, 0.065, Color("839bc4"))
		4:
			for i in range(18):
				var angle := i * 2.399
				var y := -0.025 + (i % 4) * 0.025
				var outward := Vector3(cos(angle), 0, sin(angle))
				leaf(top + outward * 0.03 + Vector3.UP * y, outward * 0.05 + Vector3.UP * 0.045, 0.02, Color("bc7e9c").lightened((i % 3) * 0.08))

func build(kind: String, variant: int, detail: int = 0) -> Mesh:
	_detail = detail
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