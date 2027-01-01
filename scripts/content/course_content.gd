extends Node
## A course is installed in one action. Immutable objects are shared across revisions.
signal transfer_progress(completed: int, total: int, detail: String)
signal catalog_changed
const BANK = preload("res://data/words/course_bank.gd")
const PACKAGE = preload("res://scripts/content/course_package.gd")
var enabled := (not OS.get_cmdline_args().has("--script") or OS.get_cmdline_user_args().has("--server-courses")) and not OS.get_cmdline_user_args().has("--offline-courses")
var base_url := "https://api.webcam-security.online"
var cache_dir := "user://server_content"
var catalog: Array = []
var catalog_checked := false
var available_revisions := {}
var _required_revisions := {}
var _policy_path := ""
var active: Dictionary = {}
var active_id := "uk-ro"
var entries: Array = []
var modules: Array = []
var busy := false
var canceled := false
var last_error := ""
var last_transfer_count := 0
var _request: HTTPRequest
var _textures := {}
var _streams := {}
var _libraries := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--course-api="): base_url = argument.trim_prefix("--course-api=").trim_suffix("/")
	BANK.bind(self)
	if not enabled: return
	DirAccess.make_dir_recursive_absolute(cache_dir.path_join("objects"))
	DirAccess.make_dir_recursive_absolute(cache_dir.path_join("installed"))
	_migrate_cached_origin("http://127.0.0.1:18080")
	var pointer := read_json(cache_dir.path_join("active.json"))
	if PACKAGE.valid_id(pointer.get("id")): restore_profile_course(pointer.id)
	var saved := read_json(cache_dir.path_join("catalog.json"))
	catalog = saved.get("items", [])


func _migrate_cached_origin(previous: String) -> void:
	if previous == base_url: return
	# Only previously valid cached packages are rebased; file hashes stay unchanged.
	for filename in DirAccess.get_files_at(cache_dir.path_join("installed")):
		if not filename.ends_with(".json"): continue
		var path := cache_dir.path_join("installed").path_join(filename)
		var manifest := read_json(path)
		if not PACKAGE.validate(manifest, previous).is_empty(): continue
		var files: Array = manifest.modules.duplicate()
		files.append_array(manifest.assets.values())
		for descriptor in files:
			descriptor.url = base_url + str(descriptor.url).trim_prefix(previous)
		if PACKAGE.validate(manifest, base_url).is_empty(): _write_json(path, manifest)

func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4 * 1024 * 1024: return {}
	var value = JSON.parse_string(file.get_as_text())
	return value if value is Dictionary else {}

func _write_json(path: String, value: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(value))
	file.flush()
	var error := file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(path + ".tmp", path) == OK

func installed(id: String) -> Dictionary:
	return read_json(cache_dir.path_join("installed").path_join(id + ".json")) if PACKAGE.valid_id(id) else {}

func _load_update_policy() -> void:
	var path := cache_dir.path_join("required_updates.json")
	if _policy_path == path: return
	_policy_path = path
	_required_revisions = read_json(path)

func required_update_pending(id: String) -> bool:
	if not enabled: return false
	_load_update_policy()
	var required: Dictionary = _required_revisions.get(id, {}).get("modules", {})
	if required.is_empty(): return false
	var versions := {}
	for module in installed(id).get("modules", []): versions[module.id] = int(module.get("revision", 0))
	for module_id in required:
		if int(versions.get(module_id, 0)) < int(required[module_id]): return true
	return false

func _remember_requirements(manifest: Dictionary) -> bool:
	_load_update_policy()
	var id: String = manifest.course.id
	var previous: Dictionary = _required_revisions.get(id, {})
	var revision := int(manifest.get("revision", 0))
	if revision < int(previous.get("revision", 0)): return true
	var required := {}
	for module in manifest.modules:
		var floor_revision := maxi(int(module.get("required_revision", 0)), int(previous.get("modules", {}).get(module.id, 0)))
		if floor_revision > 0: required[module.id] = floor_revision
	var policy := {"revision": revision, "modules": required}
	if policy == previous: return true
	# A removed module no longer blocks its course; a later reintroduction gets the server's floor.
	_required_revisions[id] = policy
	if not _write_json(_policy_path, _required_revisions):
		last_error = "Не вдалося зберегти вимоги оновлення курсу."
		return false
	return true

func check_course_update(id: String) -> bool:
	if busy or not PACKAGE.valid_id(id): return false
	busy = true
	canceled = false
	var success: bool = await _check_course_manifest(id)
	busy = false
	return success

func _check_course_manifest(id: String) -> bool:
	var response := await _http(base_url + "/wordtrail/v1/courses/" + id + "/manifest")
	if canceled or not response.ok: return false
	var manifest = JSON.parse_string(response.body.get_string_from_utf8())
	# A required update can itself require a newer app; its floor still blocks old content.
	if not PACKAGE.validate(manifest, base_url, false).is_empty() or manifest.course.id != id: return false
	if not _remember_requirements(manifest): return false
	if _valid_revision(manifest.get("revision", 0)): available_revisions[id] = int(manifest.revision)
	return true

func activate(id: String) -> bool:
	if required_update_pending(id): return false
	var manifest := installed(id)
	if not PACKAGE.validate(manifest, base_url).is_empty(): return false
	for descriptor in manifest.assets.values():
		if not FileAccess.file_exists(object_path(descriptor)): return false
	_apply_manifest(manifest)
	return true

func restore_profile_course(id: String) -> bool:
	var manifest := installed(id)
	if manifest.is_empty(): manifest = read_json(cache_dir.path_join("retained").path_join(id + ".json")) if PACKAGE.valid_id(id) else {}
	if not PACKAGE.validate(manifest, base_url).is_empty() or manifest.course.id != id: return false
	# The definition remains available for scores and purchases after content removal.
	# Gameplay still requires activate(), which verifies downloaded assets.
	_apply_manifest(manifest)
	return true

func _apply_manifest(manifest: Dictionary) -> void:
	active = manifest
	active_id = manifest.course.id
	entries.clear()
	modules.clear()
	_textures.clear()
	_streams.clear()
	_libraries.clear()
	for item in active.course.modules:
		var module: Dictionary = item.duplicate(true)
		module.words = []
		for word in item.words:
			entries.append(word)
			module.words.append(word.id)
		modules.append(module)
	BANK.bind(self)
	_write_json(cache_dir.path_join("active.json"), {"id": active_id})

func uninstall_course(id: String) -> bool:
	if busy or not PACKAGE.valid_id(id): return false
	var manifest := installed(id)
	if manifest.is_empty(): return false
	last_error = ""
	# Keep only the definition needed to reopen the profile, never its binary files.
	if not _write_json(cache_dir.path_join("retained").path_join(id + ".json"), manifest):
		last_error = "Не вдалося зберегти дані прогресу курсу."
		return false
	if DirAccess.remove_absolute(cache_dir.path_join("installed").path_join(id + ".json")) != OK:
		last_error = "Не вдалося видалити курс із пристрою."
		return false
	busy = true
	if id == active_id:
		_textures.clear()
		_streams.clear()
		_libraries.clear()
	var keep := {}
	for filename in DirAccess.get_files_at(cache_dir.path_join("installed")):
		if not filename.ends_with(".json"): continue
		var other := read_json(cache_dir.path_join("installed").path_join(filename))
		if other.is_empty():
			busy = false
			return true # Unknown metadata: preserve shared files rather than guess.
		var files: Array = other.get("modules", []).duplicate()
		files.append_array(other.get("assets", {}).values())
		for descriptor in files: keep[object_path(descriptor).get_file()] = true
	var pattern := RegEx.create_from_string("^[a-f0-9]{64}\\.[a-z0-9]+(\\.part)?$")
	var started := Time.get_ticks_usec()
	for filename in DirAccess.get_files_at(cache_dir.path_join("objects")):
		if keep.has(filename) or pattern.search(filename) == null: continue
		var path := cache_dir.path_join("objects").path_join(filename)
		if DirAccess.remove_absolute(path) != OK: last_error = "Курс видалено, але частину кешу не вдалося очистити."
		if Time.get_ticks_usec() - started > 4000:
			await get_tree().process_frame
			started = Time.get_ticks_usec()
	busy = false
	return true


func object_path(descriptor: Dictionary) -> String:
	return cache_dir.path_join("objects").path_join(descriptor.sha256 + "." + str(descriptor.url).get_extension())

func _http(url: String, target: String = "") -> Dictionary:
	if canceled: return {"ok": false}
	var request := HTTPRequest.new()
	_request = request
	request.use_threads = true
	request.timeout = 20.0
	request.max_redirects = 0
	request.body_size_limit = PACKAGE.MAX_FILE_BYTES if not target.is_empty() else 4 * 1024 * 1024
	request.download_file = target
	add_child(request)
	var error := request.request(url)
	if error != OK:
		request.queue_free()
		_request = null
		return {"ok": false}
	var result: Array = await request.request_completed
	_request = null
	request.queue_free()
	var ok: bool = not canceled and result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200
	return {"ok": ok, "body": result[3]}

func cancel() -> void:
	canceled = true
	if is_instance_valid(_request):
		_request.cancel_request()
		_request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())

func refresh_catalog() -> bool:
	if busy: return false
	busy = true
	canceled = false
	catalog_checked = false
	available_revisions.clear()
	var result := await _http(base_url + "/wordtrail/v1/courses")
	if not result.ok:
		busy = false
		return false
	var data = JSON.parse_string(result.body.get_string_from_utf8())
	if not data is Dictionary or data.get("schema_version") != 1 or not data.get("items") is Array:
		busy = false
		return false
	var clean: Array = []
	for item in data.items:
		if item is Dictionary and PACKAGE.valid_id(item.get("id")) and item.get("title") is String:
			clean.append(item)
	# Required module floors are checked even when a catalog includes a revision.
	for item in clean:
		if installed(item.id).is_empty(): continue
		await _check_course_manifest(item.id)
		if canceled: break
	busy = false
	if canceled: return false
	catalog = clean
	catalog_checked = true
	_write_json(cache_dir.path_join("catalog.json"), {"items": catalog})
	catalog_changed.emit()
	return true

func _valid_revision(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value > 0 and value == int(value)


func _verified(path: String, descriptor: Dictionary) -> bool:
	if not FileAccess.file_exists(path): return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != int(descriptor.size_bytes): return false
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	var start := Time.get_ticks_usec()
	while file.get_position() < file.get_length():
		hash.update(file.get_buffer(262144))
		if Time.get_ticks_usec() - start > 4000:
			await get_tree().process_frame
			start = Time.get_ticks_usec()
	file.close()
	return hash.finish().hex_encode() == descriptor.sha256

func _ensure_file(descriptor: Dictionary) -> bool:
	var path := object_path(descriptor)
	if await _verified(path, descriptor): return true
	var result := await _http(descriptor.url, path + ".part")
	if not result.ok or not await _verified(path + ".part", descriptor):
		DirAccess.remove_absolute(path + ".part")
		return false
	if DirAccess.rename_absolute(path + ".part", path) != OK: return false
	last_transfer_count += 1
	return true

func install_course(id: String) -> bool:
	if busy or not PACKAGE.valid_id(id): return false
	DirAccess.make_dir_recursive_absolute(cache_dir.path_join("objects"))
	DirAccess.make_dir_recursive_absolute(cache_dir.path_join("installed"))
	busy = true
	canceled = false
	last_error = ""
	last_transfer_count = 0
	transfer_progress.emit(0, 1, "Перевіряємо курс…")
	var response := await _http(base_url + "/wordtrail/v1/courses/" + id + "/manifest")
	var manifest: Dictionary = {}
	if response.ok:
		var value = JSON.parse_string(response.body.get_string_from_utf8())
		if value is Dictionary: manifest = value
	else:
		manifest = installed(id)
	last_error = PACKAGE.validate(manifest, base_url)
	if last_error.is_empty() and manifest.course.id != id: last_error = "Сервер повернув інший курс"
	if not last_error.is_empty():
		busy = false
		return false
	if not _remember_requirements(manifest):
		busy = false
		return false
	# A failed request must never fall back to a version below a known required floor.
	var module_versions := {}
	for module in manifest.modules: module_versions[module.id] = int(module.get("revision", 0))
	for module_id in _required_revisions.get(id, {}).get("modules", {}):
		if int(module_versions.get(module_id, 0)) < int(_required_revisions[id].modules[module_id]):
			last_error = "Потрібне обов’язкове оновлення. Підключись до інтернету."
			busy = false
			return false
	var files: Array = manifest.modules.duplicate()
	files.append_array(manifest.assets.values())
	var seen := {}
	var completed := 0
	for descriptor in files:
		if canceled: break
		var path := object_path(descriptor)
		if not seen.has(path):
			seen[path] = true
			if not await _ensure_file(descriptor):
				last_error = "Не вдалося завантажити або перевірити файл. Попередній курс збережено."
				break
		completed += 1
		transfer_progress.emit(completed, files.size(), "Завантажуємо весь курс · %d / %d" % [completed, files.size()])
		await get_tree().process_frame
	if canceled: last_error = "Завантаження скасовано"
	if last_error.is_empty():
		for i in range(manifest.modules.size()):
			var archive := ZIPReader.new()
			if archive.open(object_path(manifest.modules[i])) != OK:
				last_error = "Пошкоджений пакет модуля"
				break
			var data = JSON.parse_string(archive.read_file("module.json").get_string_from_utf8())
			archive.close()
			if not data is Dictionary or data.get("module") != manifest.course.modules[i]:
				last_error = "Пакет не відповідає курсу"
				break
	if last_error.is_empty() and not _write_json(cache_dir.path_join("installed").path_join(id + ".json"), manifest): last_error = "Не вдалося зберегти курс"
	busy = false
	return last_error.is_empty()

func asset_path(id: Variant) -> String:
	if not id is String or not active.get("assets", {}).has(id): return ""
	var path := object_path(active.assets[id])
	return path if FileAccess.file_exists(path) else ""

func entry(id: String) -> Dictionary:
	for word in entries:
		if word.id == id: return word
	return {}

func texture(id: String) -> Texture2D:
	var path := asset_path(entry(id).get("illustration_asset_id"))
	if path.is_empty(): return null
	if not _textures.has(path):
		var image := Image.load_from_file(path)
		if image == null: return null
		_textures[path] = ImageTexture.create_from_image(image)
	return _textures[path]

func speech(id: String, sentence: bool = false) -> AudioStream:
	var word := entry(id)
	var path := asset_path(word.get("bonus", {}).get("pronunciation_asset_id") if sentence else word.get("pronunciation_asset_id"))
	if path.is_empty(): return null
	if not _streams.has(path):
		match path.get_extension():
			"ogg": _streams[path] = AudioStreamOggVorbis.load_from_file(path)
			"wav": _streams[path] = AudioStreamWAV.load_from_file(path)
			"mp3": _streams[path] = AudioStreamMP3.load_from_file(path)
	return _streams.get(path)

func mesh_library(resource_id: Variant) -> MeshLibrary:
	var path := asset_path(resource_id)
	if path.is_empty(): return null
	if not _libraries.has(path): _libraries[path] = ResourceLoader.load(path, "MeshLibrary")
	return _libraries[path] as MeshLibrary
