extends Control
## A fixed, prewarmed batch: no particles, textures or nodes allocated on pickup.
const COUNT := 96
const PALETTE := [Color("#ffd36d"), Color("#ff8f91"), Color("#95e2b4"),
	Color("#7fd7ed"), Color("#c2a5f2")]
var elapsed := 0.0
var pieces: Array[Dictionary] = []
var _star := PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 73193
	for i in range(COUNT):
		var side := -1.0 if i % 2 == 0 else 1.0
		pieces.append({"start": Vector2(0.5 + side * 0.37, 0.8),
			"velocity": Vector2(-side * rng.randf_range(0.12, 0.38), -rng.randf_range(0.75, 1.05)),
			"delay": rng.randf_range(0.0, 0.24), "spin": rng.randf_range(-8.0, 8.0),
			"size": rng.randf_range(6.0, 11.0), "color": PALETTE[i % PALETTE.size()]})
	for i in range(10):
		_star.append(Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (1.0 if i % 2 == 0 else 0.43))


func _draw() -> void:
	for i in range(pieces.size()):
		var piece := pieces[i]
		var t: float = elapsed - piece.delay
		if t < 0.0: continue
		var at: Vector2 = (piece.start + piece.velocity * t + Vector2(0.0, 0.31 * t * t)) * size
		var color: Color = piece.color
		color.a = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(2.3, 3.0, elapsed))
		var width: float = piece.size * clampf(size.y / 720.0, 0.65, 1.5)
		draw_set_transform(at, t * piece.spin, Vector2(width, width))
		if i % 6 == 0:
			draw_colored_polygon(_star, color)
		else:
			draw_rect(Rect2(-0.5, -0.24, 1.0, 0.48), color)
	draw_set_transform(Vector2.ZERO)
