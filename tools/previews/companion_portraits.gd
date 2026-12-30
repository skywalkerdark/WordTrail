extends SceneTree
const CATALOG = preload("res://data/characters/companion_catalog.gd")


func _initialize() -> void:
	run.call_deferred()


func bounds_of(node: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		var box: AABB = mesh.global_transform * mesh.mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds


func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/portraits/companions")
	root.size = Vector2i(512, 512)
	root.transparent_bg = true
	var stage := Node3D.new()
	root.add_child(stage)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0, 0, 0, 0)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("fff0d9")
	environment.environment.ambient_light_energy = 0.6
	stage.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, -35, 0)
	light.light_energy = 1.25
	stage.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, 130, 0)
	fill.light_color = Color("c1dfef")
	fill.light_energy = 0.65
	stage.add_child(fill)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	camera.current = true
	root.msaa_3d = Viewport.MSAA_2X
	for item in CATALOG.ENTRIES:
		var requested := OS.get_cmdline_user_args()
		if not requested.is_empty() and not requested.has(item.id): continue
		var model: Node3D = load(CATALOG.model_path(item.id)).instantiate()
		stage.add_child(model)
		var animator := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if animator:
			animator.play("Walk" if item.id == "fox" or item.get("fox_rig", false) else ("idle" if item.get("native_wolf_rig", false) else "Idle"))
			animator.advance(0)
			animator.pause()
		await process_frame
		var bounds := bounds_of(model)
		var focus := bounds.get_center()
		camera.size = maxf(bounds.size.y, bounds.size.z * 0.85) * 1.24
		# Fit long-tailed quadrupeds to the actual camera projection.
		if item.id == "rat":
			var direction := Vector3(2.8, 1.25, 4.5).normalized()
			var right := direction.cross(Vector3.UP).normalized()
			var up := right.cross(direction).normalized()
			var half_extent := 0.0
			for i in range(8):
				var offset := bounds.get_endpoint(i) - focus
				half_extent = maxf(half_extent, maxf(absf(offset.dot(right)), absf(offset.dot(up))))
			camera.size = half_extent * 2.25
		camera.position = focus + Vector3(2.8, 1.25, 4.5).normalized() * 5
		camera.look_at(focus)
		for i in range(6): await process_frame
		await RenderingServer.frame_post_draw
		var path := CATALOG.portrait_path(item.id)
		root.get_texture().get_image().save_png(path)
		print("PORTRAIT_OK " + item.id)
		model.free()
	stage.free()
	for i in range(8): await process_frame
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	for i in range(8): await process_frame
	quit()
