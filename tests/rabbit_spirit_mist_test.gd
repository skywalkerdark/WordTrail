extends SceneTree
## Shared spectral smoke coverage: camera angles, pause, teleport and bounded geometry.
const CATALOG = preload("res://data/characters/companion_catalog.gd")
var checks := 0
var failures := 0
func subject_id() -> String: return "moon_rabbit"
func aura_name() -> String: return "MoonRabbitAura"
func body_radius_limit() -> float: return 2.0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        push_error(message)
func tick(aura: Node3D, delta: float) -> void:
    aura._process(delta)
    aura._flush_trail_update()
func run() -> void:
    var model: Node3D = load(CATALOG.model_path(subject_id())).instantiate()
    root.add_child(model)
    var aura = model.get_node(aura_name())
    aura.set_process(false)
    for color in ["near_color", "far_color"]:
        check(aura._body_material.get_shader_parameter(color) == aura._trail_ribbons[0].material_override.get_shader_parameter(color),
            "Body haze and moving wisps must share the companion's own palette.")
    var camera := Camera3D.new()
    root.add_child(camera)
    camera.current = true
    await process_frame
    var cpu_usec := 0
    for frame in range(90):
        model.position.z -= 0.06
        model.rotation.y += 0.005
        await process_frame
        var started := Time.get_ticks_usec()
        tick(aura, 1.0 / 60.0)
        cpu_usec += Time.get_ticks_usec() - started
    check(aura._mist_motion > 0.9, "Movement must feed the body mist gradually.")
    var meshes: Array = aura._trail_meshes.duplicate()
    meshes.append(aura._body_mesh)
    var triangles := 0
    for mesh in meshes:
        check(mesh.get_surface_count() == 1, "Smoke must use a bounded single surface per emitter.")
        triangles += mesh.surface_get_array_index_len(0) / 3
    check(triangles <= 400, "Spectral mist must stay within 400 triangles and four draw surfaces.")
    check(aura._body_mesh.surface_get_array_len(0) == 40, "Body haze must batch ten soft cards into one mesh.")
    for angle in [0.0, PI * 0.5, PI, PI * 1.5]:
        camera.position = model.position + Vector3(sin(angle) * 4, 1.8, cos(angle) * 4)
        camera.look_at(model.position + Vector3(0, 0.5, 0))
        tick(aura, 0.0)
        for mesh in meshes:
            var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            var finite := true
            for point in vertices:
                finite = finite and point.is_finite()
            check(finite, "Smoke geometry must remain finite from every camera angle.")
        var card: PackedVector3Array = aura._body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        check(absf((card[1] - card[0]).normalized().dot(camera.global_basis.x)) > 0.99,
            "Body mist must face the camera, including front and side views.")
    var frozen: PackedVector3Array = aura._body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].duplicate()
    var clock: float = aura._clock
    var motion: float = aura._mist_motion
    for frame in range(20): tick(aura, 0.0)
    check(aura._clock == clock and aura._mist_motion == motion,
        "Pause must freeze smoke flow and its movement envelope.")
    check(frozen == aura._body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
        "Pause must freeze every body-haze card.")
    tick(aura, 1.0 / 60.0)
    check(aura._mist_motion > 0.7, "Stopping must not abruptly remove body smoke.")
    for frame in range(120): tick(aura, 1.0 / 60.0)
    check(aura._mist_motion < 0.001, "The moving cloud must gather back into its animal at rest.")
    for ribbon in aura._trail_ribbons:
        check(not ribbon.visible, "Rest must leave no detached moving wisps.")
    model.position.x += 50.0
    await process_frame
    tick(aura, 1.0 / 60.0)
    check(aura._mist_motion == 0.0 and aura._flow_direction.is_zero_approx(),
        "Teleport must reset smoke advection instead of streaking across the map.")
    var vertices: PackedVector3Array = aura._body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    for point in vertices:
        check(point.distance_to(model.position) < body_radius_limit(), "Teleported body mist must stay with its animal.")
    camera.free()
    model.free()
    for voice in root.get_node("GameAudio").get_children():
        if voice is AudioStreamPlayer:
            voice.stream_paused = false
            voice.stop()
            voice.stream = null
    OS.delay_msec(80)
    for i in range(8): await process_frame
    print("SPIRIT MIST TESTS (%s): %d checks, %d failures | %d triangles, CPU %.3f ms/frame (headless)" % [subject_id(), checks, failures, triangles, cpu_usec / 90000.0])
    quit(1 if failures else 0)