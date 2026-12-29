extends SceneTree
var _checks := 0
var _failures := 0
var _events: Array[Dictionary] = []
var _audio: Node
var _game: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _frames(count: int = 4) -> void:
	for i in range(count):
		await physics_frame
	await process_frame
	await root.get_node("SceneLoader").wait_until_idle()
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()


func _capture(kind: StringName, stream: AudioStream) -> void:
	var event := {"kind": kind, "stream": stream, "pitch": 1.0, "grounded": true}
	if kind == &"step":
		event.pitch = _audio._footsteps[_audio._step_voice].pitch_scale
		event.gain = _audio._footsteps[_audio._step_voice].volume_db
		event.voice = _audio._footsteps[_audio._step_voice].get_instance_id()
		event.frame = Engine.get_physics_frames()
		if is_instance_valid(_game):
			event.grounded = _game.player.is_on_floor()
	elif kind == &"motion":
		event.pitch = _audio._motion[_audio._motion_voice].pitch_scale
		event.gain = _audio._motion[_audio._motion_voice].volume_db
	_events.append(event)


func _count(stream: AudioStream) -> int:
	return _events.filter(func(event): return event.stream == stream).size()


func _steps() -> Array[Dictionary]:
	return _events.filter(func(event): return event.kind == &"step")


func _average_pitch(events: Array[Dictionary]) -> float:
	var sum := 0.0
	for event in events:
		sum += event.pitch
	return sum / maxf(events.size(), 1)


func _find(correct: bool) -> Area3D:
	for pickup in _game.get_node("Letters").get_children():
		if (pickup.glyph == _game.lesson.expected_letter()) == correct:
			return pickup
	return null


func _run() -> void:
	root.get_node("GameSettings").study_mode = 0
	_audio = root.get_node("GameAudio")
	_audio._rng.seed = 19283
	var settings = root.get_node("GameSettings")
	var original_sound: float = settings.sound_volume
	settings.sound_volume = 0.7
	settings.changed.emit()
	_audio.sound_requested.connect(_capture)
	# Explicitly exercise native playback pause even with the dummy audio driver.
	_audio._music.play()
	_audio._ambience.play()
	await _frames(2)
	_check(_audio.MUSIC.get_length() >= 23.0 and _audio.MUSIC.loop_mode == AudioStreamWAV.LOOP_FORWARD, "The full background melody must loop.")
	_check(_audio.AMBIENCE.get_length() >= 23.0 and _audio.AMBIENCE.loop_mode == AudioStreamWAV.LOOP_FORWARD, "The meadow ambience must loop.")
	_check(_audio._voices.size() == 4 and _audio._footsteps.size() == 4 and _audio._motion.size() == 2, "Movement and feedback must have separate fixed voice pools.")
	for stream in _audio.STEPS:
		var sample := stream as AudioStreamWAV
		_check(sample != null and not sample.stereo and sample.get_length() <= 0.2 and sample.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Paw contacts must be short, mono, non-looping imported recordings.")
	for stream in [_audio.JUMP, _audio.LAND]:
		var sample := stream as AudioStreamWAV
		_check(sample != null and not sample.stereo and sample.get_length() <= 0.3 and sample.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Takeoff and landing must be short, mono, non-looping grass contacts.")
	var ids: Array = _audio.get_children().map(func(node): return node.get_instance_id())
	_audio.set_gameplay(true)
	var previous: AudioStream
	for i in range(60):
		_audio.play_step(1.0, true)
		var sample: AudioStream = _events[-1].stream
		_check(sample != previous and _audio.STEPS.has(sample), "Consecutive paw sounds must vary using preloaded samples.")
		previous = sample
		_audio.play_effect(_audio.CORRECT)
	_check(_audio.get_children().map(func(node): return node.get_instance_id()) == ids, "Repeated steps and pickups must not create players or nodes.")
	paused = true
	_audio.refresh_pause()
	var before := _events.size()
	_audio.play_step(1.0, true)
	_audio.play_motion(_audio.JUMP)
	_audio.play_effect(_audio.CORRECT)
	_check(_events.size() == before and _audio._ambience.stream_paused and not _audio._music.stream_paused, "Pause must suppress gameplay requests and ambience while keeping quiet music.")
	_audio.play_click()
	_check(_events.size() == before + 1, "Pause UI sounds must still work.")
	paused = false
	_audio.refresh_pause()
	_audio._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	before = _events.size()
	_audio.play_click()
	_check(_audio._music.stream_paused and _audio._ambience.stream_paused and _events.size() == before, "Backgrounding must pause every track and reject new sounds.")
	_audio._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	settings.sound_volume = 0.0
	settings.changed.emit()
	_audio.play_step(1.0, false)
	_audio.play_click()
	_check(_events.size() == before and AudioServer.is_bus_mute(AudioServer.get_bus_index("WordTrailEffects")), "Sound volume zero must silence all effects and ambience.")
	settings.sound_volume = 0.7
	settings.changed.emit()
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	_game.get_node("WordGame").lesson_seed = 2026
	root.add_child(_game)
	current_scene = _game
	_events.clear()
	await _frames(30)
	_check(_events.is_empty(), "Spawning and standing still must not generate landing or footstep sounds.")
	_game.player.toggle_running_mode()
	_events.clear()
	Input.action_press("ui_up")
	await _frames(60)
	var walking := _steps()
	_check(walking.size() >= 4, "Actual walking must emit paw-contact sounds.")
	for event in walking:
		_check(event.grounded and event.gain <= 2.0, "Footsteps must stay on the ground without a heavy volume boost.")
	_game.player.toggle_running_mode()
	await _frames(30)
	_events.clear()
	await _frames(60)
	var running := _steps()
	_check(running.size() >= 4 and _average_pitch(running) > _average_pitch(walking) + 0.03, "Running must produce a distinct, lighter and quicker sound.")
	for event in running:
		_check(event.grounded and event.gain <= 2.0, "Running must preserve quiet ground contacts instead of amplifying each paw heavily.")
	var previous_contact := {}
	for event in walking + running:
		if previous_contact.has(event.voice):
			var earlier: Dictionary = previous_contact[event.voice]
			var elapsed: float = (event.frame - earlier.frame) / 60.0
			_check(elapsed >= earlier.stream.get_length() / earlier.pitch, "Bunched paw contacts must not interrupt an earlier grass-rustle tail.")
		previous_contact[event.voice] = event
	Input.action_release("ui_up")
	await _frames(35)
	_events.clear()
	await _frames(30)
	_check(_steps().is_empty(), "Stopping movement must stop footsteps.")
	Input.action_press("ui_accept")
	await _frames(10)
	Input.action_release("ui_accept")
	_check(_count(_audio.JUMP) == 1 and _steps().is_empty(), "Jump takeoff must play once, without footsteps in the air.")
	await _frames(65)
	_check(_count(_audio.LAND) == 1, "A real jump must produce one landing sound.")
	var fox_audio: Node = _game.player.get_node("CharacterAudio")
	fox_audio._on_land(1.0)
	_check(_count(_audio.LAND) == 1, "A tiny ground adjustment must not trigger another landing.")
	fox_audio._on_land(2.0)
	var soft_gain: float = _events[-1].gain
	fox_audio._on_land(8.0)
	_check(_events[-1].stream == _audio.LAND and _events[-1].gain > soft_gain and _events[-1].gain <= 1.0, "Stronger landings must stay softly bounded while varying with impact.")
	var event_count := _events.size()
	fox_audio._on_paw_landed(&"foot0", 0.0)
	_check(_events.size() == event_count, "The layered landing must not double with immediate gait footsteps.")

	_events.clear()
	_game.get_node("PauseMenu").set_paused(true)
	Input.action_press("ui_up")
	Input.action_press("ui_accept")
	await _frames(15)
	Input.action_release("ui_up")
	Input.action_release("ui_accept")
	_check(_events.is_empty(), "Movement and jump input in pause must be silent.")
	_game.get_node("PauseMenu").set_paused(false)
	_find(false)._on_body_entered(_game.player)
	_check(_count(_audio.WRONG) == 1, "A wrong letter must produce one gentle error signal.")
	_events.clear()
	_game.lesson.seconds_left = 4.5
	_game._on_timer_changed()
	_game._on_timer_changed()
	_check(_count(_audio.TICK) == 1, "The final-seconds warning must not repeat within the same second.")
	_game.lesson.advance_time(301)
	_check(_count(_audio.TIMEOUT) == 1 and _count(_audio.WRONG) == 0, "Timeout must play its own single signal instead of doubling an error sound.")
	await _frames()
	_events.clear()
	_find(true)._on_body_entered(_game.player)
	await _frames()
	_check(_count(_audio.CORRECT) == 1, "A real pickup must play its reward signal once.")
	while _game.lesson.state == _game.RULES.State.PLAYING:
		_find(true)._on_body_entered(_game.player)
		await _frames()
	_check(_count(_audio.COMPLETE) == 1, "Completing a word must celebrate once.")
	while _game.celebration.active:
		await physics_frame
	_game._on_next_word_requested()
	_game._on_next_word_requested()
	await _frames()
	_game.lesson.total_score = 0
	_events.clear()
	_find(false)._on_body_entered(_game.player)
	_check(_count(_audio.GAME_OVER) == 1 and _count(_audio.WRONG) == 0, "Game over must use a single dedicated cue.")
	_game.get_node("PauseMenu")._return_to_main_menu()
	await scene_changed
	_game = null
	_events.clear()
	await _frames(35)
	_check(not _audio._in_game and _steps().is_empty(), "The title-screen fox must not trigger gameplay footsteps.")
	_check(_audio.get_children().map(func(node): return node.get_instance_id()) == ids, "All transitions must retain the same fixed audio players.")
	settings.sound_volume = original_sound
	settings.changed.emit()
	_audio._music.stop()
	_audio._ambience.stop()
	# Audio mixing uses real time even when physics tests run without a frame cap.
	OS.delay_msec(80)
	await _frames(4)
	print("GAME AUDIO TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)
