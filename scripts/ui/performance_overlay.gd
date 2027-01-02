extends CanvasLayer
## Always-visible version; optional half-second FPS average, also during pause.
const INTERVAL_USEC := 500000
var _label: Label
var _started := 0
var _frames := 0
var average_fps := 0.0
var _fps_enabled := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 101
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color("eeeede"))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_label.offset_left = -300
	_label.offset_top = -32
	_label.offset_right = -12
	_label.offset_bottom = -10
	GameSettings.changed.connect(_sync)
	_sync()

func _sync() -> void:
	if not _label.text.is_empty() and _fps_enabled == GameSettings.show_fps: return
	visible = true
	_fps_enabled = GameSettings.show_fps
	set_process(_fps_enabled)
	_started = Time.get_ticks_usec()
	_frames = 0
	average_fps = 0.0
	_label.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	if _fps_enabled: _label.text = "FPS: — · " + _label.text

func _process(_delta: float) -> void:
	sample(Time.get_ticks_usec())

func sample(now: int) -> void:
	if not _fps_enabled: return
	_frames += 1
	var elapsed := now - _started
	if elapsed < INTERVAL_USEC: return
	average_fps = float(_frames) * 1000000.0 / elapsed
	_label.text = "FPS: %.1f · v%s" % [average_fps, ProjectSettings.get_setting("application/config/version")]
	_frames = 0
	_started = now
