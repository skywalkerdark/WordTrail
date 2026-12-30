extends SceneTree
## Compare emitted geometry with the final native tail pose, after deferred skeleton updates.
class Observer extends Node:
    var callback: Callable
    func _process(_delta: float) -> void: callback.call_deferred()
var skeleton: Skeleton3D
var aura: Node3D
var tail_bone: int
var max_gap := 0.0
var max_mesh_gap := 0.0
var samples := 0
var failures := 0
var checks := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        push_error(message)
func observe() -> void:
    if not is_instance_valid(aura) or not aura._trails[0].initialized: return
    var expected: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(tail_bone) * aura._trail_origins[0].position
    max_gap = maxf(max_gap, expected.distance_to(aura._trails[0].last))
    if aura._trail_ribbons[0].visible:
        var vertices: PackedVector3Array = aura._trail_meshes[0].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var head := (vertices[-1] + vertices[-2]) * 0.5
        max_mesh_gap = maxf(max_mesh_gap, head.distance_to(expected))
        samples += 1
func run() -> void:
    var model: Node3D = load("res://assets/models/companions/moon_wolf/moon_wolf.glb").instantiate()
    root.add_child(model)
    skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
    aura = model.get_node("MoonWolfAura")
    tail_bone = skeleton.find_bone("tail_05_036")
    var observer := Observer.new()
    observer.process_priority = 200
    observer.callback = observe
    root.add_child(observer)
    var player: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
    var worst := 0.0
    for speed in [0.5, 2.0]:
        player.speed_scale = speed
        for clip in ["walk", "run", "Idle01"]:
            max_gap = 0.0
            max_mesh_gap = 0.0
            samples = 0
            player.play(clip)
            for i in range(180):
                await process_frame
                model.position.z -= 0.06
                model.rotation.y += 0.003
            check(samples > 100, "Each native clip must exercise actual visible tail mist.")
            check(max_gap < 0.001 and max_mesh_gap < 0.001,
                "%s x%.1f: tail mist must follow the final rendered pose; history %.3fm, geometry %.3fm." % [clip, speed, max_gap, max_mesh_gap])
            worst = maxf(worst, maxf(max_gap, max_mesh_gap))
    check(bool(aura._trail_ribbons[0].material_override.get_shader_parameter("attached_head")),
        "The tail mist needs a visible, overlapping connection instead of a transparent cut at its origin.")
    observer.free()
    model.free()
    for voice in root.get_node("GameAudio").get_children():
        if voice is AudioStreamPlayer:
            voice.stream_paused = false
            voice.stop()
            voice.stream = null
    OS.delay_msec(80)
    for i in range(8): await process_frame
    print("WOLF MIST ATTACHMENT TESTS: %d checks, %d failures | maximum gap %.6fm" % [checks, failures, worst])
    quit(1 if failures else 0)