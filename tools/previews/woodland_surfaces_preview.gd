extends SceneTree
## Close views use the same baked geometry and materials as the game, both LODs.
const ASSETS = preload("res://scripts/world/woodland_assets.gd")
const BIOME = preload("res://scripts/world/woodland_biome.gd")
func _initialize() -> void: run.call_deferred()
func stage(kind: String, variant: int, detail: int) -> SubViewport:
 var viewport := SubViewport.new()
 viewport.size = Vector2i(264, 300)
 viewport.own_world_3d = true
 var root3d := Node3D.new()
 viewport.add_child(root3d)
 var environment := WorldEnvironment.new()
 environment.environment = Environment.new()
 environment.environment.background_mode = Environment.BG_COLOR
 environment.environment.background_color = Color("526d64")
 environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 environment.environment.ambient_light_color = Color("d8e3dc")
 environment.environment.ambient_light_energy = 0.5
 root3d.add_child(environment)
 var sun := DirectionalLight3D.new()
 sun.rotation_degrees = Vector3(-48, -32, 0)
 sun.light_color = Color("fff0d5")
 root3d.add_child(sun)
 var mesh := MeshInstance3D.new()
 var transform := Transform3D(Basis(Vector3.UP, 0.35), Vector3.ZERO)
 if kind == "rocks": transform.basis = transform.basis.scaled(Vector3(1, 0.65, 1))
 mesh.mesh = BIOME._bake_parts([{"kind": kind, "variant": variant, "transform": transform}], detail, {})
 var material: Material
 if detail == 0:
  material = StandardMaterial3D.new()
  material.vertex_color_use_as_albedo = true
  material.roughness = 0.95
 else:
  material = ShaderMaterial.new()
  material.shader = BIOME.FAR_FOLIAGE_SHADER
  material.set_shader_parameter("sway", 0.0)
 mesh.material_override = material
 root3d.add_child(mesh)
 var camera := Camera3D.new()
 root3d.add_child(camera)
 var target := Vector3(0, 1.4, 0) if kind == "trunks" else Vector3(0, 0.3, 0)
 var offset := Vector3(1.3, 0.2, 2.1) if kind == "trunks" else Vector3(1.3, 1.45, 1.65)
 camera.look_at_from_position(target + offset, target)
 camera.fov = 50
 camera.current = true
 return viewport
func run() -> void:
 root.size = Vector2i(1400, 780)
 root.content_scale_size = root.size
 var settings = root.get_node("GameSettings")
 settings.storage_path = "res://.godot/verification/woodland-surfaces/preview.cfg"
 settings.set_option("sound_volume", 0.0)
 settings.set_option("music_volume", 0.0)
 var panel := VBoxContainer.new()
 root.add_child(panel)
 panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var title := Label.new()
 title.text = "WordTrail · Bark and stone surfaces · near / distant"
 title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 title.add_theme_font_size_override("font_size", 25)
 panel.add_child(title)
 var center := CenterContainer.new()
 panel.add_child(center)
 var grid := GridContainer.new()
 grid.columns = 5
 grid.add_theme_constant_override("h_separation", 12)
 center.add_child(grid)
 for detail in [0, 1]:
  for item in [["trunks", 2, "Береза"], ["trunks", 0, "Сосна"], ["rocks", 0, "Сірий камінь"], ["rocks", 1, "Мох"], ["rocks", 2, "Світлий камінь"]]:
   var column := VBoxContainer.new()
   grid.add_child(column)
   var viewport := stage(item[0], item[1], detail)
   column.add_child(viewport)
   var picture := TextureRect.new()
   picture.texture = viewport.get_texture()
   picture.custom_minimum_size = Vector2(264, 300)
   picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
   column.add_child(picture)
   var label := Label.new()
   label.text = item[2] + (" · близько" if detail == 0 else " · LOD")
   label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
   label.add_theme_font_size_override("font_size", 19)
   column.add_child(label)
 for i in range(15): await physics_frame
 await RenderingServer.frame_post_draw
 DirAccess.make_dir_recursive_absolute("res://.godot/verification/woodland-surfaces")
 root.get_texture().get_image().save_png("res://.godot/verification/woodland-surfaces/closeups.png")
 panel.free()
 for voice in root.get_node("GameAudio").get_children():
  if voice is AudioStreamPlayer:
   voice.stream_paused = false
   voice.stop()
   voice.stream = null
 for i in range(4): await physics_frame
 print("WOODLAND SURFACES PREVIEW COMPLETE")
 quit()
