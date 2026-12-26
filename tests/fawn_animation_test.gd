extends SceneTree
## Keep the imported spotted fawn functional with its skinned mesh and gameplay states.
var checks := 0
var failures := 0
var game: Node3D

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, text: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(text)

func frames(count: int) -> void:
	for i in range(count): await physics_frame
	await process_frame

func _run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/fawn-settings.cfg"
	settings.study_mode = 0
	root.get_node("CourseProgress").storage_path = "res://.godot/verification/fawn-course.save"
	root.get_node("GameProgress").storage_path = "res://.godot/verification/fawn-world.save"
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("Fox").character_override = "fawn"
	var world := game.get_node("World")
	world.generation_seed = 42
	world.hill_height = 0.0
	for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]:
		world.set(parameter, 0)
	root.add_child(game)
	current_scene = game
	game.get_node("PauseMenu").set_paused(false)
	game.get_node("PauseMenu").enabled = false
	await frames(50)
	var actor = game.player
	var animator = actor.fox_animator
	check(actor.has_node("Model/FawnRig"), "The active game scene must use the fawn mesh.")
	check(animator._skeleton.get_bone_count() == 22, "The fawn rig must include an articulated neck and all four leg chains.")
	check(animator._bones.has("neck"), "The fawn must bend its neck independently of its head.")
	var skin_mesh := animator._model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	check(skin_mesh.skin != null, "The organic surface must be bound to the active skeleton.")
	var valid_skin := true
	for surface in range(skin_mesh.mesh.get_surface_count()):
		var arrays := skin_mesh.mesh.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		valid_skin = valid_skin and joints.size() == positions.size() * 4 and weights.size() == joints.size()
		if not valid_skin: break
		for vertex in range(positions.size()):
			var total := 0.0
			for influence in range(4):
				var index := vertex * 4 + influence
				valid_skin = valid_skin and joints[index] >= 0 and joints[index] < 22
				valid_skin = valid_skin and is_finite(weights[index]) and weights[index] >= 0.0
				total += weights[index]
			valid_skin = valid_skin and absf(total - 1.0) < 0.001
	check(valid_skin, "Every exported vertex must retain normalized weights on valid fawn bones.")

	check(not actor.animation_player.active, "Imported Idle must not overwrite gameplay animation.")
	check(actor.is_on_floor() and animator.state == &"idle", "The fawn must settle on the ground.")
	check(animator._model.global_basis.z.normalized().dot(-actor.global_basis.z.normalized()) > 0.99,
		"The fawn's face must point in the actual movement direction.")
	var contacts := [0]
	animator.paw_landed.connect(func(_foot, _run): contacts[0] += 1)
	var at: Vector3 = actor.position
	Input.action_press("ui_up")

	await frames(30)
	var min_height := INF
	var max_height := -INF
	var max_reach := 0.0
	var flex := {"spine": 0.0, "neck": 0.0, "head": 0.0}
	var first_pose := {}
	for name in flex:
		first_pose[name] = animator._skeleton.get_bone_pose_rotation(animator._bones[name])
	for i in range(120):
		await frames(1)
		var height: float = animator._skeleton.get_bone_pose_position(animator._bones["root"]).y * animator._model_scale
		min_height = minf(min_height, height)
		max_height = maxf(max_height, height)
		for name in flex:
			var pose: Quaternion = animator._skeleton.get_bone_pose_rotation(animator._bones[name])
			flex[name] = maxf(flex[name], (first_pose[name] as Quaternion).angle_to(pose))
		for leg in animator._legs:
			max_reach = maxf(max_reach, leg.reach_error)
	check(max_height - min_height > 0.03, "The running body must visibly rise and absorb contacts through the gait.")
	check(flex["spine"] > 0.06 and flex["neck"] > 0.04 and flex["head"] > 0.04,
		"Torso, neck and head must articulate independently rather than remain a rigid running block.")
	check(max_reach < 0.10, "Expressive body motion must stay within the legs' physical IK reach.")
	print("FAWN GALLOP: lift=%.3fm, spine/neck/head=%.3f/%.3f/%.3frad, reach=%.3fm" %
		[max_height - min_height, flex["spine"], flex["neck"], flex["head"], max_reach])

	check(animator.state == &"run" and actor.position.distance_to(at) > 3.0, "Default running must move and animate the fawn.")
	check(contacts[0] >= 4, "The bounding gait must produce real paw contacts for audio.")
	for bone in range(animator._skeleton.get_bone_count()):
		check(animator._skeleton.get_bone_pose(bone).is_finite(), "Running poses must remain finite.")
	actor.toggle_running_mode()
	await frames(35)
	check(animator.state == &"walk" and Vector2(actor.velocity.x, actor.velocity.z).length() < 2.1, "Walking must select a slower gait.")
	Input.action_release("ui_up")
	await frames(40)
	var root_bone: int = animator._bones["root"]
	var rest_y: float = animator._skeleton.get_bone_pose_position(root_bone).y
	Input.action_press("ui_accept")
	await frames(3)
	check(animator.state == &"anticipation" and animator._skeleton.get_bone_pose_position(root_bone).y < rest_y,
		"The fawn must crouch before jumping.")
	Input.action_release("ui_accept")
	await frames(7)
	check(animator.state == &"jump_rise" and actor.velocity.y > 0, "Jumping must raise the physical actor.")
	var falling := false
	var landing := false
	for i in range(80):
		await frames(1)
		falling = falling or animator.state == &"jump_fall"
		landing = landing or animator.state == &"landing"
	check(falling and landing and actor.is_on_floor(), "The jump must fall, absorb landing and return to the floor.")
	actor.set_tracking(true, 10.0)
	await frames(90)
	check(animator.state == &"sniff_ground" and animator._look_pitch > 0.5, "The fawn must lower its nose during the ground search.")
	var head: int = animator._bones["head"]
	var pose: Transform3D = animator._skeleton.get_bone_pose(head)
	var paused_body: Transform3D = animator._skeleton.get_bone_pose(animator._bones["spine"])
	var paused_neck: Transform3D = animator._skeleton.get_bone_pose(animator._bones["neck"])
	paused = true
	await frames(15)
	check(animator._skeleton.get_bone_pose(head).is_equal_approx(pose), "Pause must freeze the fawn's bones.")
	check(animator._skeleton.get_bone_pose(animator._bones["spine"]).is_equal_approx(paused_body)
		and animator._skeleton.get_bone_pose(animator._bones["neck"]).is_equal_approx(paused_neck),
		"Pause must freeze body and neck motion as well as the head.")
	paused = false
	actor.set_tracking(false)
	await frames(40)
	animator.idle_time = animator.idle_delay + 0.5
	await frames(25)
	check(animator.state == &"bored", "The fawn must retain its curious idle behaviour.")
	print("FAWN ANIMATION TESTS: %d checks, %d failures" % [checks, failures])
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
