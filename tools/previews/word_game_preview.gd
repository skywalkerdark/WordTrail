extends SceneTree
## Render the actual lesson, a wrong choice, letter progress and a word result.

var _game: Node3D
var _camera: Camera3D


func _initialize() -> void:
	_preview.call_deferred()


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
	await RenderingServer.frame_post_draw


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/previews/" + filename + ".png")


func _find(correct: bool) -> Area3D:
	for pickup in _game.get_node("Letters").get_children():
		if (pickup.glyph == _game.lesson.expected_letter()) == correct:
			return pickup
	return null


func _preview() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	root.size = Vector2i(1280, 720)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.get_node("World").generation_seed = 42
	_game.get_node("WordGame").lesson_seed = 2026
	root.add_child(_game)
	current_scene = _game
	await _frames(40)
	_game.get_node("PauseMenu").set_paused(false)
	await _capture("word_game")
	# Earn credit first: an error at the initial zero score now ends the game.
	_find(true)._on_body_entered(_game.player)
	await _frames(90)
	var wrong := _find(false)
	_camera = Camera3D.new()
	_game.add_child(_camera)
	_camera.current = true
	_camera.position = wrong.position + Vector3(2.8, 1.7, 4.5)
	_camera.look_at(wrong.position + Vector3.UP * 0.15)
	_game.player.position = wrong.position - Vector3.UP * 0.95
	_game.player.velocity = Vector3.ZERO
	await _frames(4)
	await _capture("word_game_wrong")
	_game.player.position += Vector3(0, 0, 3.0)
	await _frames(6)
	_find(true)._on_body_entered(_game.player)
	await _frames(6)
	await _capture("word_game_progress")
	while _game.lesson.expected_letter() != "":
		_find(true)._on_body_entered(_game.player)
		await _frames(3)
	await _capture("word_game_result")
	print("Word gameplay previews saved to .godot/previews/word_game*.png")
	quit()
