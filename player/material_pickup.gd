extends Area3D

const InventorySlots := preload("res://player/inventory_slots.gd")
const PICKUP_LAYER := 16

@export var item_id := "timber"
@export var quantity := 12


func _ready() -> void:
	collision_layer = PICKUP_LAYER
	collision_mask = 0
	monitoring = false
	var item: Dictionary = InventorySlots.ITEMS[item_id]
	var box := BoxMesh.new()
	box.size = Vector3(0.72, 0.36, 0.52)
	var material := StandardMaterial3D.new()
	material.albedo_color = item.color
	box.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = box
	add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = box.size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)


func item_name() -> String:
	return InventorySlots.ITEMS[item_id].name


func collect_into(inventory) -> String:
	var stored: int = inventory.add(item_id, quantity)
	if stored == 0:
		return "Inventory is full"
	quantity -= stored
	if quantity == 0:
		queue_free()
	return "Picked up %d × %s" % [stored, item_name()]
