extends Node3D

const INTERACTION_DISTANCE := 12.0
var interaction_requested := false
var materialized_frame: StaticBody3D

@onready var shipyard: StaticBody3D = $Shipyard
@onready var editor = $Shipyard/ShipSpawn/FrameEditor
@onready var player = $FloatPlayer
@onready var editor_camera: Camera3D = $EditorCamera
@onready var readout: Label = $HUD/Readout
@onready var controls: Label = $HUD/Controls
@onready var reticle: Label = $HUD/Reticle


func _ready() -> void:
	_return_to_player()


func _return_to_player() -> void:
	player.set_physics_process(true)
	player.camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	reticle.show()
	controls.offset_top = -46.0
	controls.text = "WASD  Float     Space/C  Up/Down     Mouse  Look"
	if materialized_frame == null:
		controls.text += "     E  Edit frame"


func _physics_process(_delta: float) -> void:
	if editor.visible or materialized_frame != null:
		return
	var origin: Vector3 = player.camera.global_position
	var end: Vector3 = origin - player.camera.global_basis.z * (INTERACTION_DISTANCE + 5.0)
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var in_reach: bool = hit.get("collider") == shipyard and player.global_position.distance_to(hit.position) <= INTERACTION_DISTANCE
	readout.text = "E  Edit ship frame" if in_reach else "Aim at the shipyard to edit the frame"
	if interaction_requested and in_reach:
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
		editor.open(editor_camera)
		editor_camera.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		reticle.hide()
		controls.offset_top = -72.0
		controls.text = "Click vertex  Select    Drag arrow  Move    Orange +  Extend    Shift+click  Remove\nRMB  Orbit    Wheel  Zoom    Ctrl+Z  Undo    E  Create frame    Enter  Keep draft    Esc  Cancel"
	interaction_requested = false


func _process(_delta: float) -> void:
	$HUD/FPS.text = "%d FPS" % Engine.get_frames_per_second()
	if editor.visible:
		readout.text = editor.status()


func _unhandled_input(event: InputEvent) -> void:
	if editor.visible:
		if event.is_action_pressed("interact"):
			_materialize_frame()
		elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			editor.close(event.physical_keycode != KEY_ESCAPE)
			_return_to_player()
		else:
			editor.handle_event(event)
		return
	if event.is_action_pressed("interact") and materialized_frame == null:
		interaction_requested = true
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.look_with_mouse(event.relative)


func _materialize_frame() -> void:
	materialized_frame = editor.build_physical_frame()
	$Shipyard/MaterializationPoint.add_child(materialized_frame)
	editor.close(true)
	_return_to_player()
	readout.text = "Frame created"
