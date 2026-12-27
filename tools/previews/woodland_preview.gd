extends SceneTree
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
func _initialize() -> void: run.call_deferred()
func frames(count: int) -> void:
	for i in range(count): await physics_frame
	await process_frame
func capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
func run() -> void:
	root.size = Vector2i(1024, 640)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/woodland/preview.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	# Preview gallery only: grant maps in memory; never modify the player inventory.
	course.profile.owned_locations = []
	for entry in LOCATIONS.ENTRIES: course.profile.owned_locations.append(entry.id)
	root.get_node("GameProgress").persist_enabled = false
	var maps := ["pine_woodland"] if OS.get_cmdline_user_args().has("--pine-only") else [LOCATIONS.DEFAULT, "pine_woodland"]
	for id in maps:
		course.profile.selected_location = id
		var game = load("res://scenes/main.tscn").instantiate()
		game.menu_preview = true
		game.get_node("World").generation_seed = 42
		root.add_child(game)
		current_scene = game
		await frames(15)
		var camera := Camera3D.new()
		game.add_child(camera)
		camera.current = true
		camera.position = Vector3(18, 13, 24)
		camera.look_at(Vector3(0, 1.5, -8))
		camera.fov = 65
		await frames(8)
		await capture(LOCATIONS.portrait_path(id))
		if id == "pine_woodland":
			camera.position = Vector3(3.2, 2.8, 5.5)
			camera.look_at(Vector3(0, 1.3, -8))
			await frames(8)
			await capture("res://.godot/verification/woodland/ground-view.png")
			print("WOODLAND COUNTS ", game.world.placed_counts)
		game.free()
		current_scene = null
		await frames(2)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await frames(15)
	menu._shop_button.pressed.emit()
	menu._shop_menu._tab_buttons[1].pressed.emit()
	for size_value in [Vector2i(1280, 720), Vector2i(960, 540)]:
		root.size = size_value
		root.content_scale_size = size_value
		await frames(10)
		await capture("res://.godot/verification/woodland/shop-%d.png" % size_value.x)
		menu._shop_menu._scroll.scroll_vertical = 10000
		await frames(5)
		for card in menu._shop_menu._location_cards.values():
			var rect: Rect2 = card.button.get_global_rect()
			assert(rect.position.x >= 28 and rect.end.x <= size_value.x - 28, "Location buttons must fit the shop width.")
			assert(card.button.autowrap_mode == TextServer.AUTOWRAP_OFF, "Location captions must not wrap.")
		await capture("res://.godot/verification/woodland/shop-%d-bottom.png" % size_value.x)
		menu._shop_menu._scroll.scroll_vertical = 0
	# Repeated rendered sky changes must not accumulate Compatibility GL textures.
	for cycle in range(2):
		menu._shop_menu._location_cards[LOCATIONS.DEFAULT].button.pressed.emit()
		await frames(8)
		menu._shop_menu._location_cards.pine_woodland.button.pressed.emit()
		await frames(8)
	menu.free()
	current_scene = null
	await frames(5)
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames(8)
	print("WOODLAND PREVIEW COMPLETE")
	quit()