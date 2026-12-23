extends Node3D

const LETTER = preload("res://scripts/game/letter_pickup.gd")
const RULES = preload("res://scripts/game/word_game.gd")

## Zero scatters letters across the entire location; the default keeps the hunt nearby.
@export var letter_spawn_radius := 28.8
@export_range(0.0, 0.9) var letter_min_radius_ratio := 0.15
## A living title-screen backdrop; no lesson or timer is started here.
@export var menu_preview := false

var _wave_id := 0
var _rebuilding_wave := true
var _contact_shadow: Sprite3D
var _letter_storage: Node3D
var _warning_second := -1
var _speak_on_wave := false

@onready var world = $World
@onready var player: CharacterBody3D = $Fox
@onready var lesson = $WordGame
@onready var hud = $WordHUD


func _ready() -> void:
	_letter_storage = Node3D.new()
	_letter_storage.name = "LetterPool"
	_letter_storage.visible = false
	add_child(_letter_storage)
	GameAudio.set_gameplay(not menu_preview)
	_configure_graphics()
	world.generate()
	player.position = world.get_spawn_position()
	player.floor_snap_length = 0.5
	if menu_preview:
		player.controls_enabled = false
		$MobileControls.hide()
		$WordHUD.hide()
		$PauseMenu.enabled = false
		$PauseMenu.hide()
		return
	$PauseMenu.pause_changed.connect(_on_pause_changed)
	lesson.word_started.connect(_on_word_started)
	lesson.changed.connect(func(): hud.update_lesson(lesson))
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
	hud.exit_requested.connect(func(): get_tree().quit())
	lesson.start_session()


func _physics_process(_delta: float) -> void:
	# Safety net, including when testing new terrain settings.
	if player.position.y < -15.0:
		$ScentTracker.cancel()
		player.position = world.get_spawn_position()
		player.velocity = Vector3.ZERO
	if _contact_shadow != null:
		_update_contact_shadow()


func _configure_graphics() -> void:
	var settings = get_node("/root/GameSettings")
	player.spring_arm.orbit_sensitivity = 0.005 * settings.camera_sensitivity
	var legacy_driver := OS.has_feature("android") and RenderingServer.get_video_adapter_name().contains("Adreno (TM) 505")
	var quality: int = settings.graphics_quality
	get_viewport().scaling_3d_scale = 0.75 if quality == 0 else 1.0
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
	GameAudio.stop_word()
	_speak_on_wave = lesson.is_translation_mode()
	$ScentTracker.cancel()
	hud.close_result()
	_set_controls(true)
	_wave_id += 1
	_rebuilding_wave = true
	lesson.search_active = false
	_replace_wave.call_deferred()


func _replace_wave() -> void:
	if lesson.state != RULES.State.PLAYING:
		return
	var choices: Array[String] = lesson.make_letter_choices()
	var positions: Array[Vector3] = world.get_letter_positions(choices.size(), player.position, letter_spawn_radius, letter_spawn_radius * letter_min_radius_ratio)
	if positions.size() != choices.size():
		push_error("Cannot create a complete letter wave with these world settings.")
		return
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
			pickup = LETTER.new()
			pickup.name = "Letter_%02d" % i
			pickup.collector = player
			pickup.touched.connect(_on_letter_touched)
		pickup.reset_for_wave(choices[i], _wave_id, positions[i])
		if pickup.get_parent() == null:
			$Letters.add_child(pickup)
	_rebuilding_wave = false
	lesson.begin_search()
	if _speak_on_wave:
		_speak_on_wave = false
		GameAudio.play_word(lesson.speech_id)


func _on_letter_scored(points: int, seconds: float) -> void:
	GameAudio.play_effect(GameAudio.COMPLETE if lesson.letter_index == lesson.current_word.length() else GameAudio.CORRECT)
	if lesson.letter_index == lesson.current_word.length():
		# The modal appears immediately, so do not start an effect underneath it.
		hud.finish_score(lesson.total_score)
	else:
		hud.show_points(points, seconds, lesson.total_score, lesson.search_limit, lesson.score_multiplier())


func _on_score_penalized(amount: int) -> void:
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
			_replace_wave.call_deferred()
	else:
		pickup.reject()
		if lesson.state == RULES.State.PLAYING:
			hud.show_feedback(pickup.glyph, expected, false)


func _on_word_finished() -> void:
	GameAudio.stop_word()
	GameAudio.stop_movement()
	_set_controls(false)
	_deactivate_letters()
	_clear_letters.call_deferred()
	hud.show_result(lesson)


func _on_next_word_requested() -> void:
	if lesson.state in [RULES.State.SESSION_COMPLETE, RULES.State.GAME_OVER]:
		$PauseMenu._restart()
	elif lesson.state == RULES.State.PENALTY_WARNING:
		lesson.acknowledge_penalties()
	else:
		lesson.next_word()


func _set_controls(enabled: bool) -> void:
	player.controls_enabled = enabled and not get_tree().paused
	$MobileControls.visible = player.controls_enabled
	$MobileControls/Joystick.reset()
	player.reset_camera_input()
	if not player.controls_enabled:
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		Input.action_release("ui_accept")


func _on_pause_changed(is_paused: bool) -> void:
	GameAudio.refresh_pause()
	hud.visible = not is_paused
	_set_controls(not is_paused and lesson.state == RULES.State.PLAYING)
	if not is_paused:
		hud.focus_result()


func _repeat_word() -> void:
	if lesson.is_translation_mode() and lesson.state == RULES.State.PLAYING and not get_tree().paused:
		GameAudio.play_word(lesson.speech_id)


func _on_preferences_changed() -> void:
	if lesson.child_mode != GameSettings.child_mode:
		lesson.set_child_mode(GameSettings.child_mode)


func _exit_tree() -> void:
	if not menu_preview:
		GameAudio.stop_word()
