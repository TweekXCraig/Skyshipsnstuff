extends RigidBody3D

const HullGeometry = preload("res://hull_editor/hull_geometry.gd")

enum EngineMount { CENTER, STARBOARD }

## Vertical control authority in newtons, in addition to the force needed to hover.
@export_range(1.0, 500.0, 1.0, "or_greater", "suffix:N") var lift: float = 240.0
## Forward engine force in newtons. Reverse uses half this force.
@export_range(1.0, 500.0, 1.0, "or_greater", "suffix:N") var thrust: float = 160.0
## Horizontal velocity damping. Higher values slow the ship more quickly.
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:/s") var damping: float = 0.8


@export_group("Engine Placement")
## Select which stern mount supplies thrust. Both mounts use the same engine.
@export var engine_mount: EngineMount = EngineMount.CENTER:
	set(value):
		engine_mount = value
		if is_node_ready():
			_update_engine_mount()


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

var hover_altitude: float
var moving_vertically := false
var grounded := false
var is_piloted := false
var mouse_tilt := Vector2.ZERO
var hull_sections: Array[Vector2] = []
var hull_preview: MeshInstance3D
var hull_colliders: Array[CollisionShape3D] = []
var hull_collision_points := PackedVector3Array()

@onready var landing_probe: RayCast3D = $LandingProbe
@onready var hull: CollisionShape3D = $HullCollision
@onready var center_mount: Marker3D = $CenterEngineMount
@onready var starboard_mount: Marker3D = $StarboardEngineMount
@onready var engine: Node3D = $Engine
@onready var original_starboard_x: float = starboard_mount.position.x


func _ready() -> void:
	hover_altitude = global_position.y
	_update_engine_mount()


func _update_engine_mount() -> void:
	var mount := starboard_mount if engine_mount == EngineMount.STARBOARD else center_mount
	engine.transform = mount.transform


func _physics_process(delta: float) -> void:
	var elevation := Input.get_axis("descend", "climb") if is_piloted else 0.0
	var throttle := Input.get_axis("reverse", "forward") if is_piloted else 0.0
	var steering := Input.get_axis("turn_right", "turn_left") if is_piloted else 0.0
	var altitude := global_position.y
	var heading := level_basis()

	# Hold the altitude where the pilot releases the vertical control.
	if elevation != 0.0 or moving_vertically:
		hover_altitude = altitude
	moving_vertically = elevation != 0.0

	# Cut the engines when the skids reach a pad. A climb command lifts off.
	grounded = elevation <= 0.0 and _deck_below_hull()
	if grounded or not is_piloted:
		mouse_tilt = Vector2.ZERO
	_stabilize(heading, 0.0 if grounded else steering)
	mouse_tilt *= exp(-mouse_centering_speed * delta)
	if grounded:
		hover_altitude = altitude
		return

	var drive_force := -engine.global_basis.z.normalized() * throttle * thrust
	if throttle < 0.0:
		drive_force *= 0.5

	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var vertical_speed := clampf((hover_altitude - altitude) * 1.8, -DESCENT_SPEED, CLIMB_SPEED)
	if moving_vertically:
		vertical_speed = elevation * (CLIMB_SPEED if elevation > 0.0 else DESCENT_SPEED)

	var correction := mass * VERTICAL_RESPONSE * (vertical_speed - linear_velocity.y)
	if not moving_vertically and absf(drive_force.y) > absf(throttle * thrust) * 0.02:
		# Let angled thrust change altitude and resume hover at the new height.
		hover_altitude = altitude
		correction = -linear_velocity.y * damping * mass

	var lift_force := maxf(0.0, mass * gravity + clampf(correction, -lift, lift))
	apply_central_force(Vector3.UP * lift_force)

	var horizontal_velocity := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	apply_force(drive_force, engine.global_position - global_position)
	apply_central_force(-horizontal_velocity * damping * mass)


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
	var target := heading.rotated(heading.x, deg_to_rad(max_pitch_degrees) * mouse_tilt.y)
	target = target.rotated(-target.z, deg_to_rad(max_roll_degrees) * mouse_tilt.x)
	var current := global_basis.orthonormalized().get_rotation_quaternion()
	var error := target.get_rotation_quaternion() * current.inverse()
	# Choose the shortest rotation and use its vector part for a smooth correction.
	var tilt_error := Vector3(error.x, 0.0, error.z) * (-2.0 if error.w < 0.0 else 2.0)
	var tilt_velocity := Vector3(angular_velocity.x, 0.0, angular_velocity.z)
	var yaw_error := steering * yaw_speed - angular_velocity.y
	var torque := tilt_error * leveling_strength - tilt_velocity * leveling_damping
	torque.y = yaw_error * yaw_response
	apply_torque(torque * mass)


func _deck_below_hull() -> bool:
	landing_probe.target_position = global_basis.inverse() * Vector3.DOWN * (_hull_depth() + 0.09)
	landing_probe.force_raycast_update()
	return landing_probe.is_colliding()


func _hull_depth() -> float:
	if not hull_collision_points.is_empty():
		var deepest := 0.0
		for point in hull_collision_points:
			deepest = maxf(deepest, -(global_basis * point).y)
		return deepest
	# Reach past the lowest corner of the tilted collision box.
	var half_size: Vector3 = hull.shape.size * 0.5
	var extent := absf(global_basis.x.y) * half_size.x
	extent += absf(global_basis.y.y) * half_size.y
	extent += absf(global_basis.z.y) * half_size.z
	return extent + global_position.y - hull.global_position.y



func preview_hull(sections: Array[Vector2], selected: int) -> void:
	if not is_instance_valid(hull_preview):
		hull_preview = MeshInstance3D.new()
		add_child(hull_preview)
		hull_preview.add_child(MeshInstance3D.new())
	$Hull.hide()
	$Bow.hide()
	$Deck.hide()
	hull_preview.show()
	hull_preview.mesh = HullGeometry.build_mesh(sections, $Hull.mesh.surface_get_material(0))

	var outline: MeshInstance3D = hull_preview.get_child(0)
	outline.visible = selected >= 0
	if selected >= 0:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.no_depth_test = true
		material.albedo_color = Color.CORAL
		var lines := ImmediateMesh.new()
		lines.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, material)
		var vertices := HullGeometry.ring(selected, sections[selected])
		for vertex in vertices:
			lines.surface_add_vertex(vertex)
		lines.surface_add_vertex(vertices[0])
		lines.surface_end()
		outline.mesh = lines

	starboard_mount.position.x = original_starboard_x + sections.back().x - HullGeometry.DEFAULT_SECTIONS.back().x
	_update_engine_mount()


func restore_hull_preview() -> void:
	if hull_sections.is_empty():
		hull_preview.hide()
		$Hull.show()
		$Bow.show()
		$Deck.show()
		starboard_mount.position.x = original_starboard_x
		_update_engine_mount()
	else:
		preview_hull(hull_sections, -1)


func apply_hull(sections: Array[Vector2]) -> void:
	var previous_depth := _hull_depth()
	hull_sections = sections.duplicate()
	preview_hull(hull_sections, -1)

	# Each adjacent pair of rings forms one solid, convex hull section.
	for collider in hull_colliders:
		remove_child(collider)
		collider.queue_free()
	hull_colliders.clear()
	hull.disabled = true
	hull_collision_points.clear()
	for index in range(sections.size() - 1):
		var vertices := HullGeometry.ring(index, sections[index])
		vertices.append_array(HullGeometry.ring(index + 1, sections[index + 1]))
		hull_collision_points.append_array(vertices)
		var shape := ConvexPolygonShape3D.new()
		shape.points = vertices
		var collider := CollisionShape3D.new()
		collider.shape = shape
		add_child(collider)
		hull_colliders.append(collider)

	# Preserve the baseline cabin and skids in the collision assembly.
	for part in [$Cabin, $PortSkid, $StarboardSkid]:
		var shape := BoxShape3D.new()
		shape.size = part.mesh.size
		var collider := CollisionShape3D.new()
		collider.position = part.position
		collider.shape = shape
		add_child(collider)
		hull_colliders.append(collider)
		var half := shape.size * 0.5
		for x in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				hull_collision_points.append(part.position + Vector3(half.x * x, -half.y, half.z * z))
	global_position.y += _hull_depth() - previous_depth
	hover_altitude = global_position.y
