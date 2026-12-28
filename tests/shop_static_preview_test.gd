extends SceneTree
## Storefront must stay 2D through purchases, then apply the final choice once.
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
func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-ui"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/shop-static-"+label+".png")
func run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/shop-static.cfg"
	settings.set_option("sound_volume",0.0)
	settings.set_option("music_volume",0.0)
	course.reset_all()
	course.profile.wallet = 100000
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	root.add_child(menu)
	current_scene = menu
	await frames(15)
	var backdrop = menu.get_node("Backdrop")
	var original_actor: int = backdrop.player.get_instance_id()
	var original_position: Vector3 = backdrop.player.position
	var original_sniff: float = menu._next_sniff
	menu._shop_button.pressed.emit()
	await frames(30)
	var shop = menu._shop_menu
	check(root.disable_3d and not backdrop.player.can_process(),"The shop must disable 3D drawing and inherited actor animation/physics.")
	check(backdrop.player.position == original_position and menu._next_sniff == original_sniff,"The hidden menu must stop walking and sniff timers while shopping.")
	check(shop.find_children("*","Node3D",true,false).is_empty() and shop.find_children("*","SubViewport",true,false).is_empty(),"Shop portraits must not instantiate any 3D models or extra rendering viewports.")
	for item in CATALOG.shop_entries():
		check(shop._cards[item.id].portrait.texture.resource_path == CATALOG.portrait_path(item.id),"Every shop card needs the matching baked 2D portrait: "+item.id)
	await capture("store")
	for id in ["stag","rabbit","moon_fawn"]:
		shop._activate(id)
		if shop._confirm.visible: shop._purchase()
		await frames(3)
		check(course.selected_companion() == id and backdrop.player.get_instance_id() == original_actor and not root.get_node("SceneLoader").active,"Choosing companions must save the selection without loading a model or opening a loader inside the shop.")
	shop._activate("pine_woodland",true)
	shop._purchase()
	await frames(3)
	check(course.selected_location() == "pine_woodland" and backdrop.world.location_id == "enchanted_meadow", "Choosing a location must not regenerate the hidden world while shopping.")
	shop._activate("enchanted_meadow",true)
	menu._go_back()
	await menu.wait_for_loading()
	await frames()
	check(not root.disable_3d and backdrop.player.can_process() and menu._column.visible,"Leaving the shop must restore 3D and normal processing after the loader.")
	check(backdrop.player.character_id == "moon_fawn" and backdrop.player.get_instance_id() != original_actor and not menu._changing_character and not menu._changing_location,"Only the final selected animal and location must be applied on return.")
	await capture("returned")
	menu._shop_button.pressed.emit()
	shop._activate("fox")
	shop._activate("pine_woodland",true)
	menu._go_back()
	await menu.wait_for_loading()
	check(backdrop.player.character_id == "fox" and not root.disable_3d and backdrop.world.location_id == "pine_woodland" and backdrop.world.placed_counts.trees == 95,"Repeated visits must restore 3D, the original fox, and the final location at its configured density.")
	menu._shop_button.pressed.emit()
	menu.free()
	current_scene = null
	check(not root.disable_3d,"Destroying the menu while shopping must restore the shared viewport for the next scene.")
	# Check reward and status tiles through the real responsive module browser.
	course.reset_all()
	var browser = load("res://scripts/ui/course_menu.gd").new()
	root.add_child(browser)
	browser.open(0)
	await browser.wait_for_loading()
	await frames()
	for window in [Vector2i(1280,720),Vector2i(960,540),Vector2i(793,413)]:
		root.size = window
		root.content_scale_size = window
		await frames(12)
		for i in range(10):
			var tile = browser._shelf.rows[i].bonus_button
			var reward: String = course.bonus_companion(i)
			if i < 7:
				check(tile._picture.texture.resource_path == CATALOG.portrait_path(reward) and tile._caption.text == CATALOG.entry(reward).name and tile._badge.text == "Нагорода за бонус","The first seven bonus tiles need the actual reward portrait, name and visible reward caption.")
			else:
				check(tile._caption.text == "БОНУС · Речення" and tile._picture.texture.resource_path.ends_with("bonus_sentence.svg"),"Unrewarded bonuses must retain their sentence illustration without promising an animal.")
			check(tile._caption.get_visible_line_count() >= tile._caption.get_line_count(),"The entire reward name must remain visible: %s, %s, visible=%d / lines=%d, height=%.1f"%[str(window),tile._caption.text,tile._caption.get_visible_line_count(),tile._caption.get_line_count(),tile._caption.size.y])
			var bounds: Rect2 = tile.get_global_rect().grow(1)
			check(bounds.encloses(tile._picture.get_global_rect()) and bounds.encloses(tile._caption.get_global_rect()) and bounds.encloses(tile._badge.get_global_rect()),"Reward portraits and labels must fit every phone-sized bonus tile.")
			check(tile._picture.get_global_rect().end.y <= tile._caption.global_position.y and tile._caption.get_global_rect().end.y <= tile._badge.global_position.y,"Reward images and labels must never overlap.")
		browser._shelf.rows[0].horizontal.ensure_control_visible(browser._shelf.rows[0].bonus_button)
		await frames()
		await capture("bonus-%d"%window.x)
	browser.free()
	# Grant a real reward and ensure the tile announces that it was received.
	for slot in range(10):
		course.start_level(0,slot)
		course.finish_level(course.selection,100)
	course.begin_quiz(0)
	for i in range(10): course.answer_quiz(0,course.profile.modules[0].quiz.order[i])
	course.start_bonus(0)
	course.finish_level(course.selection,0)
	var row = load("res://scripts/ui/course/module_row.gd").new()
	root.add_child(row)
	row.configure(0)
	await frames()
	check(row.bonus_button._badge.text == "✓ Нагороду отримано" and not row.bonus_button.disabled and course.owns_companion("rabbit"),"A completed bonus must show a received reward and remain replayable.")
	row.free()
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames(8)
	print("SHOP STATIC PREVIEW TESTS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
