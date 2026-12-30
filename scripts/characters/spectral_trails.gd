extends Node3D
## Shared, pause-safe spectral ribbons for translucent companions.
const TRAIL_POINTS := 32
const TRAIL_SAMPLE_STEP := 1.0 / 60.0
const TRAIL_RETRACT_RATE := 5.0
const TRAIL_REST_DELAY := 0.10
const TRAIL_MIN_SPAN := 0.035
const TRAIL_SHADER = preload("res://assets/shaders/spectral_trail.gdshader")
var _clock := 0.0
const TRAIL_LANES := 3
const TRAIL_BONES := ["tail", "ear_tip.L", "ear_tip.R"]
const TRAIL_OFFSETS := [0.0, -1.0, 1.0]

class TrailHistory:
	var points := PackedVector3Array()
	var last := Vector3.ZERO
	var initialized := false
	var body_last := Vector3.ZERO
	var sample_time := 0.0
	var idle_time := 0.0

var _trail_anchors: Array[BoneAttachment3D] = []
var _trail_origins: Array[Marker3D] = []
var _trails: Array[TrailHistory] = []
var _trail_ribbons: Array[MeshInstance3D] = []
var _trail_meshes: Array[ArrayMesh] = []

func _setup_trails(skeleton: Skeleton3D, prefix: String,
		near_color: Vector3 = Vector3(0.42, 0.72, 1.0),
		far_color: Vector3 = Vector3(0.58, 0.48, 0.92),
		trail_shader: Shader = TRAIL_SHADER,
		bone_names: Array[String] = [], tip_offsets: Array[Vector3] = []) -> void:
	for lane in range(TRAIL_LANES):
		var anchor := BoneAttachment3D.new()
		anchor.name = prefix + ["TailAnchor", "LeftEarAnchor", "RightEarAnchor"][lane]
		anchor.bone_name = TRAIL_BONES[lane] if bone_names.is_empty() else bone_names[lane]
		skeleton.add_child(anchor)
		var origin := Marker3D.new()
		origin.name = "TrailOrigin"
		anchor.add_child(origin)
		if not tip_offsets.is_empty():
			origin.position = tip_offsets[lane]
		elif lane > 0:
			# These rigs split each ear into two equal segments along local Y.
			# Attach near the tip, rather than the ear-tip bone's pivot midway up.
			var bone := skeleton.find_bone(anchor.bone_name)
			origin.position.y = skeleton.get_bone_rest(bone).origin.length() * 0.96
		_trail_anchors.append(anchor)
		_trail_origins.append(origin)
		_trails.append(TrailHistory.new())
		var mesh := ArrayMesh.new()
		var material := ShaderMaterial.new()
		material.shader = trail_shader
		# Draw after the transparent coat, while retaining terrain/obstacle depth tests.
		material.render_priority = 1
		material.set_shader_parameter("near_color", near_color)
		material.set_shader_parameter("far_color", far_color)
		material.set_shader_parameter("phase", 0.0)
		material.set_shader_parameter("lane", TRAIL_OFFSETS[lane])
		var ribbon := MeshInstance3D.new()
		ribbon.name = "%sTrail%d" % [prefix, lane]
		ribbon.mesh = mesh
		ribbon.material_override = material
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ribbon.top_level = true
		add_child(ribbon)
		_trail_meshes.append(mesh)
		_trail_ribbons.append(ribbon)

func _trail_span(lane: int = 0) -> float:
	var trail := _trails[lane]
	var span := 0.0
	for point in trail.points:
		span = maxf(span, point.distance_to(trail.last))
	return span


func _reset_trail(origin: Vector3, body_at: Vector3, lane: int = 0) -> void:
	var trail := _trails[lane]
	trail.points.resize(TRAIL_POINTS)
	for i in range(TRAIL_POINTS):
		trail.points[i] = origin
	trail.last = origin
	trail.body_last = body_at
	trail.sample_time = 0.0
	trail.idle_time = 0.0
	trail.initialized = true


func _advance_trail(delta: float, origin: Vector3, body_at: Vector3, lane: int = 0) -> void:
	var trail := _trails[lane]
	if not trail.initialized or body_at.distance_to(trail.body_last) > 8.0:
		_reset_trail(origin, body_at, lane)
		return
	if delta <= 0.0:
		return
	# Body travel distinguishes a run from idle ear/tail/breathing animation.
	var moving := body_at.distance_to(trail.body_last) > delta * 0.12
	trail.idle_time = 0.0 if moving else trail.idle_time + delta
	if trail.idle_time <= TRAIL_REST_DELAY:
		# Fixed-time samples keep the same length at 30, 60 and 120 FPS.
		var sample_at := TRAIL_SAMPLE_STEP - trail.sample_time
		while sample_at <= delta:
			trail.points.remove_at(0)
			trail.points.append(trail.last.lerp(origin, sample_at / delta))
			sample_at += TRAIL_SAMPLE_STEP
		trail.sample_time = fposmod(trail.sample_time + delta, TRAIL_SAMPLE_STEP)
	else:
		# Move the existing geometry into the animal, rather than fading it in place.
		var contraction := 1.0 - exp(-TRAIL_RETRACT_RATE * delta)
		for i in range(TRAIL_POINTS):
			trail.points[i] = trail.points[i].lerp(origin, contraction)
		trail.sample_time = 0.0
	trail.last = origin
	trail.body_last = body_at
	if trail.idle_time > TRAIL_REST_DELAY and _trail_span(lane) < TRAIL_MIN_SPAN:
		trail.points.fill(origin)


func _build_trail() -> void:
	for lane in range(TRAIL_LANES):
		var trail := _trails[lane]
		var span := _trail_span(lane)
		if trail.points.size() < 2 or span < TRAIL_MIN_SPAN:
			_trail_ribbons[lane].visible = false
			continue
		var strength := minf(1.0, span / 0.6)
		var ribbon := _trail_ribbons[lane]
		var mesh := _trail_meshes[lane]
		mesh.clear_surfaces()
		ribbon.visible = true
		var lane_value: float = TRAIL_OFFSETS[lane]
		var vertices := PackedVector3Array()
		var uv := PackedVector2Array()
		var indices := PackedInt32Array()
		for i in range(trail.points.size()):
			var fraction := float(i) / float(trail.points.size() - 1)
			var previous_index := maxi(i - 1, 0)
			var next_index := mini(i + 1, trail.points.size() - 1)
			var tangent := (trail.points[next_index] - trail.points[previous_index]).normalized()
			var side := Vector3.UP.cross(tangent).normalized()
			if side.is_zero_approx():
				side = Vector3.RIGHT
			var phase := _clock * 1.2 + fraction * 7.0 + lane_value * 1.7
			var attachment := 1.0 - smoothstep(0.75, 1.0, fraction)
			var sway := sin(phase) * (0.035 + fraction * 0.11)
			var width := lerpf(0.018, 0.16 - absf(lane_value) * 0.035, fraction)
			width *= (1.0 - 0.12 * sin(fraction * PI)) * strength
			var base_point := trail.last if i == TRAIL_POINTS - 1 else trail.points[i]
			base_point += side * (lane_value * 0.10 + sway) * strength * attachment
			base_point += Vector3.UP * sin(phase + lane_value) * (0.018 + fraction * 0.045) * strength * attachment
			for sign_value in [-1.0, 1.0]:
				vertices.append(base_point + side * width * sign_value)
				uv.append(Vector2(fraction, (sign_value + 1.0) * 0.5))
			if i > 0:
				var base := (i - 1) * 2
				indices.append_array(PackedInt32Array([base, base + 1, base + 2,
					base + 1, base + 3, base + 2]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _update_trails(delta: float) -> void:
	var body_at := (get_parent() as Node3D).global_position
	for lane in range(TRAIL_LANES):
		_trail_ribbons[lane].material_override.set_shader_parameter("phase", _clock)
		_advance_trail(delta, _trail_origins[lane].global_position, body_at, lane)
	_build_trail()
