extends Node3D

const WingPart := preload("res://tools/wing_part.gd")
const SalvagePulse := preload("res://tools/salvage_pulse.gd")

const TOOL_NAMES := ["Survey", "Move / Place", "Repair", "Salvage"]
const MOVE_TOOL := 1
const SALVAGE_TOOL := 3
const SALVAGE_INTERVAL := 0.5
const PART_LAYER := 2
const SURFACE_LAYER := 1
const SURFACE_GAP := 0.015
const CARRY_DISTANCE := 4.0
const CARRY_HEIGHT := 0.45

@export var toolbar: HBoxContainer
var selected := MOVE_TOOL
var carried: PlaceablePart
var click_requested := false
var engine_rotation := 0.0
var carry_shape := SphereShape3D.new()
var preview_material := StandardMaterial3D.new()
var preview := MeshInstance3D.new()
var salvage_pulse := SalvagePulse.new()
var salvage_requested := false
var salvage_held := false
var salvage_cooldown := 0.0


func _ready() -> void:
	add_child(salvage_pulse)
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
	salvage_requested = false
	salvage_held = false
	salvage_cooldown = 0.0
	engine_rotation = 0.0
	carried = null
	preview.hide()


func handle_event(event: InputEvent) -> bool:
	if selected == SALVAGE_TOOL and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		salvage_held = event.pressed
		salvage_requested = salvage_requested or event.pressed
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R and carried is EnginePart:
			engine_rotation = fposmod(engine_rotation + deg_to_rad(15.0), TAU)
			return true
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


func update_target(camera: Camera3D, player: CollisionObject3D, ship: RigidBody3D, reach: float, delta: float) -> String:
	if selected == SALVAGE_TOOL:
		_update_salvage(camera, player, delta)
		return "LMB  Salvage pulse"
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
		if hit.collider is EnginePart:
			return "LMB  Pick up engine (%.0f N)" % hit.collider.engine_power
		return "LMB  Pick up part"
	return ""


func _update_salvage(camera: Camera3D, player: CollisionObject3D, delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		salvage_held = false
		salvage_requested = false
		return
	salvage_cooldown -= delta
	salvage_held = salvage_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if salvage_requested or (salvage_held and salvage_cooldown <= 0.0):
		var aim := -camera.global_basis.z.normalized()
		var origin := player.global_position + player.global_basis * Vector3(0.44, 0.3, -0.35)
		salvage_pulse.fire(origin, aim, SURFACE_LAYER | PlaceablePart.SOLID_LAYER)
		salvage_cooldown = SALVAGE_INTERVAL
	salvage_requested = false


func _update_carried_preview(camera: Camera3D, player: CollisionObject3D, ship: RigidBody3D) -> String:
	var clicked := click_requested
	click_requested = false
	var aim := -camera.global_basis.z.normalized()
	var pivot := player.global_position + Vector3.UP * CARRY_HEIGHT
	# Start on the crosshair ray at the player's depth, clear of the camera near plane.
	var depth := (pivot - camera.global_position).dot(aim)
	var origin := camera.global_position + aim * maxf(depth, camera.near + carry_shape.radius)
	var motion := aim * CARRY_DISTANCE
	var space := get_world_3d().direct_space_state
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = carry_shape
	sweep.transform.origin = origin
	sweep.collision_mask = SURFACE_LAYER | PlaceablePart.SOLID_LAYER
	# The original remains solid for the player while its own preview can pass it.
	sweep.exclude = [player.get_rid(), carried.solid_body.get_rid()]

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
	var set_down := false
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
	if not can_place and carried is WingPart:
		var floor_query := PhysicsRayQueryParameters3D.create(origin, origin + motion, sweep.collision_mask, sweep.exclude)
		var floor_hit := space.intersect_ray(floor_query)
		if not floor_hit.is_empty() and floor_hit.collider is StaticBody3D and floor_hit.normal.dot(Vector3.UP) > 0.99:
			contact = {"point": floor_hit.position}
			can_place = true
			set_down = true
	preview.global_transform = Transform3D(camera.global_basis, origin + motion * distance)
	if can_place:
		var aim_basis := camera.global_basis
		if not set_down and (carried is EnginePart or carried is WingPart):
			var forward := (-ship.global_basis.z).slide(contact.normal)
			if forward.length_squared() > 0.001:
				aim_basis = Basis.looking_at(forward.normalized(), contact.normal)
			if carried is EnginePart:
				aim_basis = aim_basis.rotated(contact.normal, engine_rotation)
		var pose: Transform3D
		if set_down:
			pose = carried.resting_pose(contact.point)
		else:
			pose = carried.placement_pose(ship, contact.point, contact.normal, aim_basis)
		preview.global_transform = pose
		var overlap := PhysicsShapeQueryParameters3D.new()
		overlap.shape = carried.pickup_shape.shape
		overlap.transform = pose * carried.pickup_shape.transform
		overlap.collision_mask = SURFACE_LAYER | PlaceablePart.SOLID_LAYER | player.collision_layer
		# Hull contact is already validated. Check the actual final volume against nearby bodies.
		overlap.exclude = [carried.solid_body.get_rid()]
		if not set_down:
			overlap.exclude.append(ship.get_rid())
		can_place = space.intersect_shape(overlap, 1).is_empty()
		if not can_place:
			preview_material.albedo_color = Color(1.0, 0.2, 0.2, 0.5)
			preview.show()
			return "Placement blocked     RMB  Cancel"
		if clicked:
			var destination: Node = get_parent() if set_down else ship
			if carried.get_parent() != destination:
				carried.reparent(destination)
			carried.global_transform = pose
			cancel()
			return "Wing set down" if set_down else "Part attached"

	preview_material.albedo_color = Color(0.3, 1.0, 0.67, 0.5) if can_place else Color(1.0, 0.2, 0.2, 0.5)
	preview.show()
	if set_down:
		return "LMB  Set wing down     RMB  Cancel"
	if can_place and carried is EnginePart:
		return "LMB  Attach engine     R  Rotate %d°     RMB  Cancel" % roundi(rad_to_deg(engine_rotation))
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
