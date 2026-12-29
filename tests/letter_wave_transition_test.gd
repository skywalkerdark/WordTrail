extends SceneTree
## Real collection, pause, restart and completion through both halves of the fade.
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func frames(count: int) -> void:
	for i in range(count): await process_frame

func right(game: Node) -> Area3D:
	for pickup in game.get_node("Letters").get_children():
		if pickup.active and pickup.glyph == game.lesson.expected_letter(): return pickup
	return null

func run() -> void:
	root.get_node("GameSettings").storage_path = "res://.godot/verification/wave-fade.cfg"
	root.get_node("GameSettings").set_option("music_volume", 0.0)
	root.get_node("GameSettings").set_option("sound_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.reset_all()
	root.get_node("GameProgress").persist_enabled = false
	course.start_level(0, 0)
	var game = load("res://scenes/main.tscn").instantiate()
	var world = game.get_node("World")
	world.generation_seed = 42
	for key in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(key, 0)
	root.add_child(game)
	current_scene = game
	game.get_node("PauseMenu").enabled = false
	await frames(12)
	game.lesson.set_physics_process(false)
	var pickups: Array[Node] = game.get_node("Letters").get_children()
	var ids := pickups.map(func(pickup): return pickup.get_instance_id())
	var old_positions := pickups.map(func(pickup): return pickup.position)
	var old_glyphs := pickups.map(func(pickup): return pickup.glyph)
	var seconds: float = game.lesson.seconds_left
	game._on_letter_touched(right(game))
	check(game.lesson.letter_index == 1 and game._rebuilding_wave, "Collection must advance once and immediately lock the outgoing wave.")
	for pickup in pickups: game._on_letter_touched(pickup)
	check(game.lesson.letter_index == 1 and game.lesson.total_errors == 0, "Outgoing collision callbacks must neither collect nor penalise.")
	await frames(7)
	check(pickups[0]._opacity > 0.0 and pickups[0]._opacity < 1.0, "Outgoing letters must pass through intermediate opacity.")
	check(pickups.map(func(pickup): return pickup.position) == old_positions
		and pickups.map(func(pickup): return pickup.glyph) == old_glyphs,
		"Old geometry must remain in place until it is fully faded out.")
	check(pickups[0]._material.albedo_color.a == pickups[0]._opacity
		and pickups[0]._outline_instance.albedo_color.a == pickups[0]._opacity
		and pickups[0]._halo.modulate.a == pickups[0]._opacity,
		"The solid glyph, ring, outline and halo must fade together.")
	var opacity: float = pickups[0]._opacity
	paused = true
	await frames(20)
	check(pickups[0]._opacity == opacity, "Pausing midway must freeze the fade.")
	paused = false
	game.lesson.advance_time(5.0)
	check(game.lesson.seconds_left == seconds and game.lesson.letter_search_elapsed == 0.0,
		"The word clock and hint delay must not charge transition time.")
	for i in range(40):
		if pickups[0].wave_id == game._wave_id and pickups[0]._opacity > 0.0: break
		await frames(1)
	check(pickups[0].wave_id == game._wave_id and pickups[0]._opacity > 0.0 and pickups[0]._opacity < 1.0,
		"The replacement wave must fade in only after outgoing letters disappear.")
	check(pickups.all(func(pickup): return not pickup.active) and game._rebuilding_wave,
		"Partially visible new letters must remain unavailable for collection.")
	for pickup in pickups: game._on_letter_touched(pickup)
	check(game.lesson.letter_index == 1 and game.lesson.total_errors == 0, "Incoming collision callbacks must also remain blocked.")
	await game.wait_for_wave()
	check(pickups.all(func(pickup): return pickup.active and pickup._opacity == 1.0)
		and not game._rebuilding_wave and game.lesson.search_active,
		"A fully visible new wave must restore collection and the search clock.")
	check(game.get_node("Letters").get_children().map(func(pickup): return pickup.get_instance_id()) == ids,
		"Fading must reuse all ten bodies and baked meshes.")
	game.lesson.advance_time(1.0)
	check(is_equal_approx(game.lesson.seconds_left, seconds - 1.0), "The word clock must resume normally after the fade.")
	# A restart must cancel the old callbacks and restore fully visible pickups.
	game._on_letter_touched(right(game))
	await frames(6)
	game.restart_level()
	await frames(45)
	check(game.lesson.letter_index == 0 and game.lesson.total_errors == 0
		and game.lesson.seconds_left == game.lesson.search_limit and not game._rebuilding_wave,
		"Restarting mid-fade must discard old callbacks and leave a fresh search.")
	check(pickups.all(func(pickup): return pickup.active and pickup._opacity == 1.0 and pickup._visual.visible and pickup._outline_instance.albedo_color.a == 1.0),
		"Reusing a faded pickup must restore its entire appearance.")
	# Last letters disappear too, without spawning another wave under celebration.
	while game.lesson.state == game.RULES.State.PLAYING:
		game._on_letter_touched(right(game))
		await frames(1)
		if game.lesson.state == game.RULES.State.PLAYING: await game.wait_for_wave()
	check(game.celebration.active and game.get_node("Letters").get_child_count() == 10,
		"Word completion must retain the outgoing geometry long enough to fade.")
	await frames(7)
	check(pickups[0]._opacity > 0.0 and pickups[0]._opacity < 1.0, "The final wave must also disappear smoothly.")
	await game.wait_for_wave()
	check(game.get_node("Letters").get_child_count() == 0 and game._letter_storage.get_child_count() == 10,
		"After completion faded bodies must return to the pool without spawning new letters.")
	game.free()
	current_scene = null
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames(3)
	print("LETTER WAVE TRANSITION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
