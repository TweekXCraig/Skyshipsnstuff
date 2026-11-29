extends Node3D

const TOOL_NAMES := ["Survey", "Move / Place", "Repair", "Salvage"]
const MOVE_TOOL := 1
const PART_LAYER := 2
const SURFACE_LAYER := 1
const SURFACE_GAP := 0.015
const PLACEMENT_CHECK_INTERVAL_MS := 50

@export var toolbar: HBoxContainer
var selected := MOVE_TOOL
var carried: Area3D
var click_requested := false
var next_placement_check_ms := 0
var preview := MeshInstance3D.new()


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.3, 1.0, 0.67, 0.5)
	preview.material_override = material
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
	next_placement_check_ms = 0
	if is_instance_valid(carried):
		carried.get_node("Visual").show()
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
	var carrying := is_instance_valid(carried)
	if carrying:
		var now := Time.get_ticks_msec()
		# Reuse the preview between checks. A click always checks the current aim.
		if not click_requested and now < next_placement_check_ms:
			return "LMB  Attach part     RMB  Cancel" if preview.visible else "Aim at the ship     RMB  Cancel"
		next_placement_check_ms = now + PLACEMENT_CHECK_INTERVAL_MS
	var mask := SURFACE_LAYER if carrying else SURFACE_LAYER | PART_LAYER
	var origin := camera.global_position
	var end := origin - camera.global_basis.z * (reach + 5.0)
	var query := PhysicsRayQueryParameters3D.create(origin, end, mask, [player.get_rid()])
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var in_reach: bool = not hit.is_empty() and player.global_position.distance_to(hit.position) <= reach
	var clicked := click_requested
	click_requested = false

	if is_instance_valid(carried):
		var can_place: bool = in_reach and ship != null and hit.collider == ship
		preview.visible = can_place
		if not can_place:
			return "Carrying part. Aim at the ship · RMB to cancel"
		preview.global_transform = _placement_pose(hit, camera)
		if clicked:
			carried.reparent(ship)
			carried.global_transform = preview.global_transform
			cancel()
			return "Part attached"
		return "LMB  Attach part     RMB  Cancel"

	if in_reach and hit.collider is Area3D and hit.collider.is_in_group("ship_parts"):
		var visual: MeshInstance3D = hit.collider.get_node("Visual")
		# Prepare the preview while aiming so pickup usually only toggles visibility.
		if preview.mesh != visual.mesh:
			preview.mesh = visual.mesh
		if clicked:
			carried = hit.collider
			visual.hide()
			return "Carrying part. Aim at the ship · RMB to cancel"
		return "LMB  Pick up part"
	return ""


func _placement_pose(hit: Dictionary, camera: Camera3D) -> Transform3D:
	var normal: Vector3 = hit.normal
	var forward := (-camera.global_basis.z).slide(normal)
	if forward.length_squared() < 0.001:
		forward = camera.global_basis.y.slide(normal)
	var rotation := Basis.looking_at(forward, normal)
	var depth := -preview.mesh.get_aabb().position.y
	return Transform3D(rotation, hit.position + normal * (depth + SURFACE_GAP))
