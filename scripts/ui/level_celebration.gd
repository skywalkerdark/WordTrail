extends CanvasLayer
## Presentation only: scores and saves are committed before the celebration starts.
signal finished
const CONFETTI = preload("res://scripts/ui/confetti_burst.gd")
const DURATION := 3.0
var active := false
var elapsed := 0.0
var _animator: Node
var _root: Control
var _confetti: Control
var _banner: VBoxContainer
var _word: Label


func _ready() -> void:
	layer = 12
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_confetti = CONFETTI.new()
	_root.add_child(_confetti)
	_confetti.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner = VBoxContainer.new()
	_root.add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.anchor_top = 0.35
	_banner.anchor_bottom = 0.35
	_banner.offset_left = -420
	_banner.offset_right = 420
	_banner.add_theme_constant_override("separation", 6)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Label.new()
	title.text = "Чудова робота!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color("#ffd36d"))
	_banner.add_child(title)
	_word = Label.new()
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.add_theme_font_size_override("font_size", 27)
	_banner.add_child(_word)
	for label in [title, _word]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_outline_color", Color("#102c25"))
		label.add_theme_constant_override("outline_size", 8)
	visible = false
	set_process(false)


func play(actor: CharacterBody3D, original: String, answer: String) -> void:
	cancel()
	_animator = actor.fox_animator
	_animator.begin_celebration()
	_word.text = answer if original == answer or original.is_empty() else original + "  →  " + answer
	elapsed = 0.0
	active = true
	visible = true
	set_process(true)
	_present()


func _process(delta: float) -> void:
	elapsed = minf(elapsed + delta, DURATION)
	_present()
	if elapsed >= DURATION:
		cancel()
		finished.emit()


func _present() -> void:
	_animator.set_celebration_progress(elapsed / DURATION)
	_confetti.elapsed = elapsed
	_confetti.queue_redraw()
	_banner.modulate.a = smoothstep(0.0, 0.2, elapsed) * (1.0 - smoothstep(2.6, DURATION, elapsed))
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2.ONE * (1.0 + sin(elapsed * TAU * 1.6) * 0.025)


func cancel() -> void:
	if is_instance_valid(_animator):
		_animator.end_celebration()
	_animator = null
	active = false
	visible = false
	set_process(false)


func _exit_tree() -> void:
	cancel()
