extends SceneTree
## Run without --headless to render previews into .godot/previews/.


func _initialize() -> void:
	_preview.call_deferred()


func _capture(filename: String) -> void:
	for frame in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/" + filename)


func _preview() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(1280, 720)
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	root.add_child(game)
	current_scene = game
	for frame in range(45):
		await physics_frame
	game.get_node("PauseMenu").set_paused(false)
	await _capture("gameplay.png")
	var overview := Camera3D.new()
	game.add_child(overview)
	overview.position = Vector3(65, 80, 85)
	overview.look_at(Vector3.ZERO)
	overview.current = true
	await _capture("overview.png")
	game.get_node("Fox/SpringArm3D/Camera3D").current = true
	game.get_node("PauseMenu").set_paused(true)
	await _capture("menu.png")
	quit()
