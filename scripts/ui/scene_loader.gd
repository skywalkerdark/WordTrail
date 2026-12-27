extends CanvasLayer
## Persistent feedback across resource loading, scene replacement and UI preparation.
signal failed(error: int)
signal finished
const UI = preload("res://scripts/ui/menu_theme.gd")
var active := false
var overlay: ColorRect
var _title: Label
var _detail: Label
var _activity: Label
var _elapsed := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	overlay = ColorRect.new()
	overlay.color = Color("071f1b")
	overlay.focus_mode = Control.FOCUS_ALL
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 220)
	panel.add_theme_stylebox_override("panel", UI.style(Color("193f39"), UI.GOLD, 24))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	_title = UI.label("Завантажуємо…", 30, UI.GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_activity = UI.label("●  ●  ●", 26, UI.GOLD)
	_activity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_activity)
	_detail = UI.label("Це може тривати кілька секунд", 19, UI.CREAM)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_detail)
	overlay.hide()
	set_process(false)

func begin(caption: String) -> bool:
	if active: return false
	active = true
	_elapsed = 0.0
	_title.text = caption
	_detail.text = "Це може тривати кілька секунд"
	_activity.modulate.a = 1.0
	overlay.show()
	overlay.grab_focus()
	set_process(true)
	return true

func paint() -> void:
	# Let containers settle before waiting for a rendered acknowledgement.
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

func finish() -> void:
	# Keep feedback over deferred scene setup and its first complete frame.
	await paint()
	active = false
	overlay.hide()
	overlay.release_focus()
	set_process(false)
	finished.emit()

func set_detail(caption: String) -> void:
	_detail.text = caption

func wait_until_idle() -> void:
	while active: await get_tree().process_frame

func change_scene(path: String, caption: String) -> Error:
	if not begin(caption): return ERR_BUSY
	await paint()
	set_detail("Завантажуємо ресурси…")
	var error := ResourceLoader.load_threaded_request(path, "PackedScene")
	if error == OK:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
			error = ERR_CANT_OPEN
		else:
			set_detail("Готуємо локацію та інтерфейс…")
			await paint()
			var scene := ResourceLoader.load_threaded_get(path) as PackedScene
			error = get_tree().change_scene_to_packed(scene) if scene != null else ERR_INVALID_DATA
			if error == OK:
				await get_tree().scene_changed
				var destination := get_tree().current_scene
				if destination.has_method("wait_for_loading"):
					await destination.wait_for_loading()
	await finish()
	if error != OK: failed.emit(error)
	return error

func _process(delta: float) -> void:
	_elapsed += delta
	_activity.modulate.a = 0.55 + 0.45 * (0.5 + 0.5 * sin(_elapsed * 4.0))

func _input(_event: InputEvent) -> void:
	if active: get_viewport().set_input_as_handled()
