extends "res://tests/imported_companions_test.gd"
## Regression checks on rendered skin, not just bone rotations.

func wolf_shape_and_shadow(model: Node3D, skeleton: Skeleton3D) -> void:
	# The new low-poly wolf uses a single opaque body instead of open fur cards.
	# It can cast its own solid silhouette without the archived shadow envelope.
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	check(meshes.size() == 1, "The native wolf needs one lightweight skinned mesh.")
	for mesh in meshes:
		var material := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		check(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "The wolf must cast an opaque body shadow.")
		check(mesh.skin != null and mesh.get_node(mesh.skeleton) == skeleton and mesh.mesh.get_faces().size() / 3 == 3176, "Keep the native skinned body and mobile geometry budget.")
	var head := skeleton.get_bone_global_rest(skeleton.find_bone("head_019")).origin
	var neck := skeleton.get_bone_global_rest(skeleton.find_bone("neck_01_018")).origin
	check(absf(head.x) < 0.001 and absf(neck.x) < 0.001 and head.z > neck.z, "The rest head and neck must face straight along the model's +Z axis.")

func tail_angle(mesh: MeshInstance3D, skeleton: Skeleton3D, points: Array[int]) -> float:
	var a := skin_point(mesh, skeleton, points[0])
	var b := skin_point(mesh, skeleton, points[1])
	var c := skin_point(mesh, skeleton, points[2])
	return (b - a).angle_to(c - b)

func run() -> void:
	root.get_node("GameSettings").storage_path = "res://.godot/verification/wolf-rat.cfg"
	root.get_node("GameSettings").set_option("music_volume", 0.0)
	root.get_node("GameSettings").set_option("sound_volume", 0.0)
	root.get_node("CourseProgress").persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	for id in ["wolf", "rat"]:
		var game = load("res://scenes/main.tscn").instantiate()
		game.menu_preview = true
		var world = game.get_node("World")
		world.set_script(preload("res://tests/fixtures/procedural_preview_world.gd"))
		world.generation_seed = 42
		world.hill_height = 0.0
		for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]: world.set(parameter, 0)
		game.get_node("Fox").character_override = id
		root.add_child(game)
		current_scene = game
		await frames(30)
		var actor = game.player
		var animator = actor.fox_animator
		var skeleton: Skeleton3D = animator._skeleton
		if id == "wolf":
			wolf_shape_and_shadow(animator._model, skeleton)
		else:
			var mesh: MeshInstance3D = animator._model.find_children("*", "MeshInstance3D", true, false)[0]
			var arrays := mesh.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var samples: Array[int] = []
			for name in ["tail", "tail_03", "tail_07"]:
				var point := skeleton.get_bone_global_rest(skeleton.find_bone(name)).origin
				var nearest := 0
				var distance := INF
				for i in range(vertices.size()):
					var candidate := vertices[i].distance_squared_to(point)
					if candidate < distance: distance = candidate; nearest = i
				samples.append(nearest)
			# Measure the very end of the skin, beyond the last bone origin.
			for i in range(vertices.size()):
				if vertices[i].z < vertices[samples[2]].z: samples[2] = i
			var soles: Array[int] = []
			for leg in animator._legs:
				var point := skeleton.get_bone_global_rest(leg.foot).origin - Vector3.UP * 0.04
				var nearest := 0
				var distance := INF
				for i in range(vertices.size()):
					var candidate := vertices[i].distance_squared_to(point)
					if candidate < distance: distance = candidate; nearest = i
				soles.append(nearest)
			check(animator._tail_bones.size() == 8, "Rat needs an articulated eight-section tail.")
			var contacts := {}
			animator.paw_landed.connect(func(paw, _weight): contacts[paw] = contacts.get(paw, 0) + 1)
			actor.controls_enabled = true
			Input.action_press("ui_up")
			await frames(55)
			var angle_min := INF
			var angle_max := -INF
			var minimum := [INF, INF, INF, INF]
			var maximum := [-INF, -INF, -INF, -INF]
			var skin_min := [INF, INF, INF, INF]
			var skin_max := [-INF, -INF, -INF, -INF]
			var tip_min := INF
			for frame in range(120):
				await frames(1)
				var angle := tail_angle(mesh, skeleton, samples)
				angle_min = minf(angle_min, angle); angle_max = maxf(angle_max, angle)
				tip_min = minf(tip_min, (skeleton.global_transform * skin_point(mesh, skeleton, samples[2])).y - actor.position.y)
				for i in range(4):
					var leg: Dictionary = animator._legs[i]
					var foot: float = skeleton.to_global(skeleton.get_bone_global_pose(leg.foot).origin).y - actor.position.y
					minimum[i] = minf(minimum[i], foot); maximum[i] = maxf(maximum[i], foot)
					var sole: float = (skeleton.global_transform * skin_point(mesh, skeleton, soles[i])).y - actor.position.y
					skin_min[i] = minf(skin_min[i], sole); skin_max[i] = maxf(skin_max[i], sole)
			for i in range(4):
				var name: StringName = skeleton.get_bone_name(animator._legs[i].foot)
				check(contacts.get(name, 0) >= 2, "All four rat paws must land during a run: " + name)
				check(minimum[i] < 0.10 and maximum[i] - minimum[i] > 0.025, "Rat paws must plant near the floor and lift for a step: %s %.3f..%.3f" % [name, minimum[i], maximum[i]])
				check(skin_min[i] > -0.04 and skin_min[i] < 0.075 and skin_max[i] - skin_min[i] > 0.02, "The visible rat sole must follow its planted/swinging paw: %s %.3f..%.3f" % [name, skin_min[i], skin_max[i]])
			check(angle_max - angle_min > 0.025, "The real tail skin must bend, rather than wag as a rigid stick: %.4f" % (angle_max - angle_min))
			check(tip_min > 0.01, "The animated tail must stay above flat ground: %.4f" % tip_min)
			Input.action_release("ui_up")
			await frames(40)
			var idle_a := tail_angle(mesh, skeleton, samples)
			await frames(25)
			check(absf(tail_angle(mesh, skeleton, samples) - idle_a) > 0.002, "The tail should also move subtly while the rat waits.")
			actor.set_tracking(true, 10.0)
			await frames(110)
			var searching_tip: float = (skeleton.global_transform * skin_point(mesh, skeleton, samples[2])).y - actor.position.y
			check(searching_tip > 0.005, "The tail tip must stay clear of the floor while sniffing: %.3f" % searching_tip)
			print("RAT SOLES ", skin_min, "..", skin_max)
			print("RAT MOTION tail_bend=", angle_max - angle_min, " clearance=", tip_min, " feet=", minimum, "..", maximum)
		game.free()
		current_scene = null
		await frames(2)
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames(8)
	print("WOLF RAT ANIMATION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
