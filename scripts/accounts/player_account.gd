extends Node
## Account identity only. No dependency on progress, wallets or downloaded courses.
signal changed
const VAULT = preload("res://scripts/accounts/account_vault.gd")
var enabled := not OS.get_cmdline_args().has("--script") and not OS.get_cmdline_user_args().has("--offline-accounts")
var base_url := "https://api.webcam-security.online"
var storage_dir := "user://accounts"
var profile: Dictionary = {}
var providers: Array = []
var devices: Array = []
var online := false
var busy := false
var needs_new_guest := false
var last_error := ""
var login_status := ""
var _secret: Dictionary = {}
var _attempt := ""
var _attempt_expires_msec := 0
var _poll_after := 0.0
var _worker: Thread
var _request_node: HTTPRequest
var _generation := 0
var _initialized := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	base_url = get_node("/root/CourseContent").base_url
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--account-api="): base_url = argument.trim_prefix("--account-api=").trim_suffix("/")
	if enabled: reconnect.call_deferred()

func _process(delta: float) -> void:
	if _attempt.is_empty() or busy: return
	if Time.get_ticks_msec() >= _attempt_expires_msec:
		_attempt = ""
		login_status = ""
		last_error = "Час очікування входу минув. Спробуйте ще раз."
		changed.emit()
		return
	if login_status == "verified": return
	_poll_after -= delta
	if _poll_after <= 0.0:
		_poll_after = 3.0
		_poll_login()

func _exit_tree() -> void:
	if _worker != null and _worker.is_started(): _worker.wait_to_finish()

func _vault_path() -> String:
	return storage_dir.path_join(base_url.sha256_text().left(24) + ".vault")

func _valid_secret(value: Dictionary) -> bool:
	return value.get("origin") == base_url and str(value.get("token", "")).length() == 64 and str(value.get("device_id", "")).length() == 36

func _prepare_secret(reset: bool) -> Dictionary:
	if not reset:
		var saved: Dictionary = VAULT.read_secret(_vault_path())
		if not saved.get("ok", false): return {"ok": false}
		if not saved.value.is_empty():
			return {"ok": _valid_secret(saved.value), "value": saved.value}
	var bytes := Crypto.new().generate_random_bytes(16).hex_encode()
	var identifier := "%s-%s-%s-%s-%s" % [bytes.substr(0,8),bytes.substr(8,4),bytes.substr(12,4),bytes.substr(16,4),bytes.substr(20,12)]
	var value := {"origin": base_url, "device_id": identifier, "token": Crypto.new().generate_random_bytes(32).hex_encode()}
	return {"ok": VAULT.write_secret(_vault_path(), value), "value": value}

func _load_credentials(reset: bool = false) -> bool:
	_worker = Thread.new()
	if _worker.start(_prepare_secret.bind(reset)) != OK: return false
	while _worker.is_alive(): await get_tree().process_frame
	var result: Dictionary = _worker.wait_to_finish()
	_worker = null
	if not result.get("ok", false):
		needs_new_guest = true
		last_error = "Не вдалося відкрити захищений сеанс. Можна продовжувати грати без входу."
		return false
	_secret = result.value
	if not reset:
		var meta = JSON.parse_string(FileAccess.get_file_as_string(_vault_path() + ".profile")) if FileAccess.file_exists(_vault_path() + ".profile") else null
		if meta is Dictionary and _valid_profile(meta): profile = meta
	_initialized = true
	needs_new_guest = false
	return true

func reconnect() -> void:
	if not enabled or busy: return
	busy = true
	last_error = ""
	changed.emit()
	if not _initialized and not await _load_credentials():
		busy = false
		changed.emit()
		return
	var response := await _http("/me")
	if response.code == 401 and profile.is_empty():
		response = await _http("/guest", HTTPClient.METHOD_POST, {"device_id": _secret.device_id,
			"device_token": _secret.token, "label": "WordTrail · " + OS.get_name(), "platform": OS.get_name() if OS.get_name() in ["Android","Windows","Linux","macOS","iOS"] else "other"})
	if response.ok and _valid_profile(response.data):
		profile = response.data
		_remember_profile()
		online = true
		var available := await _http("/providers")
		providers = available.data.get("providers", []) if available.ok else []
		await _refresh_devices()
	else:
		online = false
		providers = []
		devices = []
		needs_new_guest = response.code == 401
		last_error = _message(response)
	busy = false
	changed.emit()

func new_guest() -> void:
	if busy or not needs_new_guest: return
	busy = true
	profile = {}
	DirAccess.remove_absolute(_vault_path() + ".profile")
	_secret = {}
	_initialized = false
	online = false
	if await _load_credentials(true):
		busy = false
		await reconnect()
		return
	busy = false
	changed.emit()

func _remember_profile() -> void:
	var file := FileAccess.open(_vault_path() + ".profile.pending", FileAccess.WRITE)
	if file == null: return
	file.store_string(JSON.stringify(profile))
	file.flush()
	file.close()
	DirAccess.rename_absolute(_vault_path() + ".profile.pending", _vault_path() + ".profile")

func account_type(value: Dictionary) -> String:
	# Older servers and cached profiles use kind=parent for every provider-linked user.
	if value.has("account_type"): return str(value.account_type)
	return "registered" if value.get("kind") == "parent" else str(value.get("kind", ""))

func is_registered() -> bool:
	return account_type(profile) == "registered"

func _valid_profile(value: Dictionary) -> bool:
	return account_type(value) in ["guest", "registered"] and str(value.get("account_id", "")).length() == 36 and value.get("device_id") == _secret.get("device_id")

func _refresh_devices() -> void:
	var response := await _http("/devices")
	devices = response.data.get("devices", []) if response.ok else []

func start_login(provider: String) -> String:
	if busy or not online or not providers.has(provider): return ""
	busy = true
	last_error = ""
	changed.emit()
	var response := await _http("/sign-ins", HTTPClient.METHOD_POST, {"provider": provider})
	var url: String = response.data.get("authorization_url", "")
	var valid_url := url.begins_with("https://accounts.google.com/o/oauth2/v2/auth?") if provider == "google" else url.begins_with("https://appleid.apple.com/auth/authorize?")
	if response.ok and valid_url and str(response.data.get("id", "")).length() == 36:
		_attempt = response.data.id
		_attempt_expires_msec = Time.get_ticks_msec() + mini(600, int(response.data.get("expires_in", 600))) * 1000
		login_status = "pending"
		_poll_after = 3.0
	else:
		last_error = _message(response)
		url = ""
	busy = false
	changed.emit()
	return url

func _poll_login() -> void:
	if busy or _attempt.is_empty(): return
	busy = true
	var generation := _generation
	var previous_status := login_status
	var response := await _http("/sign-ins/" + _attempt)
	if generation == _generation:
		if response.ok:
			login_status = response.data.get("status", "failed")
			if login_status in ["failed", "cancelled", "consumed"]:
				_attempt = ""
				last_error = "Вхід не завершено. Спробуйте ще раз."
		elif response.code in [401,403,404,410]:
			_attempt = ""
			login_status = ""
			last_error = _message(response)
	busy = false
	if login_status != previous_status or not last_error.is_empty(): changed.emit()

func confirm_login() -> void:
	if busy or _attempt.is_empty() or login_status != "verified": return
	busy = true
	var response := await _http("/sign-ins/" + _attempt + "/confirm", HTTPClient.METHOD_POST)
	if response.ok and _valid_profile(response.data):
		profile = response.data
		_remember_profile()
		_attempt = ""
		login_status = ""
		last_error = ""
		await _refresh_devices()
	else: last_error = _message(response)
	busy = false
	changed.emit()

func cancel_login() -> void:
	if busy: return
	if not _attempt.is_empty():
		busy = true
		await _http("/sign-ins/" + _attempt, HTTPClient.METHOD_DELETE)
	_generation += 1
	_attempt = ""
	login_status = ""
	busy = false
	changed.emit()

func revoke_device(identifier: String) -> void:
	if busy or not online: return
	busy = true
	var response := await _http("/devices/" + identifier, HTTPClient.METHOD_DELETE)
	if response.ok:
		await _refresh_devices()
		last_error = ""
	else: last_error = _message(response)
	busy = false
	changed.emit()

func leave_account(delete_everywhere: bool = false) -> void:
	if busy or not online: return
	busy = true
	var response := await _http("/me" if delete_everywhere else "/devices/" + str(profile.get("device_id", "")), HTTPClient.METHOD_DELETE)
	if response.ok:
		_generation += 1
		_attempt = ""
		login_status = ""
		profile = {}
		DirAccess.remove_absolute(_vault_path() + ".profile")
		online = false
		_initialized = false
		_secret = {}
		if await _load_credentials(true):
			busy = false
			await reconnect()
			return
	else: last_error = _message(response)
	busy = false
	changed.emit()

func _message(response: Dictionary) -> String:
	if response.code == 401: return "Сеанс завершено. Увійдіть знову через новий гостьовий профіль."
	if response.code == 403: return "Для цієї дії підтвердьте вхід до акаунта ще раз. Якщо доступ призупинено, зверніться до підтримки."
	if response.code == 429: return "Забагато спроб входу. Спробуйте пізніше."
	return "Сервер входу зараз недоступний. Гру можна продовжити."

func _http(path: String, method: HTTPClient.Method = HTTPClient.METHOD_GET, body: Dictionary = {}) -> Dictionary:
	var local_debug := OS.is_debug_build() and (base_url.begins_with("http://127.0.0.1:") or base_url.begins_with("http://localhost:"))
	if not base_url.begins_with("https://") and not local_debug: return {"ok": false, "code": 0, "data": {}}
	var request := HTTPRequest.new()
	request.use_threads = true
	request.timeout = 10.0
	request.max_redirects = 0
	request.body_size_limit = 65536
	add_child(request)
	_request_node = request
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if path != "/guest" and not _secret.is_empty(): headers.append("Authorization: Bearer " + str(_secret.get("token", "")))
	var error := request.request(base_url + "/wordtrail/v1/accounts" + path, headers, method, "" if method == HTTPClient.METHOD_GET else JSON.stringify(body))
	if error != OK:
		request.queue_free()
		return {"ok": false, "code": 0, "data": {}}
	var result: Array = await request.request_completed
	request.queue_free()
	_request_node = null
	var data = JSON.parse_string(result[3].get_string_from_utf8())
	return {"ok": result[0] == HTTPRequest.RESULT_SUCCESS and result[1] >= 200 and result[1] < 300,
		"code": int(result[1]), "data": data if data is Dictionary else {}}
