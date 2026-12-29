extends SceneTree
## The real language action paints first, builds in bounded batches and cancels safely.
var checks := 0
var failures := 0
var progress_values: Array[int] = []
var batches := {}
var click_frame := 0
var first_build_frame := -1


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func frames(count: int = 4) -> void:
	for i in range(count): await process_frame
	await process_frame


func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/course-loading-" + label + ".png")


func finish_loading(browser: Control) -> void:
	for frame in range(300):
		if not browser._course_loading: break
		await process_frame
	await frames(3)
	check(not browser._course_loading, "The course loader must finish within a bounded number of frames.")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/course-loading.cfg"
	settings.set_option("child_mode", true)
	settings.set_option("sound_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.reset_all()
	course.browser_module = -1
	root.get_node("GameProgress").persist_enabled = false
	var profile: Dictionary = course.profile.duplicate(true)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(10)
	menu._play_button.pressed.emit()
	var browser = menu._course_menu
	check(root.disable_3d and not menu.get_node("Backdrop").player.can_process(), "Opening the course must suspend the main-menu 3D backdrop.")
	var shelf = browser._shelf
	shelf.population_progress.connect(func(completed, total):
		var frame := Engine.get_process_frames()
		if first_build_frame < 0: first_build_frame = frame
		batches[frame] = batches.get(frame, 0) + 1
		progress_values.append(completed)
		check(browser._course_loading and browser._loading.visible and browser._back.disabled, "Every tile must be built behind the active loader.")
		check(total == 100 and browser._loading.progress.value == completed, "The progress bar must reflect actual prepared tiles.")
	)
	var language: Button = browser._content.get_child(0)
	click_frame = Engine.get_process_frames()
	language.pressed.emit()
	check(browser._course_loading and browser._loading.visible and browser._screen == "loading", "A language tap must acknowledge loading synchronously.")
	check(shelf.rows.is_empty() and browser._loading.progress.value == 0, "No tiles may be built before the loader has a chance to paint.")
	# Simulate a queued action; the old button has already left the scene tree.
	browser._load_course(0)
	check(browser._loading.progress.value == 0 and shelf.rows.is_empty(), "A duplicate language tap must not start another build.")
	await frames(4)
	check(browser._course_loading and browser._loading.progress.value > 0 and browser._loading.progress.value < 100, "Progress must advance while the loader remains visible across multiple frames.")
	check(browser._loading._activity._elapsed > 0.0 and browser._loading._activity.is_processing(), "Course loading dots must animate while tiles are prepared.")
	check(not shelf.is_processing_input(), "Partially built course rows must not accept scrolling input.")
	browser._choose_level(0)
	check(not menu._transitioning and course.selection.is_empty(), "Queued level actions must not enter a game during loading.")
	await capture("progress")
	await finish_loading(browser)
	check(browser._screen == "course" and not browser._loading.visible and shelf.is_processing_input() and not browser._back.disabled, "The complete course must replace the loader and restore navigation.")
	check(not browser._loading._activity.is_processing(), "Course loading dots must stop when preparation finishes.")
	check(first_build_frame > click_frame and batches.size() > 1, "The first build must happen after the tap's frame and continue across frames.")
	for count in batches.values():
		check(count <= shelf.MAX_TILES_PER_FRAME, "A single frame must not build the entire set of tiles.")
	check(progress_values.size() == 100, "One tap must prepare exactly one set of 100 words.")
	for i in range(progress_values.size()):
		check(progress_values[i] == i + 1, "Progress must move monotonically through the real tile count.")
	check(shelf.rows.size() == 10 and browser._level_buttons.size() == 10, "All ten complete module rows must remain available.")
	for row in shelf.rows:
		check(row.level_buttons.size() == 10, "Every module must have all ten level tiles after loading.")
		for tile in row.level_buttons:
			check(tile._picture.texture != null, "Each loaded word must retain its illustration.")
	check(absf(shelf.rows[0].size.y * 1.5 + shelf.GAP - shelf.size.y) <= 3, "The loader must wait for the one-and-a-half-row layout to settle.")
	await capture("ready")
	# Back before the first build and during a partial build must invalidate old work.
	browser.go_back()
	browser._content.get_child(0).pressed.emit()
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	escape.pressed = false
	root.push_input(escape)
	await frames(35)
	check(browser._screen == "language" and not browser._course_loading and not browser._loading.visible, "Back before construction must return to the language screen without a late transition.")
	browser._content.get_child(0).pressed.emit()
	await frames(4)
	check(browser._course_loading, "A new language tap must start another independent load.")
	browser.go_back()
	var cancelled_count := progress_values.size()
	await frames(35)
	check(progress_values.size() == cancelled_count and browser._screen == "language", "Cancelling a partial build must prevent all subsequent progress callbacks.")
	browser._content.get_child(0).pressed.emit()
	await finish_loading(browser)
	check(shelf.rows.size() == 10 and browser._screen == "course", "A cancelled load must be safely restartable.")
	check(course.profile == profile, "Loading, cancelling and reopening must not alter word order, scores or unlocks.")
	# Scene teardown while the coroutine waits must release both UI and pending work.
	browser.go_back()
	browser._content.get_child(0).pressed.emit()
	await frames(2)
	menu.free()
	current_scene = null
	await frames(40)
	for child in root.get_node("GameAudio").get_children():
		if child is AudioStreamPlayer: child.stop()
	await frames(5)
	print("COURSE LOADING TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
