extends Node3D
const CONTENT_BANK = preload("res://data/words/course_bank.gd")
const UI = preload("res://scripts/ui/menu_theme.gd")
const SETTINGS = preload("res://scripts/ui/settings_menu.gd")
const COURSE_MENU = preload("res://scripts/ui/course_menu.gd")
const SHOP = preload("res://scripts/ui/shop_menu.gd")
const MENU_CHARACTER_YAW := -0.2
const PICKUP = preload("res://scripts/game/letter_pickup.gd")
var _course_menu: Control
var _shop_menu: Control
var _shop_button: Button
var _wallet: Label
var _wallet_panel: PanelContainer
var _play_button: Button
var _continue_button: Button
var _settings_button: Button
var _exit_button: Button
var _settings_menu: Control
var _column: VBoxContainer
var _brand_title: Label
var _subtitle: Label
var _menu_margin: MarginContainer
var _menu_gap: Control
var _loading: ColorRect
var _transitioning := false
var _camera: Camera3D
var _sniff_left := 0.0
var _next_sniff := 5.5
var _idle_rng := RandomNumberGenerator.new()
var _sniff_circle := PackedVector3Array()
var _sniff_duration := 10.0
var _sniff_start_yaw := 0.0
var _sniff_direction := 1.0
var _decoration_positions := PackedVector3Array()
var _location_caption: Label
var _backdrop_location := ""
var _changing_location := false
var _changing_character := false
var _menu_actor_transform := Transform3D.IDENTITY
var _shop_backdrop_suspended := false
var _shop_previous_disable_3d := false
var _shop_previous_process_mode := Node.PROCESS_MODE_INHERIT
var _returning_from_shop := false
var _initializing := true


func _ready() -> void:
	get_tree().paused = false
	get_tree().quit_on_go_back = false
	_idle_rng.randomize()
	_next_sniff = _idle_rng.randf_range(4.5, 7.0)
	SceneLoader.failed.connect(_on_start_failed)
	await $Backdrop.wait_for_loading()
	_build_backdrop()
	_build_menu()
	_backdrop_location = $Backdrop.world.location_id
	_location_caption.text = (str(CONTENT_BANK.service().active.course.title) if not CONTENT_BANK.service().active.is_empty() else "Румунська мова") + " · " + $Backdrop.LOCATIONS.entry(_backdrop_location).name
	CourseProgress.changed.connect(_sync_location)
	GameProgress.changed.connect(_sync_continue)
	_sync_continue()
	CourseProgress.changed.connect(_sync_continue)
	if CourseProgress.browser_module >= 0:
		_column.hide()
		_course_menu.open(CourseProgress.browser_module)
		if CourseProgress.open_quiz_on_return:
			CourseProgress.open_quiz_on_return = false
			_open_return_quiz()
	if _continue_button.visible:
		_continue_button.grab_focus()
	else:
		_play_button.grab_focus()
	if _course_menu.visible: _course_menu._back.grab_focus()
	_initializing = false


func _build_backdrop() -> void:
	var fox: CharacterBody3D = $Backdrop/Fox
	fox.rotation.y = MENU_CHARACTER_YAW
	_menu_actor_transform = fox.transform
	_camera = Camera3D.new()
	_camera.name = "MenuCamera"
	add_child(_camera)
	_camera.position = fox.position + Vector3(3.8, 2.15, -5.4)
	_camera.look_at(fox.position + Vector3(1.8, 0.95, 0.0))
	_camera.current = true
	_camera.fov = 53.0
	var glyphs := ["А", "Є", "Ї"]
	if CONTENT_BANK.remote():
		var alphabet: String = CONTENT_BANK.ALPHABET
		glyphs = [alphabet[0], alphabet[alphabet.length() / 3], alphabet[alphabet.length() * 2 / 3]]
	for item in [[glyphs[0], Vector3(-1.8, 1.3, -1.5)], [glyphs[1], Vector3(2.2, 1.8, -1.0)], [glyphs[2], Vector3(3.8, 1.2, 1.4)]]:
		var letter = PICKUP.new()
		letter.glyph = item[0]
		letter.position = item[1]
		_decoration_positions.append(item[1])
		add_child(letter)
		letter.deactivate()


func _build_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	var root := Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.42, 0.76, 1.0])
	gradient.colors = PackedColorArray([Color(0.03, 0.13, 0.12, 0.94), Color(0.05, 0.18, 0.15, 0.80), Color(0.05, 0.18, 0.15, 0.05), Color(0, 0, 0, 0.03)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 1
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2.RIGHT
	var shade := TextureRect.new()
	shade.texture = texture
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	_menu_margin = margin
	root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for item in [["left", 72], ["right", 72], ["top", 44], ["bottom", 40]]:
		margin.add_theme_constant_override("margin_" + item[0], item[1])
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	margin.add_child(row)
	_column = VBoxContainer.new()
	_column.custom_minimum_size.x = 440
	_column.add_theme_constant_override("separation", 14)
	row.add_child(_column)
	_column.add_child(UI.label("ПРИГОДА ЗІ СЛОВАМИ", 17, Color("bfd8bd")))
	_brand_title = UI.label("WordTrail", 82, UI.GOLD)
	_column.add_child(_brand_title)
	var subtitle := UI.label("Маленькі кроки —\nвеликі відкриття", 25)
	_subtitle = subtitle
	_column.add_child(subtitle)
	var gap := Control.new()
	_menu_gap = gap
	gap.custom_minimum_size.y = 16
	_column.add_child(gap)
	_continue_button = UI.button("Продовжити", true, "continue")
	_column.add_child(_continue_button)
	_continue_button.pressed.connect(_continue_game)
	_continue_button.hide()
	_play_button = UI.button("Грати", true, "play")
	_column.add_child(_play_button)
	_play_button.pressed.connect(_open_course)
	_settings_button = UI.button("Налаштування", false, "settings")
	_column.add_child(_settings_button)
	_settings_button.pressed.connect(_open_settings)
	_exit_button = UI.button("Вийти з гри", false, "exit")
	_exit_button.custom_minimum_size.y = 56
	_column.add_child(_exit_button)
	_exit_button.pressed.connect(func(): get_tree().quit())
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(spacer)
	_location_caption = UI.label("", 18, Color("c3d5b6"))
	_column.add_child(_location_caption)
	var empty := Control.new()
	empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(empty)
	_wallet_panel = PanelContainer.new()
	_wallet_panel.add_theme_stylebox_override("panel", UI.style(Color(0.12, 0.24, 0.22, 0.94), Color("799b81"), 18))
	_wallet_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_wallet_panel)
	_wallet_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_wallet_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_wallet_panel.offset_left = -336
	_wallet_panel.offset_right = -24
	_wallet_panel.offset_top = 24
	_wallet_panel.offset_bottom = 96
	_wallet = UI.label("", 25, UI.GOLD)
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wallet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wallet_panel.add_child(_wallet)
	_column.visibility_changed.connect(func(): _wallet_panel.visible = _column.visible)
	_shop_button = UI.button("Крамниця", false, "shop")
	root.add_child(_shop_button)
	_shop_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_shop_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_shop_button.offset_left = -336
	_shop_button.offset_right = -24
	_shop_button.offset_top = 108
	_shop_button.offset_bottom = 172
	_shop_button.pressed.connect(func():
		if _transitioning or _changing_location or _changing_character or SceneLoader.active: return
		_column.hide()
		_shop_menu.open())
	_column.visibility_changed.connect(func(): _shop_button.visible = _column.visible)
	_shop_menu = SHOP.new()
	root.add_child(_shop_menu)
	_shop_menu.visibility_changed.connect(_sync_overlay_backdrop)
	_shop_menu.closed.connect(_on_shop_closed)
	_course_menu = COURSE_MENU.new()
	root.add_child(_course_menu)
	_course_menu.visibility_changed.connect(_sync_overlay_backdrop)
	_course_menu.closed.connect(func(): _column.show(); _play_button.grab_focus())
	_course_menu.level_requested.connect(func(): _start_game(true))
	_settings_menu = SETTINGS.new()
	root.add_child(_settings_menu)
	_settings_menu.visibility_changed.connect(_sync_overlay_backdrop)
	_settings_menu._progress_panel.visibility_changed.connect(_sync_overlay_backdrop)
	_settings_menu.closed.connect(func(): _column.show(); _settings_button.grab_focus())
	_loading = SceneLoader.overlay
	_continue_button.visibility_changed.connect(_sync_menu_layout)
	root.resized.connect(_sync_menu_layout)
	_sync_menu_layout()


func _sync_menu_layout() -> void:
	var short: bool = get_viewport().get_visible_rect().size.y < 650.0
	var compact: bool = short or _continue_button.visible
	_column.add_theme_constant_override("separation", 8 if short else 10 if compact else 14)
	_brand_title.add_theme_font_size_override("font_size", 52 if short else 64 if compact else 82)
	_subtitle.add_theme_font_size_override("font_size", 20 if short else 22 if compact else 25)
	_menu_gap.custom_minimum_size.y = 8 if compact else 16
	_menu_margin.add_theme_constant_override("margin_top", 24 if short else 44)
	_menu_margin.add_theme_constant_override("margin_bottom", 24 if short else 40)
	_continue_button.custom_minimum_size.y = 64 if short else 78
	_play_button.custom_minimum_size.y = 64 if compact else 78
	_settings_button.custom_minimum_size.y = 56 if short else 64
	_exit_button.custom_minimum_size.y = 48 if short else 56


func _sync_overlay_backdrop() -> void:
	var overlay_visible: bool = (_shop_menu.visible or _course_menu.visible
		or _settings_menu.visible or _settings_menu._progress_panel.visible)
	if overlay_visible == _shop_backdrop_suspended: return
	if overlay_visible:
		_shop_previous_disable_3d = get_viewport().disable_3d
		_shop_previous_process_mode = $Backdrop.process_mode
		get_viewport().disable_3d = true
		$Backdrop.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		get_viewport().disable_3d = _shop_previous_disable_3d
		$Backdrop.process_mode = _shop_previous_process_mode
	_shop_backdrop_suspended = overlay_visible


func _on_shop_closed() -> void:
	# Selection is saved immediately; only the final choice needs a full model.
	var needs_update: bool = $Backdrop.player.character_id != CourseProgress.selected_companion() or _backdrop_location != CourseProgress.selected_location()
	if needs_update:
		_returning_from_shop = true
		var owns_loader := SceneLoader.begin("Повертаємося до пригоди…")
		await SceneLoader.paint()
		await _sync_location()
		await _sync_character()
		if owns_loader: await SceneLoader.finish()
		_returning_from_shop = false
	_column.show()
	_shop_button.grab_focus()


func _exit_tree() -> void:
	# Do not leave the shared viewport in 2D-only mode after a scene replacement.
	if _shop_backdrop_suspended:
		get_viewport().disable_3d = _shop_previous_disable_3d


func _open_course() -> void:
	if _transitioning or _changing_location or _changing_character or SceneLoader.active: return
	_column.hide()
	_course_menu.open()


func _open_settings() -> void:
	if _transitioning or _changing_location or _changing_character or SceneLoader.active:
		return
	_column.hide()
	_settings_menu.open()


func _start_game(resuming: bool = false) -> void:
	if _transitioning or _changing_location or _changing_character or SceneLoader.active:
		return
	if not resuming:
		GameSettings.set_option("study_mode", 1)
		GameSettings.save_settings()
		GameProgress.start_new()
	_transitioning = true
	_continue_button.disabled = true
	_play_button.disabled = true
	_settings_button.disabled = true
	_exit_button.disabled = true
	SceneLoader.change_scene("res://scenes/main.tscn", "Готуємо локацію…")


func _on_start_failed(error: int) -> void:
	if not _transitioning: return
	push_error("Could not start WordTrail: " + error_string(error))
	_transitioning = false
	_course_menu._starting = false
	_continue_button.disabled = false
	_play_button.disabled = false
	_settings_button.disabled = false
	_exit_button.disabled = false


func _go_back() -> void:
	if _transitioning or _changing_location or _changing_character or SceneLoader.active:
		return
	if _shop_menu.visible:
		_shop_menu.go_back()
	elif _course_menu.visible:
		_course_menu.go_back()
	elif _settings_menu.visible:
		_settings_menu.go_back()
	else:
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_instance_valid(_settings_menu):
		_go_back()


func _physics_process(delta: float) -> void:
	if _initializing: return
	if _shop_backdrop_suspended: return
	if _transitioning or _changing_location or _changing_character or SceneLoader.active:
		return
	var fox: CharacterBody3D = $Backdrop/Fox
	if _sniff_left > 0.0:
		_sniff_left = maxf(0.0, _sniff_left - delta)
		_follow_sniff_circle(fox)
		if _sniff_left <= 0.0:
			fox.set_tracking(false)
			_next_sniff = _idle_rng.randf_range(9.0, 17.0)
	else:
		_next_sniff -= delta
		if _next_sniff <= 0.0 and fox.is_on_floor():
			_sniff_duration = 10.0
			_sniff_left = _sniff_duration
			_sniff_start_yaw = fox.global_rotation.y
			_sniff_circle = $Backdrop.world.get_sniff_circle(fox.global_position, _sniff_start_yaw, 0.9, _decoration_positions)
			if not _sniff_circle.is_empty():
				var right := Vector3.RIGHT.rotated(Vector3.UP, _sniff_start_yaw)
				_sniff_direction = 1.0 if (_sniff_circle[_sniff_circle.size() / 2] - _sniff_circle[0]).dot(right) > 0.0 else -1.0
			fox.set_tracking(true, _sniff_duration)


func _follow_sniff_circle(fox: CharacterBody3D) -> void:
	if _sniff_circle.is_empty():
		return
	var progress := smoothstep(0.10, 0.80, 1.0 - _sniff_left / _sniff_duration)
	var index := progress * (_sniff_circle.size() - 1)
	var lower := mini(int(index), _sniff_circle.size() - 2)
	var destination := _sniff_circle[lower].lerp(_sniff_circle[lower + 1], index - lower)
	if Vector2(destination.x - fox.global_position.x, destination.z - fox.global_position.z).length() > 0.45:
		_sniff_circle.clear()
		fox.set_tracking_target(fox.global_position, fox.global_rotation.y)
		return
	fox.set_tracking_target(destination, _sniff_start_yaw - _sniff_direction * progress * TAU)


func _sync_continue() -> void:
	_sync_character()
	_wallet.text = "Рахунок: %s ★" % CourseProgress.money(CourseProgress.profile.wallet)
	var available := GameProgress.has_save()
	if CONTENT_BANK.service().enabled and CONTENT_BANK.service().installed(CONTENT_BANK.service().active_id).is_empty(): available = false
	if available and GameProgress._latest.lesson.has("course"):
		var context_value: Dictionary = GameProgress._latest.lesson.course
		available = CourseProgress.matches(context_value)
		if available and not context_value.practice and CourseProgress.profile.modules[context_value.module].finished:
			available = false
	_continue_button.visible = available
	UI.set_action(_play_button, "Грати", "play")
	_play_button.custom_minimum_size.y = 64 if available else 78
	_play_button.add_theme_font_size_override("font_size", 24 if available else 30)
	UI.apply_button(_play_button, not available)
	_sync_menu_layout()


func _sync_character() -> void:
	if is_instance_valid(_shop_menu) and _shop_menu.visible: return
	var backdrop = $Backdrop
	var old: CharacterBody3D = backdrop.player
	if old.character_id == CourseProgress.selected_companion() or _changing_character: return
	_changing_character = true
	var owns_loader := SceneLoader.begin("Готуємо друга…")
	await SceneLoader.paint()
	await SceneLoader.prepare_resource(backdrop.player.COMPANIONS.model_path(CourseProgress.selected_companion()), "PackedScene")
	_sniff_left = 0.0
	_sniff_circle.clear()
	_next_sniff = 5.5
	var actor: CharacterBody3D = load("res://scenes/characters/fawn.tscn").instantiate()
	# A sniff circle may leave the old actor facing sideways; keep the menu pose.
	var at := _menu_actor_transform
	backdrop.remove_child(old)
	old.free()
	actor.name = "Fox"
	actor.transform = at
	actor.controls_enabled = false
	backdrop.add_child(actor)
	backdrop.move_child(actor, 0)
	backdrop.player = actor
	_camera.current = true
	if owns_loader: await SceneLoader.finish()
	_changing_character = false
	if actor.character_id != CourseProgress.selected_companion(): _sync_character()


func _sync_location() -> void:
	if is_instance_valid(_shop_menu) and _shop_menu.visible: return
	var id := CourseProgress.selected_location()
	if _backdrop_location == id or _changing_location: return
	_changing_location = true
	var owns_loader := SceneLoader.begin("Готуємо локацію…")
	await SceneLoader.paint()
	_backdrop_location = id
	var backdrop = $Backdrop
	backdrop.world.apply_location(id)
	backdrop._configure_location_environment()
	backdrop._configure_graphics()
	var backdrop_physics: bool = backdrop.is_physics_processing()
	var actor_physics: bool = backdrop.player.is_physics_processing()
	backdrop.set_physics_process(false)
	backdrop.player.set_physics_process(false)
	await backdrop.world.load_menu_preview_async()
	backdrop.set_physics_process(backdrop_physics)
	backdrop.player.set_physics_process(actor_physics)
	backdrop.player.set_tracking(false)
	backdrop.player.position = backdrop.world.get_spawn_position()
	backdrop.player.rotation = Vector3(0, MENU_CHARACTER_YAW, 0)
	_menu_actor_transform = backdrop.player.transform
	backdrop.player.velocity = Vector3.ZERO
	_sniff_left = 0.0
	_sniff_circle.clear()
	_next_sniff = 5.5
	_location_caption.text = (str(CONTENT_BANK.service().active.course.title) if not CONTENT_BANK.service().active.is_empty() else "Румунська мова") + " · " + backdrop.LOCATIONS.entry(id).name
	await backdrop.wait_for_loading()
	if owns_loader: await SceneLoader.finish()
	_changing_location = false
	if CourseProgress.selected_location() != id: _sync_location()


func _continue_game() -> void:
	if _transitioning or _changing_location or _changing_character or SceneLoader.active: return
	if CONTENT_BANK.service().enabled and not _transitioning and not SceneLoader.active:
		if not SceneLoader.begin("Перевіряємо оновлення курсу…"): return
		await SceneLoader.paint()
		while CONTENT_BANK.service().busy: await get_tree().process_frame
		await CONTENT_BANK.service().check_course_update(CONTENT_BANK.service().active_id)
		await SceneLoader.finish()
		if CONTENT_BANK.service().required_update_pending(CONTENT_BANK.service().active_id):
			_column.hide()
			_course_menu.open()
			return
	if _transitioning or _changing_location or _changing_character or SceneLoader.active or not GameProgress.prepare_resume():
		return
	var saved_mode: int = GameProgress._latest.lesson.study_mode
	GameSettings.set_option("study_mode", saved_mode)
	GameSettings.save_settings()
	_start_game(true)


func _open_return_quiz() -> void:
	await _course_menu.wait_for_loading()
	_course_menu._open_quiz()


func wait_for_loading() -> void:
	while _initializing: await get_tree().process_frame
	await $Backdrop.wait_for_loading()
	await _course_menu.wait_for_loading()
	while _changing_location or _changing_character or _returning_from_shop: await get_tree().process_frame
