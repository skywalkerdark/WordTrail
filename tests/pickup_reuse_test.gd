extends SceneTree
## Structural regression checks: no timing thresholds tied to the test machine.
const PICKUP = preload("res://scripts/game/letter_pickup.gd")
const BANK = preload("res://data/words/word_bank.gd")
var _checks := 0
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)

func _frames() -> void:
	await physics_frame
	await physics_frame
	await process_frame
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()

func _ids(nodes: Array) -> Array:
	return nodes.map(func(node): return node.get_instance_id())

func _run() -> void:
	root.get_node("GameSettings").study_mode = 0
	var orphan_count := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var pickup := PICKUP.new()
	root.add_child(pickup)
	var shape_id: int = pickup.get_child(0).shape.get_instance_id()
	var material_id: int = pickup._material.get_instance_id()
	var halo_id: int = pickup._halo.get_instance_id()
	var texture_id: int = pickup._halo.texture.get_instance_id()
	var halo_material_id: int = pickup._halo.material_override.get_instance_id()
	var alphabet: String = BANK.ALPHABET + BANK.ROMANIAN.ALPHABET
	for i in range(alphabet.length()):
		pickup.reject()
		pickup.deactivate()
		pickup._inside = true
		var glyph := alphabet.substr(i, 1)
		pickup.reset_for_wave(glyph, i, Vector3(i, 1, 0))
		var mesh: Mesh = pickup.get_node("LetterVisual/Glyph").mesh
		_check(mesh is ArrayMesh and mesh.resource_name == glyph, "Every alphabet glyph must use baked geometry.")
		_check(mesh.get_surface_count() > 0 and mesh.get_aabb().size.z > 0.17 and mesh.get_aabb().size.x > 0.01, "Baked letters must preserve visible extrusion.")
		_check(pickup.get_node("LetterVisual/Outline").mesh == mesh, "Outlines must share baked letter geometry.")
		_check(pickup.active and not pickup._inside and pickup._flash == 0.0, "Reuse must reset collection and rejection state.")
		var vowel := "АЕЄИІЇОУЮЯAEIOUĂÂÎ".contains(glyph)
		_check(pickup._material.albedo_color == (pickup.VOWEL_COLOR if vowel else pickup.CONSONANT_COLOR), "Both alphabets must receive the correct vowel/consonant colour.")
		_check(pickup._halo.get_instance_id() == halo_id and pickup._halo.texture.get_instance_id() == texture_id and pickup._halo.material_override.get_instance_id() == halo_material_id, "Glyph changes must reuse the halo sprite and its shared texture.")
		_check(pickup.get_child(0).shape.get_instance_id() == shape_id and pickup._material.get_instance_id() == material_id, "Reuse must retain collisions and materials.")
	await _frames()
	_check(pickup.monitoring, "Reused collision areas must resume monitoring.")
	pickup.free()
	var game = load("res://scenes/main.tscn").instantiate()
	game.get_node("World").generation_seed = 42
	game.get_node("WordGame").lesson_seed = 2026
	root.add_child(game)
	current_scene = game
	await _frames()
	var body_ids := _ids(game.get_node("Letters").get_children())
	var reward_ids := _ids(game.hud._reward_layer.get_children())
	var tiles := _ids(game.hud._word_row.get_children())
	var word: String = game.lesson.current_word
	for index in range(40):
		if game.lesson.state != game.RULES.State.PLAYING:
			while game.celebration.active:
				await physics_frame
			_check(not game.hud._reward_layer.visible, "Modal results must hide the retained reward effect.")
			_check(game.hud._displayed_score == game.lesson.total_score, "A result must immediately show the final score, including the last letter.")
			_check(game._letter_storage.get_child_count() == 10, "A completed word must retain ten inactive bodies for the next word.")
			game._on_next_word_requested()
			if game.lesson.state == game.RULES.State.PENALTY_WARNING:
				game._on_next_word_requested()
			await _frames()
			tiles = _ids(game.hud._word_row.get_children())
			word = game.lesson.current_word
		var right: Area3D
		var wrong: Area3D
		for candidate in game.get_node("Letters").get_children():
			if candidate.glyph == game.lesson.expected_letter():
				right = candidate
			else:
				wrong = candidate
		var errors: int = game.lesson.total_errors
		right._on_body_entered(game.player)
		game._on_letter_touched(wrong)
		_check(game.lesson.total_errors == errors, "Callbacks from a deactivated wave must remain rejected.")
		await _frames()
		_check(_ids(game.hud._reward_layer.get_children()) == reward_ids, "Popups and stars must be reused, including across word results.")
		_check(game.lesson.current_word == word and _ids(game.hud._word_row.get_children()) == tiles, "Collecting a letter must retain the current word tiles.")
		if game.lesson.state == game.RULES.State.PLAYING:
			_check(_ids(game.get_node("Letters").get_children()) == body_ids, "All waves and words must reuse the same ten pickup bodies.")
			_check(game.hud._reward_layer.visible and game.hud._reward_sparks[0].visible, "A correct pickup must keep the reward animation visible.")
	game.free()
	await _frames()
	_check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == orphan_count, "Freeing a game must free the pool and all retained UI objects.")
	print("PICKUP REUSE TESTS: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)
