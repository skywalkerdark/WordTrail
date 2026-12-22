extends Node3D
const UI = preload("res://scripts/ui/menu_theme.gd")
const SETTINGS = preload("res://scripts/ui/settings_menu.gd")
const PICKUP = preload("res://scripts/game/letter_pickup.gd")
var _play_button: Button
var _settings_button: Button
var _exit_button: Button
var _settings_menu: Control
var _column: VBoxContainer
var _loading: ColorRect
var _transitioning := false
var _camera: Camera3D


func _ready() -> void:
	get_tree().paused = false
	get_tree().quit_on_go_back = false
	_build_backdrop()
	_build_menu()
	_play_button.grab_focus()


func _build_backdrop() -> void:
	var fox: CharacterBody3D = $Backdrop/Fox
	fox.rotation.y = -0.2
	_camera = Camera3D.new()
	_camera.name = "MenuCamera"
	add_child(_camera)
	_camera.position = fox.position + Vector3(3.8, 2.15, -5.4)
	_camera.look_at(fox.position + Vector3(1.8, 0.95, 0.0))
	_camera.current = true
	_camera.fov = 53.0
	for item in [["А", Vector3(-1.8, 1.3, -1.5)], ["Є", Vector3(2.2, 1.8, -1.0)], ["Ї", Vector3(3.8, 1.2, 1.4)]]:
		var letter = PICKUP.new()
		letter.glyph = item[0]
		letter.position = item[1]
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
	_column.add_child(UI.label("WordTrail", 82, UI.GOLD))
	var subtitle := UI.label("Маленькі кроки —\nвеликі відкриття", 25)
	_column.add_child(subtitle)
	var gap := Control.new()
	gap.custom_minimum_size.y = 16
	_column.add_child(gap)
	_play_button = UI.button("Грати", true)
	_column.add_child(_play_button)
	_play_button.pressed.connect(_start_game)
	_settings_button = UI.button("Налаштування")
	_column.add_child(_settings_button)
	_settings_button.pressed.connect(_open_settings)
	_exit_button = UI.button("Вийти з гри")
	_exit_button.custom_minimum_size.y = 56
	_column.add_child(_exit_button)
	_exit_button.pressed.connect(func(): get_tree().quit())
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(spacer)
	_column.add_child(UI.label("Українська · Зачарована галявина", 18, Color("c3d5b6")))
	var empty := Control.new()
	empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(empty)
	_settings_menu = SETTINGS.new()
	root.add_child(_settings_menu)
	_settings_menu.closed.connect(func(): _column.show(); _settings_button.grab_focus())
	_loading = ColorRect.new()
	_loading.color = Color(0.04, 0.15, 0.13, 0.93)
	root.add_child(_loading)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_loading.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(UI.label("Готуємо галявину…", 32, UI.GOLD))
	_loading.hide()


func _open_settings() -> void:
	if _transitioning:
		return
	_column.hide()
	_settings_menu.open()


func _start_game() -> void:
	if _transitioning:
		return
	_transitioning = true
	_play_button.disabled = true
	_settings_button.disabled = true
	_exit_button.disabled = true
	_loading.show()
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
	if error != OK:
		push_error("Could not start WordTrail: " + error_string(error))
		_transitioning = false
		_loading.hide()
		_play_button.disabled = false
		_settings_button.disabled = false
		_exit_button.disabled = false


func _go_back() -> void:
	if _transitioning:
		return
	if _settings_menu.visible:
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
