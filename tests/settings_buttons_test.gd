extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func frames() -> void:
	for i in range(8): await process_frame
func check_caption(button: Button) -> void:
	var font := button.get_theme_font("font")
	var text_width := font.get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
	var style := button.get_theme_stylebox("normal")
	var icon_width := 0.0
	if button.icon != null:
		icon_width = minf(button.icon.get_width(),button.get_theme_constant("icon_max_width")) + button.get_theme_constant("h_separation")
	check(button.autowrap_mode == TextServer.AUTOWRAP_OFF and not button.text.contains("\n"), "Every settings caption must be a single line: " + button.text)
	check(text_width+icon_width <= button.size.x-style.content_margin_left-style.content_margin_right+1.0, "The full caption and icon must fit without clipping: " + button.text)
func capture(name_value: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-settings"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/settings-"+name_value+".png")
func run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/settings-buttons.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",0.0)
	root.get_node("CourseProgress").persist_enabled = false
	root.get_node("CourseProgress").reset_all()
	root.get_node("GameProgress").persist_enabled = false
	var menu = load("res://scripts/ui/settings_menu.gd").new()
	root.add_child(menu)
	menu.open()
	for window in [Vector2i(1280,720),Vector2i(960,540),Vector2i(1536,864),Vector2i(793,413)]:
		root.size = window
		root.content_scale_size = window
		for child in [true,false]:
			settings.set_option("child_mode",child)
			await frames()
			var count := 0
			for button in menu.find_children("*","Button",true,false):
				if not button.is_visible_in_tree(): continue
				check_caption(button)
				if button == menu._quality: continue
				count += 1
				check(absf(button.size.x-520.0) < 1.0 and absf(button.get_global_rect().get_center().x-window.x*0.5) < 1.0, "Settings actions must have equal widths and share the screen center.")
			check(count == 6,"The settings screen must retain all six labelled actions, including parent accounts.")
			await capture("%d-%s"%[window.x,"child" if child else "adult"])
		menu._progress_panel.open(-1,true)
		await frames()
		for button in menu._progress_panel.find_children("*","Button",true,false):
			if button.is_visible_in_tree(): check_caption(button)
		await capture("%d-progress"%window.x)
		menu._progress_panel.hide()
	menu.free()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("SETTINGS BUTTON TESTS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
