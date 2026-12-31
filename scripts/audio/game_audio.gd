extends Node
const CONTENT_BANK = preload("res://data/words/course_bank.gd")
## Imported streams and separate fixed pools keep movement from stealing rewards.
signal sound_requested(kind: StringName, stream: AudioStream)
const SPEECH_BANK = preload("res://scripts/audio/speech_bank.gd")
const MUSIC = preload("res://assets/audio/meadow.wav")
const AMBIENCE = preload("res://assets/audio/ambience.wav")
const CLICK = preload("res://assets/audio/click.wav")
const CORRECT = preload("res://assets/audio/correct.wav")
const WRONG = preload("res://assets/audio/wrong.wav")
const COMPLETE = preload("res://assets/audio/complete.wav")
const TIMEOUT = preload("res://assets/audio/timeout.wav")
const GAME_OVER = preload("res://assets/audio/game_over.wav")
const TICK = preload("res://assets/audio/tick.wav")
const JUMP = preload("res://assets/audio/jump.wav")
const LAND = preload("res://assets/audio/land.wav")
const SNIFF = preload("res://assets/audio/sniff.wav")
const STEPS: Array[AudioStream] = [preload("res://assets/audio/step_1.wav"), preload("res://assets/audio/step_2.wav"), preload("res://assets/audio/step_3.wav")]
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _sniff: AudioStreamPlayer
var _speech: AudioStreamPlayer
var _sentence_clips: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _footsteps: Array[AudioStreamPlayer] = []
var _motion: Array[AudioStreamPlayer] = []
var _voice_gameplay: Array[bool] = [false, false, false, false]
var _voice_index := 0
var _step_voice := 0
var _motion_voice := 0
var _last_step := -1
var _backgrounded := false
var _in_game := false
var _was_paused := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for bus_name in ["WordTrailMusic", "WordTrailEffects", "WordTrailSpeech"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
	_speech = _player("WordTrailSpeech")
	_music = _player("WordTrailMusic")
	_music.stream = MUSIC
	_ambience = _player("WordTrailEffects")
	_ambience.stream = AMBIENCE
	_ambience.volume_db = -8.0
	_sniff = _player("WordTrailEffects")
	for i in range(4):
		_voices.append(_player("WordTrailEffects"))
		# Four paws may overlap briefly while the gait changes into a gallop.
		_footsteps.append(_player("WordTrailEffects"))
	for i in range(2):
		_motion.append(_player("WordTrailEffects"))
	GameSettings.changed.connect(_apply_levels)
	_apply_levels()
	if DisplayServer.get_name() != "headless":
		_music.play()
		_ambience.play()


func _player(bus_name: String) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = bus_name
	add_child(voice)
	return voice


func _apply_levels() -> void:
	for item in [["WordTrailMusic", GameSettings.music_volume], ["WordTrailEffects", GameSettings.sound_volume], ["WordTrailSpeech", GameSettings.voice_volume]]:
		var index := AudioServer.get_bus_index(item[0])
		AudioServer.set_bus_mute(index, item[1] <= 0.0)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(item[1], 0.0001)))


func _process(delta: float) -> void:
	var is_paused := get_tree().paused
	if is_paused != _was_paused:
		_was_paused = is_paused
		_sync_pause()
	var speaking := _speech.playing and not _speech.stream_paused and GameSettings.voice_volume > 0.0
	var music_target := -14.0 if speaking else -7.0 if is_paused else -2.0 if _in_game else 0.0
	_music.volume_db = move_toward(_music.volume_db, music_target, delta * (80.0 if speaking else 16.0))
	var ambient_target := -16.0 if speaking else -7.0 if _in_game else -11.0
	_ambience.volume_db = move_toward(_ambience.volume_db, ambient_target, delta * 16.0)


func set_gameplay(active: bool) -> void:
	_in_game = active
	stop_word()
	# Stop short movement sounds when a result or a scene transition interrupts.
	stop_movement()
	stop_sniff()
	for voice in _voices:
		voice.stop()


func stop_movement() -> void:
	for voice in _footsteps:
		voice.stop()
	for voice in _motion:
		voice.stop()


func _allowed(gameplay: bool, for_speech: bool = false) -> bool:
	var volume: float = GameSettings.voice_volume if for_speech else GameSettings.sound_volume
	return not _backgrounded and volume > 0.0 and (not gameplay or (_in_game and not get_tree().paused))


func _start(kind: StringName, voice: AudioStreamPlayer, stream: AudioStream, gain_db: float, pitch: float) -> void:
	voice.stream = stream
	voice.volume_db = gain_db
	voice.pitch_scale = pitch
	voice.stream_paused = false
	sound_requested.emit(kind, stream)
	# Logic tests can observe requests without running hundreds of dummy voices.
	if DisplayServer.get_name() != "headless":
		voice.play()


func play_click() -> void:
	play_effect(CLICK, -2.0, 1.0, false)


func play_effect(stream: AudioStream, gain_db: float = 0.0, pitch: float = 1.0, gameplay: bool = true) -> void:
	if not _allowed(gameplay) or _voices.is_empty():
		return
	var index := _voice_index
	_voice_index = (_voice_index + 1) % _voices.size()
	_voice_gameplay[index] = gameplay
	_start(&"feedback" if gameplay else &"ui", _voices[index], stream, gain_db, pitch)


func play_step(run_weight: float, front: bool) -> void:
	if not _allowed(true):
		return
	_last_step = (_last_step + _rng.randi_range(1, STEPS.size() - 1)) % STEPS.size()
	# The WAVs already carry the quiet B mix; only vary contact strength slightly.
	var gain := (0.0 if front else -2.0) + run_weight + _rng.randf_range(-0.8, 0.8)
	var pitch := _rng.randf_range(0.97, 1.03) + run_weight * 0.06
	_start(&"step", _footsteps[_step_voice], STEPS[_last_step], gain, pitch)
	_step_voice = (_step_voice + 1) % _footsteps.size()


func play_motion(stream: AudioStream, gain_db: float = 0.0) -> void:
	if not _allowed(true):
		return
	_start(&"motion", _motion[_motion_voice], stream, gain_db, _rng.randf_range(0.97, 1.03))
	_motion_voice = (_motion_voice + 1) % _motion.size()


func play_sniff() -> void:
	if not _allowed(true) or not is_instance_valid(_sniff):
		return
	_sniff.stream = SNIFF
	_sniff.volume_db = -12.0
	_sniff.pitch_scale = _rng.randf_range(0.96, 1.04)
	_sniff.play()


func stop_sniff() -> void:
	if is_instance_valid(_sniff):
		_sniff.stop()


func refresh_pause() -> void:
	_was_paused = get_tree().paused
	_sync_pause()


func _sync_pause() -> void:
	_speech.stream_paused = _backgrounded or get_tree().paused
	_music.stream_paused = _backgrounded
	_ambience.stream_paused = _backgrounded or get_tree().paused
	for i in range(_voices.size()):
		_voices[i].stream_paused = _backgrounded or (get_tree().paused and _voice_gameplay[i])
	for voice in _footsteps:
		voice.stream_paused = _backgrounded or get_tree().paused
	for voice in _motion:
		voice.stream_paused = _backgrounded or get_tree().paused
	if is_instance_valid(_sniff):
		_sniff.stream_paused = _backgrounded or get_tree().paused


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_backgrounded = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_backgrounded = false
	else:
		return
	if is_instance_valid(_music):
		_sync_pause()


func _exit_tree() -> void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()


func play_word(id: String, gameplay: bool = true) -> void:
	if not CONTENT_BANK.service().active.is_empty():
		if _allowed(gameplay, true): _play_downloaded_voice(id, false)
		return
	if not _allowed(gameplay, true) or not SPEECH_BANK.CLIPS.has(id):
		return
	_play_pronunciation(SPEECH_BANK.CLIPS[id])


func play_sentence(id: String, gameplay: bool = true) -> void:
	if not CONTENT_BANK.service().active.is_empty():
		if _allowed(gameplay, true): _play_downloaded_voice(id, true)
		return
	if not _allowed(gameplay, true) or not SPEECH_BANK.CLIPS.has(id): return
	# Cache only recordings actually used; do not load 100 extra streams when
	# the loader closes or an ordinary word lesson starts.
	if not _sentence_clips.has(id):
		var path := "res://assets/audio/speech/ro_sentences/%s.ogg" % id
		if not ResourceLoader.exists(path): return
		_sentence_clips[id] = load(path)
	_play_pronunciation(_sentence_clips[id])


func _play_pronunciation(stream: AudioStream) -> void:
	# Words and sentences share one voice, pause handling and music ducking.
	_speech.stop()
	_start(&"speech",_speech,stream,0.0,1.0)


func stop_word() -> void:
	if CONTENT_BANK.service().enabled: DisplayServer.tts_stop()
	if is_instance_valid(_speech):
		_speech.stop()


func _play_downloaded_voice(id: String, sentence: bool) -> void:
	var stream: AudioStream = CONTENT_BANK.service().speech(id, sentence)
	if stream != null:
		_play_pronunciation(stream)
		return
	var word: Dictionary = CONTENT_BANK.service().entry(id)
	if word.is_empty(): return
	var text: String = str(word.get("bonus", {}).get("template", "")).replace("{word}", word.answer.to_lower()) if sentence else word.answer
	var language: String = CONTENT_BANK.service().active.course.target_language
	var voices: PackedStringArray = DisplayServer.tts_get_voices_for_language(language)
	if not voices.is_empty():
		DisplayServer.tts_speak(text, voices[0], roundi(GameSettings.voice_volume * 100), 1.0, 0.75)
