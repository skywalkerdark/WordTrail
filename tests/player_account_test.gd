extends SceneTree
var checks := 0
var failures := 0
const VAULT = preload("res://scripts/accounts/account_vault.gd")
const SERVICE = preload("res://scripts/accounts/player_account.gd")
class FakeAccount extends "res://scripts/accounts/player_account.gd":
	var requests: Array = []
	var responses: Array = []
	func _http(path: String, method: HTTPClient.Method = HTTPClient.METHOD_GET, body: Dictionary = {}) -> Dictionary:
		requests.append({"path": path, "method": method, "body": body})
		return responses.pop_front() if not responses.is_empty() else {"ok": false, "code": 0, "data": {}}

func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func frames() -> void:
	for i in range(8): await process_frame
func vault_round_trip() -> bool:
	var path := "res://.godot/verification/account-vault-test.vault"
	var secret := {"device_id": "test", "token": Crypto.new().generate_random_bytes(32).hex_encode()}
	if not VAULT.write_secret(path, secret): return false
	var raw := FileAccess.get_file_as_string(path)
	var loaded: Dictionary = VAULT.read_secret(path)
	var ok: bool = not raw.contains(secret.token) and loaded.get("ok", false) and loaded.get("value") == secret
	var copied := path + ".other"
	var file := FileAccess.open(copied, FileAccess.WRITE)
	file.store_string(raw)
	file.close()
	ok = ok and not VAULT.read_secret(copied).get("ok", false)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(copied)
	return ok
func run() -> void:
	check(not root.get_node("PlayerAccount").enabled, "Standalone tests must never register production accounts.")
	root.get_node("GameSettings").storage_path = "res://.godot/verification/account-settings.cfg"
	root.get_node("GameSettings").set_option("music_volume", 0.0)
	if OS.get_name() in ["Windows", "Android"]:
		var worker := Thread.new()
		worker.start(vault_round_trip)
		while worker.is_alive(): await process_frame
		check(worker.wait_to_finish(), "OS vault must restore credentials without writing plaintext and reject another scope.")
	var progress := root.get_node("CourseProgress")
	progress.persist_enabled = false
	var before := var_to_bytes(progress.get("profile"))
	var account := FakeAccount.new()
	root.add_child(account)
	account.storage_dir = "res://.godot/verification/account-client-test"
	DirAccess.make_dir_recursive_absolute(account.storage_dir)
	account.enabled = true
	account._initialized = true
	account._secret = {"origin": "https://example.invalid", "token": "a".repeat(64), "device_id": "11111111-1111-1111-1111-111111111111"}
	var profile := {"kind": "guest", "account_id": "22222222-2222-2222-2222-222222222222", "device_id": account._secret.device_id}
	account.responses = [{"ok": false,"code":401,"data":{}}, {"ok":true,"code":200,"data":profile}, {"ok":true,"code":200,"data":{"providers":[]}}, {"ok":true,"code":200,"data":{"devices":[]}}]
	await account.reconnect()
	check(account.online and account.profile == profile, "A first connection must register and restore a guest.")
	check(account.requests.size() == 4 and account.requests[1].path == "/guest", "Registration must retry the same prepared device identity.")
	check(account.requests[1].body.device_token == account._secret.token, "A retry must use the saved random credential.")
	account.responses = [{"ok":false,"code":0,"data":{}}]
	await account.reconnect()
	check(not account.online and account.profile == profile, "Offline mode must keep account identity and allow playing.")
	check(account.providers.is_empty() and not account.busy, "Failed provider discovery must not show unusable sign-in buttons.")
	account.responses = [{"ok":false,"code":401,"data":{}}]
	await account.reconnect()
	check(account.needs_new_guest, "Expired sessions need an explicit recovery action, never silent replacement.")
	check(account.account_type({"kind":"parent"}) == "registered", "Existing provider-linked profiles must remain usable without declaring parenthood.")
	check(account.account_type({"account_type":"registered"}) == "registered", "An adult player must be recognized by the general registered status.")
	account.online = true
	account.providers = ["google"]
	account.responses = [{"ok":true,"code":200,"data":{"id":"33333333-3333-3333-3333-333333333333", "authorization_url":"https://accounts.google.com/o/oauth2/v2/auth?state=test", "expires_in":600}}]
	var url: String = await account.start_login("google")
	check(not url.is_empty() and account.login_status == "pending", "Only an approved provider URL may launch account sign-in.")
	account.responses = [{"ok":true,"code":200,"data":{"status":"verified"}}]
	await account._poll_login()
	check(account.profile.kind == "guest" and account.login_status == "verified", "Browser completion must wait for confirmation inside the game.")
	var parent_profile := profile.duplicate()
	parent_profile.kind = "parent"
	parent_profile.account_type = "registered"
	account.responses = [{"ok":true,"code":200,"data":parent_profile},{"ok":true,"code":200,"data":{"devices":[]}}]
	await account.confirm_login()
	check(account.is_registered() and account.login_status.is_empty(), "Confirmation must complete the registered session.")
	account._attempt = "expired"
	account._attempt_expires_msec = 0
	account.login_status = "pending"
	account._process(0.1)
	check(account._attempt.is_empty() and not account.last_error.is_empty(), "An offline browser sign-in must expire locally instead of polling forever.")
	check(var_to_bytes(progress.get("profile")) == before, "Account operations must never mutate local learning progress.")
	account.free()
	var menu = load("res://scripts/ui/account_menu.gd").new()
	root.add_child(menu)
	menu.open()
	menu._answer.text = "0"
	menu._check_answer()
	check(not menu._allowed and not menu._gate_error.text.is_empty(), "Parent section must reject a wrong gate answer.")
	menu._answer.text = str(menu._expected)
	menu._check_answer()
	check(menu._allowed, "Correct gate answer must open the account section.")
	for viewport in [Vector2i(1280,720),Vector2i(793,413)]:
		root.size = viewport
		root.content_scale_size = viewport
		for parent in [false,true]:
			var current = root.get_node("PlayerAccount")
			current.profile = {"kind": "parent" if parent else "guest", "account_type": "registered" if parent else "guest"}
			current.online = true
			current.providers = ["google","apple"]
			current.devices = [{"id":"one","label":"Android","current":true},{"id":"two","label":"Windows","current":false}]
			menu._render()
			await frames()
			var captions := ""
			for label in menu.find_children("*", "Label", true, false):
				captions += label.text + "\n"
			check(not captions.to_lower().contains("батьк"), "Account access must not label a signed-in adult player as a parent.")
			for button in menu.find_children("*", "Button", true, false):
				if not button.is_visible_in_tree(): continue
				check(button.autowrap_mode == TextServer.AUTOWRAP_OFF, "Account buttons must keep a single-line caption.")
				check(absf(button.get_global_rect().get_center().x-viewport.x*0.5) < 2.0, "Account actions must be centered at phone and desktop sizes.")
	menu.go_back()
	check(not menu.visible, "Back must always return to settings.")
	menu.free()
	for child in root.get_node("GameAudio").get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
	await frames()
	print("PLAYER ACCOUNT TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
