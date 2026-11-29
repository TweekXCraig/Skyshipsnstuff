extends Node3D

const INTERACTION_DISTANCE := 12.0
var interaction_requested := false
var building_frame := false
var materialized_frame

@onready var shipyard: StaticBody3D = $Shipyard
@onready var editor = $Shipyard/ShipSpawn/FrameEditor
@onready var player = $FloatPlayer
@onready var editor_camera: Camera3D = $EditorCamera
@onready var readout: Label = $HUD/Readout
@onready var controls: Label = $HUD/Controls
@onready var reticle: Label = $HUD/Reticle
@onready var part_tools = $PartTools


func _ready() -> void:
	_return_to_player()


func _return_to_player() -> void:
	player.set_physics_process(true)
	player.camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	reticle.show()
	part_tools.set_active(true)
	controls.offset_top = -101.0
	controls.offset_bottom = -72.0
	controls.text = "WASD  Float     Space/C  Up/Down     Mouse  Look     1-4 / Wheel  Tools"
	if materialized_frame == null:
		controls.text += "     E  Edit frame"
	else:
		controls.text += "     E  Use helm"


func _physics_process(_delta: float) -> void:
	if editor.visible:
		return
	if materialized_frame != null and materialized_frame.is_piloted:
		if interaction_requested:
			_leave_frame()
		interaction_requested = false
		return
	var tool_hint: String = part_tools.update_target(player.camera, player, materialized_frame, INTERACTION_DISTANCE)
	if is_instance_valid(part_tools.carried) and not interaction_requested:
		readout.text = tool_hint
		return
	var origin: Vector3 = player.camera.global_position
	var end: Vector3 = origin - player.camera.global_basis.z * (INTERACTION_DISTANCE + 5.0)
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [player.get_rid()]
	query.collide_with_areas = materialized_frame != null
	query.collision_mask = 3 if materialized_frame != null else 1
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var in_reach: bool = not hit.is_empty() and player.global_position.distance_to(hit.position) <= INTERACTION_DISTANCE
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
		player.velocity = Vector3.ZERO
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


func _process(delta: float) -> void:
	$HUD/FPS.text = "%d FPS" % Engine.get_frames_per_second()
	if editor.visible:
		readout.text = "Building frame…" if building_frame else editor.status()
	elif materialized_frame != null and materialized_frame.is_piloted:
		_update_flight_camera(1.0 - exp(-6.0 * delta))


func _unhandled_input(event: InputEvent) -> void:
	if building_frame:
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
	if (materialized_frame == null or not materialized_frame.is_piloted) and part_tools.handle_event(event):
		return
	if event.is_action_pressed("interact"):
		interaction_requested = true
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if materialized_frame != null and materialized_frame.is_piloted:
			materialized_frame.steer_with_mouse(event.screen_relative)
		else:
			player.look_with_mouse(event.relative)


func _materialize_frame() -> void:
	building_frame = true
	await get_tree().process_frame
	materialized_frame = await editor.build_physical_frame()
	$Shipyard/MaterializationPoint.add_child(materialized_frame)
	editor.close(true)
	building_frame = false
	_return_to_player()
	readout.text = "Frame created. Fit a helm to a deck to steer."


func _board_frame(helm: PlaceablePart) -> void:
	part_tools.set_active(false)
	controls.offset_top = -46.0
	controls.offset_bottom = -16.0
	player.set_piloting(true)
	player.reparent(materialized_frame, false)
	player.global_transform = helm.steering_position.global_transform
	materialized_frame.begin_piloting()
	materialized_frame.freeze = false
	editor_camera.make_current()
	_update_flight_camera(1.0)
	reticle.hide()
	readout.text = "Piloting frame"
	controls.text = "W/S  Thrust    A/D  Yaw    Mouse  Pitch/Roll    Space/C  Up/Down    E  Leave helm"


func _leave_frame() -> void:
	var exit_point: Vector3 = player.global_position + Vector3.UP * 0.9
	player.reparent(self)
	player.global_position = exit_point
	player.global_rotation = Vector3(0.0, materialized_frame.global_rotation.y, 0.0)
	player.set_piloting(false)
	materialized_frame.is_piloted = false
	_return_to_player()


func _update_flight_camera(blend: float) -> void:
	var heading: Basis = materialized_frame.level_basis()
	var focus: Vector3 = player.global_position
	var position := focus + heading * Vector3(0.0, 4.0, 11.5)
	var target := Transform3D(Basis.IDENTITY, position).looking_at(focus - heading.z * 3.0)
	editor_camera.global_transform = editor_camera.global_transform.interpolate_with(target, blend)
