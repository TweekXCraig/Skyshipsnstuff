extends StaticBody3D

const Catalog := preload("res://crafting/item_catalog.gd")
const Recipes := preload("res://crafting/recipes.gd")
const BoxScene := preload("res://tools/cargo_chest.tscn")
const RECIPE := "recipe.storage_box"

var recipe_preview := Recipes.preview(RECIPE, {"panels": Catalog.PINE})
@onready var output: Marker3D = $Output


func craft(inventory: RefCounted) -> String:
	var box = BoxScene.instantiate()
	var shape: CollisionShape3D = box.get_node("PickupShape")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape.shape
	query.transform = output.global_transform * shape.transform
	query.collide_with_areas = true
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		box.free()
		return "Output pad is blocked"
	if not inventory.consume(recipe_preview.costs):
		box.free()
		return "Not enough Pine"

	box.name = "CraftedStorageBox"
	box.caption = "Storage box"
	box.inventory.grid_size = Vector2i(4, 4)
	box.part_mass = recipe_preview.weight_kg
	# Add to the flight scene so Move / Place can reparent it to the ship.
	box.transform = get_parent().global_transform.affine_inverse() * output.global_transform
	get_parent().add_child(box, true)
	return "Storage box crafted"
