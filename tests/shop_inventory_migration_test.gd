extends SceneTree
const COMPANIONS = preload("res://data/characters/companion_catalog.gd")
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 5) -> void:
	for i in range(count): await physics_frame
	await process_frame
	if current_scene != null and current_scene.has_method("wait_for_wave"):
		await current_scene.wait_for_wave()
func read_profile(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	var value: Dictionary = file.get_var(false)
	file.close()
	return value
func run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/shop-migration.cfg"
	settings.set_option("study_mode", 1)
	settings.set_option("sound_volume", 0.0)
	settings.set_option("music_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	course.storage_path = "res://.godot/verification/shop-migration-course.save"
	course.persist_enabled = true
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/shop-migration-world.save"
	progress.persist_enabled = true
	course.reset_all()
	check(course.profile.shop_inventory_revision == course.SHOP_INVENTORY_REVISION, "A new profile must already have the inventory revision.")
	course.profile.wallet = 40000
	course.start_level(0, 0)
	course.finish_level(course.selection, 400)
	course.start_level(0, 1)
	course.profile.owned_companions = []
	for item in COMPANIONS.ENTRIES: course.profile.owned_companions.append(item.id)
	course.profile.selected_companion = "stag"
	course.profile.owned_locations = [LOCATIONS.DEFAULT, "pine_woodland"]
	course.profile.selected_location = "pine_woodland"
	var game = load("res://scenes/main.tscn").instantiate()
	var world = game.get_node("World")
	world.apply_location("pine_woodland")
	world.generation_seed = 42
	for key in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(key, 0)
	root.add_child(game)
	current_scene = game
	await frames(25)
	for pickup in game.get_node("Letters").get_children():
		if pickup.glyph == game.lesson.expected_letter():
			game._on_letter_touched(pickup)
			break
	await frames()
	game.lesson.advance_time(25)
	game.get_node("PauseMenu").set_paused(true)
	game.checkpoint()
	progress.flush()
	var saved_search: Dictionary = progress._latest.duplicate(true)
	check(progress.validate(saved_search) and saved_search.lesson.letter_index == 1 and saved_search.world.location_id == "pine_woodland", "The migration fixture must include an actual saved partial word in the forest.")
	game.free()
	current_scene = null
	paused = false
	await frames()
	course.flush()
	var legacy: Dictionary = course.profile.duplicate(true)
	legacy.erase("shop_inventory_revision")
	var expected: Dictionary = legacy.duplicate(true)
	expected.owned_companions = ["fox"]
	expected.selected_companion = "fox"
	expected.owned_locations = [LOCATIONS.DEFAULT]
	expected.selected_location = LOCATIONS.DEFAULT
	expected.shop_inventory_revision = course.SHOP_INVENTORY_REVISION
	var file := FileAccess.open(course.storage_path, FileAccess.WRITE)
	file.store_var(legacy)
	file.close()
	check(course.validate(legacy) and course.reload_saved() and course.profile == expected, "Migration must change only inventory/selection and its one-time marker; all course records and money must match exactly.")
	check(not course.select_companion("rabbit") and not course.select_location("pine_woodland"), "Previously test-opened items must be locked after migration.")
	check(progress._latest == saved_search, "Inventory migration must not modify or discard the current word snapshot.")
	course.flush()
	check(read_profile(course.storage_path) == expected, "The migrated profile and marker must be saved immediately without a later purchase.")
	check(read_profile(course.storage_path + ".bak") == legacy, "The standard atomic backup must retain the original pre-migration profile.")
	course.profile = {}
	check(course.reload_saved() and course.profile == expected and course._task < 0, "A fresh reload must preserve migrated state without migrating or writing again.")
	progress.reload_saved()
	check(progress.prepare_resume(), "The existing partial word must remain resumable after the inventory reset.")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames()
	check(game.player.character_id == "fox" and game.lesson.letter_index == 1 and game.lesson.course == saved_search.lesson.course and absf(game.lesson.seconds_left - saved_search.lesson.seconds_left) < 1.0, "Continue must restore the same word, time and run using the default fox.")
	for i in range(10):
		check(game.get_node("Letters").get_child(i).position == saved_search.wave.letters[i].position, "Inventory reset must preserve every letter's exact position in the current saved search.")
	game.free()
	current_scene = null
	await frames()
	check(course.purchase_companion("rabbit") and course.purchase_location("pine_woodland") and course.profile.wallet == 28500, "Normal paid purchases must work after the one-time inventory reset.")
	course.flush()
	var paid: Dictionary = course.profile.duplicate(true)
	course.profile = {}
	check(course.reload_saved() and course.profile == paid and course.owns_companion("rabbit") and course.owns_location("pine_woodland"), "Later purchases and selection must survive a simulated restart without another reset.")
	for invalid_revision in ["1", true, -1, 2]:
		var bad: Dictionary = paid.duplicate(true)
		bad.shop_inventory_revision = invalid_revision
		check(not course.validate(bad), "Malformed or unsupported inventory revisions must be rejected.")
	# Old test inventories in the backup path must be upgraded too.
	file = FileAccess.open(course.storage_path + ".bak", FileAccess.WRITE)
	file.store_var(legacy)
	file.close()
	file = FileAccess.open(course.storage_path, FileAccess.WRITE)
	file.store_var({"version": -1})
	file.close()
	check(course.reload_saved() and course.profile == expected, "Recovery from a legacy backup must apply the same safe one-time reset.")
	course.flush()
	progress.flush()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames()
	print("SHOP INVENTORY MIGRATION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
