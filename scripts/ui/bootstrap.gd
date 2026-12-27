extends Node
## Paint a lightweight loading screen before opening the full procedural backdrop.
func _ready() -> void:
	SceneLoader.failed.connect(_on_failed)
	start.call_deferred()

func start() -> void:
	SceneLoader.change_scene("res://scenes/main_menu.tscn", "Відкриваємо WordTrail…")

func _on_failed(error: int) -> void:
	push_error("Could not open WordTrail: " + error_string(error))
