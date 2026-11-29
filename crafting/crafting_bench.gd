extends StaticBody3D

const CargoChest := preload("res://tools/cargo_chest.gd")
const Catalog := preload("res://crafting/item_catalog.gd")
const Recipes := preload("res://crafting/recipes.gd")
const BoxScene := preload("res://tools/cargo_chest.tscn")
const RECIPE := "recipe.storage_box"

@onready var output: Marker3D = $Output


static func preview(wood_id: int) -> Dictionary:
	return Recipes.preview(RECIPE, {"panels": wood_id})


static func make_box(wood_id: int, mass_kg: float) -> CargoChest:
	var box := BoxScene.instantiate() as CargoChest
	box.name = "CraftedStorageBox"
	box.caption = Catalog.ITEMS[wood_id].name + " storage box"
	box.crafted_wood_id = wood_id
	box.inventory.grid_size = Vector2i(4, 4)
	box.part_mass = mass_kg
	return box


static func make_part(recipe_id: String, materials: Dictionary, stats: Dictionary) -> PlaceablePart:
	var part: PlaceablePart
	if stats.output_id == Catalog.STORAGE_BOX:
		part = make_box(materials.panels, stats.weight_kg)
	else:
		part = Recipes.RECIPES[recipe_id].scene.instantiate() as PlaceablePart
		part.name = Catalog.ITEMS[stats.output_id].name
	part.crafted_recipe_id = recipe_id
	part.crafted_materials = materials.duplicate()
	part.part_mass = stats.weight_kg
	if part is EnginePart:
		part.engine_power = stats.engine_power
	return part


func craft_reserved(recipe_id: String, materials: Dictionary) -> bool:
	var result := Recipes.preview(recipe_id, materials)
	if result.has("error"):
		return false
	var box := make_part(recipe_id, materials, result)
	var shape: CollisionShape3D = box.get_node("PickupShape")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape.shape
	# The marker sits at pad height. Align each output mesh's base to it.
	var spawn_pose := output.global_transform
	var bounds := box.get_node("Visual").mesh.get_aabb() as AABB
	spawn_pose.origin.y -= bounds.position.y
	query.transform = spawn_pose * shape.transform
	query.collide_with_areas = true
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		box.free()
		return false
	# Add to the flight scene so Move / Place can reparent it to the ship.
	box.transform = get_parent().global_transform.affine_inverse() * spawn_pose
	get_parent().add_child(box, true)
	return true
