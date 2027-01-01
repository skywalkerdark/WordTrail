extends SceneTree
## Actual HTTP downloads, shared objects, differential updates and offline recovery.
const BANK = preload("res://data/words/course_bank.gd")
const PACKAGE = preload("res://scripts/content/course_package.gd")
var checks := 0
var failures := 0
var server_pid := -1
var service: Node
var course: Node

func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func run() -> void:
	service = root.get_node("CourseContent")
	course = root.get_node("CourseProgress")
	var port := randi_range(22000, 44000)
	var ready := "res://.godot/verification/content-ready-%d" % port
	var python := OS.get_environment("WORDTRAIL_TEST_PYTHON")
	if python.is_empty(): python = "python" if OS.has_feature("windows") else "python3"
	server_pid = OS.create_process(python, PackedStringArray([ProjectSettings.globalize_path("res://tools/ci/course_server_fixture.py"), "--port", str(port), "--root", ProjectSettings.globalize_path("res://"), "--ready", ProjectSettings.globalize_path(ready)]))
	var deadline := Time.get_ticks_msec() + 10000
	while not FileAccess.file_exists(ready) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(10)
		await process_frame
	check(FileAccess.file_exists(ready), "The isolated HTTP fixture must start.")
	if not FileAccess.file_exists(ready): finish(); return
	service.enabled = true
	service.base_url = "http://127.0.0.1:%d" % port
	service.cache_dir = "res://.godot/verification/server-course-%d" % port
	course.persist_enabled = false
	course.storage_path = service.cache_dir.path_join("test-profile.save")
	check(await service.refresh_catalog(), "Read published courses.")
	check(service.catalog.size() == 2, "Catalog must expose both courses.")
	check(await service.install_course("test-course"), "One action must download a complete course.")
	check(await service.refresh_catalog() and service.catalog_checked and service.available_revisions.get("test-course") == 1, "Check installed publication metadata without downloading its resources.")
	check(service.last_transfer_count == 5, "Two module packages plus three shared resources, without duplicate downloads.")
	check(course.select_server_course("test-course"), "Activate downloaded data.")
	check(BANK.MODULES.size() == 2 and BANK.word_count(0) == 4, "Support variable module and word counts.")
	check(service.texture("egg") != null and service.speech("egg") != null, "Downloaded images and speech load at runtime.")
	check(BANK.sentence("egg").ro == "Am un {word}.", "Keep the bonus placeholder until rendering.")
	for slot in range(4):
		check(course.start_level(0, slot), "All word tiles may start in any order.")
		check(course.finish_level(course.selection, 250), "Record completed word by stable ID.")
	check(course.begin_quiz(0), "All four words unlock a four-question quiz.")
	for i in range(4): check(course.answer_quiz(0, course.profile.modules[0].quiz.order[i]), "Accept each answer.")
	check(course.profile.wallet == 2000 and course.profile.modules[0].finished, "Settle the variable-sized quiz once.")
	var browser = load("res://scripts/ui/course_menu.gd").new()
	root.add_child(browser)
	browser._show_course()
	check(browser._shelf.rows.size() == 2 and browser._shelf.rows[0].level_buttons.size() == 4, "Build shelves from the downloaded course.")
	browser.open()
	check(not browser._content.get_children().is_empty(), "Cached courses render before the automatic online check completes.")
	while browser._catalog_refreshing: await process_frame
	check(browser._content.get_child(0).action_button == null and browser._content.get_child(0).delete_button != null, "Opening the language screen checks updates automatically without displaying a redundant current-status label.")
	browser._show_server_courses()
	check(browser._catalog_refreshing and not browser._content.get_children().is_empty(), "Refreshing must not block cached course actions.")
	browser.go_back()
	while service.busy: await process_frame
	check(not browser.visible and not service.catalog_checked, "Leaving during a check cancels it without reopening the browser or claiming freshness.")
	browser.queue_free()
	await process_frame
	var pickup = load("res://scripts/game/word_pickup.gd").new()
	check(pickup._mesh_for("OU") != null, "Build a bonus word from downloaded letters when a word mesh is absent.")
	pickup.free()
	check(await service.install_course("other-course"), "Install another course.")
	check(course.select_server_course("other-course"), "Switch courses without sharing their word scores.")
	check(course.completed_count(0) == 0 and course.profile.wallet == 2000, "Wallet is shared, course records are isolated.")
	check(course.select_server_course("test-course"), "Return to the first course.")
	check(course.completed_count(0) == 4 and course.profile.modules[0].finished, "Completed words and quiz survive course switching.")
	await service._http(service.base_url + "/__test/revision/2")
	check(await service.refresh_catalog() and service.available_revisions.get("test-course") == 2, "Find a newer publication from metadata before downloading the update.")
	check(await service.install_course("test-course"), "Install an updated publication.")
	check(service.last_transfer_count == 1, "Only one changed module package is downloaded.")
	check(course.select_server_course("test-course") and course.completed_count(0) == 4, "A description update keeps progress.")
	# Removing downloads must never reset the active profile or shared resource files.
	course.persist_enabled = true
	course._commit()
	course.flush()
	var shared_path: String = service.asset_path("letters")
	var unique_path: String = service.object_path(service.active.modules[0])
	var session_path: String = service.cache_dir.path_join("preserved-session.save")
	var session := FileAccess.open(session_path, FileAccess.WRITE)
	session.store_var({"seed": 9223372036854, "letters": [Vector3(12, 3, 45)]})
	session.close()
	var session_bytes := FileAccess.get_file_as_bytes(session_path)
	service.busy = true
	check(not await service.uninstall_course("test-course"), "Cannot remove content during another transfer.")
	service.busy = false
	check(not await service.uninstall_course("../outside"), "Removal rejects paths and unknown IDs.")
	var removal_browser = load("res://scripts/ui/course_menu.gd").new()
	root.add_child(removal_browser)
	removal_browser.show()
	removal_browser._show_server_courses(false)
	removal_browser._request_remove_course("test-course")
	var confirmation_actions: Array[Node] = removal_browser._confirmation.find_children("*", "Button", true, false)
	confirmation_actions[0].pressed.emit()
	while removal_browser._removing_course or removal_browser._catalog_refreshing or service.busy: await process_frame
	check(service.installed("test-course").is_empty(), "The confirmed removal action deletes the complete course download.")
	check(not removal_browser._loading.visible and not removal_browser._back.disabled, "Removal returns from its loader to the usable course list.")
	removal_browser.queue_free()
	await process_frame
	check(FileAccess.file_exists(shared_path) and not FileAccess.file_exists(unique_path), "Keep shared resources for other installed courses while deleting unreferenced packages.")
	check(not service.activate("test-course"), "Removed content cannot start gameplay until it is downloaded again.")
	check(course.reload_saved() and course.completed_count(0) == 4 and course.profile.wallet == 2000, "Reloading a profile after removing its active course retains scores, quiz and wallet.")
	check(FileAccess.get_file_as_bytes(session_path) == session_bytes, "Removal never edits saved world seeds or letter positions.")
	var progress = root.get_node("GameProgress")
	var previous_snapshot: Dictionary = progress._latest.duplicate(true)
	progress._latest = {"saved": true}
	check(not progress.prepare_resume(), "A removed course cannot resume gameplay before its files have been downloaded again.")
	progress._latest = previous_snapshot
	check(course.select_server_course("other-course") and course.profile.wallet == 2000, "The remaining course stays playable.")
	check(await service.install_course("test-course") and service.last_transfer_count == 2, "Redownload only missing course packages, reusing shared resources.")
	check(course.select_server_course("test-course") and course.completed_count(0) == 4, "Reinstalled courses resume their original progress.")
	check(await service.uninstall_course("other-course") and FileAccess.file_exists(shared_path), "Deleting the inactive course does not damage the active course.")
	check(await service.uninstall_course("test-course") and not FileAccess.file_exists(shared_path), "Deleting the last course frees its previously shared binary files too.")
	check(course.reload_saved() and course.profile.wallet == 2000 and course.completed_count(0) == 4, "A restart with no downloaded courses still retains the full profile.")
	check(service.asset_path("letters").is_empty() and service.texture("egg") == null, "Removed resources are never loaded from missing files in menus.")
	check(await service.install_course("test-course") and course.select_server_course("test-course") and course.completed_count(0) == 4, "The original progress survives deleting every course and downloading again.")
	course.persist_enabled = false
	var hostile: Dictionary = service.active.duplicate(true)
	hostile.assets.letters.url = "http://elsewhere.invalid/file.res"
	check(not PACKAGE.validate(hostile, service.base_url).is_empty(), "Reject resources outside the configured server.")
	# The server holds the response: even a very fast CI runner cannot finish before cancel.
	var installed_before_cancel: Dictionary = service.installed("test-course").duplicate(true)
	check((await service._http(service.base_url + "/__test/hold-manifest")).ok, "Arm the deterministic cancellation fixture.")
	var canceled_result: Array = [false, true]
	_capture_install.call_deferred(canceled_result)
	deadline = Time.get_ticks_msec() + 5000
	while not FileAccess.file_exists(ready + ".held") and not canceled_result[0] and Time.get_ticks_msec() < deadline:
		await process_frame
	check(FileAccess.file_exists(ready + ".held") and service._request != null and service.busy and not canceled_result[0], "The server must receive and hold the live install request before cancellation.")
	service.cancel()
	deadline = Time.get_ticks_msec() + 5000
	while not canceled_result[0] and Time.get_ticks_msec() < deadline: await process_frame
	check(canceled_result[0] and not canceled_result[1] and not service.busy and service._request == null, "Cancel must end the live HTTP request and release the loader.")
	check(service.last_error == "Завантаження скасовано" and service.installed("test-course") == installed_before_cancel, "Cancellation preserves the installed course and reports cancellation instead of success.")
	service.canceled = false
	check((await service._http(service.base_url + "/__test/release-manifest")).ok, "Release the held server response and accept a subsequent request.")
	await service._http(service.base_url + "/__test/bad")
	check(not await service.install_course("test-course"), "A corrupted download must fail integrity checks.")
	check(service.installed("test-course").revision == 2, "Failed updates leave the installed revision intact.")
	# Mandatory module updates block every launch path, and survive a failed/offline check.
	check(not service.required_update_pending("test-course") and service.activate("test-course"), "Optional updates never block an installed course.")
	await service._http(service.base_url + "/__test/mandatory/5")
	check(await service.refresh_catalog() and service.required_update_pending("test-course"), "A mandatory module publication blocks the older installed course.")
	check(not service.activate("test-course") and not course.select_server_course("test-course"), "Course activation cannot bypass a mandatory update.")
	check(not course.start_level(0, 0) and not course.start_bonus(0) and not course.begin_quiz(0), "Word, bonus and test entry points all reject an outdated course.")
	check(not root.get_node("GameProgress").prepare_resume(), "Saved sessions cannot bypass a required update.")
	service._policy_path = ""
	service._required_revisions.clear()
	check(service.required_update_pending("test-course"), "Required module floors survive an application restart via the local policy file.")
	await service._http(service.base_url + "/__test/manifest-unavailable/1")
	check(not await service.check_course_update("test-course") and service.required_update_pending("test-course"), "A failed metadata check keeps the known mandatory floor.")
	check(await service.refresh_catalog() and not service.available_revisions.has("test-course"), "A failed per-course check does not offer an unverifiable update.")
	var locked_browser = load("res://scripts/ui/course_menu.gd").new()
	root.add_child(locked_browser)
	locked_browser.show()
	locked_browser._show_server_courses(false)
	var locked_rows: Array = locked_browser._content.get_children()
	var locked_row: Control
	for row in locked_rows:
		if row.get_meta("course_id") == "test-course": locked_row = row
	check(locked_row.course_button.disabled and locked_row.action_button == null, "Known mandatory requirements block the course while failed checks hide update buttons.")
	locked_browser._open_cached_course("test-course")
	check(not locked_browser._course_loading, "Clicking a cached course cannot start shelf loading around its update guard.")
	locked_browser.queue_free()
	await process_frame
	await service._http(service.base_url + "/__test/manifest-unavailable/0")
	await service._http(service.base_url + "/__test/revision/6")
	check(await service.refresh_catalog() and service.required_update_pending("test-course"), "A later optional publication cannot waive an earlier mandatory update.")
	check(await service.install_course("test-course") and not service.required_update_pending("test-course"), "Installing the latest course satisfies the required module revision.")
	check(course.select_server_course("test-course") and course.completed_count(0) == 4 and course.profile.wallet == 2000, "A mandatory update preserves completed words, test results and wallet.")
	var invalid_floor: Dictionary = service.active.duplicate(true)
	invalid_floor.modules[0].required_revision = 99999
	check(not PACKAGE.validate(invalid_floor, service.base_url).is_empty(), "Reject required versions newer than their release.")
	invalid_floor.modules[0].required_revision = -1
	check(not PACKAGE.validate(invalid_floor, service.base_url).is_empty(), "Reject negative required revisions.")
	var rollback: Dictionary = service.active.duplicate(true)
	rollback.revision = 1
	rollback.modules[0].required_revision = 0
	service._remember_requirements(rollback)
	check(service._required_revisions["test-course"].modules.m01 == 5, "Stale metadata cannot erase a remembered required floor.")
	await service._http(service.base_url + "/__test/mandatory/7")
	await service._http(service.base_url + "/__test/future-client/1")
	check(await service.refresh_catalog() and service.required_update_pending("test-course"), "A valid mandatory publication requiring a newer app still blocks the old course.")
	check(not await service.install_course("test-course") and service.last_error.contains("оновити гру"), "A newer-app requirement is reported instead of installing unsupported content.")
	await service._http(service.base_url + "/__test/future-client/0")
	check(await service.install_course("test-course") and course.select_server_course("test-course"), "A supported mandatory update makes the course playable again.")
	OS.kill(server_pid)
	server_pid = -1
	check(not await service.refresh_catalog() and not service.catalog_checked and service.available_revisions.is_empty(), "An offline check clears all network actions and stale update claims.")
	check(await service.install_course("test-course"), "The complete installed course remains available offline.")
	check(service.last_transfer_count == 0, "Offline opening downloads no module or resource.")
	course.persist_enabled = true
	course._commit()
	course.flush()
	check(course.reload_saved() and course.completed_count(0) == 4 and course.profile.wallet == 2000, "Save and restore downloaded course progress atomically.")
	course.persist_enabled = false
	var previous_origin: String = service.base_url
	var previous_path: String = service.asset_path("letters")
	service.base_url = "https://api.webcam-security.online"
	service._migrate_cached_origin(previous_origin)
	check(course.select_server_course("test-course") and course.reload_saved(), "Saved progress must open after the local-to-production origin migration.")
	check(course.completed_count(0) == 4 and course.profile.wallet == 2000, "Changing the API origin must preserve words, quiz and wallet.")
	check(service.asset_path("letters") == previous_path and service.texture("egg") != null and service.speech("egg") != null, "Rebase cached URLs while retaining original verified binary objects.")
	check(PACKAGE.validate(service.installed("test-course"), service.base_url).is_empty(), "The rebased manifest must pass the same strict origin validation.")
	service.base_url = previous_origin
	check(not service.activate("test-course"), "The old origin must no longer activate the migrated cache.")
	finish()

func finish() -> void:
	if server_pid > 0: OS.kill(server_pid)
	print("SERVER COURSE TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _capture_install(result: Array) -> void:
	result[1] = await service.install_course("test-course")
	result[0] = true
