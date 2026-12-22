extends Node
## Preloaded streams and a fixed voice pool avoid creating players during pickups.
const MUSIC = preload("res://assets/audio/meadow.wav")
const CLICK = preload("res://assets/audio/click.wav")
const CORRECT = preload("res://assets/audio/correct.wav")
const WRONG = preload("res://assets/audio/wrong.wav")
const COMPLETE = preload("res://assets/audio/complete.wav")
var _music: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _voice_index := 0
var _backgrounded := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus_name in ["WordTrailMusic", "WordTrailEffects"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
	_music = AudioStreamPlayer.new()
	_music.stream = MUSIC
	_music.bus = "WordTrailMusic"
	add_child(_music)
	for i in range(4):
		var voice := AudioStreamPlayer.new()
		voice.bus = "WordTrailEffects"
		add_child(voice)
		_voices.append(voice)
	GameSettings.changed.connect(_apply_levels)
	_apply_levels()
	if DisplayServer.get_name() != "headless":
		_music.play()


func _apply_levels() -> void:
	for item in [["WordTrailMusic", GameSettings.music_volume], ["WordTrailEffects", GameSettings.sound_volume]]:
		var index := AudioServer.get_bus_index(item[0])
		AudioServer.set_bus_mute(index, item[1] <= 0.0)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(item[1], 0.0001)))


func play_click() -> void:
	play_effect(CLICK)


func play_effect(stream: AudioStream) -> void:
	if DisplayServer.get_name() == "headless" or _backgrounded or _voices.is_empty():
		return
	var voice := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	voice.stream = stream
	voice.play()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_backgrounded = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_backgrounded = false
	else:
		return
	if is_instance_valid(_music):
		_music.stream_paused = _backgrounded
	for voice in _voices:
		voice.stream_paused = _backgrounded
