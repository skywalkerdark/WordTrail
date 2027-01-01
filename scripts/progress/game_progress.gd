extends Node
const CONTENT_BANK = preload("res://data/words/course_bank.gd")
## One current session, with native 64-bit seeds, coalesced writes and a backup.
signal changed
signal save_failed(error: int)
const RULES = preload("res://scripts/game/word_game.gd")
const COURSE_RULES = preload("res://scripts/game/module_lesson.gd")
const FILE_JOB = preload("res://scripts/progress/progress_file_job.gd")
const VERSION := 1
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
const WORLD_PROPERTIES := ["world_size", "terrain_cell_size", "hill_height", "tree_count", "bush_count", "rock_count", "grass_count", "flower_count", "start_clearing_radius", "obstacle_gap"]
var storage_path := "user://progress.save"
# Standalone test/preview scripts must opt in with an isolated path.
var persist_enabled := not OS.get_cmdline_args().has("--script")
var _latest: Dictionary = {}
var _resume: Dictionary = {}
var _pending: Dictionary = {}
var _task := -1
var _job: RefCounted


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	if CONTENT_BANK.service().enabled:
		storage_path = "user://server-sessions/" + CONTENT_BANK.service().active_id + ".save"
	if persist_enabled:
		_adopt_legacy_session()
		reload_saved()


func _adopt_legacy_session(previous: String = "user://progress.save") -> void:
	if not CONTENT_BANK.service().enabled or CONTENT_BANK.service().active_id != "uk-ro": return
	if FileAccess.file_exists(storage_path) or not FileAccess.file_exists(previous): return
	DirAccess.make_dir_recursive_absolute(storage_path.get_base_dir())
	DirAccess.copy_absolute(previous, storage_path)


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish()
	if _task < 0 and not _pending.is_empty():
		_start_write()


func record(snapshot: Dictionary) -> void:
	if not persist_enabled:
		return
	_latest = snapshot.duplicate(true)
	_pending = _latest
	if _task < 0:
		_start_write()
	changed.emit()


func _start_write() -> void:
	_job = FILE_JOB.new()
	_job.path = ProjectSettings.globalize_path(storage_path)
	_job.payload = _pending
	_pending = {}
	_task = WorkerThreadPool.add_task(_job.write)


func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	var error: int = _job.result
	_task = -1
	_job = null
	if error != OK:
		save_failed.emit(error)
		push_warning("Could not save WordTrail progress: " + error_string(error))


func flush() -> void:
	# Only focus loss, explicit exit or scene teardown may wait for disk.
	while _task >= 0 or not _pending.is_empty():
		if _task >= 0:
			_finish()
		if not _pending.is_empty():
			_start_write()


func has_save() -> bool:
	return not _latest.is_empty()


func prepare_resume() -> bool:
	if CONTENT_BANK.service().required_update_pending(CONTENT_BANK.service().active_id): return false
	if CONTENT_BANK.service().enabled and CONTENT_BANK.service().installed(CONTENT_BANK.service().active_id).is_empty(): return false
	if not has_save():
		return false
	_resume = _latest.duplicate(true)
	return true


func consume_resume() -> Dictionary:
	var snapshot := _resume
	_resume = {}
	return snapshot


func start_new() -> void:
	_resume = {}


func reload_saved() -> bool:
	flush()
	_resume = {}
	_latest = _read(storage_path)
	if _latest.is_empty():
		_latest = _read(storage_path + ".bak")
	if _latest.get("discarded", false):
		_latest = {}
	changed.emit()
	return has_save()


func discard() -> void:
	_latest = {}
	_resume = {}
	if persist_enabled:
		_pending = {"discarded": true}
		if _task < 0: _start_write()
	changed.emit()


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 4 or file.get_length() > 1048576:
		return {}
	# Objects/scripts are never deserialized from a saved game.
	var value = file.get_var(false)
	if value is Dictionary and value.get("discarded") == true:
		return value
	if value is Dictionary and value.get("lesson", {}).get("course", {}).has("module_id"):
		var context_value: Dictionary = value.lesson.course
		if context_value.get("course_id") != CONTENT_BANK.service().active_id: return {}
		for i in range(COURSE_RULES.COURSE_BANK.MODULES.size()):
			if COURSE_RULES.COURSE_BANK.module_id(i) == context_value.module_id:
				context_value.module = i
				context_value.slot = COURSE_RULES.COURSE_BANK.MODULES[i].words.find(context_value.entry_id)
				break
	if not (value is Dictionary) or not validate(value):
		return {}
	if value.lesson.has("course"):
		# Old shuffled courses may move a tile; preserve the exact word/run and world.
		var context_value: Dictionary = value.lesson.course
		context_value.slot = COURSE_RULES.COURSE_BANK.MODULES[context_value.module].words.find(context_value.entry_id)
		if COURSE_RULES.COURSE_BANK.remote():
			context_value.course_id = CONTENT_BANK.service().active_id
			context_value.module_id = COURSE_RULES.COURSE_BANK.module_id(context_value.module)
	return value


static func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= minimum and float(value) <= maximum


static func validate(snapshot: Dictionary) -> bool:
	if snapshot.get("version") != VERSION or not (snapshot.get("lesson") is Dictionary):
		return false
	var valid_lesson: bool = COURSE_RULES.validate_course(snapshot.lesson) if snapshot.lesson.has("course") else RULES.validate_progress(snapshot.lesson)
	if not valid_lesson:
		return false
	if not (snapshot.get("world") is Dictionary) or not (snapshot.get("player") is Dictionary) or not (snapshot.get("wave") is Dictionary):
		return false
	var world: Dictionary = snapshot.world
	var location = world.get("location_id", LOCATIONS.DEFAULT)
	if not (location is String) or LOCATIONS.entry(location).is_empty(): return false
	if not (world.get("seed") is int) or not (world.get("rng_state") is int) or not (world.get("parameters") is Dictionary):
		return false
	var parameters: Dictionary = world.parameters
	var size = parameters.get("world_size")
	if not (size is Vector2) or not size.is_finite() or size.x < 20.0 or size.y < 20.0 or size.x > 10000.0 or size.y > 10000.0:
		return false
	for key in WORLD_PROPERTIES:
		if key != "world_size" and not _number(parameters.get(key), 0.0, 50000.0):
			return false
	if not _number(parameters.terrain_cell_size, 0.5, 4.0):
		return false
	var player: Dictionary = snapshot.player
	var at = player.get("position")
	if not (at is Vector3) or not at.is_finite() or absf(at.x) > size.x * 0.5 or absf(at.z) > size.y * 0.5 or not _number(at.y, -20.0, 200.0):
		return false
	for key in ["yaw", "vertical_velocity", "camera_yaw", "camera_pitch"]:
		if not _number(player.get(key), -1e12, 1e12):
			return false
	if not (player.get("running") is bool):
		return false
	var wave: Dictionary = snapshot.wave
	if not (wave.get("id") is int) or wave.id < 1 or not (wave.get("letters") is Array) or not _number(wave.get("radius"), 0.0, 10000.0) or not _number(wave.get("minimum_ratio"), 0.0, 0.9):
		return false
	if snapshot.lesson.state != RULES.State.PLAYING:
		return wave.letters.is_empty()
	if wave.letters.size() != RULES.LETTERS_PER_WAVE:
		return false
	var entries: Array = [COURSE_RULES.COURSE_BANK.entry(snapshot.lesson.entry_id)] if snapshot.lesson.has("course") else RULES.BANK.entries_for(snapshot.lesson.study_mode)
	var answer := ""
	for entry in entries:
		if entry.id == snapshot.lesson.entry_id:
			answer = entry.answer
	var bonus: bool = snapshot.lesson.get("course",{}).get("bonus",false)
	var target := answer if bonus else answer.substr(snapshot.lesson.letter_index,1)
	var allowed: Array[String] = []
	if bonus:
		for id in COURSE_RULES.COURSE_BANK.MODULES[snapshot.lesson.course.module].words:
			allowed.append(COURSE_RULES.COURSE_BANK.entry(id).answer)
	else:
		for glyph in RULES.BANK.alphabet_for(snapshot.lesson.study_mode): allowed.append(glyph)
	var distinct := {}
	var matches := 0
	for letter in wave.letters:
		if not (letter is Dictionary) or not (letter.get("glyph") is String) or not allowed.has(letter.glyph) or distinct.has(letter.glyph):
			return false
		var point = letter.get("position")
		if not (point is Vector3) or not point.is_finite() or absf(point.x) > size.x * 0.5 - 0.5 or absf(point.z) > size.y * 0.5 - 0.5 or not (letter.get("inside") is bool):
			return false
		distinct[letter.glyph] = true
		matches += 1 if letter.glyph == target else 0
	return matches == 1


func _checkpoint_current() -> void:
	if not persist_enabled:
		return
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("checkpoint"):
		scene.checkpoint()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_checkpoint_current()
		flush()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_checkpoint_current()
		flush()
		get_tree().quit()


func _exit_tree() -> void:
	flush()


func select_server_course(id: String) -> void:
	flush()
	storage_path = "user://server-sessions/" + id + ".save"
	_latest = {}
	_resume = {}
	if persist_enabled:
		_adopt_legacy_session()
		reload_saved()
