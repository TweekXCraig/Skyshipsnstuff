extends Node3D

const RANGE := 50.0
const MIN_RADIUS := 0.85
const CLEARANCE := 0.09
const MAX_CONTACTS := 8
const REEL_IN_DRAG := 1.6
const AIM_ASSIST_ANGLES := [1.0, 2.0]

var points: Array[Dictionary] = []
var rope_length := 0.0
var previous_end := Vector3.ZERO
var rope := ImmediateMesh.new()


func _ready() -> void:
	var line := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#edca96")
	line.mesh = rope
	line.material_override = material
	add_child(line)


func release() -> void:
	points.clear()
	rope.clear_surfaces()


func toggle(player: CharacterBody3D, camera: Camera3D) -> void:
	if not points.is_empty():
		release()
		return
	try_attach(player, camera)


func try_attach(player: CharacterBody3D, camera: Camera3D, near_miss_only := false) -> void:
	if not points.is_empty():
		return
	var end := player.global_position
	var origin := camera.global_position
	var aim := -camera.global_basis.z.normalized()
	var ray_length := RANGE + origin.distance_to(end)
	var hit := _ray(origin, origin + aim * ray_length, player)
	var anchor: Variant = null
	if hit.is_empty():
		anchor = _nearby_anchor(player, camera, aim, ray_length)
	elif not near_miss_only:
		anchor = _valid_anchor(player, hit)
	if anchor == null:
		return
	points.append(_body_point(anchor.body, anchor.position))
	rope_length = clampf(end.distance_to(anchor.position), MIN_RADIUS, RANGE)
	previous_end = end


func _nearby_anchor(player: CharacterBody3D, camera: Camera3D, aim: Vector3, ray_length: float) -> Variant:
	# Sample two narrow rings only when the crosshair ray misses.
	var origin := camera.global_position
	for angle in AIM_ASSIST_ANGLES:
		var spread := tan(deg_to_rad(angle))
		for sample in 8:
			var azimuth := TAU * sample / 8.0
			var radial := camera.global_basis.x * cos(azimuth) + camera.global_basis.y * sin(azimuth)
			var direction := (aim + radial * spread).normalized()
			var hit := _ray(origin, origin + direction * ray_length, player)
			var anchor: Variant = _valid_anchor(player, hit)
			if anchor != null:
				return anchor
	return null


func _valid_anchor(player: CharacterBody3D, hit: Dictionary) -> Variant:
	if hit.is_empty() or player.global_position.distance_to(hit.position) > RANGE:
		return null
	var position: Vector3 = hit.position + hit.normal * CLEARANCE
	if not _ray(player.global_position, position, player).is_empty():
		return null
	return {"body": hit.collider, "position": position}


func constrain(player: CharacterBody3D, delta: float) -> void:
	for point in points:
		if not is_instance_valid(point.body):
			release()
			return
	var end := player.global_position
	_update_contacts(player, end)
	var routed := 0.0
	for index in range(1, points.size()):
		routed += _world_point(index - 1).distance_to(_world_point(index))
	var reel := float(Input.is_physical_key_pressed(KEY_CTRL)) - float(Input.is_physical_key_pressed(KEY_SHIFT))
	rope_length = clampf(rope_length + reel * 7.0 * delta, minf(RANGE, routed + MIN_RADIUS), RANGE)
	var pivot := _world_point(points.size() - 1)
	var offset := end - pivot
	var radius := maxf(MIN_RADIUS, rope_length - routed)
	var pivot_velocity := Vector3.ZERO
	var body = points.back().body
	if body is RigidBody3D:
		pivot_velocity = body.linear_velocity + body.angular_velocity.cross(pivot - body.to_global(body.center_of_mass))
	if reel < 0.0 and not offset.is_zero_approx():
		# Damp the swing relative to the pivot, preserving the motion of a moving anchor.
		var tangent := (player.velocity - pivot_velocity).slide(offset.normalized())
		player.velocity -= tangent * (1.0 - exp(-REEL_IN_DRAG * delta))
	var predicted := offset + (player.velocity - pivot_velocity) * delta
	if predicted.length() > radius:
		var normal := predicted.normalized()
		# Correct along the rope only, leaving tangential swing momentum intact.
		var correction := minf((predicted.length() - radius) / delta, 18.0)
		player.velocity -= normal * correction
	previous_end = end


func redraw(end: Vector3) -> void:
	rope.clear_surfaces()
	if points.is_empty():
		return
	for point in points:
		if not is_instance_valid(point.body):
			return
	rope.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for index in points.size():
		rope.surface_add_vertex(to_local(_world_point(index)))
	rope.surface_add_vertex(to_local(end))
	rope.surface_end()


func swing_direction(end: Vector3) -> Vector3:
	if points.is_empty() or not is_instance_valid(points.back().body):
		return Vector3.ZERO
	return (_world_point(points.size() - 1) - end).normalized()


func _update_contacts(player: CharacterBody3D, end: Vector3) -> void:
	while points.size() > 1:
		var last := points.size() - 1
		var bypass := _world_point(last - 1)
		var bend := _world_point(last)
		if not _ray(bypass, end, player).is_empty():
			break
		# Require clearance beside the direct line before dropping a contact.
		var outward := (bend - bypass).slide((end - bypass).normalized()).normalized()
		if not _ray(bypass, end - outward * CLEARANCE, player).is_empty():
			break
		points.pop_back()
	if points.size() >= MAX_CONTACTS + 1:
		return
	var pivot := _world_point(points.size() - 1)
	var hit := _ray(pivot, end, player)
	if hit.is_empty():
		return
	var clear_end := previous_end
	var blocked_end := end
	# Locate the first obstruction in the sweep so the bend lands near its edge.
	for sample in 7:
		var middle := clear_end.lerp(blocked_end, 0.5)
		var contact := _ray(pivot, middle, player)
		if contact.is_empty():
			clear_end = middle
		else:
			blocked_end = middle
			hit = contact
	var contact_point: Vector3 = hit.position + hit.normal * CLEARANCE
	if pivot.distance_to(contact_point) > CLEARANCE * 2.0:
		points.append(_body_point(hit.collider, contact_point))


func _body_point(body: Node3D, position: Vector3) -> Dictionary:
	return {"body": body, "local": body.to_local(position)}


func _world_point(index: int) -> Vector3:
	return points[index].body.to_global(points[index].local)


func _ray(from: Vector3, to: Vector3, player: CharacterBody3D) -> Dictionary:
	if from.distance_squared_to(to) < 0.000001:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)
