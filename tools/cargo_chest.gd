extends PlaceablePart

const InventorySlots := preload("res://player/inventory_slots.gd")

# Move / Place reparents this node, so its inventory stays with the chest.
var caption := "Cargo chest"
var inventory := InventorySlots.new(Vector2i(4, 5))
