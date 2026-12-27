extends "res://tools/previews/woodland_variants_preview.gd"
## All solid bushes at minimum in-game scale, next to maximum-scale walk-through grass.
var preview_detail := 0
func preview(kind: String, variant: int) -> SubViewport:
	var viewport := super.preview(kind, variant)
	var stage := viewport.get_child(0)
	for child in stage.get_children():
		if child is MeshInstance3D and not child.mesh is PlaneMesh:
			child.mesh = ASSETS.mesh("bushes", variant, preview_detail)
			child.scale = Vector3.ONE * 0.65
		elif child is Camera3D:
			child.position = Vector3(2.5, 2.1, 4.0)
			child.look_at_from_position(child.position, Vector3(0, 0.7, 0))
			child.fov = 40
	for i in range(4):
		var grass := MeshInstance3D.new()
		grass.mesh = ASSETS.mesh("grass", i, preview_detail)
		grass.material_override = BIOME.foliage_material(0)
		grass.scale = Vector3.ONE * 1.25
		grass.position = Vector3(-0.95 if i % 2 == 0 else 0.95, 0, -0.45 if i < 2 else 0.45)
		stage.add_child(grass)
	return viewport
func run() -> void:
	root.size = Vector2i(1400, 720)
	root.content_scale_size = root.size
	var settings = root.get_node("GameSettings")
	settings.storage_path = "res://.godot/verification/woodland-variants/bush-preview.cfg"
	settings.set_option("music_volume", 0.0)
	settings.set_option("sound_volume", 0.0)
	var sheet := VBoxContainer.new()
	root.add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for detail in range(2):
		preview_detail = detail
		var heading := Label.new()
		heading.text = "Minimum bush vs maximum grass / %s" % ("near" if detail == 0 else "far")
		heading.add_theme_font_size_override("font_size", 25)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sheet.add_child(heading)
		var grid := HBoxContainer.new()
		grid.alignment = BoxContainer.ALIGNMENT_CENTER
		grid.add_theme_constant_override("separation", 12)
		sheet.add_child(grid)
		for variant in range(5):
			var column := VBoxContainer.new()
			grid.add_child(column)
			var viewport := preview("bushes", variant)
			column.add_child(viewport)
			var picture := TextureRect.new()
			picture.texture = viewport.get_texture()
			picture.custom_minimum_size = Vector2(264, 250)
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			column.add_child(picture)
			var caption := Label.new()
			caption.text = CATALOG.WOODLAND_VARIANTS.bushes[variant]
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			caption.add_theme_font_size_override("font_size", 22)
			column.add_child(caption)
	await frames(12)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/verification/woodland-variants/bush-clearance.png")
	sheet.free()
	for voice in root.get_node("GameAudio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
			voice.stream = null
	await frames()
	print("WOODLAND BUSH PREVIEW COMPLETE")
	quit()
