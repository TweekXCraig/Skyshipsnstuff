extends PlaceablePart

## Added maximum pitch (degrees), yaw (degrees/sec), and roll (degrees).
var steering_bonus := Vector3.ZERO


func resting_pose(point: Vector3) -> Transform3D:
	# The wing's thin local X axis points up when laid flat.
	var flat_basis := Basis(Vector3.FORWARD, PI * 0.5)
	var thickness: float = $Visual.mesh.get_aabb().size.x
	return Transform3D(flat_basis, point + Vector3.UP * (thickness * 0.5 + mount_gap))
