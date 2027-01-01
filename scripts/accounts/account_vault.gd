extends RefCounted
## OS-protected credentials; never falls back to a plain-text bearer token.
## Run these blocking OS calls on a worker, never on the rendering thread.
const KEY_ALIAS := "wordtrail.accounts.v1"

static func read_secret(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"ok": true, "value": {}}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 16384: return {"ok": false}
	var envelope = JSON.parse_string(file.get_as_text())
	if not envelope is Dictionary or envelope.get("version") != 1: return {"ok": false}
	var plain := ""
	if OS.get_name() == "Windows" and envelope.get("storage") == "dpapi":
		plain = _windows(str(envelope.get("blob", "")), false, path.get_file())
	elif OS.get_name() == "Android" and envelope.get("storage") == "keystore":
		plain = _android(str(envelope.get("blob", "")), false, path.get_file())
	if plain.is_empty(): return {"ok": false}
	var value = JSON.parse_string(plain)
	return {"ok": value is Dictionary, "value": value if value is Dictionary else {}}

static func write_secret(path: String, value: Dictionary) -> bool:
	var blob := ""
	var storage := ""
	if OS.get_name() == "Windows":
		blob = _windows(JSON.stringify(value), true, path.get_file())
		storage = "dpapi"
	elif OS.get_name() == "Android":
		blob = _android(JSON.stringify(value), true, path.get_file())
		storage = "keystore"
	if blob.is_empty(): return false
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path + ".pending", FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify({"version": 1, "storage": storage, "blob": blob}))
	file.flush()
	var error := file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(path + ".pending", path) == OK

static func _windows(value: String, encrypt: bool, scope: String) -> String:
	# Only fixed source code appears in process arguments. Secrets travel through stdin.
	var method := "Protect" if encrypt else "Unprotect"
	var code := "try { Add-Type -AssemblyName System.Security; $inputBytes=[Convert]::FromBase64String([Console]::ReadLine()); $entropy=[Convert]::FromBase64String([Console]::ReadLine()); $result=[Security.Cryptography.ProtectedData]::%s($inputBytes,$entropy,[Security.Cryptography.DataProtectionScope]::CurrentUser); [Console]::WriteLine([Convert]::ToBase64String($result)) } catch { [Console]::WriteLine('ERR') }" % method
	var process := OS.execute_with_pipe("powershell.exe", ["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command", code], false)
	if process.is_empty(): return ""
	var pipe: FileAccess = process.stdio
	pipe.store_line(Marshalls.utf8_to_base64(value) if encrypt else value)
	pipe.store_line(Marshalls.utf8_to_base64("WordTrailAccounts:" + scope))
	pipe.flush()
	var output := PackedByteArray()
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		output.append_array(pipe.get_buffer(16384))
		if output.has(10) or not OS.is_process_running(process.pid): break
		OS.delay_msec(10)
	if OS.is_process_running(process.pid): OS.kill(process.pid)
	pipe.close()
	process.stderr.close()
	var result := output.get_string_from_utf8().strip_edges()
	if result.is_empty() or result == "ERR": return ""
	return result if encrypt else Marshalls.base64_to_utf8(result)

static func _android(value: String, encrypt: bool, scope: String) -> String:
	if not Engine.has_singleton("JavaClassWrapper"): return ""
	var java = Engine.get_singleton("JavaClassWrapper")
	java.get_exception() # Clear a previous caller's exception.
	var key_store_class = java.wrap("java.security.KeyStore")
	var key_store = key_store_class.getInstance("AndroidKeyStore")
	if java.get_exception() != null or key_store == null: return ""
	key_store.load(null)
	if java.get_exception() != null: return ""
	if not key_store.containsAlias(KEY_ALIAS):
		if not encrypt: return ""
		var builder_class = java.wrap("android.security.keystore.KeyGenParameterSpec$Builder")
		var builder = builder_class.call("KeyGenParameterSpec$Builder", KEY_ALIAS, 3) # PURPOSE_ENCRYPT | PURPOSE_DECRYPT
		if java.get_exception() != null or builder == null: return ""
		builder.setBlockModes(PackedStringArray(["GCM"]))
		builder.setEncryptionPaddings(PackedStringArray(["NoPadding"]))
		var generator_class = java.wrap("javax.crypto.KeyGenerator")
		var generator = generator_class.getInstance("AES", "AndroidKeyStore")
		if java.get_exception() != null or generator == null: return ""
		generator.init(builder.build())
		if java.get_exception() != null: return ""
		generator.generateKey()
		if java.get_exception() != null: return ""
	var key = key_store.getKey(KEY_ALIAS, PackedByteArray())
	var cipher_class = java.wrap("javax.crypto.Cipher")
	var cipher = cipher_class.getInstance("AES/GCM/NoPadding")
	if java.get_exception() != null or key == null or cipher == null: return ""
	var payload := PackedByteArray()
	if encrypt:
		cipher.init(1, key)
	else:
		payload = Marshalls.base64_to_raw(value)
		if payload.size() < 29: return ""
		var spec_class = java.wrap("javax.crypto.spec.GCMParameterSpec")
		var spec = spec_class.GCMParameterSpec(128, payload.slice(0, 12))
		if java.get_exception() != null or spec == null: return ""
		cipher.init(2, key, spec)
	if java.get_exception() != null: return ""
	cipher.updateAAD(("WordTrailAccounts:" + scope).to_utf8_buffer())
	if java.get_exception() != null: return ""
	var result = cipher.doFinal(value.to_utf8_buffer() if encrypt else payload.slice(12))
	if java.get_exception() != null or not result is PackedByteArray: return ""
	if not encrypt: return result.get_string_from_utf8()
	var iv = cipher.getIV()
	if java.get_exception() != null or not iv is PackedByteArray or iv.size() != 12: return ""
	iv.append_array(result)
	return Marshalls.raw_to_base64(iv)
