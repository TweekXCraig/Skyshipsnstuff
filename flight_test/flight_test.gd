extends Node3D

const CHASE_OFFSET := Vector3(0.0, 4.6, 11.5)
const LOOK_OFFSET := Vector3(0.0, 1.15, -5.0)
const CAMERA_RESPONSE := 6.0
const INTERACTION_DISTANCE := 12.0
const HELM_POSITION := Vector3(0.0, 2.13, -0.3)
const EXIT_POSITION := Vector3(0.0, 3.3, 1.4)

var interaction_requested := false

@onready var ship = $Skyship
@onready var player = $FloatPlayer
@onready var chase_camera: Camera3D = $ChaseCamera
@onready var readout: Label = $HUD/Readout
@onready var controls: Label = $HUD/Controls
@onready var reticle: Label = $HUD/Reticle
@onready var launch_deck: StaticBody3D = $LaunchDeck


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	chase_camera.global_transform = player.camera_pose()


func _physics_process(_delta: float) -> void:
	if ship.is_piloted:
		if interaction_requested:
			_leave_helm()
	else:
		var can_board := _aims_at_ship()
		readout.text = "E  Steer ship" if can_board else "Aim at the ship to steer"
		if interaction_requested and can_board:
			_take_helm()
	interaction_requested = false


func _process(delta: float) -> void:
	if ship.is_piloted:
		var heading_frame := Transform3D(ship.level_basis(), ship.global_position)
		var camera_position := heading_frame * CHASE_OFFSET
		var focus: Vector3 = heading_frame * LOOK_OFFSET
		var target := Transform3D(Basis.IDENTITY, camera_position).looking_at(focus)
		var blend := 1.0 - exp(-CAMERA_RESPONSE * delta)
		chase_camera.global_transform = chase_camera.global_transform.interpolate_with(target, blend)

		var horizontal_speed := Vector2(ship.linear_velocity.x, ship.linear_velocity.z).length()
		var altitude := maxf(0.0, ship.position.y - launch_deck.position.y - 1.25)
		var mode := "LANDED" if ship.grounded else "IN FLIGHT"
		readout.text = "%s    ALT %04.1f m    SPD %04.1f m/s" % [mode, altitude, horizontal_speed]
	else:
		chase_camera.global_transform = player.camera_pose()

	if ship.position.y < -32.0:
		set_process(false)
		get_tree().call_deferred("reload_current_scene")


func _aims_at_ship() -> bool:
	var origin := chase_camera.global_position
	var end := origin - chase_camera.global_basis.z * (INTERACTION_DISTANCE + 5.0)
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") == ship and player.global_position.distance_to(hit.position) <= INTERACTION_DISTANCE


func _take_helm() -> void:
	player.set_piloting(true)
	player.reparent(ship, false)
	player.position = HELM_POSITION
	player.rotation = Vector3.ZERO
	ship.is_piloted = true
	reticle.hide()
	controls.text = "W/S  Thrust     A/D  Yaw     Mouse  Pitch/Roll     Space/C  Climb/Descend     E  Leave helm     R  Reset"


func _leave_helm() -> void:
	player.reparent(self)
	player.global_position = ship.global_transform * EXIT_POSITION
	player.global_rotation = Vector3(0.0, ship.global_rotation.y, 0.0)
	player.look_pitch = 0.0
	player.set_piloting(false)
	ship.is_piloted = false
	chase_camera.global_transform = player.camera_pose()
	reticle.show()
	readout.text = "Aim at the ship to steer"
	controls.text = "WASD  Float     Space/C  Up/Down     Mouse  Look     E  Steer     R  Reset"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if ship.is_piloted:
			ship.steer_with_mouse(event.screen_relative)
		else:
			player.look_with_mouse(event.relative)
	elif event.is_action_pressed("interact"):
		interaction_requested = true
	elif event.is_action_pressed("reset_flight"):
		get_tree().call_deferred("reload_current_scene")
