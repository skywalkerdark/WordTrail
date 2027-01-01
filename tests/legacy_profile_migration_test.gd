extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
 checks += 1
 if not value:
  failures += 1
  push_error(message)
func write_value(path: String, value: Dictionary) -> void:
 var file := FileAccess.open(path, FileAccess.WRITE)
 file.store_var(value)
func run() -> void:
 var content = root.get_node("CourseContent")
 var course = root.get_node("CourseProgress")
 var session = root.get_node("GameProgress")
 course.persist_enabled = false
 session.persist_enabled = false
 content.enabled = true
 content.active_id = "uk-ro"
 var directory := "res://.godot/verification/legacy-migration-%d" % Time.get_ticks_usec()
 DirAccess.make_dir_recursive_absolute(directory)
 var source := directory.path_join("next.save")
 course.storage_path = directory.path_join("course.save")
 write_value(source, {"wallet": 8007, "completed_words": 41})
 course._adopt_experimental_profile(source)
 check(FileAccess.get_file_as_bytes(source) == FileAccess.get_file_as_bytes(course.storage_path), "Adopt Next only when the primary profile is absent, preserving exact data.")
 write_value(source, {"wallet": 3773})
 course._adopt_experimental_profile(source)
 check(FileAccess.open(course.storage_path, FileAccess.READ).get_var(false).wallet == 8007, "Never overwrite an existing primary profile with an experimental one.")
 session.storage_path = directory.path_join("sessions/uk-ro.save")
 var legacy := directory.path_join("progress.save")
 write_value(legacy, {"seed": 42, "letters": [Vector3(1,2,3)]})
 session._adopt_legacy_session(legacy)
 check(FileAccess.get_file_as_bytes(legacy) == FileAccess.get_file_as_bytes(session.storage_path), "Legacy Romanian sessions preserve the world seed and letter positions.")
 write_value(legacy, {"seed": 100})
 session._adopt_legacy_session(legacy)
 check(FileAccess.open(session.storage_path, FileAccess.READ).get_var(false).seed == 42, "A newer per-course session must never be overwritten.")
 content.active_id = "uk-en"
 session.storage_path = directory.path_join("sessions/uk-en.save")
 session._adopt_legacy_session(legacy)
 check(not FileAccess.file_exists(session.storage_path), "Romanian sessions must not become English sessions.")
 content.enabled = false
 course.storage_path = directory.path_join("offline.save")
 course._adopt_experimental_profile(source)
 check(not FileAccess.file_exists(course.storage_path), "Offline tests must not migrate production profiles.")
 print("LEGACY PROFILE MIGRATION TESTS: %d checks, %d failures" % [checks, failures])
 quit(1 if failures else 0)
