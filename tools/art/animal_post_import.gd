@tool
extends EditorScenePostImport
## Apply the same lightweight animation import policy to the animal asset library.
func _post_import(scene: Node) -> Object:
	for node in scene.find_children("*", "AnimationPlayer", true, false):
		if node.has_animation("Idle"):
			node.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	var has_envelope := false
	for mesh in meshes:
		if mesh.name == "WolfShadowProxy": has_envelope = true
	if has_envelope:
		for mesh in meshes:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if mesh.name == "WolfShadowProxy" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene
