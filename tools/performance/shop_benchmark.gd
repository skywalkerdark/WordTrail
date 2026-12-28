extends Node
## Isolated Android benchmark. Real shop, same scene and scrolling in both modes.
var menu: Node3D
var sampling := false
var samples: Array[float] = []
var draws: Array[float] = []
var primitives: Array[float] = []
var last_tick := 0
var elapsed := 0.0
func _ready() -> void: run.call_deferred()
func run() -> void:
	CourseProgress.persist_enabled = false
	GameProgress.persist_enabled = false
	CourseProgress.profile = CourseProgress._empty_profile()
	CourseProgress.profile.owned_companions = CourseProgress.COMPANIONS.AVAILABLE_IDS.duplicate()
	CourseProgress.profile.selected_companion = "golden_stag"
	CourseProgress.profile.owned_locations.append("pine_woodland")
	CourseProgress.profile.selected_location = "pine_woodland"
	GameSettings.sound_volume = 0.0
	GameSettings.music_volume = 0.0
	print("SHOP_BENCH device=",OS.get_model_name()," gpu=",RenderingServer.get_video_adapter_name())
	menu = load("res://scenes/main_menu.tscn").instantiate()
	menu.get_node("Backdrop/World").generation_seed = 42
	add_child(menu)
	await get_tree().create_timer(3.0).timeout
	menu._shop_button.pressed.emit()
	for mode in ["background_3d","static_portraits"]:
		if mode == "background_3d":
			menu._shop_backdrop_suspended = false
			get_viewport().disable_3d = false
			menu.get_node("Backdrop").process_mode = Node.PROCESS_MODE_INHERIT
		else:
			menu._sync_shop_backdrop()
		await get_tree().create_timer(3.0).timeout
		samples.clear()
		draws.clear()
		primitives.clear()
		elapsed = 0.0
		last_tick = Time.get_ticks_usec()
		sampling = true
		await get_tree().create_timer(12.0).timeout
		sampling = false
		samples.sort()
		var total := 0.0
		for ms in samples: total += ms
		var result := {"mode":mode,"frames":samples.size(),"fps":samples.size()*1000.0/total,
			"median_ms":samples[samples.size()/2],"p95_ms":samples[int(samples.size()*0.95)],
			"draw_calls":average(draws),"primitives":average(primitives),"disable_3d":get_viewport().disable_3d}
		print("SHOP_BENCH_RESULT ",JSON.stringify(result))
		var file := FileAccess.open("user://shop-benchmark-"+mode+".json",FileAccess.WRITE)
		file.store_string(JSON.stringify(result,"  "))
		file.close()
	print("SHOP_BENCH_COMPLETE")
	get_tree().quit()
func average(values: Array[float]) -> float:
	var total := 0.0
	for value in values: total += value
	return total/maxi(1,values.size())
func _process(delta: float) -> void:
	if not sampling: return
	elapsed += delta
	var scroll: ScrollContainer = menu._shop_menu._scroll
	var limit := maxf(0.0,scroll.get_v_scroll_bar().max_value-scroll.get_v_scroll_bar().page)
	scroll.scroll_vertical = roundi((0.5-0.5*cos(elapsed*TAU/4.0))*limit)
	var now := Time.get_ticks_usec()
	samples.append((now-last_tick)/1000.0)
	last_tick = now
	draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
