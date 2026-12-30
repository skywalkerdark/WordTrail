extends SceneTree
## Render a real transparent 512 px storefront portrait, without recolouring a bitmap.
func _initialize() -> void: build.call_deferred()
func frames(count: int) -> void:
	for i in range(count): await physics_frame
	await process_frame
func build() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/moon-wolf-portrait.cfg"
	for option in ["music_volume", "sound_volume", "voice_volume"]: settings.set_option(option, 0.0)
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.reset_all()
	course.select_companion("moon_wolf")
	root.get_node("GameProgress").persist_enabled = false
	root.get_node("GameProgress")._resume = {}
	var game = load("res://scenes/main.tscn").instantiate()
	game.menu_preview = true
	var world = game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for option in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(option, 0)
	root.add_child(game)
	current_scene = game
	await game.wait_for_loading()
	await frames(30)
	root.size = Vector2i(512,512)
	root.content_scale_size = root.size
	root.transparent_bg = true
	for name_value in ["WordHUD", "MobileControls", "Letters", "PauseMenu", "World"]: game.get_node(name_value).hide()
	if game._contact_shadow != null: game._contact_shadow.hide()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("adcce5")
	environment.ambient_light_energy = 0.8
	game.get_node("WorldEnvironment").environment = environment
	var actor = game.player
	actor.controls_enabled = true
	actor.running_enabled = false
	actor.walk_speed = 0.8
	Input.action_press("ui_up")
	await frames(60)
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.6
	camera.position = actor.position + Vector3(3.3, 1.8, -4.0)
	camera.look_at(actor.position + Vector3(0, 0.65, 0.12))
	camera.current = true
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	var error := picture.save_png("res://assets/portraits/companions/moon_wolf.png")
	Input.action_release("ui_up")
	game.free()
	current_scene = null
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	OS.delay_msec(80)
	await frames(8)
	print("MOON WOLF PORTRAIT: ", picture.get_size(), " error=", error)
	quit(0 if error == OK else 1)
