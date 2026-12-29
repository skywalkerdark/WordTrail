extends SceneTree
## Quiz-derived sentences, real word pickups, persistence, hints and unchanged economy.
const BANK = preload("res://data/words/romanian_bank.gd")
const SENTENCES = preload("res://data/words/romanian_sentences.gd")
const PICKUP = preload("res://scripts/game/word_pickup.gd")
var checks := 0
var failures := 0
var launches := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 5) -> void:
	for i in range(count): await physics_frame
	await process_frame
func capture(name_value: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/bonus-"+name_value+".png")
func make_game():
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	if not OS.get_cmdline_user_args().has("--capture-ui"):
		game.get_node("World").hill_height = 0.0
		for key in ["tree_count","bush_count","rock_count","grass_count","flower_count"]: game.get_node("World").set(key,0)
	root.add_child(game)
	current_scene = game
	return game
func make_browser():
	var menu = load("res://scripts/ui/course_menu.gd").new()
	root.add_child(menu)
	menu.level_requested.connect(func(): launches += 1)
	menu.open(3)
	return menu
func run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	var saves = root.get_node("GameProgress")
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/bonus-settings.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",0.0)
	course.storage_path = "res://.godot/verification/bonus-course.save"
	saves.storage_path = "res://.godot/verification/bonus-world.save"
	course.persist_enabled = true
	saves.persist_enabled = true
	course.reset_all()
	for i in range(10): check(not course.can_start_bonus(i),"A fresh course must lock every bonus.")
	var probe := PICKUP.new()
	for entry in BANK.ENTRIES:
		var sentence := SENTENCES.entry(entry.id)
		check(sentence.size() == 2 and sentence.ro.count("{word}") == 1 and not sentence.uk.is_empty(),"Every course word must have a bilingual sentence: "+entry.id)
		check(ResourceLoader.exists("res://assets/illustrations/words/%s.svg" % entry.id),"Every blank must have its original illustration.")
		var mesh: Mesh = probe._mesh_for(entry.answer)
		check(mesh != null and mesh.get_surface_count() == 1 and mesh.get_aabb().size.x <= 4.01,"Every Romanian word needs one bounded, baked mesh with diacritics.")
	probe.free()
	course.profile.modules[2].ever_completed = true
	for slot in range(10):
		check(course.start_level(3,slot),"Fixture words must use normal module progression.")
		course.finish_level(course.selection,100)
	check(not course.start_bonus(3),"Ten collected words alone may not unlock the bonus.")
	var menu = make_browser()
	await menu.wait_for_loading()
	check(menu._shelf.rows[3]._tiles.get_child_count() == 11 and menu._shelf.rows[3].bonus_button.disabled,"The bonus tile must follow all ten words and stay locked before the final test.")
	course.begin_quiz(3)
	var missed := ["ro_apple","ro_cow","ro_pear"]
	for i in range(10):
		var quiz: Dictionary = course.profile.modules[3].quiz
		var id: String = quiz.order[i]
		var answer: String = id
		if missed.has(id):
			for option in quiz.choices[i]:
				if option != id: answer = option; break
		course.answer_quiz(3,answer)
		if i == 8: check(not course.can_start_bonus(3),"An unfinished quiz may not unlock the bonus.")
	var queue: Array = course.bonus_targets(3)
	check(queue.size() == 3 and missed.all(func(id): return queue.has(id)),"Targets must be the question words answered incorrectly, not the wrong choices.")
	var wallet: int = course.profile.wallet
	var scores: Dictionary = course.profile.modules[3].scores.duplicate(true)
	menu.open(3)
	await menu.wait_for_loading()
	var row = menu._shelf.rows[3]
	check(not row.bonus_button.disabled and menu._shelf.rows[4].bonus_button.disabled,"Only a module with a completed final quiz may open bonus sentences.")
	row.horizontal.ensure_control_visible(row.bonus_button)
	await frames(5)
	await capture("tile")
	row.bonus_button.pressed.emit()
	check(launches == 1 and course.selection.bonus and course.selection.bonus_queue == queue,"The real bonus tile must launch the exact quiz-error queue.")
	menu.free()
	var game = make_game()
	await frames(40)
	var lesson = game.lesson
	check(lesson.is_bonus() and lesson.word_count() == 3 and lesson.expected_letter() == lesson.current_word,"Bonus searches must target whole words.")
	check(game.hud._sentence_row.visible and not game.hud._word_row.visible and game.hud._sentence_picture.texture != null,"The HUD must show a real picture inside the Romanian phrase instead of letter slots.")
	check(not game.hud._score_panel.visible and not game.hud._clock_panel.visible,"Training must not advertise a point reward or deadline.")
	var words: Array = []
	for pickup in game.get_node("Letters").get_children(): words.append(pickup.glyph)
	check(words.size() == 10 and BANK.MODULES[3].words.all(func(id): return words.has(BANK.entry(id).answer)),"All ten module words must appear exactly once on the location.")
	await capture("game")
	var wrong
	for pickup in game.get_node("Letters").get_children():
		if pickup.glyph != lesson.current_word: wrong = pickup; break
	game._on_letter_touched(wrong)
	check(lesson.word_errors == 1 and lesson.letter_index == 0 and course.profile.wallet == wallet,"A wrong word must remain retryable without a debit or premature completion.")
	game.checkpoint()
	saves.flush()
	course.flush()
	var snapshot: Dictionary = saves._latest.duplicate(true)
	check(saves.validate(snapshot) and course.validate(course.profile),"Bonus session and course saves must validate.")
	var corrupt: Dictionary = snapshot.duplicate(true)
	corrupt.wave.letters[0].glyph = "А"
	check(not saves.validate(corrupt),"A saved bonus wave may not contain letters or foreign words.")
	corrupt = snapshot.duplicate(true)
	corrupt.lesson.state = lesson.State.SESSION_COMPLETE
	corrupt.lesson.letter_index = lesson.current_word.length()
	corrupt.lesson.search_active = false
	corrupt.wave.letters = []
	check(not saves.validate(corrupt),"A saved bonus may not claim completion before all queued sentences.")
	game.free()
	current_scene = null
	await frames()
	check(course.reload_saved() and saves.reload_saved(),"Bonus progress must survive full save reload.")
	menu = make_browser()
	await menu.wait_for_loading()
	menu._choose_bonus()
	check(is_instance_valid(menu._confirmation),"An unfinished bonus must offer the normal resume/restart choice.")
	for button in menu._confirmation.find_children("*","Button",true,false):
		if button.text == "Так, продовжити": button.pressed.emit(); break
	menu.free()
	game = make_game()
	await frames(20)
	lesson = game.lesson
	check(lesson.is_bonus() and lesson.total_errors == 1 and lesson.course.bonus_queue == queue,"Resume must retain the exact sentence queue and errors.")
	var restored: Dictionary = {}
	for pickup in game.get_node("Letters").get_children(): restored[pickup.glyph] = pickup.position
	check(snapshot.wave.letters.all(func(item): return restored.get(item.glyph) == item.position),"All ten saved whole-word positions must be restored exactly.")
	var elapsed: float = lesson.letter_search_elapsed
	paused = true
	lesson.advance_time(25)
	check(lesson.letter_search_elapsed == elapsed,"Pause must stop the bonus hint delay.")
	paused = false
	lesson.advance_time(25)
	var scent = game.get_node("ScentTracker")
	check(not scent.can_request() and not scent.request_hint() and not game.get_node("MobileControls/ScentButton").visible,"Bonus levels must not expose scent tracking even after the normal delay.")
	check(game.player.character_id == "arctic_fox" and not course.owns_companion("arctic_fox"),"The fourth bonus must use a trial arctic fox without granting it before completion.")
	scent.cancel()
	var seed: int = game.world.active_seed
	for i in range(3):
		var stale: Dictionary = lesson.course.duplicate(true)
		for pickup in game.get_node("Letters").get_children():
			if pickup.glyph == lesson.current_word: game._on_letter_touched(pickup); break
		await frames(5)
		check(lesson.state == (lesson.State.SESSION_COMPLETE if i == 2 else lesson.State.WORD_COMPLETE),"Every missed word must require a correct collection before advancing.")
		game.celebration.cancel()
		game.hud.show_result(lesson)
		check(not game.hud._result_word.text.contains("{word}"),"The result must show the completed Romanian sentence.")
		if i == 0:
			game.checkpoint()
			saves.flush()
			course.flush()
			game.free()
			current_scene = null
			await frames()
			course.reload_saved()
			saves.reload_saved()
			menu = make_browser()
			await menu.wait_for_loading()
			menu._choose_bonus()
			check(is_instance_valid(menu._confirmation),"Leaving after a solved sentence must still offer continuation rather than reset the queue.")
			for button in menu._confirmation.find_children("*","Button",true,false):
				if button.text == "Так, продовжити": button.pressed.emit(); break
			menu.free()
			game = make_game()
			await frames(15)
			lesson = game.lesson
			check(lesson.state == lesson.State.WORD_COMPLETE and lesson.word_number == 1 and course.profile.modules[3].bonus.solved.size() == 1,"Resume between sentences must preserve the completed prefix and result panel.")
		if i < 2:
			game._on_next_word_requested()
			await frames(8)
			check(game.world.active_seed == seed and lesson.word_number == i+2 and lesson.state == lesson.State.PLAYING,"Next sentence must keep the world and advance through the error queue.")
			check(not course.finish_level(stale,9999),"Stale pickup callbacks may not settle an earlier sentence twice.")
	await capture("complete")
	check(course.bonus_completed(3) and course.owns_companion("arctic_fox") and course.profile.wallet == wallet and course.profile.modules[3].scores == scores,"Completing a bonus may not modify module scores or the wallet.")
	game.free()
	current_scene = null
	await frames()
	course.flush()
	check(course.reload_saved() and course.bonus_completed(3) and course.validate(course.profile),"Completed bonus status must persist independently of the ten word scores.")
	course.restart_module(3)
	check(not course.can_start_bonus(3) and not course.bonus_completed(3) and course.owns_companion("arctic_fox") and course.profile.wallet == wallet,"Restarting the module must relock its bonus without removing earned wallet points.")
	for slot in range(10):
		course.start_level(3,slot)
		course.finish_level(course.selection,100)
	course.begin_quiz(3)
	for i in range(10): course.answer_quiz(3,course.profile.modules[3].quiz.order[i])
	var sampled := {}
	for i in range(24):
		course.start_bonus(3)
		check(course.selection.bonus_queue.size() == 1 and BANK.MODULES[3].words.has(course.selection.entry_id),"A perfect test must select exactly one random word from this module only.")
		sampled[course.selection.entry_id] = true
	check(sampled.size() > 1,"Perfect-score repeats should not always choose the first word.")
	# All ten mistakes, the longest words, and a compact landscape viewport.
	course.profile.modules[8].ever_completed = true
	for slot in range(10):
		course.start_level(9,slot)
		course.finish_level(course.selection,100)
	course.begin_quiz(9)
	for i in range(10):
		var quiz: Dictionary = course.profile.modules[9].quiz
		for answer in quiz.choices[i]:
			if answer != quiz.order[i]: course.answer_quiz(9,answer); break
	check(course.start_bonus(9) and course.selection.bonus_queue.size() == 10,"A zero-score quiz must repeat all ten missed question words.")
	var invalid: Dictionary = course.profile.duplicate(true)
	invalid.modules[9].bonus.queue.remove_at(0)
	check(not course.validate(invalid),"A saved bonus may not silently skip any missed quiz word.")
	root.size = Vector2i(960,540)
	root.content_scale_size = root.size
	var rules = load("res://scripts/game/module_lesson.gd").new()
	root.add_child(rules)
	var hud = load("res://scripts/ui/word_hud.gd").new()
	root.add_child(hud)
	rules.start_session()
	for i in range(10):
		hud.update_lesson(rules)
		await frames(3)
		check(not hud._stats_panel.visible,"Compact bonus screens must move error counts into the task rather than overlap panels.")
		var bounds: Rect2 = hud._word_panel.get_global_rect().grow(1)
		check(bounds.encloses(hud._sentence_row.get_global_rect()) and bounds.encloses(hud._prompt_title.get_global_rect()),"Long bilingual sentences and their pictures must stay inside the task panel.")
		rules.submit_letter(rules.current_word)
		hud.show_result(rules)
		await frames(3)
		var result: Control = hud._result_title.get_parent().get_parent()
		check(Rect2(Vector2.ZERO,Vector2(960,540)).encloses(result.get_global_rect()),"A completed long sentence must fit a compact landscape screen: %s %s" % [rules.speech_id,result.get_global_rect()])
		if rules.speech_id == "ro_course_10_02": await capture("long-sentence")
		hud.close_result()
		if i < 9: rules.next_word()
	check(rules.state == rules.State.SESSION_COMPLETE and course.bonus_completed(9),"The ten-error bonus must finish only after all ten sentences.")
	hud.free()
	rules.free()
	# Choosing an ordinary word must never resume a bonus, even when the old
	# ordinary active_slot happens to be the tile being clicked.
	course.start_bonus(9)
	var latest: Dictionary = saves._latest
	saves._latest = {"lesson":{"course":course.context(9),"state":0}}
	menu = make_browser()
	await menu.wait_for_loading()
	menu._module = 9
	menu._choose_level(9)
	check(not is_instance_valid(menu._confirmation) and not course.selection.get("bonus",false) and course.selection.slot == 9,"An ordinary word tile must start its own practice instead of resuming the active bonus.")
	menu.free()
	saves._latest = latest

	course.flush()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("BONUS LEVEL TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
