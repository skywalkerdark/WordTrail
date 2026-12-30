extends SceneTree
## Independent speech mixing, real UI changes, old settings and persisted values.
var checks := 0
var failures := 0
var events: Array[StringName] = []
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 4) -> void:
	for i in range(count): await process_frame
func run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/voice-volume.cfg"
	root.get_node("CourseProgress").persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	var legacy := ConfigFile.new()
	legacy.set_value("audio", "sound", 0.25)
	legacy.set_value("audio", "music", 0.4)
	legacy.save(settings.storage_path)
	settings.load_settings()
	check(is_equal_approx(settings.voice_volume, 0.25), "Existing profiles must retain their previous pronunciation level.")
	legacy.set_value("audio", "sound", 0.0)
	legacy.save(settings.storage_path)
	settings.load_settings()
	check(settings.voice_volume == 0.0, "An old muted profile must stay muted on migration.")
	settings.set_option("sound_volume", 0.0)
	settings.set_option("voice_volume", 0.65)
	settings.set_option("music_volume", 0.4)
	check(settings.save_settings() == OK, "The independent voice preference must save.")
	settings.voice_volume = 0.1
	settings.load_settings()
	check(is_equal_approx(settings.voice_volume, 0.65) and settings.sound_volume == 0.0 and is_equal_approx(settings.music_volume, 0.4), "Reload must preserve all three independent volume levels.")
	for value in [-10.0, 5.0, NAN, "broken"]:
		settings.set_option("voice_volume", value)
		var expected: float = 0.0 if value is float and value < 0.0 else 1.0 if value is float and value > 1.0 else settings.DEFAULTS.voice_volume
		check(is_equal_approx(settings.voice_volume, expected), "Voice input must clamp finite values and reject corrupt data.")
	var corrupt := ConfigFile.new()
	corrupt.set_value("audio", "voice", "broken")
	corrupt.save(settings.storage_path)
	settings.load_settings()
	check(is_equal_approx(settings.voice_volume, settings.DEFAULTS.voice_volume), "Corrupt saved voice settings must fall back safely.")
	var audio = root.get_node("GameAudio")
	audio.sound_requested.connect(func(kind, _stream): events.append(kind))
	audio.set_gameplay(true)
	settings.set_option("sound_volume", 0.0)
	settings.set_option("voice_volume", 0.65)
	var speech_bus := AudioServer.get_bus_index("WordTrailSpeech")
	var effects_bus := AudioServer.get_bus_index("WordTrailEffects")
	var music_bus := AudioServer.get_bus_index("WordTrailMusic")
	check(not AudioServer.is_bus_mute(speech_bus) and AudioServer.is_bus_mute(effects_bus) and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(speech_bus)), 0.65), "Voice must remain audible at its own gain while effects are muted.")
	audio.play_word("ro_egg")
	audio.play_sentence("ro_egg")
	audio.play_click()
	check(events == [&"speech", &"speech"] and audio._speech.stream == audio._sentence_clips.ro_egg, "Both word and sentence recordings must work independently of effects.")
	settings.set_option("voice_volume", 0.0)
	settings.set_option("sound_volume", 0.8)
	events.clear()
	audio.play_word("ro_egg")
	audio.play_sentence("ro_egg")
	audio.play_click()
	check(events == [&"ui"] and AudioServer.is_bus_mute(speech_bus) and not AudioServer.is_bus_mute(effects_bus), "Muting voice must suppress words and sentences while preserving UI effects.")
	check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(music_bus)), settings.music_volume), "Voice changes must not change the music bus level.")
	# A recording already playing when its slider reaches zero must not duck music.
	audio._speech.play()
	audio._music.volume_db = 0.0
	audio._process(0.1)
	check(audio._music.volume_db > -2.0, "Muted pronunciation must not duck the background as if it were audible.")
	audio.stop_word()
	settings.set_option("voice_volume", 0.6)
	paused = true
	events.clear()
	audio.play_word("ro_egg")
	audio.play_sentence("ro_egg")
	check(events.is_empty(), "Independent voice volume must preserve gameplay pause restrictions.")
	paused = false
	audio._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	audio.play_word("ro_egg", false)
	check(events.is_empty(), "Backgrounding must still prevent speech.")
	audio._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var panel = load("res://scripts/ui/settings_menu.gd").new()
	root.add_child(panel)
	panel.open()
	await frames()
	var slider: HSlider = panel._sliders.voice_volume
	slider.value = 0.32
	check(is_equal_approx(settings.voice_volume, 0.32) and panel._values.voice_volume.text == "32%" and is_equal_approx(settings.sound_volume, 0.8), "The actual settings slider must immediately update only voice and its percentage.")
	panel.close()
	settings.voice_volume = 0.1
	settings.load_settings()
	check(is_equal_approx(settings.voice_volume, 0.32), "Closing settings must persist the new slider value.")
	settings.reset_defaults()
	check(is_equal_approx(slider.value, settings.DEFAULTS.voice_volume) and settings.voice_volume == settings.DEFAULTS.voice_volume, "Restore defaults must include the voice slider.")
	panel.free()
	for player in audio.get_children():
		if player is AudioStreamPlayer:
			player.stream_paused = false
			player.stop()
			player.stream = null
	audio._sentence_clips.clear()
	# With --fixed-fps, scene frames can outrun the real audio mixing thread.
	# Let its queued Ogg playback releases complete before the engine shuts down.
	OS.delay_msec(80)
	await frames(8)
	print("VOICE VOLUME TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
