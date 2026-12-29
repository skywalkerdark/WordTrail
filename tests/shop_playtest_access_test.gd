extends SceneTree
const COMPANIONS = preload("res://data/characters/companion_catalog.gd")
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func run() -> void:
	var course = root.get_node("CourseProgress")
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/shop-playtest.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",0.0)
	root.get_node("GameProgress").storage_path = "res://.godot/verification/shop-playtest-world.save"
	root.get_node("GameProgress").persist_enabled = false
	course.storage_path = "res://.godot/verification/shop-playtest-course.save"
	course.persist_enabled = true
	check(course.shop_test_access_enabled, "This build must enable temporary shop access by default.")
	course.shop_test_access_enabled = false
	course.reset_all()
	course.profile.wallet = 20000
	check(course.purchase_companion("fawn") and course.purchase_location("pine_woodland"), "The fixture must retain actual paid purchases and their selections.")
	var balance: int = course.profile.wallet
	var friends: Array = course.profile.owned_companions.duplicate()
	var maps: Array = course.profile.owned_locations.duplicate()
	var modules: Array = course.profile.modules.duplicate(true)
	course.shop_test_access_enabled = true
	var shop = load("res://scripts/ui/shop_menu.gd").new()
	root.add_child(shop)
	shop.open()
	for item in COMPANIONS.shop_entries():
		check(course.owns_companion(item.id), "Every visible companion must be available for testing: " + item.id)
		shop._activate(item.id)
		check(not shop._confirm.visible and course.selected_companion() == item.id and course.validate(course.profile), "Test selection must skip checkout and remain a valid save: " + item.id)
	for item in LOCATIONS.ENTRIES:
		check(course.owns_location(item.id), "Every location must be available for testing: " + item.id)
		shop._activate(item.id,true)
		check(not shop._confirm.visible and course.selected_location() == item.id and course.validate(course.profile), "Test map selection must skip checkout and remain a valid save: " + item.id)
	check(course.profile.wallet == balance and course.profile.owned_companions == friends and course.profile.owned_locations == maps and course.profile.modules == modules, "Trying every item must preserve real purchases, wallet and course progress exactly.")
	check(not course.owns_companion("unknown") and not course.owns_location("unknown") and not course.select_companion("bunny"), "Test access must not expose unknown items or archived animals.")
	check(not course.purchase_companion("stag") and not course.purchase_location("night_forest") and course.profile.wallet == balance, "Test-opened items must never debit the wallet through purchase callbacks.")
	course.select_companion("moon_fawn")
	course.select_location("night_forest")
	course.flush()
	check(course.reload_saved() and course.selected_companion() == "moon_fawn" and course.selected_location() == "night_forest", "Temporary selections must survive an application restart.")
	for key in ["shop_test_companion", "shop_test_location"]:
		var invalid: Dictionary = course.profile.duplicate(true)
		invalid[key] = 123
		check(not course.validate(invalid), "Corrupt temporary selections must be rejected without a runtime type error.")
	# Genuine bonus rewards must still become permanent while everything looks owned.
	for slot in range(10):
		course.start_level(0,slot)
		course.finish_level(course.selection,100)
	course.begin_quiz(0)
	for i in range(10): course.answer_quiz(0,course.profile.modules[0].quiz.order[i])
	course.start_bonus(0)
	course.finish_level(course.selection,0)
	check(course.profile.owned_companions.has("rabbit") and course.profile.modules[0].bonus.reward_new and course.validate(course.profile), "A genuinely earned bonus companion must be granted permanently during playtests.")
	balance = course.profile.wallet
	modules = course.profile.modules.duplicate(true)
	course.flush()
	course.shop_test_access_enabled = false
	check(course.reload_saved() and course.selected_companion() == "fawn" and course.selected_location() == "pine_woodland", "Disabling the flag must restore the real purchased selections from the same save.")
	check(not course.owns_companion("moon_fawn") and not course.owns_location("night_forest") and course.owns_companion("rabbit"), "Disabling test access must relock test items and preserve genuine bonus rewards.")
	check(course.profile.wallet == balance and course.profile.modules == modules and course.profile.owned_locations == maps, "Returning to paid access must preserve the course, wallet and real purchases.")
	check(course.purchase_companion("stag") and course.profile.wallet == balance-6000, "Normal pricing must resume after test access is disabled.")
	course.shop_test_access_enabled = true
	course.reset_all()
	check(course.selected_companion() == "fox" and course.selected_location() == LOCATIONS.DEFAULT and course.owns_location("night_forest"), "A fresh profile must keep the default fox and meadow while enabling test access.")
	shop.free()
	course.flush()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	for i in range(3): await process_frame
	print("SHOP PLAYTEST ACCESS TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
