extends SceneTree
const CATALOG = preload("res://data/characters/companion_catalog.gd")
func _initialize() -> void: run.call_deferred()
func frames(count: int = 10) -> void:
	for i in range(count): await physics_frame
	await process_frame
func capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/companion-" + label + ".png")
func run() -> void:
	root.size = Vector2i(1280, 720)
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/companion-motion.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.reset_all()
	for item in CATALOG.ENTRIES:
		var requested := OS.get_cmdline_user_args()
		if not requested.is_empty() and not requested.has(item.id): continue
		var game = load("res://scenes/main.tscn").instantiate()
		game.menu_preview = true
		game.get_node("World").generation_seed = 42
		if requested.has("--flat"):
			game.get_node("World").hill_height = 0.0
			for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]:
				game.get_node("World").set(parameter, 0)
		game.get_node("Fox").character_override = item.id
		root.add_child(game)
		current_scene = game
		await frames(20)
		var actor = game.player
		actor.controls_enabled = true
		var camera := Camera3D.new()
		game.add_child(camera)
		camera.current = true
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 2.8
		Input.action_press("ui_up")
		await frames(75)
		Input.action_release("ui_up")
		camera.position = actor.position + Vector3(2.4, 1.5, -3.4)
		camera.look_at(actor.position + Vector3.UP * 0.7)
		await capture(item.id + "-run")
		camera.position = actor.position + Vector3(0, 1.5, 4)
		camera.look_at(actor.position + Vector3.UP * 0.7)
		await capture(item.id + "-rear")
		actor.running_enabled = false
		Input.action_press("ui_up")
		await frames(40)
		camera.position = actor.position + Vector3(2.4, 1.5, -3.4)
		camera.look_at(actor.position + Vector3.UP * 0.7)
		await capture(item.id + "-walk")
		Input.action_press("ui_accept")
		await frames(15)
		Input.action_release("ui_accept")
		camera.position = actor.position + Vector3(2.4, 1.5, -3.4)
		camera.look_at(actor.position + Vector3.UP * 0.7)
		await capture(item.id + "-jump")
		Input.action_release("ui_up")
		await frames(90)
		actor.controls_enabled = false
		actor.set_tracking(true, 10.0)
		await frames(165)
		camera.position = actor.position + Vector3(2.4, 1.3, -3.4)
		camera.look_at(actor.position + Vector3.UP * 0.6)
		await capture(item.id + "-sniff")
		game.free()
		current_scene = null
		await frames(2)
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames(8)
	print("COMPANION MOTION PREVIEWS: requested characters complete")
	quit()
