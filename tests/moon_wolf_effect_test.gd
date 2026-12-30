extends "res://tests/moon_rabbit_effect_test.gd"
## Same visibility, retraction, pause and teleport coverage on the native wolf rig.
func subject_id() -> String: return "moon_wolf"
func aura_name() -> String: return "MoonWolfAura"
func attachment_bones() -> Array[String]: return ["tail_05_036", "ear_02_L_021", "ear_02_R_023"]
func ear_motion_axis() -> Vector3: return Vector3.FORWARD
