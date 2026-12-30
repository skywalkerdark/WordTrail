extends SceneTree
## Real pickups, pause, cancellation and restored results share one presentation path.
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func frames(count: int = 5) -> void:
	for i in range(count): await physics_frame
	await process_frame
	await root.get_node("SceneLoader").wait_until_idle()


func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/celebration-" + label + ".png")


func collect_word(game: Node) -> void:
	for i in range(30):
		if game.lesson.state != game.RULES.State.PLAYING: break
		for pickup in game.get_node("Letters").get_children():
			if pickup.active and pickup.glyph == game.lesson.expected_letter():
				pickup._on_body_entered(game.player)
				break
		await frames(2)
		await game.wait_for_wave()
	check(game.lesson.state in [game.RULES.State.WORD_COMPLETE, game.RULES.State.SESSION_COMPLETE], "Real pickups must complete the word.")


func wait_result(game: Node) -> void:
	for i in range(210):
		if not game.celebration.active: break
		await frames(1)
	check(not game.celebration.active and game.hud._result.visible, "Celebration must end once and reveal the result.")


func companion_id() -> String:
	return "fox"


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/celebration.cfg"
	settings.set_option("study_mode", 1)
	settings.set_option("child_mode", true)
	var course = root.get_node("CourseProgress")
	course.storage_path = "res://.godot/verification/celebration-course.save"
	course.persist_enabled = false
	course.reset_all()
	check(course.select_companion(companion_id()), "The celebration character must be selectable.")
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/celebration-world.save"
	progress.persist_enabled = false
	progress.start_new()
	check(course.start_level(0, 0), "A fresh course level must start.")
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await frames(35)
	game.get_node("PauseMenu").set_paused(false)
	var party = game.celebration
	var animator = game.player.fox_animator
	var model: Node3D = animator._model
	var base: Transform3D = model.transform
	var actor_at: Vector3 = game.player.position
	var world_id: int = game.world.get_instance_id()
	var seed_value: int = game.world.active_seed
	var nodes: int = party.get_child_count()
	var pieces: int = party._confetti.pieces.size()
	await collect_word(game)
	var run_id: String = game.lesson.course.run
	var score: int = game.lesson.word_score
	check(party.active and not game.hud._result.visible and not game.player.controls_enabled and not game.hud._collect_hint.visible, "Congratulations must precede the result and block movement.")
	check(course.completed_count(0) == 1 and score > 0 and course.profile.wallet == 0, "Level rewards must already be saved provisionally, without paying the wallet.")
	check(not game.get_node("ScentTracker").request_hint() and game.get_node("Letters").get_child_count() == 0, "Tracking and pickups must be inactive during congratulations.")
	check(party._word.text.contains(game.lesson.prompt_word) and party._word.text.contains(game.lesson.current_word), "The banner must display the original and the collected translation.")
	game.hud._next_button.pressed.emit()
	game._on_word_finished()
	check(game.lesson.course.run == run_id, "Queued Next taps must not skip the celebration.")
	await frames(40)
	check(animator.state == &"celebrate" and not model.transform.is_equal_approx(base), "The character must animate its rig and turn during the celebration.")
	check(party.elapsed < 1.0, "Duplicate completion callbacks must not add another presentation.")
	var pause = game.get_node("PauseMenu")
	pause.set_paused(true)
	var elapsed: float = party.elapsed
	var pose: Transform3D = model.transform
	var time_left: float = game.lesson.seconds_left
	await frames(35)
	check(party.elapsed == elapsed and model.transform == pose and not party.visible, "Pause must freeze the character and confetti and hide the celebration beneath the pause menu.")
	pause.set_paused(false)
	await frames(12)
	check(party.visible and party.elapsed > elapsed, "Resume must continue the same celebration.")
	await capture("dance")
	var tail: int = animator._bones.get("tail", animator._bones.get("tail1", -1))
	var old_tail: Quaternion = animator._skeleton.get_bone_pose_rotation(tail)
	await frames(8)
	check(not old_tail.is_equal_approx(animator._skeleton.get_bone_pose_rotation(tail)), "The character must wag its tail.")
	for i in range(15):
		await frames(2)
		check(model.transform.is_finite() and absf(model.position.y - base.origin.y) <= 0.14, "Dance hops must remain finite and small.")
		for bone in range(animator._skeleton.get_bone_count()):
			check(animator._skeleton.get_bone_pose(bone).is_finite(), "Dance poses must remain finite.")
	check(game.player.position.distance_to(actor_at) < 0.02 and game.lesson.seconds_left == time_left, "The dance must not move the actor or spend word time.")
	check(party.get_child_count() == nodes and party._confetti.pieces.size() == pieces and pieces == 96, "Confetti must reuse its prewarmed fixed batch.")
	await wait_result(game)
	check(model.transform.is_equal_approx(base) and not animator.celebrating and not party.is_processing(), "The visual transform must be fully restored with no idle effect processing.")
	check(course.completed_count(0) == 1 and game.lesson.word_score == score and game.hud._next_button.has_focus(), "Results must keep one reward and restore keyboard focus.")
	await capture("result")
	game.hud._next_button.pressed.emit()
	await frames()
	check(game.lesson.course.slot == 1 and game.world.get_instance_id() == world_id and game.world.active_seed == seed_value, "Next level must keep the same world.")
	await collect_word(game)
	await frames(15)
	check(party.active, "Every newly completed word must celebrate.")
	game.restart_level()
	await frames(205)
	check(not party.active and not game.hud._result.visible and game.lesson.state == game.RULES.State.PLAYING and game.player.controls_enabled, "Restarting during a celebration must cancel its callback and restore play.")
	check(model.transform.is_equal_approx(base), "Restart cancellation must restore the rig transform.")
	# Collect while airborne: ordinary jump physics must land before the visual dance.
	game.player.position.y += 0.5
	game.player.velocity.y = 2.0
	await collect_word(game)
	await frames(80)
	check(party.active and game.player.is_on_floor() and animator.state == &"celebrate", "An airborne final pickup must settle into a grounded dance.")
	pause._return_to_main_menu()
	await scene_changed
	await frames(205)
	check(current_scene.scene_file_path == "res://scenes/main_menu.tscn", "Leaving during congratulations must not trigger a stale result.")
	var audio = root.get_node("GameAudio")
	for child in audio.get_children():
		if child is AudioStreamPlayer: child.stop()
	current_scene.free()
	current_scene = null
	await frames(8)
	print("LEVEL CELEBRATION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
