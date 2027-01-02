extends Control
const VAULT = preload("res://scripts/accounts/account_vault.gd")
var _frame_gap := 0.0
var _measuring := false
func _ready() -> void:
	PlayerAccount.enabled = false
	GameAudio.set_process(false)
	_run.call_deferred()
func _process(delta: float) -> void:
	if _measuring: _frame_gap = maxf(_frame_gap, delta)
func _vault_check() -> bool:
	var path := "user://account-probe.vault"
	var token := Crypto.new().generate_random_bytes(32).hex_encode()
	if not VAULT.write_secret(path, {"token": token}): return false
	var loaded: Dictionary = VAULT.read_secret(path)
	var ok: bool = loaded.get("ok", false) and loaded.get("value", {}).get("token") == token
	ok = ok and not FileAccess.get_file_as_string(path).contains(token)
	DirAccess.remove_absolute(path)
	return ok
func _run() -> void:
	RenderingServer.set_default_clear_color(Color("102c29"))
	var worker := Thread.new()
	worker.start(_vault_check)
	while worker.is_alive(): await get_tree().process_frame
	var vault_ok: bool = worker.wait_to_finish()
	print("ACCOUNT PHONE VAULT: ", "PASS" if vault_ok else "FAIL")
	PlayerAccount.storage_dir = "user://account-phone-test"
	PlayerAccount.base_url = "http://127.0.0.1:18080"
	PlayerAccount.enabled = true
	_measuring = true
	await PlayerAccount.reconnect()
	var original: Dictionary = PlayerAccount.profile.duplicate()
	await PlayerAccount.reconnect()
	_measuring = false
	print("ACCOUNT PHONE GUEST: ", "PASS" if PlayerAccount.online and original == PlayerAccount.profile and not original.is_empty() else "FAIL")
	print("ACCOUNT PHONE FRAME GAP MS: ", snappedf(_frame_gap * 1000.0, 0.1))
	var menu = load("res://scripts/ui/account_menu.gd").new()
	add_child(menu)
	menu.open()
	menu._allowed = true
	menu._render()
	print("ACCOUNT PHONE UI READY")
