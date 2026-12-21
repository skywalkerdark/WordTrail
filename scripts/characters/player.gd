extends CharacterBody3D

signal running_mode_changed(is_running: bool)

const JUMP_VELOCITY = 4.5
const GRAVITY = 9.8
const ROTATION_SPEED = 2.5
const CAMERA_SENSITIVITY = 0.005
const CAMERA_MIN_ANGLE = -60.0
const CAMERA_MAX_ANGLE = 20.0

@export_group("Movement")
@export var walk_speed := 2.0
@export var run_speed := 4.0
## The selected movement mode; new games start with running enabled.
@export var running_enabled := true
@export var acceleration := 9.0
@export var deceleration := 13.0
@export_range(0.0, 0.2) var jump_anticipation := 0.09

var camera_dragging = false
var controls_enabled := true
var camera_home_rotation = Vector3.ZERO
var camera_returning = false
var _jump_charge := 0.0
var _charging_jump := false

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var joystick = $"../MobileControls/Joystick"
@onready var animation_player: AnimationPlayer = $"bake3d-fox-animated/AnimationPlayer"
@onready var fox_animator = $FoxAnimator

func _ready():
	camera_home_rotation = spring_arm.rotation
	floor_snap_length = 0.5


func _physics_process(delta):
	var was_grounded := is_on_floor()
	var previous_position := global_position
	var previous_yaw := rotation.y
	if not controls_enabled:
		_charging_jump = false
		_jump_charge = 0.0
	# Гравитация
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	# Прыжок
	if controls_enabled and Input.is_action_just_pressed("ui_accept") and was_grounded and not _charging_jump:
		_charging_jump = true
		_jump_charge = jump_anticipation
	if _charging_jump:
		_jump_charge -= delta
		if _jump_charge <= 0.0:
			velocity.y = JUMP_VELOCITY
			_charging_jump = false

	# Поворот влево и вправо
	var joystick_direction: Vector2 = joystick.get("direction") if controls_enabled else Vector2.ZERO
	var turn = Input.get_axis("ui_left", "ui_right") if controls_enabled else 0.0
	turn = clamp(turn + joystick_direction.x, -1.0, 1.0)
	rotation.y -= turn * ROTATION_SPEED * delta

	# Движение вперёд и назад относительно направления персонажа
	var move_input = Input.get_axis("ui_down", "ui_up") if controls_enabled else 0.0
	move_input = clamp(move_input - joystick_direction.y, -1.0, 1.0)

	var direction: Vector3 = -global_transform.basis.z * move_input

	var target_speed := run_speed if running_enabled and move_input > 0.0 else walk_speed
	var target_velocity := direction * target_speed
	var rate := acceleration if absf(move_input) > 0.05 else deceleration
	velocity.x = move_toward(velocity.x, target_velocity.x, rate * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, rate * delta)
	var fall_speed := velocity.y

	move_and_slide()

	var preparation := 0.0
	if _charging_jump:
		preparation = clampf(1.0 - _jump_charge / maxf(jump_anticipation, 0.001), 0.01, 1.0)
	var landing_speed := maxf(-fall_speed, 0.0) if is_on_floor() and not was_grounded else 0.0
	var input_active := absf(move_input) > 0.05 or absf(turn) > 0.05 or _charging_jump or camera_dragging
	fox_animator.update_animation(delta, global_position - previous_position,
		angle_difference(previous_yaw, rotation.y), preparation, landing_speed, input_active)


func toggle_running_mode() -> void:
	if not controls_enabled or get_tree().paused:
		return
	running_enabled = not running_enabled
	running_mode_changed.emit(running_enabled)


func _unhandled_input(event):
	if not controls_enabled:
		return
	if event.is_action_pressed("run"):
		toggle_running_mode()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			camera_dragging = event.pressed
			camera_returning = not event.pressed

	if event is InputEventMouseMotion and camera_dragging:
		spring_arm.rotation.y -= event.relative.x * CAMERA_SENSITIVITY

		spring_arm.rotation.x -= event.relative.y * CAMERA_SENSITIVITY
		spring_arm.rotation.x = clamp(
			spring_arm.rotation.x,
			deg_to_rad(CAMERA_MIN_ANGLE),
			deg_to_rad(CAMERA_MAX_ANGLE)
		)


func _process(delta):
	if camera_returning:
		var speed = 5.0

		spring_arm.rotation.x = lerp_angle(
			spring_arm.rotation.x,
			camera_home_rotation.x,
			delta * speed
		)

		spring_arm.rotation.y = lerp_angle(
			spring_arm.rotation.y,
			camera_home_rotation.y,
			delta * speed
		)

		if (
			abs(angle_difference(spring_arm.rotation.x, camera_home_rotation.x)) < 0.001
			and abs(angle_difference(spring_arm.rotation.y, camera_home_rotation.y)) < 0.001
		):
			spring_arm.rotation = camera_home_rotation
			camera_returning = false
