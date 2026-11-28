extends RigidBody3D

## Vertical control authority in newtons, in addition to the force needed to hover.
@export_range(1.0, 500.0, 1.0, "or_greater", "suffix:N") var lift: float = 240.0
## Forward engine force in newtons. Reverse uses half this force.
@export_range(1.0, 500.0, 1.0, "or_greater", "suffix:N") var thrust: float = 160.0
## Horizontal velocity damping. Higher values slow the ship more quickly.
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:/s") var damping: float = 0.8

const CLIMB_SPEED := 5.5
const DESCENT_SPEED := 3.5
const YAW_SPEED := 0.95
const VERTICAL_RESPONSE := 4.0

var hover_altitude: float
var moving_vertically := false
var grounded := false
var is_piloted := false

@onready var landing_probe: RayCast3D = $LandingProbe


func _ready() -> void:
	hover_altitude = global_position.y


func _physics_process(_delta: float) -> void:
	var elevation := Input.get_axis("descend", "climb") if is_piloted else 0.0
	var throttle := Input.get_axis("reverse", "forward") if is_piloted else 0.0
	var steering := Input.get_axis("turn_right", "turn_left") if is_piloted else 0.0
	var altitude := global_position.y

	# Hold the altitude where the pilot releases the vertical control.
	if elevation != 0.0 or moving_vertically:
		hover_altitude = altitude
	moving_vertically = elevation != 0.0

	# Cut the engines when the skids reach a pad. A climb command lifts off.
	grounded = landing_probe.is_colliding() and elevation <= 0.0
	if grounded:
		hover_altitude = altitude
		return

	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var vertical_speed := clampf((hover_altitude - altitude) * 1.8, -DESCENT_SPEED, CLIMB_SPEED)
	if moving_vertically:
		vertical_speed = elevation * (CLIMB_SPEED if elevation > 0.0 else DESCENT_SPEED)
	var correction := mass * VERTICAL_RESPONSE * (vertical_speed - linear_velocity.y)
	var lift_force := maxf(0.0, mass * gravity + clampf(correction, -lift, lift))
	apply_central_force(Vector3.UP * lift_force)

	var horizontal_velocity := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var drive_force := -global_basis.z * throttle * thrust
	if throttle < 0.0:
		drive_force *= 0.5
	apply_central_force(drive_force - horizontal_velocity * damping * mass)

	var yaw_error := steering * YAW_SPEED - angular_velocity.y
	apply_torque(Vector3.UP * mass * 32.0 * yaw_error)
