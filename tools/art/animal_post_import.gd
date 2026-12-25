@tool
extends EditorScenePostImport
## Apply the same lightweight animation import policy to the animal asset library.
func _post_import(scene: Node) -> Object:
	for node in scene.find_children("*", "AnimationPlayer", true, false):
		if node.has_animation("Idle"):
			node.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
	return scene
