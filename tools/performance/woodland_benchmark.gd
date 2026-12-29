extends Node
## Dedicated Android package: exercises the real scene without touching player saves.
@export var location_id := "pine_woodland"
var game: Node3D
var camera: Camera3D
var elapsed := 0.0
var sampling := false
var samples: Array[float] = []
var draws: Array[float] = []
var primitives: Array[float] = []
var last_tick := 0
var walking := false

func _ready() -> void:
 run.call_deferred()

func run() -> void:
 GameProgress.persist_enabled = false
 CourseProgress.persist_enabled = false
 CourseProgress.profile = CourseProgress._empty_profile()
 CourseProgress.profile.owned_locations.append(location_id)
 CourseProgress.profile.selected_location = location_id
 GameSettings.sound_volume = 0.0
 GameSettings.music_volume = 0.0
 print("WOODLAND_BENCH location=",location_id," device=", OS.get_model_name(), " gpu=", RenderingServer.get_video_adapter_name(), " viewport=", get_viewport().size)
 for quality in [1, 0]:
  GameSettings.graphics_quality = quality
  CourseProgress.start_level(0, 0)
  game = load("res://scenes/main.tscn").instantiate()
  game.get_node("World").generation_seed = 42
  add_child(game)
  await game.wait_for_loading()
  # Let the actual game camera submit its first frame before the orbit camera.
  await RenderingServer.frame_post_draw
  await get_tree().process_frame
  # Full lesson, letters, HUD, player physics and animation remain active.
  camera = Camera3D.new()
  game.add_child(camera)
  camera.current = true
  camera.fov = 65.0
  elapsed = 0.0
  sampling = false
  await get_tree().create_timer(6.0).timeout
  samples.clear(); draws.clear(); primitives.clear()
  elapsed = 0.0
  last_tick = Time.get_ticks_usec()
  sampling = true
  await get_tree().create_timer(24.0).timeout
  sampling = false
  samples.sort()
  var total := 0.0
  var over50 := 0
  var over100 := 0
  for ms in samples:
   total += ms
   if ms > 50.0: over50 += 1
   if ms > 100.0: over100 += 1
  var result := {"location":location_id,"quality": quality, "frames": samples.size(), "fps": samples.size() * 1000.0 / total,
   "median_ms": samples[samples.size() / 2], "p95_ms": samples[int(samples.size() * 0.95)],
   "over50": over50, "over100": over100, "draw_calls": average(draws), "primitives": average(primitives),
   "counts": game.world.placed_counts}
  print("WOODLAND_BENCH_RESULT ", JSON.stringify(result))
  var file := FileAccess.open("user://woodland-benchmark-%d.json" % quality, FileAccess.WRITE)
  file.store_string(JSON.stringify(result, "  "))
  file.close()
  if quality == 0:
   camera.current = false
   game.player.spring_arm.get_node("Camera3D").current = true
   walking = true
   Input.action_press("ui_up")
   Input.action_press("ui_right", 0.25)
   await get_tree().create_timer(4.0).timeout
   samples.clear()
   last_tick = Time.get_ticks_usec()
   sampling = true
   await get_tree().create_timer(16.0).timeout
   sampling = false
   Input.action_release("ui_up")
   Input.action_release("ui_right")
   walking = false
   total = 0.0
   for ms in samples: total += ms
   samples.sort()
   print("WOODLAND_WALK_RESULT ", JSON.stringify({"fps": samples.size() * 1000.0 / total, "median_ms": samples[samples.size() / 2], "p95_ms": samples[int(samples.size() * 0.95)], "position": str(game.player.position)}))
  if quality == 0:
   # A control with the whole forest hidden separates world cost from HUD/player.
   game.world.visible = false
   samples.clear()
   last_tick = Time.get_ticks_usec()
   sampling = true
   await get_tree().create_timer(8.0).timeout
   sampling = false
   total = 0.0
   for ms in samples: total += ms
   print("WOODLAND_CONTROL_RESULT ", JSON.stringify({"fps": samples.size() * 1000.0 / total}))
  game.queue_free()
  game = null
  await get_tree().process_frame
 print("WOODLAND_BENCH_COMPLETE")
 get_tree().quit()

func average(values: Array[float]) -> float:
 var total := 0.0
 for value in values: total += value
 return total / maxi(1, values.size())

func _process(delta: float) -> void:
 if not is_instance_valid(game) or not is_instance_valid(camera): return
 elapsed += delta
 # Repeated deterministic near-ground sweep exposes all tree types and grass.
 var angle := elapsed * TAU / 24.0
 var at := Vector3(sin(angle) * 16, 0, cos(angle) * 16)
 at.y = game.world.get_height_at(at.x, at.z) + 3.2
 if not walking:
  var focus := Vector3(0,1.3,0)
  if location_id == "tropical_forest":
   at.x += game.world.RIVER.center_x(game.world,at.z)-7.0
   at.y = game.world.get_height_at(at.x,at.z)+3.2
   focus.x = game.world.RIVER.center_x(game.world,0.0)
  camera.position = at
  camera.look_at(focus)
 if sampling:
  var now := Time.get_ticks_usec()
  samples.append((now - last_tick) / 1000.0)
  last_tick = now
  draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
  primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
