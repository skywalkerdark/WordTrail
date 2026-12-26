extends SceneTree
## Native UI comparison: renders the actual shop portraits without editing sources.
const CATALOG = preload("res://data/characters/companion_catalog.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	root.size = Vector2i(1440, 660)
	var panel := ColorRect.new()
	panel.color = Color("102d29")
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)
	var title := Label.new()
	title.text = "WordTrail · Кролик"
	title.position = Vector2(40, 20)
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color("ffdb8c"))
	panel.add_child(title)
	var names := ["Лисичка · оригінал", "Зайчик · без змін", "Кролик · Wild Rabbit"]
	var index := 0
	for id in ["fox", "bunny", "rabbit"]:
		var portrait := TextureRect.new()
		portrait.texture = load(CATALOG.portrait_path(id)) as Texture2D
		portrait.position = Vector2(30 + index * 470, 90)
		portrait.size = Vector2(440, 470)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		panel.add_child(portrait)
		var label := Label.new()
		label.text = names[index]
		label.position = Vector2(30 + index * 470, 580)
		label.size = Vector2(440, 40)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 25)
		label.add_theme_color_override("font_color", Color("ffdb8c") if id == "rabbit" else Color("d1e4d3"))
		panel.add_child(label)
		index += 1
	for i in range(10): await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/verification")
	root.get_texture().get_image().save_png("res://.godot/verification/rabbit-comparison.png")
	panel.free()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stream_paused = false
			voice.stop()
			voice.stream = null
	for i in range(8): await process_frame
	print("RABBIT COMPARISON: .godot/verification/rabbit-comparison.png")
	quit()