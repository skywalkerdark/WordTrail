extends Node
## One cancellable hint per current wave. All clocks inherit the game's pause.
@export_range(4.0, 12.0) var sniff_duration := 7.2
@export_range(0.45, 1.5) var circle_radius := 0.9
@export_range(5.0, 15.0) var trail_length := 15.0
var sniffing := false
var elapsed := 0.0
var _wave := -1
var _target: Area3D
var _circle := PackedVector3Array()
var _start_yaw := 0.0
var _circle_direction := 1.0
@onready var _game = get_parent()
@onready var _player = _game.get_node("Fox")
@onready var trail = $ScentTrail

func can_request() -> bool:
	return not _game.menu_preview and not sniffing and not get_tree().paused and _player.controls_enabled and _player.is_on_floor() and not _game._rebuilding_wave and _game.lesson.state == _game.RULES.State.PLAYING and _game.lesson.search_active

func request_hint() -> bool:
	if not can_request():
		return false
	_target = null
	for pickup in _game.get_node("Letters").get_children():
		if pickup.active and pickup.glyph == _game.lesson.expected_letter():
			_target = pickup
			break
	if _target == null:
		return false
	_wave = _game._wave_id
	elapsed = 0.0
	sniffing = true
	trail.clear()
	_start_yaw = _player.global_rotation.y
	var letters := PackedVector3Array()
	for pickup in _game.get_node("Letters").get_children():
		if pickup.active:
			letters.append(pickup.global_position)
	var started := Time.get_ticks_usec()
	_circle = _game.world.get_sniff_circle(_player.global_position, _start_yaw, circle_radius, letters)
	if OS.is_debug_build():
		print("Scent circle: %d points, build %.2f ms" % [_circle.size(), (Time.get_ticks_usec() - started) / 1000.0])
	if not _circle.is_empty():
		var right := Vector3.RIGHT.rotated(Vector3.UP, _start_yaw)
		_circle_direction = 1.0 if (_circle[_circle.size() / 2] - _circle[0]).dot(right) > 0.0 else -1.0
	_player.set_tracking(true, sniff_duration)
	_set_buttons(true)
	_game.hud.show_scent_notice("Лисичка шукає запах…")
	return true

func _physics_process(delta: float) -> void:
	if _game.menu_preview:
		return
	if _wave >= 0 and (_wave != _game._wave_id or _game.lesson.state != _game.RULES.State.PLAYING):
		cancel()
	if not sniffing:
		return
	elapsed += delta
	if elapsed < sniff_duration:
		_update_circle()
		return
	sniffing = false
	_player.set_tracking(false)
	_set_buttons(false)
	if not is_instance_valid(_target) or not _target.active or _wave != _game._wave_id:
		cancel()
		return
	var started := Time.get_ticks_usec()
	var points: PackedVector3Array = _game.world.get_scent_path(_player.position, _target.position, clampf(trail_length, 5.0, 15.0))
	if OS.is_debug_build():
		print("Scent hint: %d points, path build %.2f ms" % [points.size(), (Time.get_ticks_usec() - started) / 1000.0])
	if points.size() > 1:
		trail.show_path(points)
		_game.hud.show_scent_notice("Йди за золотавим слідом. Далі — шукай сама!")
	else:
		var close_by: bool = _player.position.distance_to(_target.position) < 3.0
		_game.hud.show_scent_notice("Шукана буква зовсім поруч!" if close_by else "Відійди на крок і спробуй понюхати ще.")

func _update_circle() -> void:
	if _circle.is_empty():
		return
	# Lower the nose first; ease into a full loop, then stop to sniff the air.
	var progress := smoothstep(0.10, 0.80, elapsed / sniff_duration)
	var index := progress * (_circle.size() - 1)
	var lower := mini(int(index), _circle.size() - 2)
	var destination := _circle[lower].lerp(_circle[lower + 1], index - lower)
	if Vector2(destination.x - _player.global_position.x, destination.z - _player.global_position.z).length() > 0.45:
		# An unexpected collision cancels locomotion without a teleport or retry loop.
		_circle.clear()
		_player.set_tracking_target(_player.global_position, _player.global_rotation.y)
		return
	_player.set_tracking_target(destination, _start_yaw - _circle_direction * progress * TAU)

func _set_buttons(locked: bool) -> void:
	_game.get_node("MobileControls/JumpButton").disabled = locked
	_game.get_node("MobileControls/RunButton").disabled = locked

func cancel() -> void:
	sniffing = false
	elapsed = 0.0
	_wave = -1
	_target = null
	_circle.clear()
	_player.set_tracking(false)
	_set_buttons(false)
	trail.clear()
