extends SceneTree
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var failures := 0

func _initialize() -> void: run.call_deferred()
func frames(count: int = 10) -> void:
	for i in range(count): await physics_frame
	await process_frame
func capture(name_value: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/shop-" + name_value + ".png")

func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var course = root.get_node("CourseProgress")
	course.storage_path = "res://.godot/verification/shop-preview.save"
	course.persist_enabled = false
	course.reset_all()
	course.profile.wallet = 7800
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/shop-preview.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await frames(25)
	await capture("main")
	menu._shop_button.pressed.emit()
	await frames()
	await capture("open")
	var shop = menu._shop_menu
	shop._tab_buttons[1].pressed.emit()
	await frames()
	await capture("locations-locked")
	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	await frames()
	shop._scroll.scroll_vertical = 10000
	await frames()
	await capture("locations-compact")
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	shop._scroll.scroll_vertical = 0
	course.profile.wallet = 12345
	course._commit()
	await frames()
	shop._activate("pine_woodland", true)
	await frames()
	await capture("location-confirm")
	shop._cancel()
	course.profile.wallet = 7800
	course._commit()
	shop._tab_buttons[0].pressed.emit()
	await frames()

	root.size = Vector2i(960, 540)
	root.content_scale_size = Vector2i(960, 540)
	await frames()
	var touch_scroll: ScrollContainer = menu._shop_menu._scroll
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = touch_scroll.get_global_rect().get_center() + Vector2(0, 70)
	var touch_origin := touch.position
	touch.pressed = true
	Input.parse_input_event(touch)
	await frames(2)
	for i in range(1, 13):
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = touch_origin - Vector2(0, i * 18)
		drag.relative = Vector2(0, -18)
		drag.screen_relative = drag.relative
		Input.parse_input_event(drag)
		await frames(1)
	touch = InputEventScreenTouch.new()
	touch.index = 0
	touch.position = touch_origin - Vector2(0, 216)
	touch.pressed = false
	Input.parse_input_event(touch)
	await frames()
	if touch_scroll.scroll_vertical <= 0:
		push_error("Touch drag must scroll the shop")
		failures += 1
	print("SHOP TOUCH SCROLL: ", touch_scroll.scroll_vertical)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	touch_scroll.scroll_vertical = 0
	await frames()
	for card in menu._shop_menu._cards.values():
		var button: Button = card.button
		var global := button.get_global_rect()
		if global.end.x > menu._shop_menu.size.x - 20:
			push_error("Shop card overflows the viewport")
			failures += 1
	menu._shop_menu._activate("fawn")
	await frames()
	await capture("confirm")
	menu._shop_menu._buy.pressed.emit()
	await frames()
	await capture("purchased")
	menu._go_back()
	await frames()
	await capture("fawn-main")
	root.size = Vector2i(960, 540)
	root.content_scale_size = Vector2i(960, 540)
	menu._shop_button.pressed.emit()
	await frames()
	await capture("compact")
	var scroll: ScrollContainer = menu._shop_menu._scroll
	scroll.scroll_vertical = 10000
	await frames()
	await capture("bottom")
	settings.set_option("child_mode", false)
	await frames()
	await capture("bottom-adult")
	menu._go_back()
	menu.free()
	current_scene = null
	for i in range(8): await process_frame
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	for i in range(8): await process_frame
	print("SHOP PREVIEW: failures=%d" % failures)
	quit(1 if failures else 0)
