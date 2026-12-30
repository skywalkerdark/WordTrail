extends SceneTree
## Language-flag colors and actual shop swaps in the middle of a sniff circle.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 5) -> void:
	for i in range(count): await physics_frame
	await process_frame
func capture(name_value: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/menu-flag-pose-" + name_value + ".png")
func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/menu-flag-pose.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	course.reset_all()
	course.profile.owned_companions = CATALOG.AVAILABLE_IDS.duplicate()
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await frames(15)
	menu._play_button.pressed.emit()
	var language: Button = menu._course_menu._content.get_child(0)
	check(language.text == "Румунська мова" and language.icon != null and language.icon.resource_path == "res://assets/icons/romania.svg", "The Romanian action must retain its caption and use the national flag asset.")
	var picture: Image = language.icon.get_image()
	check(picture.get_pixel(8, 24).is_equal_approx(Color("002b7f")) and picture.get_pixel(24, 24).is_equal_approx(Color("fcd116")) and picture.get_pixel(40, 24).is_equal_approx(Color("ce1126")), "The flag must show blue, yellow and red vertical stripes from left to right.")
	for child_mode in [true, false]:
		settings.set_option("child_mode", child_mode)
		for viewport_size in [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(793, 413)]:
			root.size = viewport_size
			root.content_scale_size = viewport_size
			await frames()
			check(language.icon != null and absf(language.get_global_rect().get_center().x - viewport_size.x * 0.5) < 2, "The flag and caption must remain centered at phone-sized resolutions in both child and adult modes.")
			for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
				check(language.get_theme_color("icon_" + state + "_color") == Color.WHITE, "Button states must preserve the flag's actual colors.")
			await capture("flag-%d-%s" % [viewport_size.x, str(child_mode)])
	menu._course_menu.hide()
	menu._column.show()
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var anchor: Transform3D = menu._menu_actor_transform
	var wallet: int = course.profile.wallet
	for id in ["rabbit", "pink_rabbit", "fawn", "moon_fawn", "stag", "golden_stag", "arctic_fox", "wolf", "moon_wolf", "fox"]:
		menu._next_sniff = 0.0
		await frames(12)
		check(menu._sniff_left > 0.0, "The previous animal must begin its real menu sniff animation.")
		# Advance the real walk: skipping its clock would invalidate the path follower.
		await frames(165)
		var previous: CharacterBody3D = menu.get_node("Backdrop").player
		check(absf(angle_difference(previous.rotation.y, menu.MENU_CHARACTER_YAW)) > 0.25, "The regression fixture must actually have turned the outgoing animal sideways.")
		check(course.select_companion(id), "The owned test animal must be selectable: " + id)
		await menu.wait_for_loading()
		var actor: CharacterBody3D = menu.get_node("Backdrop").player
		check(actor.character_id == id and absf(angle_difference(actor.rotation.y, menu.MENU_CHARACTER_YAW)) < 0.001, "The replacement must face the original menu direction rather than inherit a sniff-turn: " + id)
		check(Vector2(actor.position.x - anchor.origin.x, actor.position.z - anchor.origin.z).length() < 0.01 and not actor.tracking_active and not actor.controls_enabled and menu._sniff_circle.is_empty(), "The replacement must return to the original stage position and cancel old tracking.")
		await frames(10)
		check(absf(angle_difference(actor.rotation.y, menu.MENU_CHARACTER_YAW)) < 0.001 and menu._camera.current and course.profile.wallet == wallet, "The corrected pose must stay stable after initialization without moving the menu camera or charging points.")
		await capture(id)
	menu.free()
	current_scene = null
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("MENU FLAG AND POSE TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
