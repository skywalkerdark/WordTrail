extends Node3D

const LOCATIONS = preload("res://data/locations/location_catalog.gd")
const WOODLAND_ENVIRONMENT = preload("res://data/locations/pine_woodland_environment.tres")
const NIGHT_ENVIRONMENT = preload("res://data/locations/night_forest_environment.tres")
const TROPICAL_ENVIRONMENT = preload("res://data/locations/tropical_forest_environment.tres")
const CELEBRATION = preload("res://scripts/ui/level_celebration.gd")
const WORD_PICKUP = preload("res://scripts/game/word_pickup.gd")
const LETTER = preload("res://scripts/game/letter_pickup.gd")
const RULES = preload("res://scripts/game/word_game.gd")
const WAVE_FADE_OUT_SECONDS := 0.26
const WAVE_FADE_IN_SECONDS := 0.34

## Zero scatters letters across the entire location; the default keeps the hunt nearby.
@export var letter_spawn_radius := 28.8
@export_range(0.0, 0.9) var letter_min_radius_ratio := 0.15
## A living title-screen backdrop; no lesson or timer is started here.
@export var menu_preview := false

var celebration: CanvasLayer
var _wave_id := 0
var _rebuilding_wave := true
var _wave_tween: Tween
var _contact_shadow: Sprite3D
var _letter_storage: Node3D
var _warning_second := -1
var _speak_on_wave := false
var _progress_ready := false
var _speech_revision := 0
var _night_environment_pending := false
var _environment_revision := 0
var _initializing := true

@onready var world = $World
@onready var player: CharacterBody3D = $Fox
@onready var lesson = $WordGame
@onready var hud = $WordHUD
@onready var _default_environment: Environment = $WorldEnvironment.environment
@onready var _default_sun_rotation: Vector3 = $DirectionalLight3D.rotation
@onready var _default_sun_color: Color = $DirectionalLight3D.light_color
@onready var _default_sun_energy: float = $DirectionalLight3D.light_energy


func companion_override_for_level() -> String:
	# Called while the actor enters the tree, before the world consumes resume.
	if menu_preview: return ""
	var context: Dictionary = CourseProgress.selection
	var pending = GameProgress._resume.get("lesson",{})
	var candidate = pending.get("course",{}) if pending is Dictionary else {}
	var saved_context: Dictionary = candidate if candidate is Dictionary else {}
	if not saved_context.is_empty() and CourseProgress.matches(saved_context): context = saved_context
	if context.get("bonus",false) and CourseProgress.matches(context):
		return CourseProgress.bonus_companion(context.module)
	return ""


func _ready() -> void:
	# Loading overlays cover the scene; do not render partial scenery or the actor.
	var initial_visibility := visible
	visible = false
	lesson.set_physics_process(false)
	player.controls_enabled = false
	$PauseMenu.enabled = false
	_letter_storage = Node3D.new()
	_letter_storage.name = "LetterPool"
	_letter_storage.visible = false
	add_child(_letter_storage)
	GameAudio.set_gameplay(not menu_preview)
	var saved := {} if menu_preview else GameProgress.consume_resume()
	if not saved.is_empty() and not GameProgress.validate(saved):
		saved = {}
	if saved.has("lesson") and saved.lesson.has("course") and not CourseProgress.matches(saved.lesson.course):
		saved = {}
	if not saved.is_empty():
		world.location_id = saved.world.get("location_id", LOCATIONS.DEFAULT)
	elif world.location_id == LOCATIONS.DEFAULT and CourseProgress.selected_location() != LOCATIONS.DEFAULT:
		world.apply_location(CourseProgress.selected_location())
	_configure_location_environment()
	_configure_graphics()
	if not saved.is_empty():
		for key in GameProgress.WORLD_PROPERTIES:
			world.set(key, saved.world.parameters[key])
		world.generation_seed = saved.world.seed
	if menu_preview:
		player.set_physics_process(false)
		await world.load_menu_preview_async()
		player.set_physics_process(true)
	elif SceneLoader.active:
		player.set_physics_process(false)
		await world.generate_async()
		player.set_physics_process(true)
	else:
		world.generate()
	$PauseMenu.set_location_name(LOCATIONS.entry(world.location_id).name)
	player.position = world.get_spawn_position()
	player.floor_snap_length = 0.5
	if menu_preview:
		player.controls_enabled = false
		$MobileControls.hide()
		$WordHUD.hide()
		$PauseMenu.enabled = false
		$PauseMenu.hide()
		visible = initial_visibility
		_initializing = false
		return
	$PauseMenu.enabled = true
	SceneLoader.finished.connect(_on_loading_finished)
	lesson.set_physics_process(not SceneLoader.active)
	celebration = CELEBRATION.new()
	add_child(celebration)
	celebration.finished.connect(_on_celebration_finished)
	$PauseMenu.pause_changed.connect(_on_pause_changed)
	lesson.word_started.connect(_on_word_started)
	lesson.changed.connect(_on_lesson_changed)
	lesson.word_finished.connect(_on_word_finished)
	lesson.timer_changed.connect(_on_timer_changed)
	lesson.letter_scored.connect(_on_letter_scored)
	lesson.letter_timed_out.connect(_on_letter_timed_out)
	lesson.score_penalized.connect(_on_score_penalized)
	lesson.game_over.connect(_on_game_over)
	lesson.penalty_warning.connect(func(): hud.show_penalty_warning())
	lesson.study_mode = GameSettings.study_mode
	lesson.child_mode = GameSettings.child_mode
	GameSettings.changed.connect(_on_preferences_changed)
	hud.repeat_pronunciation_requested.connect(_repeat_word)
	hud.next_word_requested.connect(_on_next_word_requested)
	hud.exit_requested.connect(_quit_game)
	hud.modules_requested.connect(_return_to_modules)
	if saved.is_empty() or not _restore_progress(saved):
		lesson.start_session()
	_begin_autosave()
	visible = initial_visibility
	_initializing = false


func _physics_process(_delta: float) -> void:
	if _initializing: return
	# Safety net, including when testing new terrain settings.
	if player.position.y < -15.0:
		$ScentTracker.cancel()
		player.position = world.get_spawn_position()
		player.velocity = Vector3.ZERO
	if _contact_shadow != null:
		_update_contact_shadow()


func _configure_location_environment() -> void:
	# Reuse theme resources: repeatedly duplicating a rendered Sky leaks GL textures
	# in the Compatibility renderer. The meadow's original resource is untouched.
	_environment_revision += 1
	_night_environment_pending = false
	var woodland: bool = LOCATIONS.is_forest(world.location_id)
	$WorldEnvironment.environment = NIGHT_ENVIRONMENT if world.location_id == "night_forest" else TROPICAL_ENVIRONMENT if world.location_id == "tropical_forest" else WOODLAND_ENVIRONMENT if woodland else _default_environment
	$DirectionalLight3D.light_color = Color("90b5ff") if world.location_id == "night_forest" else Color("fff0d5") if woodland else _default_sun_color
	$DirectionalLight3D.light_energy = 0.72 if world.location_id == "night_forest" else 0.9 if woodland else _default_sun_energy
	$DirectionalLight3D.rotation = Vector3(deg_to_rad(-32), deg_to_rad(-20), 0) if world.location_id == "night_forest" else Vector3(deg_to_rad(-48), deg_to_rad(-32), 0) if woodland else _default_sun_rotation
	if world.location_id == "night_forest" and _legacy_graphics_driver():
		# Adreno 505 hangs when its first frame initializes a new night sky and
		# forest shaders together. Submit the known-safe sky first, under the loader.
		$WorldEnvironment.environment = WOODLAND_ENVIRONMENT
		_night_environment_pending = true
		_finish_night_environment.call_deferred(_environment_revision)


func _legacy_graphics_driver() -> bool:
	return OS.has_feature("android") and RenderingServer.get_video_adapter_name().contains("Adreno (TM) 505")


func _finish_night_environment(revision: int) -> void:
	for i in range(4):
		await get_tree().process_frame
		if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
		if revision != _environment_revision: return
	if world.location_id == "night_forest": $WorldEnvironment.environment = NIGHT_ENVIRONMENT
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
	if revision == _environment_revision: _night_environment_pending = false


func wait_for_loading() -> void:
	while _initializing or _night_environment_pending: await get_tree().process_frame


func _configure_graphics() -> void:
	var settings = get_node("/root/GameSettings")
	player.spring_arm.orbit_sensitivity = 0.005 * settings.camera_sensitivity
	var legacy_driver := _legacy_graphics_driver()
	var quality: int = settings.graphics_quality
	world.woodland_detail_distance = [12.0, 20.0, 42.0][quality]
	world.meadow_detail_distance = [20.0, 28.0, 44.0][quality]
	get_viewport().scaling_3d_scale = 0.75 if quality == 0 else 1.0
	if legacy_driver and LOCATIONS.is_forest(world.location_id):
		# Device-tested woodland profile. Keep UI at native resolution; only the
		# 3D buffer and sub-pixel vegetation detail change on this old GPU.
		world.woodland_detail_distance = [10.0, 12.0, 20.0][quality]
		get_viewport().scaling_3d_scale = [0.65, 0.75, 0.9][quality]
	get_viewport().msaa_3d = Viewport.MSAA_2X if quality == 2 and not legacy_driver else Viewport.MSAA_DISABLED
	# Never re-enable the shadow-map path that crashes the old Adreno driver.
	if not legacy_driver and quality != 0:
		return
	$DirectionalLight3D.shadow_enabled = false
	world.simple_tree_shadows = true
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	gradient.colors = PackedColorArray([Color(0.12, 0.15, 0.19, 0.32), Color(0.12, 0.15, 0.19, 0.25), Color(0.12, 0.15, 0.19, 0.08), Color(0.12, 0.15, 0.19, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	_contact_shadow = Sprite3D.new()
	_contact_shadow.name = "FoxContactShadow"
	_contact_shadow.texture = texture
	_contact_shadow.pixel_size = 0.022
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_contact_shadow)
	print("Using baked tree shadows and fox contact shadow (quality/driver compatibility).")


func _update_contact_shadow() -> void:
	var at := player.position
	var ground: float = world.get_height_at(at.x, at.z)
	var dx: float = world.get_height_at(at.x + 0.1, at.z) - world.get_height_at(at.x - 0.1, at.z)
	var dz: float = world.get_height_at(at.x, at.z + 0.1) - world.get_height_at(at.x, at.z - 0.1)
	var normal := Vector3(-dx, 0.2, -dz).normalized()
	var tangent := Vector3.RIGHT.slide(normal).normalized()
	_contact_shadow.basis = Basis(tangent, normal.cross(tangent), normal)
	_contact_shadow.position = Vector3(at.x, ground + 0.035, at.z)
	var airborne := maxf(at.y - ground, 0.0)
	_contact_shadow.modulate.a = 1.0 / (1.0 + airborne * 0.8)
	_contact_shadow.scale *= 1.0 + airborne * 0.15


func _on_word_started() -> void:
	_cancel_wave_transition()
	celebration.cancel()
	_speech_revision += 1
	GameAudio.stop_word()
	_speak_on_wave = lesson.is_translation_mode()
	$ScentTracker.cancel()
	hud.close_result()
	_set_controls(true)
	_wave_id += 1
	_rebuilding_wave = true
	lesson.search_active = false
	_replace_wave.call_deferred()


func _replace_wave(fading_in: bool = false) -> void:
	if lesson.state != RULES.State.PLAYING:
		return
	var choices: Array[String] = lesson.make_letter_choices()
	var positions: Array[Vector3] = world.get_letter_positions(choices.size(), player.position, letter_spawn_radius, letter_spawn_radius * letter_min_radius_ratio)
	if positions.size() != choices.size():
		push_error("Cannot create a complete letter wave with these world settings.")
		return
	_install_wave(choices, positions)
	if fading_in:
		_set_wave_opacity(0.0)
		for pickup in $Letters.get_children(): pickup.deactivate()
		return
	_finish_wave_transition(_wave_id)


func _finish_wave_transition(revision: int) -> void:
	if revision != _wave_id or lesson.state != RULES.State.PLAYING: return
	for pickup in $Letters.get_children(): pickup.activate()
	_rebuilding_wave = false
	lesson.begin_search()
	if _speak_on_wave and not SceneLoader.active:
		_speak_on_wave = false
		_play_lesson_speech(lesson.speech_id)
	checkpoint()


func _set_wave_opacity(opacity: float) -> void:
	for pickup in $Letters.get_children(): pickup.set_opacity(opacity)


func _cancel_wave_transition() -> void:
	if _wave_tween != null and _wave_tween.is_valid(): _wave_tween.kill()
	_wave_tween = null


func _transition_wave(revision: int, replace: bool) -> void:
	if revision != _wave_id: return
	_cancel_wave_transition()
	_wave_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	_wave_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_wave_tween.tween_method(_set_wave_opacity, 1.0, 0.0, WAVE_FADE_OUT_SECONDS)
	if replace:
		_wave_tween.tween_callback(_replace_wave.bind(true))
		_wave_tween.tween_method(_set_wave_opacity, 0.0, 1.0, WAVE_FADE_IN_SECONDS)
		_wave_tween.tween_callback(_finish_wave_transition.bind(revision))
	else:
		_wave_tween.tween_callback(_clear_letters)


func wait_for_wave() -> void:
	while _wave_tween != null and _wave_tween.is_valid() and _wave_tween.is_running() and not get_tree().paused:
		await get_tree().process_frame


func _on_letter_scored(points: int, seconds: float) -> void:
	if lesson.is_course():
		GameAudio.play_effect(GameAudio.COMPLETE if lesson.letter_index == lesson.current_word.length() else GameAudio.CORRECT)
		return
	GameAudio.play_effect(GameAudio.COMPLETE if lesson.letter_index == lesson.current_word.length() else GameAudio.CORRECT)
	if lesson.letter_index == lesson.current_word.length():
		# Settle the score before the word celebration replaces pickup effects.
		hud.finish_score(lesson.total_score)
	else:
		hud.show_points(points, seconds, lesson.total_score, lesson.search_limit, lesson.score_multiplier())


func _on_score_penalized(amount: int) -> void:
	if lesson.is_course():
		GameAudio.play_effect(GameAudio.WRONG)
		return
	if lesson.total_score < 0:
		hud.finish_score(lesson.total_score)
	else:
		GameAudio.play_effect(GameAudio.TIMEOUT if lesson.seconds_left <= 0.0 else GameAudio.WRONG)
		hud.show_penalty(amount, lesson.total_score, lesson.next_penalty())


func _on_timer_changed() -> void:
	hud.update_timer(lesson)
	var second := ceili(lesson.seconds_left)
	if second != _warning_second:
		_warning_second = second
		if second > 0 and second <= 5 and lesson.state == RULES.State.PLAYING and lesson.search_active:
			GameAudio.play_effect(GameAudio.TICK, -8.0)


func _on_game_over() -> void:
	GameAudio.play_effect(GameAudio.GAME_OVER)
	_on_word_finished()


func _on_letter_timed_out() -> void:
	if lesson.is_course():
		GameAudio.play_effect(GameAudio.TIMEOUT)
		hud.show_scent_notice("Час вийшов. Заверши слово для тренування — нагорода цього разу 0.")
		checkpoint.call_deferred()
		return
	_rebuilding_wave = true
	_wave_id += 1
	_deactivate_letters()
	hud.show_timeout(lesson.expected_letter(), lesson.last_penalty if lesson.word_number > 1 else 0)
	_replace_wave.call_deferred()


func _deactivate_letters() -> void:
	$ScentTracker.cancel()
	for pickup in $Letters.get_children():
		pickup.deactivate()


func _clear_letters() -> void:
	for pickup in $Letters.get_children():
		pickup.deactivate()
		pickup.set_process(false)
		pickup.reparent(_letter_storage, false)


func _on_letter_touched(pickup: Area3D) -> void:
	if get_tree().paused or _rebuilding_wave or not pickup.active or pickup.wave_id != _wave_id or lesson.state != RULES.State.PLAYING:
		return
	var expected: String = lesson.expected_letter()
	var correct: bool = pickup.glyph == expected
	if correct:
		# Lock immediately so overlapping/stale physics callbacks cannot collect
		# a second letter or add an error after the expected letter changes.
		_rebuilding_wave = true
		_wave_id += 1
		_deactivate_letters()
	var accepted: bool = lesson.submit_letter(pickup.glyph)
	if accepted:
		if lesson.state == RULES.State.PLAYING:
			hud.show_feedback(pickup.glyph, expected, true)
			lesson.search_active = false
			_transition_wave.call_deferred(_wave_id, true)
	else:
		pickup.reject()
		if lesson.state == RULES.State.PLAYING:
			hud.show_feedback(pickup.glyph, expected, false)


func _on_word_finished() -> void:
	GameAudio.stop_word()
	GameAudio.stop_movement()
	_set_controls(false)
	_deactivate_letters()
	if lesson.state in [RULES.State.WORD_COMPLETE, RULES.State.SESSION_COMPLETE]:
		_transition_wave.call_deferred(_wave_id, false)
	else:
		_cancel_wave_transition()
		_clear_letters.call_deferred()
	if lesson.state in [RULES.State.WORD_COMPLETE, RULES.State.SESSION_COMPLETE]:
		if celebration.active: return
		hud.close_result()
		celebration.play(player, lesson.COURSE_BANK.entry(lesson.speech_id).prompt if lesson.is_bonus() else lesson.prompt_word if lesson.is_translation_mode() else "", lesson.current_word)
		if lesson.is_translation_mode():
			_speak_completed_word(lesson.speech_id)
	else:
		celebration.cancel()
		hud.show_result(lesson)


func _on_celebration_finished() -> void:
	if lesson.state in [RULES.State.WORD_COMPLETE, RULES.State.SESSION_COMPLETE]:
		hud.show_result(lesson)


func _return_to_modules() -> void:
	if lesson.is_course(): CourseProgress.browser_module = lesson.course.module
	$PauseMenu._return_to_main_menu()


func restart_level() -> void:
	if not lesson.is_course(): return
	_cancel_wave_transition()
	$ScentTracker.cancel()
	_clear_letters()
	if (CourseProgress.start_bonus(lesson.course.module) if lesson.is_bonus() else CourseProgress.start_level(lesson.course.module, lesson.course.slot)):
		lesson.start_session()


func _on_next_word_requested() -> void:
	if celebration.active or get_tree().paused: return
	if lesson.is_course():
		if lesson.state not in [RULES.State.WORD_COMPLETE, RULES.State.SESSION_COMPLETE]: return
		if lesson.is_bonus():
			if lesson.state == RULES.State.SESSION_COMPLETE: _return_to_modules()
			else: lesson.next_word()
		elif lesson.course.practice:
			_return_to_modules()
		elif CourseProgress.next_slot(lesson.course.module, lesson.course.slot) < 0:
			CourseProgress.open_quiz_on_return = true
			_return_to_modules()
		else:
			lesson.next_word()
		return
	if lesson.state in [RULES.State.SESSION_COMPLETE, RULES.State.GAME_OVER]:
		$PauseMenu._restart()
	elif lesson.state == RULES.State.PENALTY_WARNING:
		lesson.acknowledge_penalties()
	else:
		lesson.next_word()


func _set_controls(enabled: bool) -> void:
	player.controls_enabled = enabled and not get_tree().paused and not SceneLoader.active
	$MobileControls.visible = player.controls_enabled
	$MobileControls/Joystick.reset()
	player.reset_camera_input()
	if not player.controls_enabled:
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		Input.action_release("ui_accept")


func _on_loading_finished() -> void:
	lesson.set_physics_process(true)
	_set_controls(lesson.state == RULES.State.PLAYING)
	if _speak_on_wave:
		_speak_on_wave = false
		_play_lesson_speech(lesson.speech_id)


func _on_pause_changed(is_paused: bool) -> void:
	if is_paused:
		checkpoint()
	GameAudio.refresh_pause()
	hud.visible = not is_paused
	celebration.visible = celebration.active and not is_paused
	_set_controls(not is_paused and lesson.state == RULES.State.PLAYING)
	if not is_paused:
		hud.focus_result()


func _play_lesson_speech(id: String) -> void:
	if lesson.is_bonus(): GameAudio.play_sentence(id)
	else: GameAudio.play_word(id)


func _repeat_word() -> void:
	_speech_revision += 1
	if lesson.is_translation_mode() and lesson.state in [RULES.State.PLAYING, RULES.State.WORD_COMPLETE, RULES.State.SESSION_COMPLETE] and not get_tree().paused:
		_play_lesson_speech(lesson.speech_id)


func _on_preferences_changed() -> void:
	if lesson.child_mode != GameSettings.child_mode:
		lesson.set_child_mode(GameSettings.child_mode)


func _exit_tree() -> void:
	# Child Areas have already emitted body_exited here; save before leaving instead.
	if not menu_preview:
		GameAudio.stop_word()


func _speak_completed_word(id: String) -> void:
	var wave := _wave_id
	var revision := _speech_revision
	await get_tree().create_timer(GameAudio.COMPLETE.get_length() + 0.1, false).timeout
	if revision == _speech_revision and wave == _wave_id and lesson.speech_id == id and lesson.state in [RULES.State.WORD_COMPLETE, RULES.State.SESSION_COMPLETE]:
		_play_lesson_speech(id)


func _install_wave(choices: Array[String], positions: Array[Vector3]) -> void:
	# Keep the ten bodies, collision shapes and visuals alive between waves.
	# Geometry is baked offline; switching a glyph only assigns a shared mesh.
	var pickups := $Letters.get_children()
	for i in range(choices.size()):
		var pickup: Area3D
		if i < pickups.size():
			pickup = pickups[i]
		elif _letter_storage.get_child_count() > 0:
			pickup = _letter_storage.get_child(0)
			pickup.reparent($Letters, false)
		else:
			pickup = WORD_PICKUP.new() if lesson.is_bonus() else LETTER.new()
			pickup.name = "Letter_%02d" % i
			pickup.collector = player
			pickup.touched.connect(_on_letter_touched)
		pickup.reset_for_wave(choices[i], _wave_id, positions[i])
		if pickup.get_parent() == null:
			$Letters.add_child(pickup)


func _begin_autosave() -> void:
	_progress_ready = true
	var timer := Timer.new()
	timer.wait_time = 3.0
	timer.timeout.connect(checkpoint)
	add_child(timer)
	timer.start()
	GameProgress.save_failed.connect(_on_save_failed)
	CourseProgress.save_failed.connect(_on_save_failed)


func _on_lesson_changed() -> void:
	hud.update_lesson(lesson)
	checkpoint.call_deferred()


func checkpoint() -> void:
	if menu_preview or not _progress_ready or not GameProgress.persist_enabled:
		return
	if lesson.state == RULES.State.PLAYING and (_rebuilding_wave or not lesson.search_active):
		return
	var letters: Array[Dictionary] = []
	if lesson.state == RULES.State.PLAYING:
		for pickup in $Letters.get_children():
			if pickup.active:
				letters.append({"glyph": pickup.glyph, "position": pickup.position, "inside": pickup._inside})
		if letters.size() != RULES.LETTERS_PER_WAVE:
			return
	var parameters := {}
	for key in GameProgress.WORLD_PROPERTIES:
		parameters[key] = world.get(key)
	var snapshot := {
		"version": GameProgress.VERSION,
		"lesson": lesson.export_progress(),
		"world": {"location_id": world.location_id, "seed": world.active_seed, "rng_state": world._rng.state, "parameters": parameters},
		"player": {"position": player.position, "yaw": player.rotation.y, "vertical_velocity": player.velocity.y, "running": player.running_enabled, "camera_yaw": player.spring_arm._world_yaw, "camera_pitch": player.spring_arm._pitch},
		"wave": {"id": _wave_id, "letters": letters, "radius": letter_spawn_radius, "minimum_ratio": letter_min_radius_ratio},
	}
	GameProgress.record(snapshot)


func _restore_progress(saved: Dictionary) -> bool:
	var choices: Array[String] = []
	var positions: Array[Vector3] = []
	for letter in saved.wave.letters:
		# Rebuild the same world first, then verify the saved walking cells.
		if not world._reachable_points.has(letter.position):
			return false
		choices.append(letter.glyph)
		positions.append(letter.position)
	if not lesson.import_progress(saved.lesson):
		return false
	_wave_id = saved.wave.id
	letter_spawn_radius = saved.wave.radius
	letter_min_radius_ratio = saved.wave.minimum_ratio
	player.position = saved.player.position
	player.rotation.y = saved.player.yaw
	player.velocity = Vector3(0, saved.player.vertical_velocity, 0)
	player.running_enabled = saved.player.running
	player.running_mode_changed.emit(player.running_enabled)
	player.spring_arm._world_yaw = saved.player.camera_yaw
	player.spring_arm._pitch = saved.player.camera_pitch
	player.spring_arm._apply_pose()
	if lesson.state == RULES.State.PLAYING:
		_install_wave(choices, positions)
		for i in range(saved.wave.letters.size()):
			$Letters.get_child(i)._inside = saved.wave.letters[i].inside
	world._rng.state = saved.world.rng_state
	_rebuilding_wave = false
	hud.update_lesson(lesson)
	hud.finish_score(lesson.total_score)
	hud.update_timer(lesson)
	_set_controls(lesson.state == RULES.State.PLAYING)
	if lesson.state == RULES.State.PENALTY_WARNING:
		if lesson.child_mode:
			lesson.acknowledge_penalties()
		else:
			hud.show_penalty_warning()
	elif lesson.state != RULES.State.PLAYING:
		hud.show_result(lesson)
	if lesson.is_translation_mode() and lesson.state in [RULES.State.PLAYING, RULES.State.WORD_COMPLETE, RULES.State.SESSION_COMPLETE]:
		if SceneLoader.active: _speak_on_wave = true
		else: _play_lesson_speech(lesson.speech_id)
	return true


func _on_save_failed(_error: int) -> void:
	hud.show_scent_notice("Не вдалося зберегти прогрес. Перевір вільне місце.")


func _quit_game() -> void:
	checkpoint()
	GameProgress.flush()
	get_tree().quit()
