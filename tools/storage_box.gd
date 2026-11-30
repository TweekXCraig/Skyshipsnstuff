extends StaticBody3D

const InventorySlots := preload("res://player/inventory_slots.gd")
const Catalog := preload("res://crafting/item_catalog.gd")
const PlayerProgression := preload("res://player/player_progression.gd")

@export var starting_items: Dictionary[int, int] = {}
var inventory := InventorySlots.new(Vector2i(4, 4))


func _ready() -> void:
	add_to_group("stationary_storage")


func populate_starting_items(progression: PlayerProgression) -> void:
	for id in starting_items:
		var item: Dictionary = Catalog.ITEMS.get(id, {})
		if item.get("type") == "schematic" and progression.is_recipe_unlocked(item.recipe_id):
			continue
		inventory.add(id, starting_items[id])
