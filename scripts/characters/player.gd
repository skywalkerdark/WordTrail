extends CharacterBody3D

signal running_mode_changed(is_running: bool)
signal jumped
signal landed(impact_speed: float)

const JUMP_VELOCITY = 4.5
const GRAVITY = 9.8
const ROTATION_SPEED = 2.5 / 1.5
# The sniff circle keeps its choreography independently of manual steering.
const TRACKING_ROTATION_SPEED = 2.5

@export_group("Movement")
@export var walk_speed := 2.0
@export var run_speed := 4.0
## The selected movement mode; new games start with running enabled.
@export var running_enabled := true
@export var acceleration := 9.0
@export var deceleration := 13.0
@export_range(0.0, 0.2) var jump_anticipation := 0.09

@export_group("Visual rig")
@export var model_path: NodePath = ^"bake3d-fox-animated"
@export var animator_path: NodePath = ^"FoxAnimator"

## Only the active game scene uses the shop; original character scenes remain usable.
@export var use_shop_character := false
## Main scenes preload only the selected model, rather than an unused default fawn.
@export var lazy_shop_model := false
@export var character_override := ""
var character_id := "fox"
const COMPANIONS = preload("res://data/characters/companion_catalog.gd")


func _enter_tree() -> void:
	if not use_shop_character: return
	character_id = character_override if not character_override.is_empty() else CourseProgress.selected_companion()
	if get_parent().has_method("companion_override_for_level"):
		var trial: String = get_parent().companion_override_for_level()
		if not trial.is_empty(): character_id = trial
	var item := COMPANIONS.entry(character_id)
	if item.is_empty():
		character_id = COMPANIONS.STARTER
		item = COMPANIONS.entry(character_id)
	# Standalone fawn scenes retain their embedded original model.
	if character_id == "fawn" and not lazy_shop_model: return
	var old_model := get_node(model_path)
	remove_child(old_model)
	old_model.free()
	var model: Node3D = load(COMPANIONS.model_path(character_id)).instantiate()
	var animator := get_node(animator_path)
	# Keep the original fox's mesh, scale, node paths and established animation.
	if character_id == "fox" or item.get("fox_rig", false):
		model.name = "bake3d-fox-animated"
		model_path = ^"bake3d-fox-animated"
		animator.name = "FoxAnimator"
		animator_path = ^"FoxAnimator"
		animator.set_script(preload("res://scripts/characters/fox_animator.gd"))
	else:
		model.name = "Model"
		if character_id == "rabbit" or item.get("rabbit_rig", false):
			animator.set_script(preload("res://scripts/characters/rabbit_animator.gd"))
		elif character_id == "fawn" or item.get("fawn_rig", false):
			animator.set_script(preload("res://scripts/characters/fawn_animator.gd"))
		elif item.get("native_wolf_rig", false):
			animator.set_script(preload("res://scripts/characters/wolf_animator.gd"))
		elif item.get("imported", false):
			animator.set_script(preload("res://scripts/characters/imported_companion_animator.gd"))
		else:
			animator.set_script(preload("res://scripts/characters/companion_animator.gd"))
	model.rotation.y = PI
	model.scale = Vector3.ONE * item.scale
	add_child(model)
	move_child(model, 0)


var camera_dragging = false
var controls_enabled := true
var tracking_active := false
var _tracking_goal := Vector3.ZERO
var _tracking_heading := 0.0
var _jump_charge := 0.0
var _charging_jump := false

@onready var _settings = get_node("/root/GameSettings")
@onready var spring_arm = $SpringArm3D
@onready var joystick = $"../MobileControls/Joystick"
@onready var animation_player: AnimationPlayer = get_node(model_path).find_child("AnimationPlayer", true, false)
# Retained as the gameplay animation interface for existing scene/save integrations.
@onready var fox_animator = get_node(animator_path)

func _ready():
	floor_snap_length = 0.5


func _physics_process(delta):
	var movement_enabled := controls_enabled and not tracking_active
	var was_grounded := is_on_floor()
	var previous_position := global_position
	var previous_yaw := rotation.y
	if not movement_enabled:
		_charging_jump = false
		_jump_charge = 0.0
	# Гравитация
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	# Прыжок
	if movement_enabled and Input.is_action_just_pressed("ui_accept") and was_grounded and not _charging_jump:
		_charging_jump = true
		_jump_charge = jump_anticipation
	if _charging_jump:
		_jump_charge -= delta
		if _jump_charge <= 0.0:
			velocity.y = JUMP_VELOCITY
			_charging_jump = false
			jumped.emit()

	# Поворот влево и вправо
	var joystick_direction: Vector2 = joystick.get("direction") if movement_enabled else Vector2.ZERO
	var turn = Input.get_axis("ui_left", "ui_right") if movement_enabled else 0.0
	turn = clamp(turn + joystick_direction.x, -1.0, 1.0)
	rotation.y -= turn * ROTATION_SPEED * _settings.turn_speed * delta

	# Движение вперёд и назад относительно направления персонажа
	var move_input = Input.get_axis("ui_down", "ui_up") if movement_enabled else 0.0
	move_input = clamp(move_input - joystick_direction.y, -1.0, 1.0)

	var direction: Vector3 = -global_transform.basis.z * move_input

	var target_speed := run_speed if running_enabled and move_input > 0.0 else walk_speed
	var target_velocity := direction * target_speed
	if tracking_active:
		var difference := _tracking_goal - global_position
		target_velocity = Vector3(difference.x, 0, difference.z) / maxf(delta, 0.001)
		target_velocity = target_velocity.limit_length(walk_speed)
		rotation.y = rotate_toward(rotation.y, _tracking_heading, TRACKING_ROTATION_SPEED * delta)
	var rate := acceleration if absf(move_input) > 0.05 else deceleration
	# Accelerate along the horizontal vector. Independent X/Z ramps bend a
	# diagonal trajectory while starting, stopping or changing walk/run speed.
	var horizontal_velocity := Vector2(velocity.x, velocity.z).move_toward(
		Vector2(target_velocity.x, target_velocity.z), rate * delta)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.y
	if tracking_active:
		# Follow the prevalidated loop through ordinary collision-aware movement.
		velocity.x = target_velocity.x
		velocity.z = target_velocity.z
	var fall_speed := velocity.y

	move_and_slide()

	var preparation := 0.0
	if _charging_jump:
		preparation = clampf(1.0 - _jump_charge / maxf(jump_anticipation, 0.001), 0.01, 1.0)
	var landing_speed := maxf(-fall_speed, 0.0) if is_on_floor() and not was_grounded else 0.0
	if landing_speed > 1.4:
		landed.emit(landing_speed)
	var input_active := absf(move_input) > 0.05 or absf(turn) > 0.05 or _charging_jump or camera_dragging
	fox_animator.update_animation(delta, global_position - previous_position,
		angle_difference(previous_yaw, rotation.y), preparation, landing_speed, input_active)


func set_tracking(active: bool, duration: float = 10.0) -> void:
	var was_tracking := tracking_active
	tracking_active = active
	_tracking_goal = global_position
	_tracking_heading = global_rotation.y
	if active or was_tracking:
		velocity.x = 0.0
		velocity.z = 0.0
	fox_animator.set_sniffing(active, duration)
	if active:
		_charging_jump = false
		_jump_charge = 0.0
		joystick.reset()
		Input.action_release("ui_accept")


func set_tracking_target(destination: Vector3, heading: float) -> void:
	_tracking_goal = destination
	_tracking_heading = heading


func toggle_running_mode() -> void:
	if not controls_enabled or tracking_active or get_tree().paused:
		return
	running_enabled = not running_enabled
	running_mode_changed.emit(running_enabled)


func reset_camera_input() -> void:
	camera_dragging = false
	spring_arm.end_orbit()


func _unhandled_input(event):
	if not controls_enabled:
		return
	if event.is_action_pressed("run"):
		toggle_running_mode()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		camera_dragging = event.pressed
		if camera_dragging:
			spring_arm.begin_orbit()
		else:
			spring_arm.end_orbit()
	if event is InputEventMouseMotion and camera_dragging:
		spring_arm.orbit(event.relative)
