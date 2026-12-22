extends Node
## One cancellable hint per current wave. All clocks inherit the game's pause.
@export_range(1.5, 5.0) var sniff_duration := 2.8
@export_range(5.0, 10.0) var trail_length := 8.0
var sniffing := false
var elapsed := 0.0
var _wave := -1
var _target: Area3D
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
		return
	sniffing = false
	_player.set_tracking(false)
	_set_buttons(false)
	if not is_instance_valid(_target) or not _target.active or _wave != _game._wave_id:
		cancel()
		return
	var started := Time.get_ticks_usec()
	var points: PackedVector3Array = _game.world.get_scent_path(_player.position, _target.position, clampf(trail_length, 5.0, 10.0))
	if OS.is_debug_build():
		print("Scent hint: %d points, path build %.2f ms" % [points.size(), (Time.get_ticks_usec() - started) / 1000.0])
	if points.size() > 1:
		trail.show_path(points)
		_game.hud.show_scent_notice("Йди за золотавим слідом. Далі — шукай сама!")
	else:
		var close_by: bool = _player.position.distance_to(_target.position) < 3.0
		_game.hud.show_scent_notice("Шукана буква зовсім поруч!" if close_by else "Відійди на крок і спробуй понюхати ще.")

func _set_buttons(locked: bool) -> void:
	_game.get_node("MobileControls/JumpButton").disabled = locked
	_game.get_node("MobileControls/RunButton").disabled = locked

func cancel() -> void:
	sniffing = false
	elapsed = 0.0
	_wave = -1
	_target = null
	_player.set_tracking(false)
	_set_buttons(false)
	trail.clear()
