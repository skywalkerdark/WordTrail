extends SceneTree
## Trial avatars, atomic rewards, full-sentence speech, no scent, old-save migration.
const BANK = preload("res://data/words/romanian_bank.gd")
const PHRASES = preload("res://data/words/romanian_sentences.gd")
const SPEECH = preload("res://scripts/audio/sentence_speech_bank.gd")
const WORD_SPEECH = preload("res://scripts/audio/speech_bank.gd")
const EXPECTED := ["rabbit","fawn","stag","arctic_fox","pink_rabbit","moon_fawn","golden_stag"]
var checks := 0
var failures := 0
var spoken: Array[AudioStream] = []
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 5) -> void:
	for i in range(count): await physics_frame
	await process_frame
func make_game():
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	game.get_node("World").hill_height = 0.0
	for key in ["tree_count","bush_count","rock_count","grass_count","flower_count"]: game.get_node("World").set(key,0)
	root.add_child(game)
	current_scene = game
	return game
func finish_quiz(course: Node, index: int) -> void:
	for slot in range(10):
		course.start_level(index,slot)
		course.finish_level(course.selection,100)
	course.begin_quiz(index)
	for i in range(10): course.answer_quiz(index,course.profile.modules[index].quiz.order[i])
func run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	var saves = root.get_node("GameProgress")
	var settings = root.get_node("GameSettings")
	var audio = root.get_node("GameAudio")
	settings.storage_path = "res://.godot/verification/bonus-rewards-settings.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",1.0)
	course.storage_path = "res://.godot/verification/bonus-rewards-course.save"
	saves.storage_path = "res://.godot/verification/bonus-rewards-world.save"
	course.persist_enabled = true
	saves.persist_enabled = true
	course.reset_all()
	audio._backgrounded = false
	audio.sound_requested.connect(func(kind,stream):
		if kind == &"speech": spoken.append(stream)
	)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/speech/ro_sentences/manifest.json"))
	check(SPEECH.CLIPS.size() == 100 and manifest.size() == 100,"Every bonus sentence must have one bundled recording and matching provenance.")
	for entry in BANK.ENTRIES:
		var expected: String = PHRASES.entry(entry.id).ro.replace("{word}",entry.answer.to_lower())
		check(SPEECH.CLIPS.has(entry.id) and manifest[entry.id].text == expected,"Recordings must contain the entire authored sentence, including the answer word: "+entry.id)
		check(SPEECH.CLIPS[entry.id].get_length() > WORD_SPEECH.CLIPS[entry.id].get_length(),"A full sentence recording must be longer than the isolated word: "+entry.id)
	for index in range(7):
		finish_quiz(course,index)
		var wallet: int = course.profile.wallet
		check(course.bonus_companion(index) == EXPECTED[index] and not course.owns_companion(EXPECTED[index]),"Each of the first seven modules must have its specified unowned reward.")
		course.start_bonus(index)
		var game = make_game()
		await frames(35)
		check(game.player.character_id == EXPECTED[index] and game.player.fox_animator._model.scene_file_path == course.COMPANIONS.model_path(EXPECTED[index]),"The actual bonus model must be the specified trial companion, regardless of selection: "+EXPECTED[index])
		check(course.selected_companion() == "fox" and not course.owns_companion(EXPECTED[index]) and course.profile.wallet == wallet,"Entering the bonus may not select, buy or grant the trial animal.")
		var scent = game.get_node("ScentTracker")
		game.lesson.advance_time(60)
		check(not scent.can_request() and not scent.request_hint() and not game.get_node("MobileControls/ScentButton").visible,"Bonus scent must be unavailable through logic and the touch button.")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_F
		key.pressed = true
		Input.parse_input_event(key)
		await frames(2)
		check(not game.player.tracking_active and not scent.sniffing and not game.get_node("MobileControls/ScentButton")._hint_visible,"The F hotkey and delayed child hint may not bypass the bonus restriction.")
		check(not spoken.is_empty() and spoken[-1] == SPEECH.CLIPS[game.lesson.speech_id],"Entering a bonus must pronounce its full Romanian sentence.")
		var count := spoken.size()
		game._repeat_word()
		check(spoken.size() == count+1 and audio._speech.stream == SPEECH.CLIPS[game.lesson.speech_id],"Repeat must restart the full sentence using the dedicated speech player.")
		audio._speech.play()
		game.get_node("PauseMenu").set_paused(true)
		game._repeat_word()
		check(audio._speech.stream_paused and spoken.size() == count+1,"Pause must stop sentence speech and reject repeat requests.")
		game.get_node("PauseMenu").set_paused(false)
		if index == 0:
			game.checkpoint()
			course.flush()
			saves.flush()
			game.free()
			current_scene = null
			await frames()
			course.reload_saved()
			saves.reload_saved()
			check(course.selection.is_empty() and saves.prepare_resume(),"A cold resume must begin without a transient course selection.")
			game = make_game()
			await frames(20)
			check(game.player.character_id == "rabbit" and game.lesson.is_bonus() and not course.owns_companion("rabbit"),"A cold resume must restore the bonus trial rabbit before loading the actor.")
		for pickup in game.get_node("Letters").get_children():
			if pickup.glyph == game.lesson.current_word: game._on_letter_touched(pickup); break
		await frames(5)
		check(course.bonus_completed(index) and course.owns_companion(EXPECTED[index]) and course.profile.modules[index].bonus.reward_new,"Completing the entire bonus must award its companion exactly once.")
		check(course.profile.wallet == wallet and course.selected_companion() == "fox","Animal rewards must not spend money or overwrite the chosen companion.")
		game.celebration.cancel()
		game.hud.show_result(game.lesson)
		check(game.hud._result_summary.text.contains(course.COMPANIONS.entry(EXPECTED[index]).name),"The result must name the awarded companion.")
		game._repeat_word()
		check(audio._speech.stream == SPEECH.CLIPS[game.lesson.speech_id],"The completed result must also repeat the whole sentence.")
		var owned_count: int = course.profile.owned_companions.size()
		course.finish_level(game.lesson.course,0)
		check(course.profile.owned_companions.size() == owned_count,"Duplicate completion callbacks may not duplicate a reward.")
		course.flush()
		check(course.reload_saved() and course.owns_companion(EXPECTED[index]) and course.validate(course.profile),"Ownership and completed bonus state must survive the same atomic save.")
		game.free()
		current_scene = null
		await frames()
	# Menu/backdrop must keep the player's selection even with an active bonus context.
	course.selection = course.context(6)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await menu.wait_for_loading()
	check(menu.get_node("Backdrop").player.character_id == "fox","Trial avatars must never leak into the main menu selection.")
	menu.free()
	current_scene = null
	await frames()
	# Owning or replaying the reward must not create duplicates or refunds.
	var owned: Array = course.profile.owned_companions.duplicate()
	var balance: int = course.profile.wallet
	course.start_bonus(1)
	course.finish_level(course.selection,0)
	check(not course.profile.modules[1].bonus.reward_new and course.profile.owned_companions == owned and course.profile.wallet == balance,"Replaying an owned reward must acknowledge it without granting points or a duplicate.")
	for index in range(7,10):
		finish_quiz(course,index)
		course.select_companion("rabbit")
		course.start_bonus(index)
		var game = make_game()
		await frames(15)
		check(course.bonus_companion(index).is_empty() and game.player.character_id == "rabbit","Bonuses eight through ten must keep the selected animal and have no reward.")
		for pickup in game.get_node("Letters").get_children():
			if pickup.glyph == game.lesson.current_word: game._on_letter_touched(pickup); break
		await frames(3)
		check(course.profile.owned_companions == owned and not course.profile.modules[index].bonus.has("reward_claimed"),"Unassigned bonuses must not grant any companion.")
		game.free()
		current_scene = null
		await frames()
	# Migrate previously completed bonuses that predate animal rewards.
	course.flush()
	var legacy: Dictionary = course.profile.duplicate(true)
	legacy.owned_companions = ["fox"]
	legacy.selected_companion = "fox"
	for record in legacy.modules:
		if record.has("bonus"):
			record.bonus.erase("reward_new")
			record.bonus.erase("reward_claimed")
	var wallet: int = legacy.wallet
	check(course.validate(legacy),"Previously completed bonuses without reward flags must remain loadable.")
	var file := FileAccess.open(course.storage_path,FileAccess.WRITE)
	file.store_var(legacy)
	file.close()
	check(course.reload_saved() and EXPECTED.all(func(id): return course.owns_companion(id)) and course.profile.wallet == wallet,"Old completed bonuses must receive their rewards on load without changing wallet points.")
	course.flush()
	check(course.reload_saved() and course.profile.owned_companions.size() == 8 and course.profile.wallet == wallet,"Reward migration must run only once and never duplicate animals.")
	course.persist_enabled = false
	saves.persist_enabled = false
	for voice in audio.get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("BONUS REWARDS TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
