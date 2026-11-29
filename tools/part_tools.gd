extends Node3D

const TOOL_NAMES := ["Survey", "Move / Place", "Repair", "Salvage"]
const MOVE_TOOL := 1
const PART_LAYER := 2
const SURFACE_LAYER := 1
const SURFACE_GAP := 0.015
const CARRY_DISTANCE := 4.0
const CARRY_HEIGHT := 0.45

@export var toolbar: HBoxContainer
var selected := MOVE_TOOL
var carried: PlaceablePart
var click_requested := false
var carry_shape := SphereShape3D.new()
var preview_material := StandardMaterial3D.new()
var preview := MeshInstance3D.new()


func _ready() -> void:
	preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preview.material_override = preview_material
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(preview)
	preview.hide()

	for index in range(TOOL_NAMES.size()):
		var slot := PanelContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = Vector2(112, 44)
		var title := Label.new()
		title.text = "%d   %s" % [index + 1, TOOL_NAMES[index]]
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(title)
		toolbar.add_child(slot)
	_update_toolbar()


func set_active(active: bool) -> void:
	toolbar.visible = active
	if not active:
		cancel()


func cancel() -> void:
	click_requested = false
	carried = null
	preview.hide()


func handle_event(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
			var new_slot := int(event.physical_keycode - KEY_1)
			if new_slot != selected:
				cancel()
				selected = new_slot
				_update_toolbar()
			return true
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			cancel()
			selected = posmod(selected + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), TOOL_NAMES.size())
			_update_toolbar()
			return true
		if selected == MOVE_TOOL and event.button_index == MOUSE_BUTTON_LEFT:
			click_requested = true
			return true
		if event.button_index == MOUSE_BUTTON_RIGHT and is_instance_valid(carried):
			cancel()
			return true
	return false


func _update_toolbar() -> void:
	for index in range(toolbar.get_child_count()):
		var slot: PanelContainer = toolbar.get_child(index)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#173d4b") if index == selected else Color("#141f29")
		style.border_color = Color("#7ee8cf") if index == selected else Color("#435666")
		style.set_border_width_all(2 if index == selected else 1)
		style.set_corner_radius_all(5)
		slot.add_theme_stylebox_override("panel", style)


func update_target(camera: Camera3D, player: CollisionObject3D, ship: RigidBody3D, reach: float) -> String:
	if selected != MOVE_TOOL:
		return "%s · Placeholder" % TOOL_NAMES[selected]
	if is_instance_valid(carried):
		return _update_carried_preview(camera, player, ship)
	var origin := camera.global_position
	var end := origin - camera.global_basis.z * (reach + 5.0)
	var query := PhysicsRayQueryParameters3D.create(origin, end, SURFACE_LAYER | PART_LAYER, [player.get_rid()])
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var in_reach: bool = not hit.is_empty() and player.global_position.distance_to(hit.position) <= reach
	var clicked := click_requested
	click_requested = false

	if in_reach and hit.collider is PlaceablePart:
		var visual: MeshInstance3D = hit.collider.visual
		# Prepare the preview while aiming so pickup usually only toggles visibility.
		if preview.mesh != visual.mesh:
			preview.mesh = visual.mesh
		if clicked:
			carried = hit.collider
			carry_shape.radius = preview.mesh.get_aabb().size.length() * 0.5
			return _update_carried_preview(camera, player, ship)
		return "LMB  Pick up part"
	return ""


func _update_carried_preview(camera: Camera3D, player: CollisionObject3D, ship: RigidBody3D) -> String:
	var clicked := click_requested
	click_requested = false
	var origin := player.global_position + Vector3.UP * CARRY_HEIGHT
	var motion := -camera.global_basis.z * CARRY_DISTANCE
	var space := get_world_3d().direct_space_state
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = carry_shape
	sweep.transform.origin = origin
	sweep.collision_mask = SURFACE_LAYER
	sweep.exclude = [player.get_rid()]

	# Sweep the part's bounding sphere, like a spring arm, from the player toward the aim.
	# Check the starting pose too, since a cast ignores shapes it already overlaps.
	var contact := space.get_rest_info(sweep)
	var distance := 0.0
	if contact.is_empty():
		sweep.motion = motion
		var travel := space.cast_motion(sweep)
		distance = travel[0]
		if travel[1] < 1.0:
			sweep.motion = Vector3.ZERO
			sweep.transform.origin = origin + motion * travel[1] + motion.normalized() * SURFACE_GAP
			contact = space.get_rest_info(sweep)

	var can_place := false
	if ship != null:
		if carried.mount == PlaceablePart.Mount.EXTERIOR:
			var outside := _exterior_contact(space, ship, origin, motion)
			# A solid obstacle in front of the envelope blocks attachment.
			if not outside.is_empty() and (contact.is_empty() or contact.rid == ship.get_rid() or
					(outside.point - origin).dot(motion) <= (contact.point - origin).dot(motion)):
				contact = outside
				can_place = true
		else:
			can_place = carried.accepts_hull_contact(ship, contact)
	preview.global_transform = Transform3D(camera.global_basis, origin + motion * distance)
	if can_place:
		var pose := carried.placement_pose(ship, contact.point, contact.normal, camera.global_basis)
		preview.global_transform = pose
		if clicked:
			if carried.get_parent() != ship:
				carried.reparent(ship)
			carried.global_transform = pose
			cancel()
			return "Part attached"

	preview_material.albedo_color = Color(0.3, 1.0, 0.67, 0.5) if can_place else Color(1.0, 0.2, 0.2, 0.5)
	preview.show()
	return "LMB  Attach part     RMB  Cancel" if can_place else "Aim at the ship     RMB  Cancel"


func _exterior_contact(space: PhysicsDirectSpaceState3D, ship: RigidBody3D, origin: Vector3, motion: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + motion, PlaceablePart.EXTERIOR_LAYER)
	query.collide_with_bodies = false
	query.collide_with_areas = true
	query.hit_from_inside = true
	var hit := space.intersect_ray(query)
	# A ray starting inside the solid envelope reports a zero normal.
	if hit.is_empty() or hit.collider.get_parent() != ship or hit.normal == Vector3.ZERO:
		return {}
	return {"point": hit.position, "normal": hit.normal}
