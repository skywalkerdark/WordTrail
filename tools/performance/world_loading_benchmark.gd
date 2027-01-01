extends Node
## Isolated loading measurements; never reads or writes a player's profile.
class ProfileWorld:
	extends "res://scripts/world/world_generator.gd"
	var phases := {}
	func measure(label: String, started: int) -> void:
		phases[label] = snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.01)
	func _create_terrain() -> void:
		var started := Time.get_ticks_usec()
		await super._create_terrain()
		measure("terrain_ms", started)
	func _flush_batches() -> void:
		var started := Time.get_ticks_usec()
		await super._flush_batches()
		measure("geometry_ms", started)
	func _bake_tree_shadows() -> void:
		var started := Time.get_ticks_usec()
		await super._bake_tree_shadows()
		measure("shadows_ms", started)
	func _build_walkable_points() -> void:
		var started := Time.get_ticks_usec()
		await super._build_walkable_points()
		measure("walkable_ms", started)

func _ready() -> void: run.call_deferred()
func run() -> void:
	GameProgress.persist_enabled = false
	CourseProgress.persist_enabled = false
	GameSettings.sound_volume = 0.0
	GameSettings.music_volume = 0.0
	print("WORLD_LOADING_DEVICE ", OS.get_model_name())
	for id in ["enchanted_meadow", "pine_woodland", "tropical_forest", "night_forest", "enchanted_meadow"]:
		var world := ProfileWorld.new()
		world.apply_location(id)
		world.generation_seed = 42
		world.simple_tree_shadows = true
		world.visible = false
		add_child(world)
		var started := Time.get_ticks_usec()
		await world.generate_async()
		var result := world.phases.duplicate()
		result["total_ms"] = snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.01)
		result["location"] = id
		result["counts"] = world.placed_counts
		result["slices"] = world.generation_stats
		print("WORLD_LOADING_RESULT ", JSON.stringify(result))
		world.free()
		await get_tree().process_frame
	print("WORLD_LOADING_COMPLETE")
	get_tree().quit()
