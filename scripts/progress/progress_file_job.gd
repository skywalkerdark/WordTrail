extends RefCounted
## Detached disk job: the game thread owns no open save file.
var path := ""
var payload: Dictionary = {}
var result: Error = ERR_BUSY


func write() -> void:
	result = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if result != OK:
		return
	var temporary := path + ".tmp"
	var backup := path + ".bak"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		result = FileAccess.get_open_error()
		return
	file.store_var(payload, false)
	file.flush()
	result = file.get_error()
	file.close()
	if result != OK:
		return
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup):
			result = DirAccess.remove_absolute(backup)
			if result != OK:
				return
		result = DirAccess.rename_absolute(path, backup)
		if result != OK:
			return
	result = DirAccess.rename_absolute(temporary, path)
	if result != OK and not FileAccess.file_exists(path) and FileAccess.file_exists(backup):
		DirAccess.rename_absolute(backup, path)
