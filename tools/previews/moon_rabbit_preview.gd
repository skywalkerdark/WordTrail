extends SceneTree
## Render the actual moon rabbit in a dark contrast stage and on the woodland floor.
## godot --path . --fixed-fps 60 --script res://tools/previews/moon_rabbit_preview.gd
var _game: Node3D
var _camera: Camera3D
var _mode := "dark"

func _initialize() -> void: run.call_deferred()
func frames(count: int) -> void:
	for i in range(count):
		await physics_frame
		_camera.global_position = _game.player.global_position + Vector3(2.2, 1.6, 3.0)
		_camera.look_at(_game.player.global_position + Vector3(0, 0.55, 0.6))
	await process_frame

func capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/moon-rabbit-%s-%s.png" % [_mode, label])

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
	var course = root.get_node("CourseProgress")
	course.persist_enabled = false
	course.reset_all()
	course.purchase_companion("moon_rabbit")
	root.get_node("GameProgress").persist_enabled = false
	for mode in ["dark", "woodland"]:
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
		_camera.global_position = _game.player.global_position + Vector3(2.2, 1.6, -3.0)
		_camera.look_at(_game.player.global_position + Vector3(0, 0.55, 0.6))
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
			voice.stop()
			voice.stream = null
	for i in range(8): await process_frame
	print("MOON RABBIT PREVIEW: dark and woodland run/stop/rest captures in .godot/verification")
	quit()
