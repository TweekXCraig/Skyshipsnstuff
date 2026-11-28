extends CharacterBody3D

const MOVE_SPEED := 8.0
const MOUSE_SENSITIVITY := 0.003

var look_pitch := 0.0

@onready var camera_arm: SpringArm3D = $CameraArm
@onready var camera: Camera3D = $CameraArm/CharacterCamera


func _ready() -> void:
	# Sweep against the world without retracting into our own capsule.
	camera_arm.add_excluded_object(get_rid())


func _process(_delta: float) -> void:
	# Avoid filling the view with the capsule when the arm has to collapse.
	$Capsule.visible = not camera.current or camera_arm.get_hit_length() >= 0.9


func look_with_mouse(relative: Vector2) -> void:
	rotate_y(-relative.x * MOUSE_SENSITIVITY)
	look_pitch = clampf(look_pitch - relative.y * MOUSE_SENSITIVITY, -1.25, 1.25)
	camera_arm.rotation.x = look_pitch


func _physics_process(_delta: float) -> void:
	var move := Input.get_vector("turn_left", "turn_right", "forward", "reverse")
	var elevation := Input.get_axis("descend", "climb")
	var direction := global_basis * Vector3(move.x, elevation, move.y)
	velocity = direction.limit_length() * MOVE_SPEED
	move_and_slide()


func set_piloting(piloting: bool) -> void:
	set_physics_process(not piloting)
	$CollisionShape3D.set_deferred("disabled", piloting)
	velocity = Vector3.ZERO
