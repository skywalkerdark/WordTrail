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
	check(browser._content.get_child(0).status_label != null, "Opening the language screen automatically checks updates and shows current status.")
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
	var hostile: Dictionary = service.active.duplicate(true)
	hostile.assets.letters.url = "http://elsewhere.invalid/file.res"
	check(not PACKAGE.validate(hostile, service.base_url).is_empty(), "Reject resources outside the configured server.")
	var canceled_result: Array = [false, true]
	_capture_install.call_deferred(canceled_result)
	while service._request == null and not canceled_result[0]: await process_frame
	service.cancel()
	while not canceled_result[0]: await process_frame
	check(not canceled_result[1] and not service.busy, "Cancel must end the live HTTP request and release the loader.")
	service.canceled = false
	await service._http(service.base_url + "/__test/bad")
	check(not await service.install_course("test-course"), "A corrupted download must fail integrity checks.")
	check(service.installed("test-course").revision == 2, "Failed updates leave the installed revision intact.")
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
