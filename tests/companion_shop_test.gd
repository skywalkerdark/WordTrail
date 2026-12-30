extends SceneTree
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func frames(count: int = 5) -> void:
	for i in range(count): await physics_frame
	await process_frame
	await root.get_node("SceneLoader").wait_until_idle()


func nose_position(animator: Node) -> Vector3:
	var skeleton: Skeleton3D = animator._skeleton
	var head: int = animator._bones["head"]
	var id: String = animator.get_parent().character_id
	if CATALOG.entry(id).get("imported", false):
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/companions/%s/model-info.json" % id))
		var p: Array = info.nose_reference_godot
		var rest := Vector3(p[0], p[1], p[2])
		return skeleton.global_transform * skeleton.get_bone_global_pose(head) * skeleton.get_bone_global_rest(head).affine_inverse() * rest
	for mesh in animator._model.find_children("*", "MeshInstance3D", true, false):
		for surface in range(mesh.mesh.get_surface_count()):
			var material = mesh.mesh.surface_get_material(surface)
			if material == null: continue
			var material_name: String = material.resource_name.to_lower()
			var muzzle: bool = material_name.contains("nose") or (id == "capybara" and material_name.contains("muzzle shade")) or (id == "bunny" and material_name.contains("inner ears")) or id == "rabbit" or CATALOG.entry(id).get("rabbit_rig", false)
			if not muzzle: continue
			var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			var forward := -INF
			for vertex in vertices: forward = maxf(forward, vertex.z)
			var center := Vector3.ZERO
			var count := 0
			for vertex in vertices:
				if vertex.z > forward - 0.04:
					center += vertex
					count += 1
			center /= count
			var rest_point: Vector3 = skeleton.global_transform.affine_inverse() * mesh.global_transform * center
			return skeleton.global_transform * skeleton.get_bone_global_pose(head) * skeleton.get_bone_global_rest(head).affine_inverse() * rest_point
	return Vector3(0, INF, 0)


func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/shop.cfg"
	settings.set_option("sound_volume", 0.0)
	settings.set_option("music_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	course.storage_path = "res://.godot/verification/shop-course.save"
	course.persist_enabled = true
	var progress = root.get_node("GameProgress")
	progress.storage_path = "res://.godot/verification/shop-world.save"
	progress.persist_enabled = false
	course.reset_all()
	check(course.owns_companion("fox") and course.selected_companion() == "fox" and CATALOG.entry("fox").price == 0 and not course.owns_companion("fawn"), "Fox must be the free starter; fawn must be a shop companion.")
	check(not course.purchase_companion("wolf") and not course.select_companion("wolf") and not course.purchase_companion("unknown"), "Unowned, unaffordable and unknown characters must never unlock.")
	course.profile.wallet = 10000
	check(course.purchase_companion("rabbit"), "An affordable companion must be purchased.")
	var balance: int = course.profile.wallet
	check(balance == 8500 and course.selected_companion() == "rabbit", "A purchase must debit the exact price and select the companion.")
	check(not course.purchase_companion("rabbit") and course.profile.wallet == balance, "Double taps must never charge twice.")
	check(course.select_companion("fox") and course.select_companion("rabbit") and course.profile.wallet == balance, "Owned appearances must switch for free.")
	course.flush()
	check(course.reload_saved() and course.owns_companion("rabbit") and course.selected_companion() == "rabbit" and course.profile.wallet == balance, "Inventory, selection and wallet must survive a real reload.")
	var malformed: Dictionary = course.profile.duplicate(true)
	malformed.selected_companion = "wolf"
	check(not course.validate(malformed), "A saved selection must belong to the inventory.")
	malformed = course.profile.duplicate(true)
	malformed.owned_companions.append("rabbit")
	check(not course.validate(malformed), "Duplicate inventory entries must be rejected.")
	var legacy: Dictionary = course.profile.duplicate(true)
	legacy.erase("owned_companions")
	legacy.erase("selected_companion")
	legacy.erase("companion_starter")
	var file := FileAccess.open(course.storage_path, FileAccess.WRITE)
	file.store_var(legacy)
	file.close()
	check(course.reload_saved() and course.profile.wallet == balance and course.selected_companion() == "fox", "Old course saves must migrate without losing earned points.")
	var old_shop: Dictionary = course.profile.duplicate(true)
	old_shop.erase("companion_starter")
	old_shop.owned_companions = ["fawn", "bunny"]
	old_shop.selected_companion = "fawn"
	var old_modules: Array = old_shop.modules.duplicate(true)
	file = FileAccess.open(course.storage_path, FileAccess.WRITE)
	file.store_var(old_shop)
	file.close()
	check(course.reload_saved() and course.selected_companion() == "fox" and course.owns_companion("fawn") and course.owns_companion("bunny") and course.owns_companion("fox") and course.profile.wallet == balance and course.profile.modules == old_modules, "The previous shop starter must migrate to fox without losing friends, course progress or points.")
	check(course.select_companion("fawn"), "The retained fawn must remain selectable after migration.")
	course.flush()
	check(course.reload_saved() and course.selected_companion() == "fawn", "Migration must run only once and preserve later explicit fawn selections.")
	course.select_companion("fox")
	course.profile.wallet = 100000
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(20)
	check(menu.get_node("Backdrop").player.character_id == "fox" and menu.get_node("Backdrop").player.has_node("bake3d-fox-animated/Skeleton3D") and menu.get_node("Backdrop").player.fox_animator.get_script().resource_path == "res://scripts/characters/fox_animator.gd", "A fresh menu must use the original fox mesh and its original animator.")
	check(menu._shop_button.get_global_rect().position.y > menu._wallet_panel.get_global_rect().end.y, "The shop button must sit below the wallet.")
	menu._shop_button.pressed.emit()
	check(menu._shop_menu.visible and not menu._column.visible and not menu._wallet_panel.visible, "The shop must open from its real menu button.")
	var shop = menu._shop_menu
	await frames()
	check(shop._cards.keys() == ["fox", "rabbit", "fawn", "stag", "arctic_fox", "pink_rabbit", "moon_rabbit", "moon_fawn", "golden_stag", "wolf", "moon_wolf"], "The shop must show the retained companions and all fantasy coat variants, in order.")
	for item in CATALOG.ENTRIES:
		if CATALOG.is_available(item.id): continue
		shop._activate(item.id)
		check(not shop._confirm.visible and not course.purchase_companion(item.id) and not shop._cards.has(item.id), "Archived companions must have no card or purchase flow: " + item.id)
	# Test touch dragging in a compact layout.
	root.size = Vector2i(960, 540)
	root.content_scale_size = Vector2i(960, 540)
	await frames()
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = shop._scroll.get_global_rect().get_center()
	touch.pressed = true
	shop._input(touch)
	await frames(1)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = touch.position - Vector2(0, 180)
	shop._input(drag)
	await frames(1)
	touch.position = drag.position
	touch.pressed = false
	shop._input(touch)
	check(shop._scroll.scroll_vertical > 0 and not shop._confirm.visible and course.profile.wallet == 100000, "A touch swipe must scroll without purchasing a card.")
	shop._scroll.scroll_vertical = 0
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	await frames()
	shop._activate("stag")
	check(shop._confirm.visible and not course.owns_companion("stag"), "Opening a purchase confirmation must not charge or unlock.")
	menu._go_back()
	check(shop.visible and not shop._confirm.visible, "Back must cancel a purchase before closing the shop.")
	shop._activate("stag")
	shop._buy.pressed.emit()
	await menu.wait_for_loading()
	check(course.owns_companion("stag") and course.selected_companion() == "stag" and menu.get_node("Backdrop").player.character_id == "fox", "A purchase must save selection without loading the real model behind the shop.")
	var paid_balance: int = course.profile.wallet
	shop._activate("fox")
	await menu.wait_for_loading()
	check(course.selected_companion() == "fox" and menu.get_node("Backdrop").player.has_node("bake3d-fox-animated") and course.profile.wallet == paid_balance, "Switching shop selections must preserve the existing background model and wallet.")
	shop._activate("stag")
	await menu.wait_for_loading()
	shop._purchase()
	check(course.profile.wallet == paid_balance, "Stale confirmation callbacks must not repeat a debit.")
	menu._go_back()
	await menu.wait_for_loading()
	check(menu._column.visible and not shop.visible and menu.get_node("Backdrop").player.character_id == "stag", "Back must apply the final selected companion and return to the main menu.")
	course.restart_module(0)
	check(course.owns_companion("stag") and course.profile.wallet == paid_balance, "Resetting one module must preserve purchased friends and the wallet.")
	course.start_level(0, 0)
	menu._start_game(true)
	await scene_changed
	var active_game = current_scene
	await frames(20)
	check(active_game.player.character_id == "stag" and active_game.lesson.state == active_game.RULES.State.PLAYING and active_game.get_node("Letters").get_child_count() == 10, "A purchased selection must enter a real course level with its normal letter wave.")
	active_game.free()
	current_scene = null
	await frames()
	# Exercise actual rigs in the same controller, including searching and a moving gait.
	for item in CATALOG.ENTRIES:
		var game = load("res://scenes/main.tscn").instantiate()
		game.menu_preview = true
		# Rig clearance is measured on a fixed, flat stage. Random hills can add
		# centimetres under the nose while the paws stand on lower ground.
		game.get_node("World").generation_seed = 42
		game.get_node("World").hill_height = 0.0
		game.get_node("World").tree_count = 0
		game.get_node("World").bush_count = 0
		game.get_node("World").rock_count = 0
		game.get_node("World").grass_count = 0
		game.get_node("World").flower_count = 0
		game.get_node("Fox").character_override = item.id
		root.add_child(game)
		current_scene = game
		await frames(20)
		var actor = game.player
		var animator = actor.fox_animator
		check(actor.character_id == item.id and animator._legs.size() == 4 and animator._bones.has("neck"), "Every companion must load its complete animated rig.")
		actor.controls_enabled = true
		Input.action_press("ui_up")
		await frames(40)
		Input.action_release("ui_up")
		check(animator.movement_weight > 0.6 and actor.global_transform.is_finite(), "Every companion must run through the real movement controller.")
		var finite := true
		for i in range(animator._skeleton.get_bone_count()):
			finite = finite and animator._skeleton.get_bone_pose(i).is_finite()
		check(finite, "All animated bone transforms must stay finite.")
		var upright_nose := nose_position(animator)
		actor.set_tracking(true, 10.0)
		await frames(90)
		check(actor.tracking_active and animator._sniff_weight > 0.5, "Every companion must support the existing scent-search animation.")
		if item.id == "fox" or item.get("fox_rig", false):
			check(actor.has_node("bake3d-fox-animated/Skeleton3D") and animator._bones.has("footL0") and animator._model.scale.is_equal_approx(Vector3.ONE * 3.0), "Shop selection must retain the original fox's rig, paw chains and scale.")
		else:
			var nose := nose_position(animator)
			var clearance: float = nose.y - game.world.get_height_at(nose.x, nose.z)
			check(is_finite(clearance) and clearance > 0.025 and nose.y < upright_nose.y, "Sniffing must lower the nose without burying the muzzle: %s, %.3f m" % [item.id, clearance])
		game.free()
		current_scene = null
		await frames()
	# Profiles already past the playtest reset can retain historical inventories.
	var old_inventory: Array = []
	for item in CATALOG.ENTRIES: old_inventory.append(item.id)
	var archived: Dictionary = course.profile.duplicate(true)
	archived.owned_companions = old_inventory
	var preserved_modules: Array = archived.modules.duplicate(true)
	var preserved_wallet: int = archived.wallet
	course.flush()
	for item in CATALOG.ENTRIES:
		if CATALOG.is_available(item.id): continue
		archived.selected_companion = item.id
		check(course.validate(archived), "Historical inventories must remain valid: " + item.id)
		file = FileAccess.open(course.storage_path, FileAccess.WRITE)
		file.store_var(archived)
		file.close()
		check(course.reload_saved() and course.selected_companion() == "fox" and course.profile.selected_companion == "fox" and course.profile.wallet == preserved_wallet and course.profile.modules == preserved_modules and course.profile.owned_companions == old_inventory, "An archived selection must fall back to Fox without losing purchases, wallet or course: " + item.id)
		check(not course.select_companion(item.id) and not course.purchase_companion(item.id), "Even owned archived animals must stay unavailable: " + item.id)
	for id in CATALOG.AVAILABLE_IDS:
		check(course.select_companion(id), "Retained owned companions must stay selectable: " + id)
		course.flush()
		check(course.reload_saved() and course.selected_companion() == id, "Retained selection must survive reload: " + id)
	course.reset_all()
	check(course.profile.wallet == 0 and course.profile.owned_companions == ["fox"] and course.selected_companion() == "fox", "A full progress reset must consistently reset the wallet and inventory.")
	course.flush()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames()
	print("COMPANION SHOP TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
