extends SceneTree
## Cached-first ordering, language flags, truthful actions and phone-sized rows.
var checks := 0
var failures := 0
var service: Node
var browser: Control
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 8) -> void:
	for i in range(count): await process_frame
func rows() -> Array:
	return browser._content.get_children()
func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	root.get_node("GameSettings").storage_path = "res://.godot/verification/course-catalog-settings.cfg"
	service = root.get_node("CourseContent")
	service.enabled = true
	service.cache_dir = "res://.godot/verification/course-catalog-%d" % Time.get_ticks_usec()
	service._write_json(service.cache_dir.path_join("installed/uk-ro.json"), {"revision": 2, "course": {"title": "Румунська мова", "target_language": "ro"}})
	service.catalog = [{"id": "uk-en", "title": "Англійська мова", "target_language": "en-GB"}, {"id": "uk-ro", "title": "Румунська мова", "target_language": "ro"}]
	browser = load("res://scripts/ui/course_menu.gd").new()
	root.add_child(browser)
	browser.show()
	service.catalog_checked = true
	service.available_revisions = {"uk-ro": 2}
	browser._show_server_courses(false)
	await frames()
	check(rows().size() == 2 and rows()[0].get_meta("course_id") == "uk-ro", "Installed courses precede uninstalled courses, regardless of their alphabetical order.")
	check(rows()[0].get_child_count() == 2 and rows()[0].action_button == null and rows()[0].delete_button != null, "A current course has only its course and removal buttons, with no status or empty action slot.")
	check(rows()[1].action_button.text == "Завантажити" and rows()[1].course_button.disabled, "Uninstalled courses have a distinct adjacent download action.")
	check(rows()[0].course_button.icon.resource_path.ends_with("romania.svg") and rows()[1].course_button.icon.resource_path.ends_with("united_kingdom.svg"), "Romanian and English (including regional language tags) have national flags.")
	check(rows()[0].delete_button.text.is_empty() and rows()[0].delete_button.tooltip_text == "Видалити курс", "Removal is an icon-only trash button with a meaningful tooltip.")
	service.catalog_checked = false
	browser._show_server_courses(false)
	await frames()
	check(rows()[1].action_button == null and rows()[1].course_button.disabled, "A failed catalog check hides download actions for uninstalled courses too.")
	service.catalog_checked = true
	service._write_json(service.cache_dir.path_join("installed/uk-en.json"), {"revision": 1, "course": {"title": "Англійська мова", "target_language": "en"}})
	service.available_revisions["uk-en"] = 2
	browser._show_server_courses(false)
	await frames()
	check(rows()[0].get_meta("course_id") == "uk-en" and rows()[0].action_button.text == "Оновити", "A newer published revision alone offers an update beside its course.")
	for child_mode in [true, false]:
		root.get_node("GameSettings").set_option("child_mode", child_mode)
		for viewport_size in [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(793, 413)]:
			root.size = viewport_size
			root.content_scale_size = viewport_size
			await frames(12)
			for row in rows():
				check(row.delete_button.icon_alignment == HORIZONTAL_ALIGNMENT_CENTER, "Icon-only trash remains centered after changing the child preference.")
				var rect: Rect2 = row.get_global_rect()
				check(rect.position.x >= 0 and rect.end.x <= viewport_size.x + 1, "Course rows must fit the phone viewport without horizontal clipping.")
				check(absf(rect.get_center().x - viewport_size.x * 0.5) < 2, "Course/action groups remain centered at all tested sizes.")
				check(row.course_button.icon != null and row.course_button.get_theme_color("icon_normal_color") == Color.WHITE, "Both preference modes retain the flag's actual colors.")
				if row.action_button != null:
					check(row.action_button.get_global_rect().position.x > row.course_button.get_global_rect().end.x, "Update actions share a row without overlapping the course.")
					var font: Font = row.action_button.get_theme_font("font")
					var text_width: float = font.get_string_size(row.action_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.action_button.get_theme_font_size("font_size")).x
					check(text_width + 24 + 12 + 24 <= row.action_button.size.x + 1, "The complete update caption fits one line beside its icon.")
			var group_center: float = (rows()[0].get_global_rect().position.y + rows()[-1].get_global_rect().end.y) * 0.5
			check(not browser._scroll.get_v_scroll_bar().visible and absf(group_center - browser._scroll.get_global_rect().get_center().y) < 2, "A short list is centered vertically inside its available viewport.")
			check(rows().all(func(row): return row.delete_button != null and row.delete_button.get_global_rect().position.x > row.course_button.get_global_rect().end.x), "Every downloaded course has an adjacent removal button, including offline courses.")
			if OS.get_cmdline_user_args().has("--capture-ui"):
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.godot/verification/course-catalog-%d-%s.png" % [viewport_size.x, str(child_mode)])
	service.catalog_checked = false
	browser._show_server_courses(false)
	await frames()
	check(rows().all(func(row): return row.action_button == null and row.delete_button != null and not row.course_button.disabled), "A failed check hides download/update actions and current-status claims, while cached courses stay playable.")
	service.catalog_checked = true
	service.available_revisions = {"uk-ro": 1}
	browser._show_server_courses(false)
	await frames()
	check(rows()[0].action_button == null, "A failed per-course version check offers no update action or current-status claim.")
	check(rows()[1].action_button == null, "An older publication must never offer a downgrade.")
	service.catalog = []
	service.catalog_checked = false
	browser._show_server_courses(false)
	await frames()
	check(rows().size() == 2 and rows().all(func(row): return not row.course_button.disabled and row.action_button == null), "Installed courses remain listed when the online catalog is unavailable or empty.")
	var plain: HBoxContainer = load("res://scripts/ui/course/course_catalog_row.gd").new()
	plain.setup({"id": "plain", "title": "Курс", "target_language": "en"}, false, false, 0, func(): pass, func(): pass, func(): pass)
	browser._content.add_child(plain)
	await frames()
	check(plain.get_child_count() == 1 and absf(plain.course_button.size.x - plain.size.x) < 1, "Without side actions the course button fills the entire centered row.")
	browser._request_remove_course("uk-ro")
	await frames()
	var actions: Array[Node] = browser._confirmation.find_children("*", "Button", true, false)
	check(actions.size() == 2 and actions[0].text == "Видалити", "Removal has an explicit confirmation, preserving room for a future parent gate.")
	actions[1].pressed.emit()
	check(not service.installed("uk-ro").is_empty(), "Canceling removal leaves the downloaded course intact.")
	for index in range(14):
		service.catalog.append({"id": "course-%02d" % index, "title": "Мова %02d" % index, "target_language": "en"})
	browser._show_server_courses(false)
	await frames(16)
	check(browser._scroll.get_v_scroll_bar().visible, "Long catalogs use vertical scrolling instead of squeezing the buttons.")
	check(rows()[0].get_global_rect().position.y >= browser._scroll.get_global_rect().position.y - 2, "The first row of a long catalog remains reachable at the top.")
	browser._scroll.scroll_vertical = int(browser._scroll.get_v_scroll_bar().max_value)
	await frames()
	check(rows()[-1].get_global_rect().end.y <= browser._scroll.get_global_rect().end.y + 2, "The last row remains reachable at the bottom of the scroll.")
	browser.queue_free()
	await frames()
	print("COURSE CATALOG TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
