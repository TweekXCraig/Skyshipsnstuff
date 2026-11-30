extends StaticBody3D
## Builds recipe parts for the output pad and reconstructs them when loading a yard layout.

const WingPart := preload("res://tools/wing_part.gd")

const CargoChest := preload("res://tools/cargo_chest.gd")
const Catalog := preload("res://crafting/item_catalog.gd")
const Recipes := preload("res://crafting/recipes.gd")
const BoxScene := preload("res://tools/cargo_chest.tscn")
const RECIPE := "recipe.storage_box"

@onready var output: Marker3D = $Output


## Validates the wood ID in older saved storage-box records.
static func preview(wood_id: int) -> Dictionary:
	return Recipes.preview(RECIPE, {"panels": wood_id})


## Builds the storage box used by both current recipes and older yard saves.
static func make_box(wood_id: int, mass_kg: float) -> CargoChest:
	var box := BoxScene.instantiate() as CargoChest
	box.name = "CraftedStorageBox"
	box.caption = Catalog.ITEMS[wood_id].name + " storage box"
	box.crafted_wood_id = wood_id
	box.inventory.grid_size = Vector2i(4, 4)
	box.part_mass = mass_kg
	return box


## Applies validated recipe stats and records the material choices for saving.
static func make_part(recipe_id: String, materials: Dictionary, stats: Dictionary) -> PlaceablePart:
	var part: PlaceablePart
	if stats.output_id == Catalog.STORAGE_BOX:
		part = make_box(materials.panels, stats.weight_kg)
	else:
		part = Recipes.RECIPES[recipe_id].scene.instantiate() as PlaceablePart
		part.name = Catalog.ITEMS[stats.output_id].name
		part.part_mass = stats.weight_kg
	part.crafted_recipe_id = recipe_id
	part.crafted_materials = materials.duplicate()
	if part is EnginePart:
		part.engine_power = stats.engine_power
	if part is WingPart:
		part.steering_bonus = stats.steering_bonus
	return part


## Runs during the physics step after the inventory panel reserves the materials.
## On failure the panel keeps the materials reserved so the player can retry.
func craft_reserved(recipe_id: String, materials: Dictionary) -> bool:
	var result := Recipes.preview(recipe_id, materials)
	if result.has("error"):
		return false
	var box := make_part(recipe_id, materials, result)
	var shape: CollisionShape3D = box.get_node("PickupShape")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape.shape
	# Wings rest flat on their side. Other parts sit upright with their mesh base at pad height.
	var spawn_pose := output.global_transform
	if box is WingPart:
		spawn_pose = box.resting_pose(output.global_position)
	else:
		var bounds := box.get_node("Visual").mesh.get_aabb() as AABB
		spawn_pose.origin.y -= bounds.position.y
	query.transform = spawn_pose * shape.transform
	# Loose parts are pickup areas and can block the pad along with solid bodies.
	query.collide_with_areas = true
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		box.free()
		return false
	# Convert the world pose to flight-scene coordinates before adding the part.
	box.transform = get_parent().global_transform.affine_inverse() * spawn_pose
	get_parent().add_child(box, true)
	return true
