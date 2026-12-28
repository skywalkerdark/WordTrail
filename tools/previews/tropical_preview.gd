extends SceneTree
const RIVER = preload("res://scripts/world/tropical_river.gd")
func _initialize() -> void: run.call_deferred()
func frames(count: int = 8) -> void:
	for i in range(count): await physics_frame
	await process_frame
func capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
func run() -> void:
	root.size = Vector2i(1024,640)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/tropical-preview.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",0.0)
	root.get_node("GameProgress").persist_enabled = false
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.reset_all()
	course.profile.owned_locations.append("tropical_forest")
	course.profile.selected_location = "tropical_forest"
	var game = load("res://scenes/main.tscn").instantiate()
	game.menu_preview = true
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	await frames(15)
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.current = true
	camera.fov = 65.0
	var world = game.world
	camera.position = Vector3(RIVER.center_x(world,20)-14,9.0,25)
	camera.look_at(Vector3(RIVER.center_x(world,-10),0,-10))
	await frames()
	await capture("res://assets/portraits/locations/tropical_forest.png")
	camera.position = Vector3(RIVER.center_x(world,8)-5.7,2.5,11)
	camera.look_at(Vector3(RIVER.center_x(world,-12),0.2,-12))
	await frames()
	await capture("res://.godot/verification/tropical-bank.png")
	camera.position = Vector3(8,7,9)
	camera.look_at(Vector3(0,1.0,-12))
	await frames()
	await capture("res://.godot/verification/tropical-glade.png")
	print("TROPICAL PREVIEW COUNTS ",world.placed_counts," varieties=",world.variant_counts)
	game.free()
	current_scene = null
	await frames()
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await frames(15)
	menu._shop_button.pressed.emit()
	menu._shop_menu._tab_buttons[1].pressed.emit()
	await frames()
	await capture("res://.godot/verification/tropical-shop.png")
	menu.free()
	current_scene = null
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("TROPICAL PREVIEW COMPLETE")
	quit()
