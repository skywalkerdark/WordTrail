extends SceneTree
## The sun stag preserves ownership and has strong, pause-safe warm glow.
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
func run() -> void:
	root.size = Vector2i(1280,720)
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/golden-stag.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",0.0)
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	course.storage_path = "res://.godot/verification/golden-stag-course.save"
	course.persist_enabled = true
	root.get_node("GameProgress").persist_enabled = false
	course.reset_all()
	course.profile.wallet = 2500
	check(course.selected_companion() == "fox" and not course.owns_companion("golden_stag") and CATALOG.entry("stag").price == 6000, "The trial clone may not replace the starter or unlock the original paid stag.")
	check(FileAccess.get_sha256(CATALOG.model_path("stag")) == "058f3b4169b59e41293102f303bf46647eb25b16436d49196109261f8ac370dc", "The approved stag geometry and belly binding must stay byte-for-byte intact.")
	check(CATALOG.entry("golden_stag").name == "Сонячний олень", "The existing inventory ID must display the new Sun stag name.")
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await menu.wait_for_loading()
	menu._shop_button.pressed.emit()
	var shop = menu._shop_menu
	check(shop._cards.has("golden_stag") and shop._cards.golden_stag.status.text == "Безкоштовно", "The golden clone must have a separate free shop card.")
	shop._activate("golden_stag")
	check(shop._confirm.visible and shop._buy.text == "Додати й обрати", "Free adoption must use the normal explicit shop flow.")
	shop._buy.pressed.emit()
	check(course.selected_companion() == "golden_stag" and menu.get_node("Backdrop").player.character_id == "fox" and not menu._loading.visible, "Adoption must save the choice while keeping the open shop static.")
	menu._go_back()
	await menu.wait_for_loading()
	check(menu.get_node("Backdrop").player.character_id == "golden_stag" and course.profile.wallet == 2500 and course.owns_companion("golden_stag"), "Adoption must update the real menu character without a debit.")
	course.flush()
	check(course.reload_saved() and course.selected_companion() == "golden_stag", "Golden ownership and selection must persist.")
	menu._shop_button.pressed.emit()
	shop._activate("fox")
	menu._go_back()
	await menu.wait_for_loading()
	check(menu.get_node("Backdrop").player.character_id == "fox", "Switching back must restore the original starter.")
	menu._shop_button.pressed.emit()
	shop._activate("golden_stag")
	menu._go_back()
	await menu.wait_for_loading()
	menu.free()
	current_scene = null
	await frames()
	var game = load("res://scenes/main.tscn").instantiate()
	game.menu_preview = true
	game.get_node("World").hill_height = 0.0
	game.get_node("World").generation_seed = 42
	for key in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: game.get_node("World").set(key,0)
	root.add_child(game)
	current_scene = game
	await frames(40)
	var actor = game.player
	var animator = actor.fox_animator
	var model: Node3D = animator._model
	var skeleton: Skeleton3D = animator._skeleton
	check(actor.character_id == "golden_stag" and animator._search_bow == .9 and skeleton.get_bone_count() == 22 and animator._legs.size() == 4, "The clone must use the actual stag rig, gait and search-bow profile.")
	var skin: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var original = load(CATALOG.model_path("stag")).instantiate()
	var source: MeshInstance3D = original.find_children("*", "MeshInstance3D", true, false)[0]
	check(skin.mesh.get_faces().size() == source.mesh.get_faces().size() and skin.mesh.get_surface_count() == 1 and skin.skin != null, "Golden coat and aura must not duplicate the skinned triangle surface.")
	var material := skin.get_active_material(0) as ShaderMaterial
	check(material != null and material.get_shader_parameter("base_texture") == source.mesh.surface_get_material(0).albedo_texture, "The gold coat must share the original detailed fur texture.")
	original.free()
	var aura = model.get_node("GoldenAura")
	check(aura._stars.size() == 8 and model.find_children("*", "Sprite3D", true, false).size() == 12 and model.find_children("*", "Light3D", true, false).is_empty(), "The sun glow must stay at four billboards and eight glints without additional lights.")
	check(model.find_child("SunCorona", true, false) == null, "The sun stag must have soft glow without the removed ring corona.")
	check(aura._body_halo.modulate.a > 0.15 and aura._crown_halo.modulate.a > 0.5, "The body and antler glow must remain strong between pulses.")
	check(aura._head_attachment.get_parent() == skeleton and aura._head_attachment.bone_name == "head" and aura._root_attachment.bone_name == "root", "Crown glow and body aura must follow the actual animated bones.")
	var shadowless := true
	for sprite in model.find_children("*", "Sprite3D", true, false): shadowless = shadowless and sprite.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(shadowless, "Glow sprites must not cast broken rectangular shadows.")
	var before: Vector3 = aura._stars[0].sprite.position
	await frames(20)
	check(before.distance_to(aura._stars[0].sprite.position) > .001 and float(material.get_shader_parameter("shimmer_time")) > 0, "Glints and surface shimmer must actually animate.")
	var clock: float = aura._clock
	var shimmer: float = material.get_shader_parameter("shimmer_time")
	var glow_colour: Color = aura._crown_halo.modulate
	var at: Vector3 = aura._stars[0].sprite.position
	paused = true
	await frames(20)
	check(aura._clock == clock and material.get_shader_parameter("shimmer_time") == shimmer and aura._stars[0].sprite.position == at, "Pause must freeze glints, halo pulse and shader shimmer together.")
	check(aura._crown_halo.modulate == glow_colour, "Pause must freeze the strengthened antler glow.")
	paused = false
	actor.controls_enabled = true
	Input.action_press("ui_up")
	await frames(60)
	check(animator.state == &"run" and actor.velocity.length() > 3.8, "The golden clone must run normally.")
	actor.toggle_running_mode()
	await frames(45)
	check(animator.state == &"walk", "The golden clone must retain walking.")
	Input.action_release("ui_up")
	await frames(35)
	Input.action_press("ui_accept")
	await frames(13)
	Input.action_release("ui_accept")
	check(not actor.is_on_floor() and actor.velocity.y > 0, "The golden clone must jump physically.")
	await frames(90)
	actor.set_tracking(true,10.0)
	await frames(165)
	check(actor.tracking_active and animator._sniff_ground > .8 and aura._head_attachment.global_transform.is_finite(), "Ground search must preserve the stag's pose and attached glowing crown.")
	actor.set_tracking(false)
	await frames(40)
	animator.begin_celebration()
	animator.set_celebration_progress(.3)
	await frames(2)
	check(animator.state == &"celebrate", "The premium stag must join the completion dance.")
	animator.end_celebration()
	animator.idle_time = animator.idle_delay + .5
	await frames(25)
	check(animator.state == &"bored", "The premium stag must retain idle motion.")
	var finite := true
	for bone in range(skeleton.get_bone_count()): finite = finite and skeleton.get_bone_pose(bone).is_finite()
	check(finite and aura._clock > clock, "All poses and resumed effect clocks must remain valid.")
	game.free()
	current_scene = null
	course.flush()
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("GOLDEN STAG TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
