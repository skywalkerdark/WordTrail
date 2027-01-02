extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/fps-settings.cfg"
	var overlay = root.get_node("PerformanceOverlay")
	settings.set_option("show_fps", false)
	check(overlay.visible and not overlay.is_processing(), "The version stays visible without per-frame work when FPS is disabled.")
	var version: String = "v" + str(ProjectSettings.get_setting("application/config/version"))
	check(overlay._label.text == version, "With FPS disabled, the indicator shows only the actual application version.")
	overlay.sample(1000000)
	check(overlay._frames == 0 and overlay._label.text == version, "Disabled FPS must not collect samples or replace the version.")
	settings.set_option("show_fps", true)
	check(overlay.visible and overlay.is_processing(), "FPS can be enabled immediately.")
	overlay.set_process(false)
	overlay._started = 1000000
	overlay._frames = 0
	var before: String = overlay._label.text
	for i in range(1, 10): overlay.sample(1000000 + i * 50000)
	check(overlay._label.text == before, "The label must not redraw more often than every 500 ms.")
	overlay.sample(1500000)
	check(is_equal_approx(overlay.average_fps, 20.0), "Average FPS is frame count divided by real elapsed time.")
	check(overlay._label.text.contains("20.0") and overlay._label.text.contains(str(ProjectSettings.get_setting("application/config/version"))), "FPS and the actual project version must appear together.")
	overlay.sample(1510000)
	overlay.sample(1520000)
	overlay.sample(2000000)
	check(is_equal_approx(overlay.average_fps, 6.0), "A stalled frame must count against the average; do not average instantaneous FPS.")
	check(overlay.process_mode == Node.PROCESS_MODE_ALWAYS and overlay._label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "The indicator must keep working during pause and never capture controls.")
	for dimensions in [Vector2i(1280,720), Vector2i(960,540), Vector2i(1920,720)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		await process_frame
		var rect: Rect2 = overlay._label.get_global_rect()
		check(absf(rect.end.x - dimensions.x + 12.0) < 1 and absf(rect.end.y - dimensions.y + 10.0) < 1, "Diagnostics must stay in the bottom-right corner on all aspect ratios.")
	check(settings.save_settings() == OK, "The FPS preference must save successfully.")
	settings.show_fps = false
	settings.load_settings()
	check(settings.show_fps, "The preference must survive a settings reload.")
	settings.set_option("show_fps", "invalid")
	check(not settings.show_fps and overlay.visible and not overlay.is_processing() and overlay._label.text == version, "Invalid preference values disable only FPS and preserve the version.")
	settings.reset_defaults()
	check(not settings.show_fps and overlay.visible and overlay._label.text == version, "Default settings keep the version visible and FPS off.")
	settings.save_settings()
	print("PERFORMANCE OVERLAY TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
