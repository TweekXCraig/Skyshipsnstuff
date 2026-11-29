extends StaticBody3D

const InventorySlots := preload("res://player/inventory_slots.gd")
var inventory := InventorySlots.new(Vector2i(4, 4))
