extends SceneTree
## Offline native render: bake the sky once, avoiding its complex shader on phones.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	root.size = Vector2i(2048,1024)
	root.content_scale_size = root.size
	var source := FileAccess.get_file_as_string("res://scripts/world/night_sky.gdshader")
	source = source.replace("shader_type sky;", "shader_type canvas_item;\nrender_mode unshaded;")
	source = source.replace("void sky() {", "void fragment() {\nvec2 SKY_COORDS = UV;\nfloat longitude = (UV.x-0.5)*6.2831853;\nfloat latitude = UV.y*3.14159265;\nvec3 EYEDIR = vec3(sin(longitude)*sin(latitude),cos(latitude),cos(longitude)*sin(latitude));\nvec3 sky_color;")
	source = source.replace("COLOR", "sky_color")
	var end := source.rfind("}")
	source = source.left(end)+"\nCOLOR = vec4(pow(max(sky_color,vec3(0.0)),vec3(1.0/2.2)),1.0);\n}"
	var shader := Shader.new()
	shader.code = source
	var material := ShaderMaterial.new()
	material.shader = shader
	var canvas := ColorRect.new()
	canvas.size = Vector2(root.size)
	canvas.material = material
	root.add_child(canvas)
	for i in range(8): await process_frame
	await RenderingServer.frame_post_draw
	var panorama := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://assets/textures/night_forest")
	var error := panorama.save_png("res://assets/textures/night_forest/moonlit_sky.png")
	print("NIGHT SKY BAKE=",error," size=",panorama.get_size())
	canvas.free()
	material = null
	shader = null
	panorama = null
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	for i in range(3): await process_frame
	quit(error)
