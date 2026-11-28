extends CharacterBody3D

const MOVE_SPEED := 8.0
const MOUSE_SENSITIVITY := 0.003
const CAMERA_OFFSET := Vector3(0.75, 0.8, 4.5)

var look_pitch := 0.0


func look_with_mouse(relative: Vector2) -> void:
	rotate_y(-relative.x * MOUSE_SENSITIVITY)
	look_pitch = clampf(look_pitch - relative.y * MOUSE_SENSITIVITY, -1.25, 1.25)


func camera_pose() -> Transform3D:
	var view_basis := global_basis.rotated(global_basis.x, look_pitch)
	return Transform3D(view_basis, global_position + view_basis * CAMERA_OFFSET)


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
