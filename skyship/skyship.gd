extends RigidBody3D

const WingPart := preload("res://tools/wing_part.gd")

## Maximum supported total mass, including the frame and fittings.
@export_range(1.0, 5000.0, 1.0, "or_greater", "suffix:kg") var lift_capacity := 1000.0
## Converts nominal engine ratings into flight force at the new ship mass scale.
@export_range(1.0, 50.0, 0.5, "or_greater") var engine_force_scale := 25.0
## Lever travel per second while a pilot holds a control key.
@export_range(0.1, 3.0, 0.05) var lever_rate := 0.85
## Travel around center that commands zero thrust or vertical speed.
@export_range(0.0, 0.9, 0.01) var lever_deadzone := 0.10
## Horizontal velocity damping. Higher values slow the ship more quickly.
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:/s") var damping: float = 0.8

@export_group("Engine Trim")
@export_range(0.0, 90.0, 0.5, "suffix:deg") var alignment_deadband := 10.0
@export_range(0.0, 90.0, 0.5, "suffix:deg") var alignment_full_effect := 25.0
@export_range(0.0, 1.0, 0.01) var yaw_deadband := 0.2
@export_range(0.0, 1.0, 0.01) var yaw_full_effect := 0.5

@export_group("Attitude")
## Maximum commanded nose-up or nose-down angle.
@export_range(0.0, 45.0, 0.5, "suffix:deg") var max_pitch_degrees: float = 20.0
## Maximum commanded bank angle.
@export_range(0.0, 45.0, 0.5, "suffix:deg") var max_roll_degrees: float = 25.0
## Change in normalized tilt input per pixel of mouse movement.
@export_range(0.001, 0.05, 0.001) var mouse_tilt_sensitivity: float = 0.012
## How quickly mouse tilt input returns to neutral.
@export_range(0.5, 12.0, 0.1, "suffix:/s") var mouse_centering_speed: float = 3.0
## Target turning rate at full yaw input.
@export_range(0.0, 4.0, 0.05, "suffix:rad/s") var yaw_speed: float = 0.95
## How strongly pitch and roll return to their target angles.
@export_range(1.0, 150.0, 1.0) var leveling_strength: float = 52.0
## How strongly the ship resists pitch and roll velocity.
@export_range(1.0, 100.0, 1.0) var leveling_damping: float = 25.0
## How quickly yaw approaches its target rate or stops when released.
@export_range(1.0, 100.0, 1.0) var yaw_response: float = 32.0

const CLIMB_SPEED := 5.5
const DESCENT_SPEED := 3.5
const VERTICAL_RESPONSE := 4.0
const FLIGHT_ACTIONS: Array[StringName] = [&"climb", &"descend", &"forward", &"reverse", &"turn_left", &"turn_right"]

var hover_altitude: float
var moving_vertically := false
var is_piloted := false
var mouse_tilt := Vector2.ZERO
var inherited_actions: Array[StringName] = []
var engine_reference_half_width := 1.0
var frame_mass := 12.0
var thrust_lever := 0.0
var elevation_lever := 0.0
var wing_steering_bonus := Vector3.ZERO
var mounted_engines: Array[EnginePart] = []


func _ready() -> void:
	hover_altitude = global_position.y
	update_mass()
	child_order_changed.connect(update_mass)


func update_mass() -> void:
	# Fittings change the supported mass. The frame's center of mass stays fixed.
	var total := frame_mass
	wing_steering_bonus = Vector3.ZERO
	# Child changes are infrequent. Keep the flight tick from scanning hull colliders.
	mounted_engines.clear()
	for child in get_children():
		if child is EnginePart:
			mounted_engines.append(child)
		if child is PlaceablePart:
			total += child.part_mass
		if child is WingPart:
			wing_steering_bonus += child.steering_bonus
	mass = total


## Pitch and roll are command angles. Yaw is a maximum turn rate.
func steering_limits() -> Vector3:
	return Vector3(
		minf(max_pitch_degrees + wing_steering_bonus.x, 45.0),
		minf(rad_to_deg(yaw_speed) + wing_steering_bonus.y, rad_to_deg(4.0)),
		minf(max_roll_degrees + wing_steering_bonus.z, 45.0),
	)


func begin_piloting() -> void:
	# Float controls share keys with flight. Ignore any keys held during boarding.
	inherited_actions.clear()
	for action in FLIGHT_ACTIONS:
		if Input.is_action_pressed(action):
			inherited_actions.append(action)
	is_piloted = true


func _flight_strength(action: StringName) -> float:
	if not is_piloted:
		return 0.0
	if action in inherited_actions:
		if Input.is_action_pressed(action):
			return 0.0
		inherited_actions.erase(action)
	return Input.get_action_strength(action)


func _physics_process(delta: float) -> void:
	# Godot retains applied forces while frozen and releases them on the first flight tick.
	if freeze:
		return
	var thrust_input := _flight_strength(&"forward") - _flight_strength(&"reverse")
	var elevation_input := _flight_strength(&"climb") - _flight_strength(&"descend")
	thrust_lever = clampf(thrust_lever + thrust_input * lever_rate * delta, -1.0, 1.0)
	elevation_lever = clampf(elevation_lever + elevation_input * lever_rate * delta, -1.0, 1.0)
	var elevation := lever_output(elevation_lever)
	var throttle := lever_output(thrust_lever)
	var steering := _flight_strength(&"turn_left") - _flight_strength(&"turn_right")
	var altitude := global_position.y
	var heading := level_basis()

	# At neutral, hold the altitude where the elevation lever stopped commanding motion.
	if elevation != 0.0 or moving_vertically:
		hover_altitude = altitude
	moving_vertically = elevation != 0.0

	if not is_piloted:
		mouse_tilt = Vector2.ZERO
	_stabilize(heading, steering)
	mouse_tilt *= exp(-mouse_centering_speed * delta)

	var drive_force := Vector3.ZERO
	if throttle != 0.0:
		var output := _engine_output()
		var drive := throttle if throttle > 0.0 else throttle * 0.5
		var local_force := Vector3(output.x, output.y, output.z)
		drive_force = global_basis * local_force * drive * engine_force_scale
		# Leave enough manual yaw authority to counter even a very asymmetric build.
		var yaw_limit := yaw_speed * yaw_response * mass * 0.65
		apply_torque(Vector3.UP * clampf(output.w * drive * engine_force_scale, -yaw_limit, yaw_limit))

	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var vertical_speed := clampf((hover_altitude - altitude) * 1.8, -DESCENT_SPEED, CLIMB_SPEED)
	if moving_vertically:
		vertical_speed = elevation * (CLIMB_SPEED if elevation > 0.0 else DESCENT_SPEED)

	var correction := mass * VERTICAL_RESPONSE * (vertical_speed - linear_velocity.y)
	if not moving_vertically and absf(drive_force.y) > drive_force.length() * 0.02:
		# Let angled thrust change altitude and resume hover at the new height.
		hover_altitude = altitude
		correction = -linear_velocity.y * damping * mass

	# Positive vertical engine thrust shares the lift budget.
	var upward_force := clampf(mass * gravity + correction + maxf(0.0, drive_force.y), 0.0, lift_capacity * gravity)
	drive_force.y = minf(0.0, drive_force.y)
	apply_central_force(Vector3.UP * upward_force)

	var horizontal_velocity := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	apply_central_force(drive_force - horizontal_velocity * damping * mass)


func neutralize_levers() -> void:
	thrust_lever = 0.0
	elevation_lever = 0.0


func lever_output(setting: float) -> float:
	return signf(setting) * clampf((absf(setting) - lever_deadzone) / (1.0 - lever_deadzone), 0.0, 1.0)


## XYZ is full-throttle force in ship space. W is the trimmed yaw torque.
func _engine_output() -> Vector4:
	var force := Vector3.ZERO
	var yaw := 0.0
	var total_power := 0.0
	# Read the live pose and power so repositioning an attached engine takes effect.
	for engine in mounted_engines:
		var engine_force := -engine.basis.z.normalized() * engine.engine_power
		force += engine_force
		yaw += (engine.position - center_of_mass).cross(engine_force).y
		total_power += engine.engine_power
	if total_power <= 0.0:
		return Vector4.ZERO

	if not force.is_zero_approx():
		var angle := rad_to_deg(Vector3.FORWARD.angle_to(force))
		var alignment_blend := smoothstep(alignment_deadband, maxf(alignment_full_effect, alignment_deadband + 0.01), angle)
		force.x *= alignment_blend
		force.y *= alignment_blend
	var reference_torque := total_power * maxf(engine_reference_half_width, 1.0)
	var yaw_blend := smoothstep(yaw_deadband, maxf(yaw_full_effect, yaw_deadband + 0.001), absf(yaw) / reference_torque)
	return Vector4(force.x, force.y, force.z, yaw * yaw_blend)


func level_basis() -> Basis:
	var forward := -global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.UP.cross(global_basis.x)
	return Basis.looking_at(forward, Vector3.UP)


func steer_with_mouse(relative: Vector2) -> void:
	mouse_tilt += Vector2(relative.x, -relative.y) * mouse_tilt_sensitivity
	mouse_tilt = mouse_tilt.clamp(-Vector2.ONE, Vector2.ONE)


func _stabilize(heading: Basis, steering: float) -> void:
	var limits := steering_limits()
	var target := heading.rotated(heading.x, deg_to_rad(limits.x) * mouse_tilt.y)
	target = target.rotated(-target.z, deg_to_rad(limits.z) * mouse_tilt.x)
	var current := global_basis.orthonormalized().get_rotation_quaternion()
	var error := target.get_rotation_quaternion() * current.inverse()
	# Choose the shortest rotation and use its vector part for a smooth correction.
	var tilt_error := Vector3(error.x, 0.0, error.z) * (-2.0 if error.w < 0.0 else 2.0)
	var tilt_velocity := Vector3(angular_velocity.x, 0.0, angular_velocity.z)
	var yaw_error := steering * deg_to_rad(limits.y) - angular_velocity.y
	var torque := tilt_error * leveling_strength - tilt_velocity * leveling_damping
	torque.y = yaw_error * yaw_response
	apply_torque(torque * mass)
