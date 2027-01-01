extends SceneTree
## Check the actual textured skin, rather than only a moving skeleton.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
const IMPORTED := ["fawn", "doe", "wolf", "mouflon", "stag", "rat"]
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int) -> void:
	for i in range(count): await physics_frame
	await process_frame

func skin_point(mesh: MeshInstance3D, skeleton: Skeleton3D, index: int, rest: bool = false) -> Vector3:
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertex: Vector3 = arrays[Mesh.ARRAY_VERTEX][index]
	var result := Vector3.ZERO
	for influence in range(4):
		var at := index * 4 + influence
		var weight: float = arrays[Mesh.ARRAY_WEIGHTS][at]
		if weight <= 0.0: continue
		var bind: int = arrays[Mesh.ARRAY_BONES][at]
		var bone := skeleton.find_bone(mesh.skin.get_bind_name(bind))
		if bone < 0: bone = mesh.skin.get_bind_bone(bind)
		var pose := skeleton.get_bone_global_rest(bone) if rest else skeleton.get_bone_global_pose(bone)
		result += pose * mesh.skin.get_bind_pose(bind) * vertex * weight
	return result

func run() -> void:
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/imported-animals.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	root.get_node("CourseProgress").persist_enabled = false
	root.get_node("GameProgress").persist_enabled = false
	var protected := {
		"res://assets/models/fox/bake3d-fox-animated.glb": "aebb175a0c5dfb89329b6d73945820c74d5515f3a0d58036f129f80350eb02c2",
		"res://assets/models/companions/bunny/bunny.glb": "e24c498728a6b74e30245f5512a95fb370b7273835a96b1c15247444724924fd",
		"res://assets/models/companions/rabbit/rabbit.glb": "dbf0ebdd27df248e57cba5411b3eca63a9f35c115613b0ff419ef7d1c3e04534",
	}
	# The approved Fox, Bunny and Rabbit appearances must not change.
	for path in protected:
		check(FileAccess.get_sha256(path) == protected[path], "An approved companion changed: " + path)
	for id in IMPORTED:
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
		await frames(25)
		var actor = game.player
		var animator = actor.fox_animator
		var skeleton: Skeleton3D = animator._skeleton
		var mesh: MeshInstance3D = animator._model.find_children("*", "MeshInstance3D", true, false)[0]
		check(skeleton.get_bone_count() == {"rat": 29, "wolf": 48}.get(id, 22) and mesh.skin != null, "Imported skin must use the complete anatomical rig: " + id)
		var arrays := mesh.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		check(mesh.mesh.get_faces().size() / 3 <= 45000, "Imported mesh exceeds its mobile triangle budget: " + id)
		var valid := weights.size() == vertices.size() * 4 and bones.size() == weights.size()
		for vertex in range(vertices.size()):
			var total := 0.0
			for influence in range(4):
				var at := vertex * 4 + influence
				total += weights[at]
				valid = valid and is_finite(weights[at]) and weights[at] >= 0 and bones[at] >= 0 and bones[at] < mesh.skin.get_bind_count()
			valid = valid and absf(total - 1.0) < 0.001
		check(valid, "Every surface vertex needs finite normalized weights on valid binds: " + id)
		var error := 0.0
		var to_skeleton := skeleton.global_transform.affine_inverse() * mesh.global_transform
		for index in range(0, vertices.size(), 97):
			error = maxf(error, skin_point(mesh, skeleton, index, true).distance_to(to_skeleton * vertices[index]))
		check(error < 0.001, "Inverse binds distort the standing model: %s %.5f m" % [id, error])
		var material := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		check(material != null and material.albedo_texture != null and material.albedo_texture.get_width() <= 2048, "The original coat must remain textured within the mobile resolution budget: " + id)
		check(material.cull_mode == BaseMaterial3D.CULL_DISABLED, "Thin fur and ear surfaces must retain their source's two-sided rendering: " + id)
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/companions/%s/model-info.json" % id))
		var p: Array = info.nose_reference_godot
		var reference := Vector3(p[0], p[1], p[2])
		var nearest := 0
		var distance := INF
		for index in range(vertices.size()):
			var candidate: float = (to_skeleton * vertices[index]).distance_squared_to(reference)
			if candidate < distance:
				distance = candidate
				nearest = index
		var upright := skeleton.global_transform * skin_point(mesh, skeleton, nearest)
		actor.set_tracking(true, 10.0)
		await frames(90)
		var nose := skeleton.global_transform * skin_point(mesh, skeleton, nearest)
		check(nose.is_finite() and nose.y > 0.025 and nose.y < upright.y - 0.02, "The textured nose must actually lower above ground during search: %s %.3f -> %.3f" % [id, upright.y, nose.y])
		if id == "rat":
			var grounded_paws := true
			for leg in animator._legs:
				if leg.front: grounded_paws = grounded_paws and (leg.target as Vector3).y < actor.global_position.y + 0.10
			check(grounded_paws, "The quadruped rat must plant its front paws on the ground.")
		print("IMPORTED SKIN ", id, " rest_error=", error, " nose=", nose.y)
		game.free()
		current_scene = null
		await frames(2)
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	await frames(8)
	print("IMPORTED COMPANIONS TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
