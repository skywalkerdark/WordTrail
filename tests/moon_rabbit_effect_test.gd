extends SceneTree
## Exercise real spectral mesh/material resources at different frame rates and stops.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0

func subject_id() -> String: return "moon_rabbit"
func aura_name() -> String: return "MoonRabbitAura"
func ear_motion_axis() -> Vector3: return Vector3.RIGHT
func attachment_bones() -> Array[String]: return ["tail", "ear_tip.L", "ear_tip.R"]
func check_effect_colors(aura: Node3D) -> void:
	var near_color: Vector3 = aura._trail_ribbons[0].material_override.get_shader_parameter("near_color")
	check(near_color.z > near_color.x and near_color.z > near_color.y, "Rabbit ribbons must retain their blue colour.")

func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var model: Node3D = load(CATALOG.model_path(subject_id())).instantiate()
	root.add_child(model)
	var aura = model.get_node(aura_name())
	aura.set_process(false)
	check_effect_colors(aura)
	var skin: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var coat := skin.get_active_material(0) as ShaderMaterial
	check(coat.shader.code.contains("depth_draw_never") and not coat.shader.code.contains("depth_draw_always"), "Transparent fur must not occlude additive trails with depth writes.")
	for ribbon in aura._trail_ribbons:
		check(ribbon.material_override.render_priority > coat.render_priority and ribbon.material_override.shader.code.contains("depth_draw_never") and not ribbon.material_override.shader.code.contains("depth_test_disabled"), "Trails must render over translucent fur while still respecting opaque world geometry.")
	for lane in range(3):
		check_travel(aura, lane)
	await check_attachments(aura)
	model.free()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	OS.delay_msec(80)
	for i in range(8): await process_frame
	print("SPECTRAL EFFECT TESTS (%s): %d checks, %d failures" % [subject_id(), checks, failures])
	quit(1 if failures else 0)

func check_travel(aura: Node3D, lane: int) -> void:
	var min_span := INF
	var max_span := 0.0
	for fps in [20, 30, 60, 120]:
		for speed in [0.6, 2.5, 6.0]:
			var body := Vector3.ZERO
			var origin := Vector3(0, 0.7 + lane * 0.3, 0)
			aura._reset_trail(origin, body, lane)
			for frame in range(fps * 2):
				body.x += speed / float(fps)
				origin.x = body.x
				aura._advance_trail(1.0 / fps, origin, body, lane)
			aura._build_trail()
			var span: float = aura._trail_span(lane)
			check(span > speed * 0.45 and span < speed * 0.56, "Trail length must stay consistent during slow walking and running at %d FPS / %.1f m/s: %.3f" % [fps, speed, span])
			if speed == 6.0:
				min_span = minf(min_span, span)
				max_span = maxf(max_span, span)
			var ribbon: MeshInstance3D = aura._trail_ribbons[lane]
			check(ribbon.visible and ribbon.mesh.get_surface_count() == 1, "Each ribbon must have visible geometry during travel.")
			var paused: PackedVector3Array = aura._trails[lane].points.duplicate()
			aura._advance_trail(0.0, origin, body, lane)
			check(aura._trails[lane].points == paused, "A paused effect must not consume its history.")
			for frame in range(ceili(fps * 0.2)):
				aura._advance_trail(1.0 / fps, origin, body, lane)
			var before: PackedVector3Array = aura._trails[lane].points.duplicate()
			var before_span: float = aura._trail_span(lane)
			for frame in range(ceili(fps * 0.3)):
				aura._advance_trail(1.0 / fps, origin, body, lane)
			var after_span: float = aura._trail_span(lane)
			check(after_span < before_span * 0.4, "Stopping must pull the existing ribbon into its origin rather than just change its opacity.")
			var contracts := true
			for i in range(before.size()):
				contracts = contracts and aura._trails[lane].points[i].distance_to(origin) <= before[i].distance_to(origin) + 0.00001
			check(contracts, "Every historical ribbon point must move towards its origin after stopping.")
			for frame in range(fps * 2):
				aura._advance_trail(1.0 / fps, origin, body, lane)
			aura._build_trail()
			check(aura._trail_span(lane) < 0.001 and not aura._trail_ribbons[lane].visible, "Rest must leave no detached ribbons or stationary clumps.")
	check(max_span - min_span < 0.04, "The visible trail length must agree across 20-120 FPS: %.3f to %.3f" % [min_span, max_span])
	# Ear/tail breathing alone must not regenerate a full movement trail.
	for frame in range(180):
		aura._advance_trail(1.0 / 60.0, Vector3(12, 0.7 + sin(frame * 0.1) * 0.008, 0), Vector3(12, 0, 0), lane)
	aura._build_trail()
	check(aura._trail_span(lane) < 0.035 and not aura._trail_ribbons[lane].visible, "Idle ear/tail animation must not restart the movement ribbons.")
	aura._advance_trail(1.0 / 60.0, Vector3(100, 0.7, 0), Vector3(100, 0, 0), lane)
	aura._build_trail()
	check(aura._trail_span(lane) == 0.0 and not aura._trail_ribbons[lane].visible, "Teleporting must reset history instead of drawing a ribbon across the map.")

func check_attachments(aura: Node3D) -> void:
	var skeleton: Skeleton3D = aura._trail_anchors[0].get_parent()
	for lane in range(3):
		var bone_name: String = attachment_bones()[lane]
		check(aura._trail_anchors[lane].bone_name == bone_name,
			"Ribbons must attach independently to the tail and both ear bones.")
		check(aura._trail_origins[lane].get_parent() == aura._trail_anchors[lane],
			"Each ribbon must follow its own animated bone attachment.")
	await process_frame
	# Actual head/ear poses must move their ribbons without moving the tail origin.
	var tail_before: Vector3 = aura._trail_origins[0].global_position
	var ear_before: Vector3 = aura._trail_origins[1].global_position
	var other_ear_before: Vector3 = aura._trail_origins[2].global_position
	var bone := skeleton.find_bone(attachment_bones()[1])
	skeleton.set_bone_pose_rotation(bone, Quaternion(ear_motion_axis(), 0.5))
	await process_frame
	await process_frame
	check(aura._trail_origins[1].global_position.distance_to(ear_before) > 0.02,
		"An ear twitch must move the ribbon origin near that ear's tip.")
	check(aura._trail_origins[0].global_position.is_equal_approx(tail_before)
		and aura._trail_origins[2].global_position.is_equal_approx(other_ear_before),
		"Moving one ear must not move the tail or the other ear's origin.")
	# Exercise the real update path through a turn, retaining separate histories.
	for frame in range(40):
		aura.get_parent().position.x += 0.07
		aura.get_parent().rotation.y += 0.02
		aura._update_trails(1.0 / 60.0)
	for lane in range(3):
		var vertices: PackedVector3Array = aura._trail_meshes[lane].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var head := (vertices[-1] + vertices[-2]) * 0.5
		check(head.distance_to(aura._trail_origins[lane].global_position) < 0.0001,
			"A moving ribbon's head must stay at its own animated origin.")
		check(aura._trails[lane].last.is_equal_approx(aura._trail_origins[lane].global_position),
			"Each lane must record its own trajectory through a turn.")
