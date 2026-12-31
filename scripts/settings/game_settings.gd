extends Node
## User preferences survive scene changes and application restarts.
signal changed
signal save_failed(error: int)
enum Quality { LOW, BALANCED, HIGH }
const DEFAULTS := {"sound_volume": 0.7, "voice_volume": 0.7, "music_volume": 0.2, "camera_sensitivity": 1.0, "turn_speed": 1.0, "graphics_quality": Quality.BALANCED, "show_fps": false, "child_mode": true, "study_mode": 1}
var storage_path := "user://settings.cfg"
var sound_volume := 0.7
var voice_volume := 0.7
var music_volume := 0.2
var camera_sensitivity := 1.0
var turn_speed := 1.0
var graphics_quality := Quality.BALANCED
var show_fps := false
var child_mode := true
var study_mode := 1
var _save_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.4
	_save_timer.timeout.connect(save_settings)
	add_child(_save_timer)
	load_settings()


func _number(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	if not (value is float or value is int) or not is_finite(float(value)):
		return fallback
	return clampf(float(value), minimum, maximum)


func load_settings() -> void:
	var config := ConfigFile.new()
	config.load(storage_path)
	sound_volume = _number(config.get_value("audio", "sound", DEFAULTS.sound_volume), DEFAULTS.sound_volume, 0.0, 1.0)
	# Existing settings inherit the old speech level once, then save independently.
	voice_volume = _number(config.get_value("audio", "voice", sound_volume), DEFAULTS.voice_volume, 0.0, 1.0)
	music_volume = _number(config.get_value("audio", "music", DEFAULTS.music_volume), DEFAULTS.music_volume, 0.0, 1.0)
	camera_sensitivity = _number(config.get_value("controls", "camera", DEFAULTS.camera_sensitivity), DEFAULTS.camera_sensitivity, 0.4, 2.0)
	turn_speed = _number(config.get_value("controls", "turn_speed", DEFAULTS.turn_speed), DEFAULTS.turn_speed, 0.5, 2.0)
	graphics_quality = int(_number(config.get_value("graphics", "quality", DEFAULTS.graphics_quality), DEFAULTS.graphics_quality, Quality.LOW, Quality.HIGH))
	var fps_value = config.get_value("graphics", "show_fps", false)
	show_fps = fps_value if fps_value is bool else false
	var child_value = config.get_value("learning", "child_mode", true)
	child_mode = child_value if child_value is bool else true
	study_mode = int(_number(config.get_value("learning", "mode", 1), 1, 0, 1))
	changed.emit()


func set_option(option: String, value: Variant) -> void:
	match option:
		"sound_volume": sound_volume = _number(value, DEFAULTS.sound_volume, 0.0, 1.0)
		"voice_volume": voice_volume = _number(value, DEFAULTS.voice_volume, 0.0, 1.0)
		"music_volume": music_volume = _number(value, DEFAULTS.music_volume, 0.0, 1.0)
		"camera_sensitivity": camera_sensitivity = _number(value, DEFAULTS.camera_sensitivity, 0.4, 2.0)
		"turn_speed": turn_speed = _number(value, DEFAULTS.turn_speed, 0.5, 2.0)
		"graphics_quality": graphics_quality = int(_number(value, DEFAULTS.graphics_quality, Quality.LOW, Quality.HIGH))
		"show_fps": show_fps = value if value is bool else false
		"child_mode": child_mode = value if value is bool else true
		"study_mode": study_mode = int(_number(value, 1, 0, 1))
		_: return
	changed.emit()
	# Sliders update immediately; disk writes are debounced instead of per pixel.
	_save_timer.start()


func save_settings() -> Error:
	_save_timer.stop()
	var config := ConfigFile.new()
	config.set_value("audio", "sound", sound_volume)
	config.set_value("audio", "voice", voice_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("controls", "camera", camera_sensitivity)
	config.set_value("controls", "turn_speed", turn_speed)
	config.set_value("graphics", "quality", graphics_quality)
	config.set_value("graphics", "show_fps", show_fps)
	config.set_value("learning", "child_mode", child_mode)
	config.set_value("learning", "mode", study_mode)
	var error := config.save(storage_path)
	if error != OK:
		save_failed.emit(error)
	return error


func reset_defaults() -> void:
	for option in DEFAULTS:
		set_option(option, DEFAULTS[option])


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(_save_timer) and not _save_timer.is_stopped():
		save_settings()


func _exit_tree() -> void:
	if is_instance_valid(_save_timer) and not _save_timer.is_stopped():
		save_settings()
