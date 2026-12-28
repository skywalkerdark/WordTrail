extends SceneTree
## One-off local save edit for playtesting; the normal shop economy is unchanged.
## Close the game first. Run with --headless --script res://tools/dev/unlock_companions.gd.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
const LOCATIONS = preload("res://data/locations/location_catalog.gd")


func _initialize() -> void:
	unlock.call_deferred()


func fail(message: String) -> void:
	push_error(message)
	quit(1)


func unlock() -> void:
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	var path: String = course.storage_path
	var existing := FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")
	if not course.reload_saved() and existing:
		fail("The existing course save could not be read; no changes were made.")
		return
	var before: Dictionary = course.profile.duplicate(true)
	var stamp := "%d-%d" % [Time.get_unix_time_from_system(), OS.get_process_id()]
	for suffix in ["", ".bak"]:
		if not FileAccess.file_exists(path + suffix): continue
		var backup: String = path + suffix + ".before-all-companions-" + stamp
		var error := DirAccess.copy_absolute(ProjectSettings.globalize_path(path + suffix), ProjectSettings.globalize_path(backup))
		if error != OK:
			fail("Unable to back up the save: " + error_string(error))
			return
		print("BACKUP ", ProjectSettings.globalize_path(backup))
	var owned: Array = []
	for item in CATALOG.ENTRIES: owned.append(item.id)
	course.profile.owned_companions = owned
	var owned_locations: Array = []
	for item in LOCATIONS.ENTRIES: owned_locations.append(item.id)
	course.profile.owned_locations = owned_locations
	if not course.validate(course.profile):
		fail("The updated inventory failed validation; the save was not changed.")
		return
	# Exercise only the currently offered appearances without saving each switch.
	for item in CATALOG.shop_entries():
		if not course.owns_companion(item.id) or not course.select_companion(item.id):
			fail("Companion is unavailable: " + item.id)
			return
	course.select_companion(before.selected_companion)
	course.select_location(before.selected_location)
	var expected: Dictionary = before.duplicate(true)
	expected.owned_companions = owned
	expected.owned_locations = owned_locations
	if course.profile != expected:
		fail("Unlocking would change progress, wallet or selections; the save was not changed.")
		return
	course.persist_enabled = true
	course._commit()
	course.flush()
	course.persist_enabled = false
	if not course.reload_saved() or course.profile != expected:
		fail("The unlocked inventory could not be verified after saving.")
		return
	print("SHOP UNLOCKED: companions %d/%d, locations %d/%d; wallet, modules and selections preserved." % [
		course.profile.owned_companions.size(),
		CATALOG.ENTRIES.size(),
		course.profile.owned_locations.size(),
		LOCATIONS.ENTRIES.size(),
	])
	quit()
