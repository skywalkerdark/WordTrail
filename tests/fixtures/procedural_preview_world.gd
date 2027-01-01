extends "res://scripts/world/world_generator.gd"
## Physics/animation fixtures honor their terrain and density settings.
## Production menu tests separately exercise the baked scenery path.
func load_menu_preview_async() -> void:
	generate()
