extends Node
const CONTENT_BANK = preload("res://data/words/course_bank.gd")
const COMPANIONS = preload("res://data/characters/companion_catalog.gd")
## One cancellable hint per current wave. All clocks inherit the game's pause.
## Initial thinking time for each new letter; errors do not restart the wait.
@export_range(0.0, 60.0, 1.0) var search_delay := 20.0
@export_range(4.0, 12.0) var sniff_duration := 10.0
@export_range(0.45, 1.5) var circle_radius := 0.9
@export_range(0.1, 0.95, 0.05) var path_fraction := 0.8
var sniffing := false
var elapsed := 0.0
var _wave := -1
var _target: Area3D
var _circle := PackedVector3Array()
var _start_yaw := 0.0
var _circle_direction := 1.0
var full_route_length := 0.0
var _path_task := -1
var _path_job: RefCounted
var _retired_tasks: Array[Dictionary] = []
@onready var _game = get_parent()
@onready var _player = _game.get_node("Fox")
@onready var trail = $ScentTrail

func _ready() -> void:
	if not CONTENT_BANK.service().active.is_empty():
		search_delay = float(CONTENT_BANK.service().active.course.rules.hint_delay_seconds)
		sniff_duration = float(CONTENT_BANK.service().active.course.rules.sniff_seconds)


func wait_seconds() -> float:
	var remaining: float = search_delay - _game.lesson.letter_search_elapsed
	return remaining if remaining > 0.000001 else 0.0


func can_request() -> bool:
	return not _game.lesson.is_bonus() and not _game.menu_preview and wait_seconds() <= 0.0 and not sniffing and _path_task < 0 and not get_tree().paused and _player.controls_enabled and _player.is_on_floor() and not _game._rebuilding_wave and _game.lesson.state == _game.RULES.State.PLAYING and _game.lesson.search_active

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
	full_route_length = 0.0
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
	GameAudio.play_sniff()
	_game.hud.show_scent_notice("%s шукає запах…" % COMPANIONS.entry(_player.character_id).name)
	return true

func _physics_process(delta: float) -> void:
	_drain_retired_tasks()
	if _game.menu_preview or _game.lesson.is_bonus():
		return
	if _wave >= 0 and (_wave != _game._wave_id or _game.lesson.state != _game.RULES.State.PLAYING):
		cancel()
	if not sniffing:
		_take_path_if_ready()
		return
	elapsed += delta
	if elapsed >= sniff_duration * 0.84 and _path_task < 0:
		_start_path()
	if elapsed < sniff_duration:
		_update_circle()
		return
	GameAudio.stop_sniff()
	sniffing = false
	_player.set_tracking(false)
	_set_buttons(false)
	if not is_instance_valid(_target) or not _target.active or _wave != _game._wave_id:
		cancel()
		return
	_take_path_if_ready()

func _start_path() -> void:
	var others := PackedVector3Array()
	for pickup in _game.get_node("Letters").get_children():
		if pickup.active and pickup != _target:
			others.append(pickup.global_position)
	var started := Time.get_ticks_usec()
	_path_job = _game.world.create_scent_job(_player.position, _target.position, others, path_fraction, trail.trail_width)
	_path_task = WorkerThreadPool.add_task(_path_job.compute)
	if OS.is_debug_build():
		print("Scent snapshot: %.2f ms on main thread" % [(Time.get_ticks_usec() - started) / 1000.0])

func _take_path_if_ready() -> void:
	if _path_task < 0 or sniffing or not WorkerThreadPool.is_task_completed(_path_task):
		return
	WorkerThreadPool.wait_for_task_completion(_path_task)
	var job = _path_job
	_path_task = -1
	_path_job = null
	if not is_instance_valid(_target) or not _target.active or _wave != _game._wave_id:
		return
	var points: PackedVector3Array = job.points
	full_route_length = job.total_length
	if OS.is_debug_build():
		print("Scent hint: %d points, worker %.2f ms, full route %.2f m, visible %.0f%%" % [points.size(), job.build_usec / 1000.0, full_route_length, path_fraction * 100.0])
	if points.size() > 1:
		trail.show_path(points, _player.walk_speed)
		_game.hud.show_scent_notice("Йди за золотавим слідом. Далі — шукай сама!")
	else:
		var close_by: bool = _player.position.distance_to(_target.position) < 3.0
		_game.hud.show_scent_notice(("Шукане слово зовсім поруч!" if _game.lesson.is_bonus() else "Шукана буква зовсім поруч!") if close_by else "Відійди на крок і спробуй понюхати ще.")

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
	if _path_task >= 0:
		_retired_tasks.append({"id": _path_task, "job": _path_job})
		_path_task = -1
		_path_job = null
	full_route_length = 0.0
	GameAudio.stop_sniff()
	sniffing = false
	elapsed = 0.0
	_wave = -1
	_target = null
	_circle.clear()
	_player.set_tracking(false)
	_set_buttons(false)
	trail.clear()

func _drain_retired_tasks() -> void:
	for i in range(_retired_tasks.size() - 1, -1, -1):
		var id: int = _retired_tasks[i].id
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_retired_tasks.remove_at(i)

func _exit_tree() -> void:
	# Only scene teardown can wait for unfinished work; gameplay never does.
	if _path_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_path_task)
	for task in _retired_tasks:
		WorkerThreadPool.wait_for_task_completion(task.id)
	_retired_tasks.clear()
	_path_job = null
