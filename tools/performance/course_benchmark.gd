extends Node
## Manual live-backend smoke check. Run only in the isolated benchmark package.
const BANK = preload("res://data/words/course_bank.gd")
var checks := 0
var failures := 0
var status: Label
func _ready() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 4) -> void:
	for i in range(count): await get_tree().process_frame
func run() -> void:
	var root := get_tree().root
	var service := root.get_node("CourseContent")
	var course := root.get_node("CourseProgress")
	root.get_node("GameProgress").persist_enabled = false
	course.persist_enabled = false
	course.shop_test_access_enabled = false
	service.enabled = true
	service.cache_dir = "user://live-course-probe-" + service.base_url.sha256_text().left(8)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 32)
	status.position = Vector2(40, 60)
	add_child(status)
	service.transfer_progress.connect(func(done, total, detail): status.text = "%s (%d/%d)" % [detail, done, total])
	var started := Time.get_ticks_msec()
	check(await service.refresh_catalog(), "Live catalog must be reachable")
	var installed: bool = await service.install_course("uk-en")
	check(installed, "Complete English course must download: " + service.last_error)
	if not installed: report(); return
	var transfers: int = service.last_transfer_count
	check(course.select_server_course("uk-en"), "Activate English course")
	course.reset_all()
	check(BANK.MODULES.size() == 10 and BANK.ENTRIES.size() == 100 and BANK.ALPHABET.length() == 26, "Ten complete modules and English alphabet")
	var alphabet: MeshLibrary = service.mesh_library(service.active.alphabet.document.mesh_asset_id)
	check(alphabet != null and alphabet.get_item_list().size() == 26, "All letter meshes load on this device")
	for module in range(10):
		var library: MeshLibrary = service.mesh_library(BANK.MODULES[module].word_mesh_asset_id)
		check(library != null and library.get_item_list().size() == 10, "Ten bonus word meshes per module")
		for id in BANK.MODULES[module].words:
			check(service.texture(id) != null, "Load picture " + id)
			var word_audio: AudioStream = service.speech(id)
			var sentence_audio: AudioStream = service.speech(id, true)
			check(word_audio != null and word_audio.get_length() > 0.3, "Load spoken word " + id)
			check(sentence_audio != null and sentence_audio.get_length() > 0.6, "Load spoken sentence " + id)
		await frames(1)
	for slot in range(10):
		check(course.start_level(0, slot), "Any word can be started")
		check(course.finish_level(course.selection, 250), "Save English result")
	check(course.begin_quiz(0), "English final quiz starts after all ten words")
	var quiz: Dictionary = course.profile.modules[0].quiz
	for i in range(10):
		var answer: String = quiz.order[i]
		if i < 2:
			for option in quiz.choices[i]:
				if option != answer: answer = option; break
		course.answer_quiz(0, answer)
	var before := {"scores": course.profile.modules[0].scores.duplicate(true), "quiz": course.profile.modules[0].quiz.duplicate(true), "wallet": course.profile.wallet}
	check(await service.install_course("uk-en") and service.last_transfer_count == 0, "Reopening downloads no unchanged files")
	check(course.select_server_course("uk-en") and course.profile.modules[0].scores == before.scores and course.profile.modules[0].quiz == before.quiz and course.profile.wallet == before.wallet, "Reopening keeps word and quiz progress")
	status.queue_free()
	var menu = load("res://scripts/ui/course_menu.gd").new()
	add_child(menu)
	menu.show()
	menu._module = 0
	menu._show_quiz_result()
	await frames(12)
	var card = menu._bonus_invitation
	check(card != null and card.is_visible_in_tree() and card.reward_id == "rabbit" and card._picture.texture != null, "Offer actual English bonus reward")
	check(card._action.get_global_rect().end.y <= root.get_visible_rect().size.y, "Primary action stays visible")
	check(not menu._scroll.get_v_scroll_bar().visible and menu._content.get_combined_minimum_size().y <= menu._scroll.size.y + 1, "Entire result including footer fits without scrolling")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://english-bonus-result.png")
	menu.level_requested.connect(func(): check(course.context(0).get("bonus", false), "Bonus invitation starts bonus"))
	card._action.pressed.emit()
	check(course.profile.modules[0].bonus.queue.size() == 2, "Bonus practices exactly two missed words")
	check(course.bonus_companion(0) == "rabbit", "Trial animal is the advertised rabbit")
	course.finish_level(course.context(0), 0)
	course.advance_bonus(course.context(0))
	course.finish_level(course.context(0), 0)
	check(course.bonus_completed(0) and course.owns_companion("rabbit"), "Finish bonus and grant reward")
	print("LIVE_COURSE_TRANSFER ", JSON.stringify({"files": transfers, "elapsed_ms": Time.get_ticks_msec() - started, "modules": BANK.MODULES.size(), "words": BANK.ENTRIES.size()}))
	report()
func report() -> void:
	print("LIVE_COURSE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "device": OS.get_model_name()}))
	await get_tree().create_timer(3.0).timeout
	get_tree().quit(1 if failures else 0)
