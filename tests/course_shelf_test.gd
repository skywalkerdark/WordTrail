extends SceneTree
## Real layout, input gestures, illustrations and navigation for the unified course.
const BANK = preload("res://data/words/romanian_bank.gd")
const MENU = "res://scripts/ui/course_menu.gd"
var checks := 0
var failures := 0
var launches := 0


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func frames(count: int = 15) -> void:
	for i in range(count): await physics_frame
	await process_frame


func capture(name_value: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/course-" + name_value + ".png")


func check_contents(shelf: ScrollContainer) -> void:
	for row in shelf.rows:
		for tile in row.level_buttons:
			var bounds: Rect2 = tile.get_global_rect().grow(1)
			var picture: Rect2 = tile._picture.get_global_rect()
			var caption: Rect2 = tile._caption.get_global_rect()
			var badge: Rect2 = tile._badge.get_global_rect()
			check(bounds.encloses(picture) and bounds.encloses(caption) and bounds.encloses(badge), "Illustration, word caption and score must remain inside every tile.")
			check(picture.end.y <= caption.position.y and caption.end.y <= badge.position.y, "Word captions must never overlap illustrations or scores.")


func mouse_button(position_value: Vector2, pressed_value: bool, button: int = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = position_value
	event.global_position = position_value
	event.button_index = button
	event.pressed = pressed_value
	Input.parse_input_event(event)


func drag(position_value: Vector2, relative_value: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position_value
	event.global_position = position_value
	event.relative = relative_value
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)


func run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	var course = root.get_node("CourseProgress")
	var settings = root.get_node("GameSettings")
	root.get_node("GameProgress").persist_enabled = false
	course.persist_enabled = false
	course.reset_all()
	settings.storage_path = "res://.godot/verification/course-shelf-settings.cfg"
	settings.set_option("child_mode", true)
	settings.set_option("sound_volume", 0.0)
	var menu = load(MENU).new()
	root.add_child(menu)
	menu.level_requested.connect(func(): launches += 1)
	menu.open(0)
	await menu.wait_for_loading()
	await frames(25)
	var shelf = menu._shelf
	check(menu._screen == "course" and shelf.rows.size() == 10, "All ten modules must share one course screen.")
	check(shelf.rows[0].get_meta("module_state") == "open" and shelf.rows[1].get_meta("module_state") == "locked", "Open and locked module badges must match actual progression.")
	var pictures := {}
	var original_orders: Array = []
	for i in range(10):
		original_orders.append(course.profile.modules[i].order.duplicate())
		for slot in range(10):
			var tile = shelf.rows[i].level_buttons[slot]
			pictures[tile.word_id] = true
			check(tile._picture.texture != null and tile._caption.text == BANK.entry(tile.word_id).prompt, "Every word must have its own illustration and matching Ukrainian caption.")
			check(not tile._caption.text.contains("Зібрати слово") and tile.disabled == not course.can_start(i, slot), "Tiles must omit the old instruction and enforce real unlock rules.")
	check(pictures.size() == 100, "Illustrations must cover all 100 distinct course words.")
	for window in [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1284, 588), Vector2i(1536, 864)]:
		root.content_scale_size = window
		root.size = window
		await frames()
		var row = shelf.rows[0]
		check(absf(row.size.y * 1.5 + shelf.GAP - shelf.size.y) <= 3, "The course viewport must fit one and a half module rows.")
		var tiles = row.level_buttons
		var first: Rect2 = tiles[0].get_global_rect()
		var fifth: Rect2 = tiles[4].get_global_rect()
		check(absf(fifth.end.x - row.horizontal.get_global_rect().end.x) < 2 and absf(first.position.x - row.horizontal.global_position.x) < 2, "Exactly five full word tiles must fit across the horizontal viewport.")
		check(tiles[5].position.x >= row.horizontal.size.x, "The remaining five word tiles must stay behind horizontal scrolling.")
		check_contents(shelf)
		await capture("size-%d" % window.x)
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	await frames()
	shelf.focus_module(3, false)
	await frames()
	check(absf(shelf.rows[3].get_global_rect().get_center().y - shelf.get_global_rect().get_center().y) < 2, "A selected middle module must be centered vertically.")
	shelf.focus_module(9, false)
	await frames()
	check(absf(shelf.rows[9].get_global_rect().get_center().y - shelf.get_global_rect().get_center().y) < 2, "The final module must also be centerable, with bottom breathing room.")
	await capture("last")
	shelf.focus_module(0, false)
	await frames()
	check(shelf.scroll_vertical == 0, "The first module must stay aligned to the top.")
	# Complete a real module so horizontal swipes pass across enabled tiles.
	for slot in range(10):
		check(course.start_level(0, slot) and course.finish_level(course.selection, 400), "The fixture must complete actual course levels.")
	course.begin_quiz(0)
	for i in range(10): course.answer_quiz(0, course.profile.modules[0].quiz.order[i])
	menu._show_course(0)
	await frames()
	shelf = menu._shelf
	check(shelf.rows[0].get_meta("module_state") == "completed" and shelf.rows[1].get_meta("module_state") == "open", "Finishing the quiz must mark the module complete and unlock the next row.")
	check(shelf.rows[0].quiz_button != null and shelf.rows[0].quiz_button.text == "Результат модуля", "A completed row must expose its final test result.")
	check_contents(shelf)
	# A newly opened completed module must lay out correctly without a resize.
	var fresh = load(MENU).new()
	root.add_child(fresh)
	fresh.open(0)
	await fresh.wait_for_loading()
	await frames()
	check_contents(fresh._shelf)
	fresh.free()
	await frames()
	await capture("completed")
	shelf.rows[0].horizontal.scroll_horizontal = 0
	await frames(2)
	var start: Vector2 = shelf.rows[0].level_buttons[2].get_global_rect().get_center()
	mouse_button(start, true)
	await frames(1)
	drag(start - Vector2(360, 6), Vector2(-360, -6))
	await frames(1)
	mouse_button(start - Vector2(360, 6), false)
	await frames()
	check(shelf.rows[0].horizontal.scroll_horizontal >= 300 and shelf.scroll_vertical == 0, "A horizontal mouse drag must scroll only the words.")
	check(launches == 0, "Dragging across enabled word tiles must never launch a level.")
	await capture("horizontal")
	shelf.rows[0].horizontal.scroll_horizontal = 0
	start = shelf.rows[0].level_buttons[2].get_global_rect().get_center()
	mouse_button(start, true)
	await frames(1)
	drag(start - Vector2(8, 300), Vector2(-8, -300))
	await frames(1)
	mouse_button(start - Vector2(8, 300), false)
	await frames(30)
	check(shelf.selected_module == 1 and absf(shelf.rows[1].get_global_rect().get_center().y - shelf.get_global_rect().get_center().y) < 2, "A vertical drag must settle with the next module centered.")
	check(launches == 0, "A vertical swipe across tiles must not trigger a click.")
	await capture("centered")
	mouse_button(shelf.get_global_rect().get_center(), true, MOUSE_BUTTON_WHEEL_DOWN)
	await frames(30)
	check(shelf.selected_module == 2, "The mouse wheel must move between centered module rows.")
	# Several wheel packets (including high resolution factors) form one gesture.
	await frames(20)
	for packet in range(8):
		mouse_button(shelf.get_global_rect().get_center(), true, MOUSE_BUTTON_WHEEL_DOWN)
		await frames(2)
	await frames(30)
	check(shelf.selected_module == 3, "One burst of wheel events must move exactly one module, never several rows.")
	await frames(20)
	mouse_button(shelf.get_global_rect().get_center(), true, MOUSE_BUTTON_WHEEL_DOWN)
	await frames(30)
	check(shelf.selected_module == 4, "A separate wheel gesture must move to the next adjacent module.")
	mouse_button(shelf.get_global_rect().get_center(), true, MOUSE_BUTTON_WHEEL_UP)
	await frames(30)
	check(shelf.selected_module == 3, "Changing wheel direction must remain responsive and move one adjacent row.")
	# Test both primary touch with mouse emulation and a separate touch index.
	Input.emulate_mouse_from_touch = true
	for touch_index in [0, 2]:
		shelf.focus_module(0, false)
		shelf.rows[0].horizontal.scroll_horizontal = 0
		await frames()
		start = shelf.rows[0].level_buttons[2].get_global_rect().get_center()
		var touch := InputEventScreenTouch.new()
		touch.index = touch_index
		touch.pressed = true
		touch.position = start
		Input.parse_input_event(touch)
		await frames(1)
		var swipe := InputEventScreenDrag.new()
		swipe.index = touch_index
		swipe.position = start - Vector2(280, 0)
		swipe.relative = Vector2(-280, 0)
		Input.parse_input_event(swipe)
		await frames(1)
		touch.pressed = false
		touch.position = swipe.position
		Input.parse_input_event(touch)
		await frames()
		check(shelf.rows[0].horizontal.scroll_horizontal >= 250 and shelf.scroll_vertical == 0 and launches == 0, "A touch swipe must scroll horizontally without moving modules or launching words.")
	shelf.focus_module(0, false)
	await frames()
	start = shelf.rows[0].level_buttons[2].get_global_rect().get_center()
	var long_touch := InputEventScreenTouch.new()
	long_touch.index = 3
	long_touch.pressed = true
	long_touch.position = start
	Input.parse_input_event(long_touch)
	await frames(1)
	var long_drag := InputEventScreenDrag.new()
	long_drag.index = 3
	long_drag.position = start - Vector2(4, shelf.size.y * 3)
	long_drag.relative = Vector2(-4, -shelf.size.y * 3)
	Input.parse_input_event(long_drag)
	await frames(1)
	long_touch.pressed = false
	long_touch.position = long_drag.position
	Input.parse_input_event(long_touch)
	await frames(30)
	check(shelf.selected_module == 1 and launches == 0, "Even a long touch swipe must stop at the adjacent module and never trigger a word.")
	var bar_point: Vector2 = shelf.get_v_scroll_bar().get_global_rect().get_center()
	mouse_button(bar_point, true)
	await frames(25)
	check(not shelf._snapping and shelf._bar_pointer == -1, "Snapping must wait while the player holds the vertical scrollbar.")
	mouse_button(bar_point, false)
	await frames(30)
	check(absf(shelf.scroll_vertical - shelf.target_scroll(shelf.selected_module)) < 2, "Releasing the vertical scrollbar must settle on a centered module.")
	menu._shelf.rows[0].quiz_button.pressed.emit()
	await frames()
	check(menu._screen == "result", "The row's result action must open the existing final test results.")
	menu.go_back()
	await menu.wait_for_loading()
	await frames()
	check(menu._screen == "course" and menu._module == 0, "Back from test results must return to the same module on the common screen.")
	menu._restart_module(0)
	check(is_instance_valid(menu._confirmation) and not menu._shelf.is_processing_input(), "Confirmation must suspend shelf input beneath the modal.")
	menu._dismiss_confirmation()
	check(menu._shelf.is_processing_input() and course.profile.modules[0].finished, "Cancelling restart must restore gestures and retain module completion.")
	for i in range(10):
		check(original_orders[i] == course.profile.modules[i].order, "Browsing, snapping and review must not reshuffle saved word positions.")
	var tile = menu._shelf.rows[0].level_buttons[0]
	menu._shelf.focus_module(0, false)
	menu._shelf.rows[0].horizontal.scroll_horizontal = 0
	await frames()
	var click: Vector2 = tile.get_global_rect().get_center()
	mouse_button(click, true)
	await frames(1)
	mouse_button(click, false)
	await frames()
	check(launches == 1 and course.selection.module == 0 and course.selection.slot == 0 and course.selection.practice, "A normal click must still start the chosen completed word as practice.")
	settings.set_option("child_mode", false)
	await frames()
	check_contents(menu._shelf)
	settings.set_option("child_mode", true)
	await frames(20)
	for player in root.get_node("GameAudio").get_children():
		if player is AudioStreamPlayer: player.stop()
	menu.free()
	await frames(3)
	print("COURSE SHELF TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
