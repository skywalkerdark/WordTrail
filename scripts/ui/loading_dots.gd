extends Control
## Shared lightweight activity indicator; hidden loaders do no animation work.
const UI = preload("res://scripts/ui/menu_theme.gd")
const CYCLE_SECONDS := 1.2
const DOT_DELAY := 0.16
var _elapsed := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(100, 30)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()

func _on_visibility_changed() -> void:
	_elapsed = 0.0
	set_process(is_visible_in_tree())
	queue_redraw()

func _process(delta: float) -> void:
	_elapsed = fposmod(_elapsed + delta, CYCLE_SECONDS)
	queue_redraw()

func _draw() -> void:
	for dot in range(3):
		var phase := fposmod(_elapsed - dot * DOT_DELAY, CYCLE_SECONDS) / CYCLE_SECONDS
		var pulse := pow(maxf(0.0, sin(phase * TAU)), 2.0)
		var center := Vector2(size.x * 0.5 + (dot - 1) * 24.0, size.y * 0.5 + 3.0 - pulse * 6.0)
		var radius := 3.5 + pulse * 1.5
		draw_circle(center, radius + 3.0, Color(UI.GOLD, pulse * 0.12), true, -1.0, true)
		draw_circle(center, radius, Color(UI.GOLD, 0.35 + pulse * 0.65), true, -1.0, true)
