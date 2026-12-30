extends "res://scripts/characters/spectral_trails.gd"
## Shared spectral smoke: animated bone sources, per-companion colour and scale.
const MIST_SHADER = preload("res://assets/shaders/spirit_mist.gdshader")
const WISP_LAYERS := 2
const BODY_CARDS := 10
var _mist_sources: Array[Sprite3D] = []
var _mist_scale := 1.0
var _mist_camera: Camera3D
var _body_haze: MeshInstance3D
var _body_mesh: ArrayMesh
var _body_material: ShaderMaterial
var _mist_motion := 0.0
var _flow_direction := Vector3.ZERO
var _trail_update_pending := false
var _pending_trail_delta := 0.0

func _configure_mist(sparks: Array[Dictionary], size: float = 1.0) -> void:
    _mist_sources.clear()
    for item in sparks:
        _mist_sources.append(item.sprite)
    _mist_scale = size

func _setup_trails(skeleton: Skeleton3D, prefix: String,
        near_color: Vector3 = Vector3(0.30, 0.70, 1.0),
        far_color: Vector3 = Vector3(0.12, 0.38, 0.80),
        trail_shader: Shader = MIST_SHADER,
        bone_names: Array[String] = [], tip_offsets: Array[Vector3] = []) -> void:
    # Pose producers run first; commit the geometry after Skeleton3D's deferred
    # pose update has moved BoneAttachment3D to the same pose the skin will render.
    process_priority = 100
    super._setup_trails(skeleton, prefix, near_color, far_color, trail_shader, bone_names, tip_offsets)
    _body_mesh = ArrayMesh.new()
    _body_material = ShaderMaterial.new()
    _body_material.shader = MIST_SHADER
    _body_material.render_priority = 1
    _body_material.set_shader_parameter("body_haze", true)
    _body_material.set_shader_parameter("near_color", near_color)
    _body_material.set_shader_parameter("far_color", far_color)
    _body_haze = MeshInstance3D.new()
    _body_haze.name = prefix + "BodyMist"
    _body_haze.mesh = _body_mesh
    _body_haze.material_override = _body_material
    _body_haze.top_level = true
    _body_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_body_haze)

func _view_side(tangent: Vector3, at: Vector3) -> Vector3:
    var view := (_mist_camera.global_position - at).normalized() if _mist_camera != null else Vector3.UP
    var side := tangent.cross(view).normalized()
    if side.is_zero_approx():
        side = Vector3.RIGHT
    return side

func _build_trail() -> void:
    _mist_camera = get_viewport().get_camera_3d()
    for lane in range(TRAIL_LANES):
        var trail := _trails[lane]
        var span := _trail_span(lane)
        var ribbon := _trail_ribbons[lane]
        if trail.points.size() < 2 or span < TRAIL_MIN_SPAN:
            ribbon.visible = false
            continue
        var strength := minf(1.0, span / 0.6)
        var attached_head: bool = ribbon.material_override.get_shader_parameter("attached_head") == true
        var vertices := PackedVector3Array()
        var uv := PackedVector2Array()
        var colors := PackedColorArray()
        var indices := PackedInt32Array()
        var path := trail.points.duplicate()
        # Native tails can flick sharply during a stride. Smooth the visual path,
        # retaining the exact animated attachment and untouched retraction history.
        for i in range(1, TRAIL_POINTS - 1):
            path[i] = (trail.points[i - 1] + trail.points[i] * 2.0 + trail.points[i + 1]) * 0.25
        var sides := PackedVector3Array()
        var previous_side := Vector3.ZERO
        for i in range(TRAIL_POINTS):
            var tangent := (path[mini(i + 1, TRAIL_POINTS - 1)] - path[maxi(i - 1, 0)]).normalized()
            var side := _view_side(tangent, path[i])
            # Prevent a view-parallel tangent from flipping the strip inside out.
            if side.dot(previous_side) < 0.0:
                side = -side
            sides.append(side)
            previous_side = side
        for layer in range(WISP_LAYERS):
            for i in range(TRAIL_POINTS):
                var fraction := float(i) / float(TRAIL_POINTS - 1)
                var base := trail.last if i == TRAIL_POINTS - 1 else path[i]
                var side := sides[i]
                var attachment := 1.0 - smoothstep(0.70, 1.0, fraction)
                var angle := _clock * 1.15 + fraction * 9.0 + layer * 2.4 + lane
                var spread := sin(fraction * PI) * strength
                base += side * sin(angle) * (0.10 + layer * 0.065) * spread * _mist_scale
                base += Vector3.UP * (sin(angle * 0.8) * 0.07 + (1.0 - fraction) * 0.16) * attachment * strength * _mist_scale
                # Broad smoke behind the haunches, finer eddies from each ear.
                var width := lerpf(0.055, 0.40 if lane == 0 else 0.24, fraction)
                width *= (1.0 - layer * 0.17) * strength * _mist_scale
                if attached_head:
                    width *= lerpf(1.0, 0.20, smoothstep(0.85, 1.0, fraction))
                for sign_value in [-1.0, 1.0]:
                    vertices.append(base + side * width * sign_value)
                    uv.append(Vector2(fraction, (sign_value + 1.0) * 0.5))
                    colors.append(Color(1, 1, 1, 0.86 - layer * 0.20))
                if i > 0:
                    var offset := (layer * TRAIL_POINTS + i - 1) * 2
                    indices.append_array(PackedInt32Array([offset, offset + 1, offset + 2,
                        offset + 1, offset + 3, offset + 2]))
        _upload(_trail_meshes[lane], vertices, uv, colors, indices)
        ribbon.visible = true

func _upload(mesh: ArrayMesh, vertices: PackedVector3Array, uv: PackedVector2Array,
        colors: PackedColorArray, indices: PackedInt32Array) -> void:
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    mesh.clear_surfaces()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _build_body_haze() -> void:
    var camera := get_viewport().get_camera_3d()
    var right := camera.global_basis.x if camera != null else Vector3.RIGHT
    var up := camera.global_basis.y if camera != null else Vector3.UP
    var vertices := PackedVector3Array()
    var uv := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    # Distributed on the animated spine/chest, rather than a detached emitter cloud.
    for i in range(BODY_CARDS):
        var sprite: Sprite3D = _mist_sources[i % _mist_sources.size()]
        var angle := _clock * 0.45 + i * 2.399
        var center := sprite.global_position + (right * sin(angle) * 0.08 + up * cos(angle * 0.8) * 0.055) * _mist_scale
        center -= _flow_direction * float(i % 4) * 0.14 * _mist_motion * _mist_scale
        var radius := (0.30 + float(i % 3) * 0.035) * _mist_scale
        var opacity := 0.50 + 0.12 * sin(angle * 1.3)
        var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
        for corner in corners:
            vertices.append(center + (right * corner.x + up * corner.y) * radius)
            uv.append((corner + Vector2.ONE) * 0.5)
            colors.append(Color(1, 1, 1, opacity))
        var offset := i * 4
        indices.append_array(PackedInt32Array([offset, offset + 1, offset + 2,
            offset + 1, offset + 3, offset + 2]))
    _upload(_body_mesh, vertices, uv, colors, indices)
    _body_material.set_shader_parameter("phase", _clock)

func _update_trails(delta: float) -> void:
    if delta > 0.0 and _trails[0].initialized:
        var travel: Vector3 = (get_parent() as Node3D).global_position - _trails[0].body_last
        if travel.length() > 8.0:
            _mist_motion = 0.0
            _flow_direction = Vector3.ZERO
        else:
            var moving := clampf(travel.length() / delta / 2.5, 0.0, 1.0)
            var response := 1.0 - exp(-5.0 * delta)
            _mist_motion = lerpf(_mist_motion, moving, response)
            if travel.length() > delta * 0.12:
                _flow_direction = _flow_direction.lerp(travel.normalized(), response)
    super._update_trails(delta)
    _build_body_haze()

func _queue_trail_update(delta: float) -> void:
    if not _trails[0].initialized:
        _update_trails(0.0)
    _pending_trail_delta += delta
    if not _trail_update_pending:
        _trail_update_pending = true
        _flush_trail_update.call_deferred()

func _flush_trail_update() -> void:
    if not _trail_update_pending:
        return
    _trail_update_pending = false
    var delta := _pending_trail_delta
    _pending_trail_delta = 0.0
    if can_process():
        _update_trails(delta)
