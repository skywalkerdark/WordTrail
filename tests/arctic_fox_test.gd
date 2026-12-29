extends SceneTree
## Real shop selection, persistence, inherited rig and motion of the winter fox.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0
var game: Node3D
var camera: Camera3D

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
	var actor: Node3D = game.player
	camera.position = actor.position + Vector3(2.4, 1.4, -3.4)
	camera.look_at(actor.position + Vector3.UP * .8)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/arctic-" + name_value + ".png")
func finite_pose(animator: Node) -> bool:
	for bone in range(animator._skeleton.get_bone_count()):
		if not animator._skeleton.get_bone_pose(bone).is_finite(): return false
	return animator._model.transform.is_finite()
func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/arctic.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	course.storage_path = "res://.godot/verification/arctic-course.save"
	course.persist_enabled = true
	root.get_node("GameProgress").persist_enabled = false
	course.reset_all()
	course.profile.wallet = 1234
	check(course.selected_companion() == "fox" and CATALOG.STARTER == "fox", "The original fox must remain the default; adding the winter fox must not change existing inventory.")
	check(FileAccess.get_sha256(CATALOG.model_path("fox")) == "aebb175a0c5dfb89329b6d73945820c74d5515f3a0d58036f129f80350eb02c2", "The approved original fox GLB must be byte-for-byte unchanged.")
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await menu.wait_for_loading()
	menu._shop_button.pressed.emit()
	var shop = menu._shop_menu
	check(shop._cards.has("arctic_fox") and shop._cards.arctic_fox.status.text == "Безкоштовно" and not shop._cards.arctic_fox.button.disabled, "The winter fox must have its own available free shop card and portrait.")
	var portrait: Texture2D = load(CATALOG.portrait_path("arctic_fox"))
	check(portrait != null and portrait.get_size() == Vector2(512,512), "The winter fox must have its own rendered shop portrait.")
	shop._activate("arctic_fox")
	check(shop._confirm.visible and shop._confirmation.text.contains("безкоштовно") and shop._buy.text == "Додати й обрати" and not course.owns_companion("arctic_fox"), "Opening the free adoption confirmation must not modify the profile.")
	shop._buy.pressed.emit()
	check(course.selected_companion() == "arctic_fox" and menu.get_node("Backdrop").player.character_id == "fox" and not menu._loading.visible, "Adoption must save the choice while keeping the open shop static.")
	menu._go_back()
	await menu.wait_for_loading()
	check(course.owns_companion("arctic_fox") and course.profile.wallet == 1234 and menu.get_node("Backdrop").player.character_id == "arctic_fox", "Adopting must change the real menu model without spending points.")
	if OS.get_cmdline_user_args().has("--capture-ui"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/verification/arctic-shop.png")
	course.flush()
	check(course.reload_saved() and course.selected_companion() == "arctic_fox", "The new companion's inventory and selection must persist.")
	menu._shop_button.pressed.emit()
	shop._activate("fox")
	menu._go_back()
	await menu.wait_for_loading()
	check(menu.get_node("Backdrop").player.has_node("bake3d-fox-animated/Skeleton3D"), "Switching back must restore the approved original fox and rig.")
	menu._shop_button.pressed.emit()
	shop._activate("arctic_fox")
	menu._go_back()
	await menu.wait_for_loading()
	menu.free()
	current_scene = null
	await frames()
	game = load("res://scenes/main.tscn").instantiate()
	game.menu_preview = true
	game.get_node("World").generation_seed = 42
	game.get_node("World").hill_height = 0.0
	for key in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: game.get_node("World").set(key, 0)
	root.add_child(game)
	current_scene = game
	camera = Camera3D.new()
	game.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.0
	camera.current = true
	await frames(40)
	var actor = game.player
	var animator = actor.fox_animator
	check(actor.character_id == "arctic_fox" and animator.get_script().resource_path == "res://scripts/characters/fox_animator.gd" and animator._legs.size() == 4, "Gameplay must use the existing fox IK/animation code, four paw chains and canonical model paths.")
	var source = load(CATALOG.model_path("fox")).instantiate()
	var skeleton: Skeleton3D = source.get_node("Skeleton3D")
	check(skeleton.get_bone_count() == animator._skeleton.get_bone_count(), "The winter fox must retain every original skeleton bone.")
	for bone in range(skeleton.get_bone_count()):
		check(skeleton.get_bone_name(bone) == animator._skeleton.get_bone_name(bone) and skeleton.get_bone_rest(bone).is_equal_approx(animator._skeleton.get_bone_rest(bone)), "The winter coat must not alter bind poses or break IK.")
	var original_mesh: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	var winter_mesh: MeshInstance3D = animator._model.find_children("*", "MeshInstance3D", true, false)[0]
	check(original_mesh.mesh.get_faces().size() == winter_mesh.mesh.get_faces().size() and winter_mesh.mesh.get_surface_count() == 1, "The winter fox must not increase triangle count or draw surfaces.")
	check(winter_mesh.mesh.get_aabb().end.y < original_mesh.mesh.get_aabb().end.y - .04 and winter_mesh.get_active_material(0) is ShaderMaterial, "The ears must actually be shorter and the winter shader must be applied after import.")
	var material: ShaderMaterial = winter_mesh.get_active_material(0)
	check(material.get_shader_parameter("base_texture") != null and material.shader.resource_path.ends_with("winter_coat.gdshader"), "The single-pass winter material must retain the detailed source atlas.")
	source.free()
	await capture("idle")
	actor.controls_enabled = true
	actor.running_enabled = false
	Input.action_press("ui_up")
	await frames(50)
	check(animator.state == &"walk" and actor.velocity.length() > 1.8 and finite_pose(animator), "The winter fox must walk through the real controller with valid skinning.")
	await capture("walk")
	actor.toggle_running_mode()
	await frames(60)
	check(animator.state == &"run" and actor.velocity.length() > 3.8 and finite_pose(animator), "The winter fox must retain the fox's full-speed gallop.")
	await capture("run")
	Input.action_release("ui_up")
	await frames(30)
	Input.action_press("ui_accept")
	await frames(13)
	Input.action_release("ui_accept")
	check(not actor.is_on_floor() and actor.velocity.y > 0 and finite_pose(animator), "The winter fox must jump normally without model or camera rotation errors.")
	await capture("jump")
	await frames(90)
	check(actor.is_on_floor(), "The winter fox must recover from a jump.")
	actor.set_tracking(true, 10.0)
	await frames(165)
	check(actor.tracking_active and animator._sniff_weight > .9 and animator._sniff_ground > .8 and finite_pose(animator), "The same ten-second ground-sniff animation must animate the new head and ears.")
	await capture("sniff")
	actor.set_tracking(false)
	await frames(50)
	animator.begin_celebration()
	animator.set_celebration_progress(.4)
	await frames(2)
	check(animator.state == &"celebrate" and finite_pose(animator), "The new companion must retain its completion dance.")
	await capture("celebrate")
	animator.end_celebration()
	await frames(400)
	check(animator.state == &"bored" and finite_pose(animator), "The new companion must retain the existing idle/bored animation.")
	game.free()
	current_scene = null
	course.flush()
	await frames()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("ARCTIC FOX TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
