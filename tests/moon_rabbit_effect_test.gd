extends SceneTree
## Exercise real spectral mesh/material resources at different frame rates and stops.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0

func subject_id() -> String: return "moon_rabbit"
func aura_name() -> String: return "MoonRabbitAura"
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
	var min_span := INF
	var max_span := 0.0
	for fps in [20, 30, 60, 120]:
		for speed in [0.6, 2.5, 6.0]:
			var body := Vector3.ZERO
			var tail := Vector3(0, 0.7, 0)
			aura._reset_trail(tail, body)
			for frame in range(fps * 2):
				body.x += speed / float(fps)
				tail.x = body.x
				aura._advance_trail(1.0 / fps, tail, body)
			aura._build_trail()
			var span: float = aura._trail_span()
			check(span > speed * 0.45 and span < speed * 0.56, "Trail length must stay consistent during slow walking and running at %d FPS / %.1f m/s: %.3f" % [fps, speed, span])
			if speed == 6.0:
				min_span = minf(min_span, span)
				max_span = maxf(max_span, span)
			for ribbon in aura._trail_ribbons:
				check(ribbon.visible and ribbon.mesh.get_surface_count() == 1, "All three ribbons must have visible geometry during travel.")
			var paused: PackedVector3Array = aura._trail_history.duplicate()
			aura._advance_trail(0.0, tail, body)
			check(aura._trail_history == paused, "A paused effect must not consume its history.")
			for frame in range(ceili(fps * 0.2)):
				aura._advance_trail(1.0 / fps, tail, body)
			var before: PackedVector3Array = aura._trail_history.duplicate()
			var before_span: float = aura._trail_span()
			for frame in range(ceili(fps * 0.3)):
				aura._advance_trail(1.0 / fps, tail, body)
			var after_span: float = aura._trail_span()
			check(after_span < before_span * 0.4, "Stopping must pull the existing ribbon into the tail rather than just change its opacity.")
			var contracts := true
			for i in range(before.size()):
				contracts = contracts and aura._trail_history[i].distance_to(tail) <= before[i].distance_to(tail) + 0.00001
			check(contracts, "Every historical ribbon point must move towards the tail after stopping.")
			for frame in range(fps * 2):
				aura._advance_trail(1.0 / fps, tail, body)
			aura._build_trail()
			check(aura._trail_span() < 0.001 and not aura._trail_ribbons[0].visible, "Rest must leave no detached ribbons or stationary clumps.")
	check(max_span - min_span < 0.04, "The visible trail length must agree across 20-120 FPS: %.3f to %.3f" % [min_span, max_span])
	# Tail breathing alone must not regenerate a full movement trail.
	for frame in range(180):
		aura._advance_trail(1.0 / 60.0, Vector3(12, 0.7 + sin(frame * 0.1) * 0.008, 0), Vector3(12, 0, 0))
	aura._build_trail()
	check(aura._trail_span() < 0.035 and not aura._trail_ribbons[0].visible, "Idle tail animation must not restart the movement ribbons.")
	aura._advance_trail(1.0 / 60.0, Vector3(100, 0.7, 0), Vector3(100, 0, 0))
	aura._build_trail()
	check(aura._trail_span() == 0.0 and not aura._trail_ribbons[0].visible, "Teleporting must reset history instead of drawing a ribbon across the map.")
	model.free()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await process_frame
	print("SPECTRAL EFFECT TESTS (%s): %d checks, %d failures" % [subject_id(), checks, failures])
	quit(1 if failures else 0)
