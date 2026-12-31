extends CanvasLayer
## Persistent feedback across resource loading, scene replacement and UI preparation.
signal failed(error: int)
signal finished
const UI = preload("res://scripts/ui/menu_theme.gd")
const DOTS = preload("res://scripts/ui/loading_dots.gd")
const COMPANIONS = preload("res://data/characters/companion_catalog.gd")
var _warm_resources: Array[Resource] = []
var active := false
var _started_usec := 0
var overlay: ColorRect
var _title: Label
var _detail: Label
var _activity: Control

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
	_activity = DOTS.new()
	column.add_child(_activity)
	_detail = UI.label("Це може тривати кілька секунд", 19, UI.CREAM)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_detail)
	overlay.hide()

func begin(caption: String) -> bool:
	if active: return false
	active = true
	_started_usec = Time.get_ticks_usec()
	_warm_resources.clear()
	_title.text = caption
	_detail.text = "Це може тривати кілька секунд"
	overlay.show()
	overlay.grab_focus()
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
	_warm_resources.clear()
	if OS.is_debug_build(): print("Scene ready: ", snappedf((Time.get_ticks_usec() - _started_usec) / 1000.0, 0.1), " ms")
	finished.emit()

func set_detail(caption: String) -> void:
	_detail.text = caption

func wait_until_idle() -> void:
	while active: await get_tree().process_frame

func prepare_resource(path: String, type_hint: String = "") -> Error:
	# Hold the resource until attachment finishes, so an enter-tree load is cached.
	var error := ResourceLoader.load_threaded_request(path, type_hint)
	if error != OK: return error
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
		return ERR_CANT_OPEN
	var resource := ResourceLoader.load_threaded_get(path)
	if resource == null: return ERR_INVALID_DATA
	_warm_resources.append(resource)
	return OK

func _destination_companion(path: String) -> String:
	var id: String = CourseProgress.selected_companion()
	if path != "res://scenes/main.tscn": return id
	var context: Dictionary = CourseProgress.selection
	var pending = GameProgress._resume.get("lesson", {})
	var candidate = pending.get("course", {}) if pending is Dictionary else {}
	if candidate is Dictionary and not candidate.is_empty() and CourseProgress.matches(candidate):
		context = candidate
	if context.get("bonus", false) and CourseProgress.matches(context):
		return CourseProgress.bonus_companion(context.module)
	return id

func _retire_world() -> void:
	var source := get_tree().current_scene
	if source == null: return
	# Save/exit handlers have already run. Freeze the old game during disposal.
	source.process_mode = Node.PROCESS_MODE_DISABLED
	var world := source.get_node_or_null("World")
	if world == null: world = source.get_node_or_null("Backdrop/World")
	if world != null: await world.clear_generated_async()

func change_scene(path: String, caption: String) -> Error:
	if not begin(caption): return ERR_BUSY
	await paint()
	set_detail("Завантажуємо ресурси…")
	var error := await prepare_resource(path, "PackedScene")
	if error == OK:
		var scene := _warm_resources[0] as PackedScene
		error = await prepare_resource(COMPANIONS.model_path(_destination_companion(path)), "PackedScene")
		if error == OK:
			set_detail("Готуємо локацію та інтерфейс…")
			await paint()
			await _retire_world()
			error = get_tree().change_scene_to_packed(scene) if scene != null else ERR_INVALID_DATA
			if error == OK:
				await get_tree().scene_changed
				var destination := get_tree().current_scene
				if destination.has_method("wait_for_loading"):
					await destination.wait_for_loading()
	await finish()
	if error != OK: failed.emit(error)
	return error

func _input(_event: InputEvent) -> void:
	if active: get_viewport().set_input_as_handled()
