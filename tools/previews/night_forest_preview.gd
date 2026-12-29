extends SceneTree
## Capture the actual playable night forest and its shop card, not concept art.
var game: Node3D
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
	settings.storage_path = "res://.godot/verification/night-preview.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",0.0)
	root.get_node("GameProgress").persist_enabled = false
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.reset_all()
	course.profile.owned_locations.append("night_forest")
	course.profile.selected_location = "night_forest"
	course.start_level(0,0)
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	game.get_node("WordHUD").hide()
	game.get_node("MobileControls").hide()
	game.get_node("PauseMenu").hide()
	game.player.controls_enabled = false
	# Location thumbnails show scenery only, including no detached contact shadow.
	game.player.hide()
	if is_instance_valid(game._contact_shadow): game._contact_shadow.hide()
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.current = true
	camera.fov = 65.0
	camera.position = Vector3(0.3,2.6,6.0)
	camera.look_at(Vector3(0,1.2,-14))
	await frames(25)
	await capture("res://assets/portraits/locations/night_forest.png")
	await capture("res://.godot/verification/night-forest-glade.png")
	camera.position = Vector3(0.5,2.5,4.2)
	camera.look_at(Vector3(0,1.1,-12))
	await frames()
	await capture("res://.godot/verification/night-forest-path.png")
	var flowers: Array = game.world._batches.flowersVariant2.transforms
	if not flowers.is_empty():
		var at: Vector3 = flowers[0].origin
		camera.position = at + Vector3(2.5,1.3,3.8)
		camera.look_at(at+Vector3(0,0.5,-1.0))
		await frames()
		await capture("res://.godot/verification/night-forest-mushrooms.png")
	game.free()
	game = null
	current_scene = null
	await frames()
	course.browser_module = -1
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await menu.wait_for_loading()
	menu._shop_button.pressed.emit()
	menu._shop_menu._tab_buttons[1].pressed.emit()
	await frames()
	menu._shop_menu._scroll.scroll_vertical = int(menu._shop_menu._scroll.get_v_scroll_bar().max_value)
	await frames()
	await capture("res://.godot/verification/night-forest-shop.png")
	menu.free()
	current_scene = null
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("NIGHT FOREST PREVIEW COMPLETE")
	quit()
