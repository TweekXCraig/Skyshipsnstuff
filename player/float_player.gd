extends CharacterBody3D

const MOUSE_SENSITIVITY := 0.003
const FLOAT_SPEED := 8.0
const COLLISION_LAYER := 32
const Grapple := preload("res://player/grapple.gd")
const PlayerProgression := preload("res://player/player_progression.gd")
var progression := PlayerProgression.new()

@export_range(0.1, 2.0, 0.01) var gravity_scale := 0.85
@export var move_speed := 6.0
@export var jump_speed := 6.8
@export var step_height := 0.42
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.14
@export var roll_speed := 10.0
@export var roll_duration := 0.35
@export var roll_recovery := 0.25
@export var grapple_boost_speed := 13.0

var look_pitch := 0.0
var ground_grace := 0.0
var jump_buffer := 0.0
var roll_left := 0.0
var recovery_left := 0.0
var roll_direction := Vector3.ZERO
var free_float := false
var airborne_drift := Vector3.ZERO
var just_dismounted := false
var float_drift := Vector3.ZERO
var grapple := Grapple.new()
var grapple_requested := false

@onready var camera_arm: SpringArm3D = $CameraArm
@onready var camera: Camera3D = $CameraArm/CharacterCamera
@onready var steering_camera: Camera3D = $SteeringCamera


func _ready() -> void:
	# Sweep against the world without retracting into our own capsule.
	camera_arm.add_excluded_object(get_rid())
	add_child(grapple)


func _process(delta: float) -> void:
	# Avoid filling the view with the capsule when the arm has to collapse.
	$Capsule.visible = not steering_camera.current and (not camera.current or camera_arm.get_hit_length() >= 0.9)
	var rope_direction := grapple.swing_direction(global_position)
	if roll_left <= 0.0 or (not is_on_floor() and not rope_direction.is_zero_approx()):
		var pose := Quaternion.IDENTITY
		if not is_on_floor() and not rope_direction.is_zero_approx():
			# Hang below the last rope contact while keeping the collision capsule upright.
			var local_up := (global_basis.inverse() * rope_direction).normalized()
			pose = Quaternion(Vector3.UP, local_up)
		var current: Quaternion = $Capsule.basis.get_rotation_quaternion()
		$Capsule.basis = Basis(current.slerp(pose, 1.0 - exp(-9.0 * delta)))
	if not grapple.points.is_empty():
		grapple.redraw($Capsule.to_global(Vector3.UP * 0.58))


func look_with_mouse(relative: Vector2) -> void:
	rotate_y(-relative.x * MOUSE_SENSITIVITY)
	look_pitch = clampf(look_pitch - relative.y * MOUSE_SENSITIVITY, -1.25, 1.25)
	camera_arm.rotation.x = look_pitch


func _physics_process(delta: float) -> void:
	var move := Input.get_vector("turn_left", "turn_right", "forward", "reverse")
	if grapple_requested:
		grapple_requested = false
		if not free_float:
			if not grapple.points.is_empty() and not is_on_floor():
				airborne_drift = Vector3(velocity.x, 0.0, velocity.z)
			grapple.toggle(self, camera)
	if free_float:
		var elevation := Input.get_axis("descend", "climb")
		velocity = (global_basis * Vector3(move.x, elevation, move.y)).limit_length() * FLOAT_SPEED + float_drift
		float_drift = float_drift.move_toward(Vector3.ZERO, 8.0 * delta)
		move_and_slide()
		return
	var direction := global_basis * Vector3(move.x, 0.0, move.y)
	# Floor contact can still reflect the last tick before boarding.
	var grounded := is_on_floor() and not just_dismounted
	just_dismounted = false
	var jump_pressed := Input.is_action_just_pressed("climb")
	if jump_pressed and not grounded and _boost_from_grapple():
		move_and_slide()
		return
	var platform_velocity := get_platform_velocity() if grounded else Vector3.ZERO
	platform_velocity.y = 0.0
	# Keep a brief jump window on either side of landing or leaving a ledge.
	ground_grace = coyote_time if grounded else maxf(0.0, ground_grace - delta)
	jump_buffer = jump_buffer_time if jump_pressed else maxf(0.0, jump_buffer - delta)
	recovery_left = maxf(0.0, recovery_left - delta)
	if grounded and recovery_left == 0.0 and Input.is_action_just_pressed("descend"):
		roll_direction = direction.normalized() if not direction.is_zero_approx() else -global_basis.z
		roll_left = roll_duration
		recovery_left = roll_duration + roll_recovery

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if not grapple.points.is_empty() and not grounded:
		horizontal += direction * 8.0 * delta
	elif roll_left > 0.0:
		horizontal = roll_direction * roll_speed
	else:
		horizontal = horizontal.move_toward(direction * move_speed + airborne_drift, (30.0 if grounded else 8.0) * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	# Platform motion is applied by move_and_slide. Start grounded ticks without
	# residual vertical velocity from landing or sliding along an angled deck.
	if grounded:
		velocity.y = 0.0
	velocity.y -= get_gravity().length() * gravity_scale * delta
	if jump_buffer > 0.0 and ground_grace > 0.0 and roll_left <= 0.0:
		velocity.y = jump_speed
		ground_grace = 0.0
		jump_buffer = 0.0
	elif grounded:
		_try_step(horizontal * delta)
	if not grapple.points.is_empty():
		grapple.constrain(self, delta)
	move_and_slide()
	# Godot adds platform velocity on departure. Keep it in the air-control target
	# so releasing movement keys doesn't brake the jump against the moving deck.
	if grounded and not is_on_floor():
		airborne_drift = platform_velocity
	elif is_on_floor():
		if not grounded:
			velocity -= airborne_drift
			airborne_drift = Vector3.ZERO
		velocity.y = 0.0
	if roll_left > 0.0:
		roll_left = maxf(0.0, roll_left - delta)
		var roll_axis := global_basis.inverse() * Vector3.UP.cross(roll_direction)
		$Capsule.basis = Basis(roll_axis.normalized(), TAU * (1.0 - roll_left / roll_duration))


func _boost_from_grapple() -> bool:
	var direction := grapple.swing_direction(global_position)
	if direction.is_zero_approx():
		return false
	var launch_direction := direction * 0.5 + velocity.normalized() * 0.3 + Vector3.UP * 0.2
	grapple.release()
	# Normalize the blend so swing direction does not change the launch speed.
	velocity = (direction if launch_direction.is_zero_approx() else launch_direction.normalized()) * grapple_boost_speed
	airborne_drift = Vector3(velocity.x, 0.0, velocity.z)
	ground_grace = 0.0
	jump_buffer = 0.0
	return true


func _try_step(motion: Vector3) -> void:
	if motion.is_zero_approx():
		return
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, motion, hit) or hit.get_normal().dot(Vector3.UP) >= cos(floor_max_angle):
		return
	var up := Vector3.UP * step_height
	if test_move(global_transform, up):
		return
	var raised := global_transform.translated(up)
	# Probe beyond the rounded capsule lip to find the step's flat top.
	var probe := motion.normalized() * maxf(motion.length(), 0.35)
	if test_move(raised, probe):
		return
	if not test_move(raised.translated(probe), -up, hit) or hit.get_normal().dot(Vector3.UP) < cos(floor_max_angle):
		return
	# Raise only as far as the walkable surface found beyond the obstruction.
	global_position.y += maxf(0.0, step_height + hit.get_travel().y) + safe_margin


func set_piloting(piloting: bool) -> void:
	set_physics_process(not piloting)
	$CollisionShape3D.set_deferred("disabled", piloting)
	reset_motion()


func toggle_free_float() -> void:
	free_float = not free_float
	motion_mode = MOTION_MODE_FLOATING if free_float else MOTION_MODE_GROUNDED
	reset_motion()


func inherit_helm_velocity(world_velocity: Vector3) -> void:
	velocity = world_velocity
	airborne_drift = Vector3(world_velocity.x, 0.0, world_velocity.z)
	float_drift = world_velocity if free_float else Vector3.ZERO
	just_dismounted = true


func reset_motion() -> void:
	grapple_requested = false
	grapple.release()
	velocity = Vector3.ZERO
	airborne_drift = Vector3.ZERO
	float_drift = Vector3.ZERO
	just_dismounted = false
	ground_grace = 0.0
	jump_buffer = 0.0
	roll_left = 0.0
	recovery_left = 0.0
	$Capsule.basis = Basis.IDENTITY
