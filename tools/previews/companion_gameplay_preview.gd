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
		if item.id == "fawn": continue
		var game = load("res://scenes/main.tscn").instantiate()
		game.menu_preview = true
		game.get_node("World").generation_seed = 42
		game.get_node("Fox").character_override = item.id
		root.add_child(game)
		current_scene = game
		await frames(20)
		var actor = game.player
		actor.controls_enabled = true
		var camera := Camera3D.new()
		game.add_child(camera)
		camera.current = true
		Input.action_press("ui_up")
		await frames(75)
		Input.action_release("ui_up")
		camera.position = actor.position + Vector3(2.4, 1.5, -3.4)
		camera.look_at(actor.position + Vector3.UP * 0.7)
		await capture(item.id + "-run")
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
	print("COMPANION MOTION PREVIEWS: all nine characters")
	quit()
