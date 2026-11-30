extends Node3D
## Coordinates the flight-test scene, including player modes, interactions, HUD, and yard layouts.

const WingPart := preload("res://tools/wing_part.gd")

const INTERACTION_DISTANCE := 12.0
const RESPAWN_DROP_DISTANCE := 118.0
const SAVE_PATH := "user://yard-layout.save"
const SAVE_VERSION := 5
const Recipes := preload("res://crafting/recipes.gd")
const InventorySlots := preload("res://player/inventory_slots.gd")
const Catalog := preload("res://crafting/item_catalog.gd")
const MaterialPickup := preload("res://player/material_pickup.gd")
const CraftingBench := preload("res://crafting/crafting_bench.gd")
const StorageBox := preload("res://tools/storage_box.gd")
const CargoChest := preload("res://tools/cargo_chest.gd")
var interaction_requested := false
var grapple_assist_requested := false
var building_frame := false
var materialized_frame
var thrust_handle: Node3D
var lift_handle: Node3D
var interaction_ray := PhysicsRayQueryParameters3D.new()
var displayed_fps := -1
var displayed_mass := Vector3i.ZERO
var displayed_overload := false
var yard_parts: Dictionary = {}
var part_spawn_poses: Dictionary = {}
var player_spawn_pose: Transform3D
var save_notice_until := 0
var save_notice := ""

@onready var shipyard: StaticBody3D = $Shipyard
@onready var editor = $Shipyard/ShipSpawn/FrameEditor
@onready var player = $FloatPlayer
@onready var editor_camera: Camera3D = $EditorCamera
@onready var readout: Label = $HUD/Readout
@onready var fps_label: Label = $HUD/FPS
@onready var ship_mass_label: Label = $HUD/ShipMass
@onready var controls: Label = $HUD/Controls
@onready var reticle: Label = $HUD/Reticle
@onready var part_tools = $PartTools
@onready var inventory_panel = $HUD/Inventory


func _ready() -> void:
	inventory_panel.progression = player.progression
	for box in get_tree().get_nodes_in_group("stationary_storage"):
		if is_ancestor_of(box) and box is StorageBox:
			box.populate_starting_items(player.progression)
	# Each run rewards the first successful transfer into the delivery chest.
	$DeliveryPlatform/DeliveryChest.inventory.received_transfer.connect(_complete_delivery, CONNECT_ONE_SHOT)
	interaction_ray.exclude = [player.get_rid()]
	interaction_ray.collide_with_areas = true
	interaction_ray.collision_mask = 3 | MaterialPickup.PICKUP_LAYER
	player_spawn_pose = player.transform
	for child in get_children():
		if child is PlaceablePart:
			yard_parts[String(child.name)] = child
			part_spawn_poses[child] = child.transform
	_return_to_player()


func _complete_delivery() -> void:
	var rewards := $DeliveryPlatform/Rewards
	var bundles := {Catalog.PINE: 24, Catalog.IRON: 16, Catalog.SKY_CRYSTAL: 8}
	var index := 0
	for id in bundles:
		var pickup := MaterialPickup.new()
		pickup.item_id = id
		pickup.quantity = bundles[id]
		pickup.position.x = (index - 1) * 1.15
		rewards.add_child(pickup)
		index += 1
	$HUD/DeliverySuccess.show()


func _return_to_player() -> void:
	player.set_physics_process(true)
	player.camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	reticle.show()
	part_tools.set_active(true)
	controls.offset_top = -101.0
	controls.offset_bottom = -72.0
	_update_character_controls()


func _update_character_controls() -> void:
	controls.text = "WASD  Float     Space/C  Up/Down     F  Walk" if player.free_float else "WASD  Move     Space  Jump     C  Roll     F  Float"
	controls.text += "     Mouse  Look     1-4 / Wheel  Tools     I  Inventory"
	if materialized_frame == null:
		controls.text += "     E  Edit frame"
	else:
		controls.text += "     E  Use helm"
	controls.text += "     Ctrl+K Save / Ctrl+L Restore"


## Consume world interaction requests during physics so they use the current collision state.
func _physics_process(delta: float) -> void:
	if inventory_panel.visible:
		# Run the bench's output overlap query in the physics step.
		if inventory_panel.craft_requested:
			inventory_panel.craft_requested = false
			var crafted: bool = player.progression.is_recipe_unlocked(inventory_panel.recipe_id) and $CraftingBench.craft_reserved(inventory_panel.recipe_id, inventory_panel.materials)
			inventory_panel.complete_craft("Part crafted" if crafted else "Output pad is blocked", crafted)
		return
	if editor.visible or building_frame:
		return
	if not player.free_float and player.global_position.y < player_spawn_pose.origin.y - RESPAWN_DROP_DISTANCE:
		player.transform = player_spawn_pose
		player.reset_motion()
		part_tools.cancel()
	if materialized_frame != null and materialized_frame.is_piloted:
		if interaction_requested:
			_leave_frame()
		interaction_requested = false
		return
	# Give the Move tool first chance at the click. Grapple assist is the fallback when nothing was or became carried.
	var was_carrying := is_instance_valid(part_tools.carried)
	var tool_hint: String = part_tools.update_target(player.camera, player, materialized_frame, INTERACTION_DISTANCE, delta)
	if grapple_assist_requested:
		grapple_assist_requested = false
		if not player.free_float and not was_carrying and not is_instance_valid(part_tools.carried):
			player.grapple.try_attach(player, player.camera, true)
	if is_instance_valid(part_tools.carried) and not interaction_requested:
		readout.text = tool_hint
		return
	# Aim from the camera, then measure reach from the player. The extra ray length covers the camera offset.
	var origin: Vector3 = player.camera.global_position
	var end: Vector3 = origin - player.camera.global_basis.z * (INTERACTION_DISTANCE + 5.0)
	interaction_ray.from = origin
	interaction_ray.to = end
	var hit := get_world_3d().direct_space_state.intersect_ray(interaction_ray)
	var in_reach: bool = not hit.is_empty() and player.global_position.distance_to(hit.position) <= INTERACTION_DISTANCE
	if in_reach and hit.collider is CraftingBench:
		readout.text = "E  Use crafting bench"
		if interaction_requested:
			_open_inventory(null, "Box", true)
		interaction_requested = false
		return
	if in_reach and hit.collider is StorageBox:
		var caption := "Delivery chest" if hit.collider == $DeliveryPlatform/DeliveryChest else "Box"
		readout.text = "E  Open " + caption.to_lower()
		if interaction_requested:
			_open_inventory(hit.collider.inventory, caption)
		interaction_requested = false
		return
	if in_reach and hit.collider is CargoChest:
		readout.text = "E  Open " + hit.collider.caption.to_lower()
		if not tool_hint.is_empty():
			readout.text += "     " + tool_hint
		if interaction_requested:
			_open_inventory(hit.collider.inventory, hit.collider.caption)
		interaction_requested = false
		return
	if in_reach and hit.collider is MaterialPickup:
		var pickup: MaterialPickup = hit.collider
		readout.text = "E  Pick up %s × %d" % [pickup.item_name(), pickup.quantity]
		if interaction_requested:
			_show_save_notice(pickup.collect_into(inventory_panel.inventory))
		interaction_requested = false
		return
	if materialized_frame != null:
		var helm := hit.get("collider") as PlaceablePart
		var can_board: bool = in_reach and helm != null and helm.get_parent() == materialized_frame and helm.steering_position != null
		if can_board:
			readout.text = "E  Use helm"
			if interaction_requested:
				_board_frame(helm)
		elif not tool_hint.is_empty():
			readout.text = tool_hint
		else:
			readout.text = "Fit a helm to a deck, then aim at it to steer"
		interaction_requested = false
		return
	in_reach = in_reach and hit.collider == shipyard
	readout.text = "E  Edit ship frame" if in_reach else "Aim at the shipyard to edit the frame"
	if interaction_requested and in_reach:
		part_tools.set_active(false)
		player.reset_motion()
		player.set_physics_process(false)
		editor.open(editor_camera)
		editor_camera.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		reticle.hide()
		controls.offset_top = -72.0
		controls.offset_bottom = -16.0
		controls.text = "Click vertex  Select    Drag arrow  Move    Orange +  Extend    Shift+click  Remove\nRMB  Orbit    Wheel  Zoom    Ctrl+Z  Undo    E  Create frame    Enter  Keep draft    Esc  Cancel"
	if not editor.visible and not tool_hint.is_empty():
		readout.text = tool_hint
	interaction_requested = false


## Refresh the HUD. Editor status, helm telemetry, and timed notices can override the world prompt.
func _process(_delta: float) -> void:
	var fps := Engine.get_frames_per_second()
	if fps != displayed_fps:
		fps_label.text = "%d FPS" % fps
		displayed_fps = fps
	_update_ship_mass_readout()
	if editor.visible:
		readout.text = "Building frame…" if building_frame else editor.status()
	elif materialized_frame != null and materialized_frame.is_piloted:
		_update_lever_readout()
	elif building_frame or Time.get_ticks_msec() < save_notice_until:
		readout.text = save_notice


func _update_ship_mass_readout() -> void:
	if materialized_frame == null:
		ship_mass_label.hide()
		return
	var total: float = materialized_frame.mass
	var capacity: float = materialized_frame.lift_capacity
	var reserve := capacity - total
	var mass_readout := Vector3i(roundi(total), roundi(capacity), roundi(absf(reserve)))
	# Near zero, both states round to zero kg but still need different labels.
	var overloaded := reserve < 0.0
	if not ship_mass_label.visible or mass_readout != displayed_mass or overloaded != displayed_overload:
		var load_status := "overloaded" if overloaded else "reserve"
		ship_mass_label.text = "%d / %d kg   %d kg %s" % [mass_readout.x, mass_readout.y, mass_readout.z, load_status]
		displayed_mass = mass_readout
		displayed_overload = overloaded
		ship_mass_label.show()


## Route input to the current mode and queue world actions that require physics queries.
func _unhandled_input(event: InputEvent) -> void:
	if building_frame:
		return
	var inventory_key: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_I
	if inventory_panel.visible:
		if inventory_key or event.is_action_pressed("ui_cancel"):
			inventory_panel.hide()
			_return_to_player()
		return
	if inventory_key and not editor.visible and (materialized_frame == null or not materialized_frame.is_piloted):
		_open_inventory()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.physical_keycode in [KEY_K, KEY_L]:
		if not editor.visible and (materialized_frame == null or not materialized_frame.is_piloted):
			if event.physical_keycode == KEY_K:
				_save_layout()
			else:
				_restore_layout()
		return
	if editor.visible:
		if event.is_action_pressed("interact"):
			_materialize_frame()
		elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			editor.close(event.physical_keycode != KEY_ESCAPE)
			_return_to_player()
		else:
			editor.handle_event(event)
		return
	if materialized_frame == null or not materialized_frame.is_piloted:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not player.free_float and part_tools.selected != part_tools.SALVAGE_TOOL:
			grapple_assist_requested = true
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F:
			player.toggle_free_float()
			_update_character_controls()
			return
		if part_tools.handle_event(event):
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not player.free_float:
			player.grapple_requested = true
			return
	if event.is_action_pressed("interact"):
		interaction_requested = true
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_X:
		if materialized_frame != null and materialized_frame.is_piloted:
			materialized_frame.neutralize_levers()
	elif event.is_action_pressed("ui_cancel"):
		$HUD/PauseMenu.open()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if materialized_frame != null and materialized_frame.is_piloted:
			materialized_frame.steer_with_mouse(event.screen_relative)
		else:
			player.look_with_mouse(event.relative)


func _open_inventory(storage: RefCounted = null, caption := "Box", crafting := false) -> void:
	interaction_requested = false
	save_notice_until = 0
	player.reset_motion()
	player.set_physics_process(false)
	part_tools.set_active(false)
	reticle.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if crafting:
		inventory_panel.open_crafting()
	else:
		inventory_panel.open(storage, caption)


## Yield before building so the editor can show build status while colliders are generated.
func _materialize_frame() -> void:
	building_frame = true
	await get_tree().process_frame
	materialized_frame = await editor.build_physical_frame()
	_spawn_at_yard(materialized_frame)
	editor.close(true)
	building_frame = false
	_return_to_player()
	readout.text = "Frame created. Fit a helm to a deck to steer."


## Save fitted parts in ship-local coordinates. Scene-owned parts use their original yard names as IDs.
func _save_layout(save_path := SAVE_PATH) -> void:
	if materialized_frame == null:
		_show_save_notice("Create a frame before saving")
		return
	var attachments := {}
	var chest_contents := {}
	for id in yard_parts:
		var part: PlaceablePart = yard_parts[id]
		if part.get_parent() == materialized_frame:
			attachments[id] = part.transform
			if part is CargoChest:
				chest_contents[id] = part.inventory.stacks
	# Crafted storage boxes carry inventory and use their own record format.
	var crafted_boxes: Array[Dictionary] = []
	var crafted_parts: Array[Dictionary] = []
	for child in materialized_frame.get_children():
		if child is CargoChest and child.crafted_wood_id != 0:
			crafted_boxes.append({
				"wood_id": child.crafted_wood_id,
				"mass_kg": child.part_mass,
				"pose": child.transform,
				"stacks": child.inventory.stacks,
			})
		elif child is PlaceablePart and not child.crafted_recipe_id.is_empty():
			var record := {
				"recipe_id": child.crafted_recipe_id,
				"materials": child.crafted_materials,
				"mass_kg": child.part_mass,
				"pose": child.transform,
			}
			if child is EnginePart:
				record.engine_power = child.engine_power
			if child is WingPart:
				record.steering_bonus = child.steering_bonus
			crafted_parts.append(record)
	# Finish writing the temporary file before replacing the previous save.
	var temporary := save_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		_show_save_notice("Could not open the layout for saving")
		return
	file.store_var({
		"version": SAVE_VERSION,
		"frame": editor.stations,
		"attachments": attachments,
		"chest_contents": chest_contents,
		"crafted_boxes": crafted_boxes,
		"crafted_parts": crafted_parts,
	})
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, save_path)
	_show_save_notice("Saved Yard Layout" if error == OK else "Could not save Yard Layout")


## Validate the layout and prepare inventories before replacing the live ship.
func _restore_layout(save_path := SAVE_PATH) -> void:
	if not FileAccess.file_exists(save_path):
		_show_save_notice("No Yard Layout saved yet")
		return
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		_show_save_notice("Could not read Yard Layout")
		return
	var layout: Variant = file.get_var(false)
	file.close()
	if not layout is Dictionary or layout.get("version") not in [1, 2, 3, 4, SAVE_VERSION] or not layout.get("frame") is Array or not layout.get("attachments") is Dictionary:
		_show_save_notice("Yard Layout is damaged or uses an unsupported version")
		return
	var attachments: Dictionary = layout.attachments
	# Older layout files have no chest contents and restore fitted chests empty.
	var chest_contents: Variant = layout.get("chest_contents", {})
	if not chest_contents is Dictionary:
		_show_save_notice("Yard Layout contains invalid chest contents")
		return
	for id in chest_contents:
		if not attachments.has(id) or not yard_parts.get(id) is CargoChest:
			_show_save_notice("Yard Layout contains an unknown cargo chest")
			return
	var restored_contents := {}
	for id in attachments:
		var pose: Variant = attachments[id]
		if not yard_parts.has(id) or not pose is Transform3D or not pose.is_finite():
			_show_save_notice("Yard Layout contains an unknown part or invalid pose")
			return
		var chest := yard_parts[id] as CargoChest
		if chest != null:
			var inventory := chest.inventory.restored_copy(chest_contents.get(id, []))
			if inventory == null:
				_show_save_notice("Yard Layout contains invalid chest contents")
				return
			restored_contents[id] = inventory
	var crafted_boxes: Variant = layout.get("crafted_boxes", [])
	if not crafted_boxes is Array:
		_show_save_notice("Yard Layout contains invalid crafted boxes")
		return
	var restored_boxes: Array[Dictionary] = []
	var box_grid := InventorySlots.new(Vector2i(4, 4))
	for record in crafted_boxes:
		if not record is Dictionary:
			_show_save_notice("Yard Layout contains an invalid crafted box")
			return
		var wood_id: Variant = record.get("wood_id")
		var mass_kg: Variant = record.get("mass_kg")
		var pose: Variant = record.get("pose")
		if not wood_id is int or CraftingBench.preview(wood_id).has("error") \
				or not (mass_kg is float or mass_kg is int) or not is_finite(float(mass_kg)) \
				or mass_kg <= 0 or not pose is Transform3D or not pose.is_finite():
			_show_save_notice("Yard Layout contains an invalid crafted box")
			return
		var box_inventory := box_grid.restored_copy(record.get("stacks"))
		if box_inventory == null:
			_show_save_notice("Yard Layout contains invalid crafted box contents")
			return
		restored_boxes.append({
			"wood_id": wood_id,
			"mass_kg": mass_kg,
			"pose": pose,
			"stacks": box_inventory.stacks,
		})
	var crafted_parts: Variant = layout.get("crafted_parts", [])
	if not crafted_parts is Array:
		_show_save_notice("Yard Layout contains invalid crafted parts")
		return
	var restored_parts: Array[Dictionary] = []
	for record in crafted_parts:
		var part := _validate_crafted_part(record)
		if part.is_empty():
			_show_save_notice("Yard Layout contains an invalid crafted part")
			return
		restored_parts.append(part)
	if not editor.restore_draft(layout.frame):
		_show_save_notice("Yard Layout contains an invalid frame")
		return

	building_frame = true
	interaction_requested = false
	part_tools.set_active(false)
	player.set_physics_process(false)
	_show_save_notice("Restoring Yard Layout")
	await get_tree().process_frame
	# Build the replacement first. Detach reusable yard parts before freeing the old ship.
	var restored: RigidBody3D = await editor.build_physical_frame()
	for id in yard_parts:
		var part: PlaceablePart = yard_parts[id]
		if part.get_parent() != self:
			part.reparent(self, false)
		part.transform = part_spawn_poses[part]
	if materialized_frame != null:
		materialized_frame.get_parent().remove_child(materialized_frame)
		materialized_frame.queue_free()
	materialized_frame = restored
	_spawn_at_yard(restored)
	for id in attachments:
		var part: PlaceablePart = yard_parts[id]
		part.reparent(restored, false)
		part.transform = attachments[id]
		if part is CargoChest:
			part.inventory.stacks = restored_contents[id].stacks
	for record in restored_parts:
		var part := CraftingBench.make_part(record.recipe_id, record.materials, record.stats)
		part.transform = record.pose
		restored.add_child(part, true)
	for record in restored_boxes:
		var box := CraftingBench.make_box(record.wood_id, record.mass_kg)
		box.inventory.stacks = record.stacks
		box.transform = record.pose
		restored.add_child(box, true)
	player.transform = player_spawn_pose
	player.reset_motion()
	building_frame = false
	_return_to_player()
	_show_save_notice("Restored Yard Layout")


func _validate_crafted_part(record: Variant) -> Dictionary:
	if not record is Dictionary:
		return {}
	var id: Variant = record.get("recipe_id")
	var materials: Variant = record.get("materials")
	var pose: Variant = record.get("pose")
	var mass_kg: Variant = record.get("mass_kg")
	if not id is String or not materials is Dictionary or not pose is Transform3D or not pose.is_finite():
		return {}
	if not (mass_kg is float or mass_kg is int) or not is_finite(float(mass_kg)) or mass_kg <= 0:
		return {}
	var recipe: Dictionary = Recipes.RECIPES.get(id, {})
	if not recipe.has("scene"):
		return {}
	var stats := Recipes.preview(id, materials)
	if stats.has("error") or stats.output_id == Catalog.STORAGE_BOX:
		return {}
	# Preserve the part's as-built stats across recipe balance changes.
	stats.weight_kg = mass_kg
	if stats.has("engine_power"):
		var power: Variant = record.get("engine_power")
		if not (power is float or power is int) or not is_finite(float(power)) or power < 0:
			return {}
		stats.engine_power = power
	if stats.has("steering_bonus"):
		var bonus: Variant = record.get("steering_bonus")
		if not bonus is Vector3 or not bonus.is_finite() or bonus != bonus.abs():
			return {}
		stats.steering_bonus = bonus
	return {"recipe_id": id, "materials": materials, "pose": pose, "stats": stats}


func _show_save_notice(message: String) -> void:
	save_notice = message
	readout.text = message
	save_notice_until = Time.get_ticks_msec() + 1800


func _spawn_at_yard(ship: RigidBody3D) -> void:
	# Keep wide hulls clear of the pedestal while leaving a walkable approach.
	ship.position.x = maxf(0.0, float(ship.engine_reference_half_width) + 1.8 - 5.5)
	$Shipyard/MaterializationPoint.add_child(ship)


## Parent the player to the ship so the helm position follows the moving frame.
func _board_frame(helm: PlaceablePart) -> void:
	thrust_handle = helm.get_node_or_null("ThrustLever") as Node3D
	lift_handle = helm.get_node_or_null("LiftLever") as Node3D
	part_tools.set_active(false)
	controls.offset_top = -46.0
	controls.offset_bottom = -16.0
	player.set_piloting(true)
	player.reparent(materialized_frame, false)
	player.global_transform = helm.steering_position.global_transform
	materialized_frame.begin_piloting()
	materialized_frame.freeze = false
	player.steering_camera.make_current()
	reticle.hide()
	_update_lever_readout()
	controls.text = "W/S  Thrust lever    Space/C  Lift lever    X  Neutral    A/D  Yaw    Mouse  Pitch/Roll    E  Leave helm"


func _leave_frame() -> void:
	thrust_handle = null
	lift_handle = null
	var exit_point: Vector3 = player.global_position + Vector3.UP * 0.9
	var center: Vector3 = materialized_frame.to_global(materialized_frame.center_of_mass)
	# Turning adds tangential velocity at the helm relative to the ship's center.
	var exit_velocity: Vector3 = materialized_frame.linear_velocity + materialized_frame.angular_velocity.cross(player.global_position - center)
	player.reparent(self)
	player.global_position = exit_point
	player.global_rotation = Vector3(0.0, materialized_frame.global_rotation.y, 0.0)
	player.set_piloting(false)
	player.inherit_helm_velocity(exit_velocity)
	materialized_frame.is_piloted = false
	_return_to_player()


func _update_lever_readout() -> void:
	readout.text = "Thrust %s     Lift %s" % [
		_format_lever(materialized_frame.thrust_lever),
		_format_lever(materialized_frame.elevation_lever),
	]
	var limits: Vector3 = materialized_frame.steering_limits()
	readout.text += "\nPitch %.1f°    Yaw %.1f°/s    Roll %.1f°" % [limits.x, limits.y, limits.z]
	if thrust_handle != null:
		thrust_handle.rotation.x = -materialized_frame.thrust_lever * deg_to_rad(38.0)
	if lift_handle != null:
		lift_handle.rotation.x = -materialized_frame.elevation_lever * deg_to_rad(38.0)


func _format_lever(setting: float) -> String:
	var percent := "%+d%%" % roundi(setting * 100.0)
	return "Neutral (%s)" % percent if is_zero_approx(materialized_frame.lever_output(setting)) else percent
