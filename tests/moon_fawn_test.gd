extends SceneTree
## A free moon clone with the original rig and pause-safe, bone-attached glow.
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
	settings.storage_path = "res://.godot/verification/moon-fawn.cfg"
	settings.set_option("music_volume",0.0)
	settings.set_option("sound_volume",0.0)
	var course = root.get_node("CourseProgress")
	course.shop_test_access_enabled = false
	course.storage_path = "res://.godot/verification/moon-fawn-course.save"
	course.persist_enabled = true
	root.get_node("GameProgress").persist_enabled = false
	course.reset_all()
	course.profile.wallet = 2500
	check(course.selected_companion() == "fox" and not course.owns_companion("moon_fawn") and CATALOG.entry("fawn").price == 2500, "The trial clone may not replace the starter or unlock the original paid fawn.")
	check(FileAccess.get_sha256(CATALOG.model_path("fawn")) == "9a7ea3e1ea61180442f821ef47737b1c6a1cbc67a1ab7dfbd89645e7c5aeeb0c", "The approved fawn geometry and binding must stay byte-for-byte intact.")
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await menu.wait_for_loading()
	menu._shop_button.pressed.emit()
	var shop = menu._shop_menu
	check(shop._cards.has("moon_fawn") and shop._cards.moon_fawn.status.text == "Безкоштовно", "The moon clone must have a separate free shop card.")
	shop._activate("moon_fawn")
	check(shop._confirm.visible and shop._buy.text == "Додати й обрати", "Free adoption must use the normal explicit shop flow.")
	shop._buy.pressed.emit()
	check(course.selected_companion() == "moon_fawn" and menu.get_node("Backdrop").player.character_id == "fox" and not menu._loading.visible, "Adoption must save the choice while keeping the open shop static.")
	menu._go_back()
	await menu.wait_for_loading()
	check(menu.get_node("Backdrop").player.character_id == "moon_fawn" and course.profile.wallet == 2500 and course.owns_companion("moon_fawn"), "Adoption must update the real menu character without a debit.")
	course.flush()
	check(course.reload_saved() and course.selected_companion() == "moon_fawn", "Moon ownership and selection must persist.")
	menu._shop_button.pressed.emit()
	shop._activate("fox")
	menu._go_back()
	await menu.wait_for_loading()
	check(menu.get_node("Backdrop").player.character_id == "fox", "Switching back must restore the original starter.")
	menu._shop_button.pressed.emit()
	shop._activate("moon_fawn")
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
	check(actor.character_id == "moon_fawn" and animator.get_script().resource_path == "res://scripts/characters/fawn_animator.gd" and skeleton.get_bone_count() == 22 and animator._legs.size() == 4, "The clone must use the original fawn rig, proportions and gait.")
	var skin: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var original = load(CATALOG.model_path("fawn")).instantiate()
	var source: MeshInstance3D = original.find_children("*", "MeshInstance3D", true, false)[0]
	check(skin.mesh.get_faces().size() == source.mesh.get_faces().size() and skin.mesh.get_surface_count() == 1 and skin.skin != null, "Moon coat and aura must not duplicate the skinned triangle surface.")
	var material := skin.get_active_material(0) as ShaderMaterial
	check(material != null and material.get_shader_parameter("base_texture") == source.mesh.surface_get_material(0).albedo_texture, "The moon coat must share the original detailed fur texture.")
	var a := glb_data(CATALOG.model_path("fawn"))
	var b := glb_data(CATALOG.model_path("moon_fawn"))
	var original_surface: Dictionary = a.doc.meshes[0].primitives[0]
	var variant_surface: Dictionary = b.doc.meshes[0].primitives[0]
	for attribute in ["POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"]:
		check(accessor_data(a,original_surface.attributes[attribute]) == accessor_data(b,variant_surface.attributes[attribute]), "Moon coat may not change the original attribute: " + attribute)
	check(accessor_data(a,original_surface.indices) == accessor_data(b,variant_surface.indices), "Moon coat must preserve all original triangles.")
	check(a.doc.nodes == b.doc.nodes and a.doc.skins == b.doc.skins and a.doc.animations == b.doc.animations, "The clone must preserve all bones, bind poses and animation channels.")
	for pair in [["normal_texture", "normal_texture"], ["roughness_texture", "roughness_texture"]]:
		check(material.get_shader_parameter(pair[0]) == source.mesh.surface_get_material(0).get(pair[1]), "Moon coat must share each original texture: " + pair[0])
	var portrait: Texture2D = load(CATALOG.portrait_path("moon_fawn"))
	check(portrait != null and portrait.get_size() == Vector2(512,512), "Moon fawn must have its own rendered shop portrait.")
	original.free()
	var aura = model.get_node("MoonSparkles")
	check(aura._stars.size() == 4 and model.find_children("*", "Sprite3D", true, false).size() == 4 and model.find_children("*", "Light3D", true, false).is_empty(), "Glow budget must stay at four glints with no additional lights.")
	check(aura._trail_ribbons.size() == 3 and aura._trail_anchors.size() == 3 and aura._trail_anchors[0].bone_name == "tail" and aura._trail_anchors[1].bone_name == "ear_tip.L" and aura._trail_anchors[2].bone_name == "ear_tip.R", "Three mist emitters must follow the fawn's tail and both ears.")
	check(aura._anchors.size() == 2 and aura._anchors[0].get_parent() == skeleton and aura._anchors[0].bone_name == "spine" and aura._anchors[1].bone_name == "chest", "Silver glints must follow the animated spine and chest.")
	var shadowless := true
	for sprite in model.find_children("*", "Sprite3D", true, false): shadowless = shadowless and sprite.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(shadowless, "Glow sprites must not cast broken rectangular shadows.")
	var before: Vector3 = aura._stars[0].sprite.position
	await frames(20)
	check(before.distance_to(aura._stars[0].sprite.position) > .001 and float(material.get_shader_parameter("shimmer_time")) > 0, "Glints and surface shimmer must actually animate.")
	var clock: float = aura._clock
	var shimmer: float = material.get_shader_parameter("shimmer_time")
	var at: Vector3 = aura._stars[0].sprite.position
	paused = true
	await frames(20)
	check(aura._clock == clock and material.get_shader_parameter("shimmer_time") == shimmer and aura._stars[0].sprite.position == at, "Pause must freeze glints, halo pulse and shader shimmer together.")
	paused = false
	actor.controls_enabled = true
	Input.action_press("ui_up")
	await frames(60)
	check(animator.state == &"run" and actor.velocity.length() > 3.8, "The moon clone must run normally.")
	check(aura._trail_ribbons[0].visible and aura._trail_span() > 0.5, "The real running fawn must produce visible flowing mist.")
	var running_history: PackedVector3Array = aura._trails[0].points.duplicate()
	clock = aura._clock
	paused = true
	await frames(12)
	check(aura._trails[0].points == running_history and aura._clock == clock, "Pause must freeze an active movement trail as well as the coat.")
	paused = false
	actor.toggle_running_mode()
	await frames(45)
	check(animator.state == &"walk", "The moon clone must retain walking.")
	Input.action_release("ui_up")
	await frames(35)
	Input.action_press("ui_accept")
	await frames(13)
	Input.action_release("ui_accept")
	check(not actor.is_on_floor() and actor.velocity.y > 0, "The moon clone must jump physically.")
	await frames(90)
	actor.set_tracking(true,10.0)
	await frames(165)
	check(actor.tracking_active and animator._sniff_ground > .8 and aura._anchors[0].global_transform.is_finite(), "Ground search must preserve the fawn's pose and attached silver glints.")
	actor.set_tracking(false)
	await frames(40)
	animator.begin_celebration()
	animator.set_celebration_progress(.3)
	await frames(2)
	check(animator.state == &"celebrate", "The moon fawn must join the completion dance.")
	animator.end_celebration()
	animator.idle_time = animator.idle_delay + .5
	await frames(25)
	check(animator.state == &"bored", "The moon fawn must retain idle motion.")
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
	print("MOON FAWN TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func glb_data(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var size := bytes.decode_u32(12)
	return {"doc": JSON.parse_string(bytes.slice(20, 20 + size).get_string_from_utf8()), "binary": bytes.slice(28 + size)}

func accessor_data(asset: Dictionary, index: int) -> Dictionary:
	var info: Dictionary = asset.doc.accessors[index]
	var view: Dictionary = asset.doc.bufferViews[info.bufferView]
	var width: int = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[info.type]
	var component: int = {5121: 1, 5123: 2, 5126: 4}[int(info.componentType)]
	var offset: int = view.get("byteOffset", 0) + info.get("byteOffset", 0)
	return {"type": info.type, "component": info.componentType, "count": info.count,
		"bytes": asset.binary.slice(offset, offset + int(info.count) * width * component)}
