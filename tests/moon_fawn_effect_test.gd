extends "res://tests/moon_rabbit_effect_test.gd"
## The same frame-rate, stop, idle and teleport coverage for the violet fawn.
func subject_id() -> String: return "moon_fawn"
func aura_name() -> String: return "MoonSparkles"
func check_effect_colors(aura: Node3D) -> void:
	for ribbon in aura._trail_ribbons:
		var near_color: Vector3 = ribbon.material_override.get_shader_parameter("near_color")
		var far_color: Vector3 = ribbon.material_override.get_shader_parameter("far_color")
		check(near_color.z > near_color.x and near_color.x > near_color.y
			and far_color.z > far_color.x and far_color.x > far_color.y,
			"The fawn's spectral ribbons must be violet at both ends.")
