extends SceneTree
## Render spectral and sun companions on dark, woodland and bright meadow backgrounds.
## godot --path . --fixed-fps 60 --script res://tools/previews/moon_rabbit_preview.gd
var _game: Node3D
var _camera: Camera3D
var _mode := "dark"
var _companion_id := "moon_rabbit"
var _focus_height := 0.55
var _camera_scale := 1.0

func _initialize() -> void: run.call_deferred()
func frames(count: int) -> void:
	for i in range(count):
		await physics_frame
		_camera.global_position = _game.player.global_position + Vector3(2.2, 1.6, 3.0) * _camera_scale
		_camera.look_at(_game.player.global_position + Vector3(0, _focus_height, 0.6))
	await process_frame

func capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/%s-%s-%s.png" % [_companion_id.replace("_", "-"), _mode, label])

func dark_stage() -> void:
	# Preview-only overrides: leave the actual locations and their lighting intact.
	var floor_material := ShaderMaterial.new()
	floor_material.shader = Shader.new()
	floor_material.shader.code = """shader_type spatial;
render_mode unshaded;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float cell = mod(floor(at.x * 2.0) + floor(at.z * 2.0), 2.0);
	ALBEDO = mix(vec3(0.014, 0.025, 0.045), vec3(0.045, 0.09, 0.12), cell);
}
"""
	_game.world.get_node("MeadowTerrain").material_override = floor_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("07101d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b1c5e8")
	environment.ambient_light_energy = 0.55
	_game.get_node("WorldEnvironment").environment = environment
	_game.get_node("DirectionalLight3D").light_energy = 0.65

func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	DirAccess.make_dir_recursive_absolute("res://.godot/verification")
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/moon-rabbit-preview.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	settings.set_option("voice_volume", 0.0)
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.reset_all()
	root.get_node("GameProgress").persist_enabled = false
	var companions: Array[String] = []
	for id in ["moon_rabbit", "moon_fawn", "golden_stag", "moon_wolf"]:
		if OS.get_cmdline_user_args().has(id): companions.append(id)
	if companions.is_empty(): companions.append("moon_rabbit")
	for id in companions:
		_companion_id = id
		_focus_height = 0.85 if id == "moon_wolf" else 1.0 if id == "golden_stag" else 0.75 if id == "moon_fawn" else 0.55
		_camera_scale = 1.30 if id == "moon_wolf" else 1.55 if id == "golden_stag" else 1.25 if id == "moon_fawn" else 1.0
		course.purchase_companion(id)
		course.select_companion(id)
		var selected_stages: Array[String] = []
		for stage in ["dark", "woodland", "meadow"]:
			if OS.get_cmdline_user_args().has("--" + stage): selected_stages.append(stage)
		for mode in ["dark", "woodland", "meadow"]:
			if not selected_stages.is_empty() and not selected_stages.has(mode): continue
			if OS.get_cmdline_user_args().has("--dark-only") and mode != "dark": continue
			_mode = mode
			course.profile.selected_location = "pine_woodland" if mode == "woodland" else "enchanted_meadow"
			if mode == "woodland" and not course.profile.owned_locations.has("pine_woodland"):
				course.profile.owned_locations.append("pine_woodland")
			_game = load("res://scenes/main.tscn").instantiate()
			_game.menu_preview = true
			var world = _game.get_node("World")
			world.generation_seed = 42
			if mode == "dark":
				world.hill_height = 0.0
				for parameter in ["tree_count", "bush_count", "rock_count", "grass_count", "flower_count"]:
					world.set(parameter, 0)
			root.add_child(_game)
			current_scene = _game
			_camera = Camera3D.new()
			_game.add_child(_camera)
			_camera.current = true
			_camera.fov = 50.0
			if mode == "dark": dark_stage()
			await frames(20)
			_game.player.controls_enabled = true
			Input.action_press("ui_up")
			await frames(80)
			await capture("running")
			# From the front, the ribbon lies behind the translucent body.
			_camera.global_position = _game.player.global_position + Vector3(2.2, 1.6, -3.0) * _camera_scale
			_camera.look_at(_game.player.global_position + Vector3(0, _focus_height, 0.6))
			await capture("front")
			await frames(1)
			Input.action_release("ui_up")
			await frames(6)
			await capture("stop-010")
			await frames(18)
			await capture("stop-040")
			await frames(24)
			await capture("stop-080")
			await frames(60)
			await capture("rest")
			_game.free()
			_game = null
			_camera = null
			current_scene = null
			for i in range(8): await process_frame
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	OS.delay_msec(80)
	for i in range(8): await process_frame
	print("COMPANION EFFECT PREVIEW: dark, woodland and meadow captures in .godot/verification")
	quit()
