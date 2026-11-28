extends Node3D

const CHASE_OFFSET := Vector3(0.0, 4.6, 11.5)
const LOOK_OFFSET := Vector3(0.0, 1.15, -5.0)
const CAMERA_RESPONSE := 6.0

var camera_focus: Vector3

@onready var ship = $Skyship
@onready var chase_camera: Camera3D = $ChaseCamera
@onready var readout: Label = $HUD/Readout
@onready var launch_deck: StaticBody3D = $LaunchDeck


func _ready() -> void:
	chase_camera.position = ship.global_transform * CHASE_OFFSET
	camera_focus = ship.global_transform * LOOK_OFFSET
	chase_camera.look_at(camera_focus)


func _process(delta: float) -> void:
	var blend := 1.0 - exp(-CAMERA_RESPONSE * delta)
	chase_camera.position = chase_camera.position.lerp(ship.global_transform * CHASE_OFFSET, blend)
	camera_focus = camera_focus.lerp(ship.global_transform * LOOK_OFFSET, blend)
	chase_camera.look_at(camera_focus)

	var horizontal_speed := Vector2(ship.linear_velocity.x, ship.linear_velocity.z).length()
	var altitude := maxf(0.0, ship.position.y - launch_deck.position.y - 1.25)
	var mode := "LANDED" if ship.grounded else "IN FLIGHT"
	readout.text = "%s    ALT %04.1f m    SPD %04.1f m/s" % [mode, altitude, horizontal_speed]

	if ship.position.y < -32.0:
		set_process(false)
		get_tree().call_deferred("reload_current_scene")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_flight"):
		get_viewport().set_input_as_handled()
		get_tree().call_deferred("reload_current_scene")
