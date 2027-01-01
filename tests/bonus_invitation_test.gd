extends SceneTree
## The quiz result motivates bonus play without awarding/purchasing in advance.
const BANK = preload("res://data/words/course_bank.gd")
var checks := 0
var failures := 0
var starts := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 4) -> void:
	for i in range(count): await process_frame
func settle(course: Node, module: int, mistakes: int = 0) -> void:
	for slot in range(BANK.word_count(module)):
		course.start_level(module, slot)
		course.finish_level(course.selection, 100)
	course.begin_quiz(module)
	var quiz: Dictionary = course.profile.modules[module].quiz
	for i in range(quiz.order.size()):
		var answer: String = quiz.order[i]
		if i < mistakes:
			for option in quiz.choices[i]:
				if option != answer:
					answer = option
					break
		course.answer_quiz(module, answer)
func check_fits(menu: Control, description: String) -> void:
	var area: Rect2 = menu._scroll.get_global_rect()
	check(menu._content.get_combined_minimum_size().y <= menu._scroll.size.y + 1, description + ": all result content must fit without vertical scrolling.")
	check(not menu._scroll.get_v_scroll_bar().visible and not menu._scroll.get_h_scroll_bar().visible, description + ": neither scrollbar may be needed.")
	var actions: HBoxContainer = menu._content.get_node("ResultActions")
	var group_center: float = (menu._bonus_invitation.get_global_rect().position.y + actions.get_global_rect().end.y) * 0.5
	check(absf(group_center - area.get_center().y) < 1, description + ": reward, summary and footer must be vertically centered as one group.")
	for control in [menu._bonus_invitation, actions]:
		var rect: Rect2 = control.get_global_rect()
		check(area.encloses(rect.grow(-1)), description + ": reward and every action must stay inside the visible content area.")
	for button in actions.get_children():
		var font: Font = button.get_theme_font("font")
		var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
		check(button.size.x >= text_width + 66, description + ": footer captions and icons must fit on one line.")
	check(absf(actions.get_global_rect().get_center().x - menu.get_viewport_rect().size.x * 0.5) < 1, description + ": footer must be centered.")

func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.shop_test_access_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	course.reset_all()
	var menu = load("res://scripts/ui/course_menu.gd").new()
	root.add_child(menu)
	menu.show()
	menu.level_requested.connect(func(): starts += 1)
	settle(course, 0, 2)
	menu._module = 0
	var before := var_to_bytes(course.profile)
	menu._show_quiz_result()
	await frames()
	var card = menu._bonus_invitation
	check_fits(menu, "New reward")
	check(card != null and card.reward_id == "rabbit", "The result must prominently invite the newly unlocked bonus and its actual reward.")
	check(card._picture.texture == load(course.COMPANIONS.portrait_path("rabbit")), "Use the static reward portrait instead of loading a 3D model.")
	check(card._reward.text.begins_with("Нагорода:") and card._description.text.contains("стане твоїм"), "Clearly explain how an unowned animal is earned.")
	check(var_to_bytes(course.profile) == before and not course.owns_companion("rabbit"), "Viewing a result must not grant an animal, change scores or start a bonus.")
	check(absf(card.get_global_rect().get_center().x - 640.0) < 1.0, "Reward cards must be centered on the screen.")
	check(card._action.get_global_rect().end.y < 720.0 and card._action.has_focus(), "The primary bonus action must be visible above the fold and keyboard-accessible.")
	var font: Font = card._action.get_theme_font("font")
	check(card._action.size.x > font.get_string_size(card._action.text, HORIZONTAL_ALIGNMENT_LEFT, -1, card._action.get_theme_font_size("font_size")).x + 90, "The bonus caption and icon must fit on one line.")
	card._action.pressed.emit()
	card._action.pressed.emit()
	check(starts == 1 and course.context(0).get("bonus", false), "Double taps must launch exactly one bonus through the real menu action.")
	check(course.profile.modules[0].bonus.queue.size() == 2 and not course.owns_companion("rabbit"), "The invitation must retain missed-word targets and trial-only reward access.")
	course.finish_level(course.context(0), 0)
	course.advance_bonus(course.context(0))
	course.finish_level(course.context(0), 0)
	check(course.bonus_completed(0) and course.owns_companion("rabbit"), "Only actual bonus completion may grant the advertised reward.")
	menu._starting = false
	menu._show_quiz_result()
	await frames()
	card = menu._bonus_invitation
	check(card._action.text == "Зіграти ще" and card._reward.text.begins_with("Твій друг:"), "Completed bonuses must offer replay and acknowledge the existing collection.")
	for module in range(1, 8): settle(course, module)
	menu._module = 7
	menu._show_quiz_result()
	await frames()
	card = menu._bonus_invitation
	check(card.reward_id.is_empty() and card._picture.texture != null and not card._reward.text.contains("Нагорода"), "Modules without an animal must offer practice without inventing a reward.")
	check(card._action.text == "Пройти бонус", "Perfect tests must still offer one random module word.")
	for dimensions in [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1600, 720), Vector2i(1024, 768)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		await frames()
		for module in [0, 5, 6, 7]:
			menu._module = module
			menu._show_quiz_result()
			await frames(8)
			check_fits(menu, "%s / module %d" % [dimensions, module])
			if OS.get_cmdline_user_args().has("--capture-ui"):
				DirAccess.make_dir_recursive_absolute("res://.godot/previews")
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.godot/previews/bonus-%dx%d-%d.png" % [dimensions.x, dimensions.y, module])
	menu._show_quiz_review()
	await frames()
	check(menu._content.alignment == BoxContainer.ALIGNMENT_BEGIN and menu._content.size_flags_vertical == Control.SIZE_FILL, "Review pages must restore top alignment for normal scrolling.")
	var previous_modules: Array = BANK.MODULES
	BANK.MODULES = BANK.MODULES.duplicate(true)
	BANK.MODULES[7].bonus_enabled = false
	menu._show_quiz_result()
	check(menu._bonus_invitation == null, "A course that disables a bonus must not advertise it.")
	BANK.MODULES = previous_modules
	menu.free()
	await frames()
	print("BONUS INVITATION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
