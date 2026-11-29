class_name PlaceablePart
extends Area3D

enum Mount { UPRIGHT_DECK, SURFACE, EXTERIOR }

const EXTERIOR_LAYER := 4
const SOLID_LAYER := 8

## Local +Y points away from the mounting surface. Upright mounts use the ship's +Y.
@export var mount: Mount = Mount.SURFACE
## Optional seat used by parts that provide ship steering.
@export var steering_position: Marker3D
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:kg") var part_mass := 0.0
@export_range(0.0, 2.0, 0.005, "or_greater", "suffix:m") var mount_gap := 0.015

@onready var visual: MeshInstance3D = $Visual
@onready var pickup_shape: CollisionShape3D = $PickupShape
var solid_body: AnimatableBody3D
var crafted_recipe_id := ""
var crafted_materials: Dictionary = {}


func _ready() -> void:
	# Keep physical collision separate from the pickup Area3D and the ship's hull shapes.
	# Only character movement, camera and placement sweeps query this layer.
	var collider := CollisionShape3D.new()
	collider.shape = pickup_shape.shape
	collider.transform = pickup_shape.transform
	solid_body = AnimatableBody3D.new()
	solid_body.sync_to_physics = false
	solid_body.collision_layer = SOLID_LAYER
	solid_body.collision_mask = 0
	solid_body.add_child(collider)
	add_child(solid_body)


func accepts_hull_contact(ship: RigidBody3D, contact: Dictionary) -> bool:
	if contact.is_empty() or contact.rid != ship.get_rid() or mount == Mount.EXTERIOR:
		return false
	if mount == Mount.SURFACE:
		return true
	var owner_id := ship.shape_find_owner(contact.shape)
	var collider := ship.shape_owner_get_owner(owner_id)
	return collider.has_meta("deck_surface") and contact.normal.dot(ship.global_basis.y.normalized()) >= cos(deg_to_rad(5.1))


func placement_pose(ship: RigidBody3D, point: Vector3, normal: Vector3, aim: Basis) -> Transform3D:
	var up := ship.global_basis.y.normalized() if mount == Mount.UPRIGHT_DECK else normal
	var forward := (-aim.z).slide(up)
	if forward.length_squared() < 0.001:
		forward = aim.y.slide(up)
	var rotation := Basis.looking_at(forward, up)
	# Account for the mesh footprint when an upright part sits on a slightly sloped deck.
	var local_normal := rotation.inverse() * normal
	var bounds := visual.mesh.get_aabb()
	var clearance := bounds.size.abs().dot(local_normal.abs()) * 0.5 - bounds.get_center().dot(local_normal)
	return Transform3D(rotation, point + normal * (clearance + mount_gap))
