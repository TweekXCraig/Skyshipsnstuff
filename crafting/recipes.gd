extends RefCounted

const Catalog := preload("res://crafting/item_catalog.gd")

const RECIPES := {
	"recipe.storage_box": {
		"station": "bench",
		"output_id": Catalog.STORAGE_BOX,
		"slots": [
			{"key": "panels", "quantity": 6, "category": "wood"},
		],
	},
	"recipe.basic_engine": {
		"station": "assembly_station",
		"output_id": Catalog.ENGINE,
		"slots": [
			{"key": "casing", "quantity": 8, "category": "metal"},
			{"key": "internals", "quantity": 12, "category": "metal"},
			{"key": "propeller", "quantity": 6, "category": "wood"},
			{"key": "heat_sink", "quantity": 4, "category": "metal"},
		],
	},
	"recipe.basic_wing": {
		"station": "assembly_station",
		"output_id": Catalog.WING,
		"slots": [
			{"key": "spar", "quantity": 8, "category": "wood"},
			{"key": "ribs", "quantity": 6, "category": "wood"},
			{"key": "covering", "quantity": 4, "item_id": Catalog.CANVAS},
		],
	},
}


## Resolve a complete selection without modifying inventory. The aggregated costs
## are shared by the preview and future fabrication, including repeated materials.
static func preview(recipe_id: String, selections: Dictionary) -> Dictionary:
	var recipe: Dictionary = RECIPES.get(recipe_id, {})
	if recipe.is_empty():
		return {"error": "Unknown recipe"}
	if selections.size() != recipe.slots.size():
		return {"error": "Select one material for each slot"}

	var costs := {}
	var weight_kg := 0.0
	for slot in recipe.slots:
		var id: Variant = selections.get(slot.key)
		if not id is int or not Catalog.ITEMS.has(id):
			return {"error": "Select an item for %s" % slot.key}
		var item: Dictionary = Catalog.ITEMS[id]
		if slot.has("item_id"):
			if id != slot.item_id:
				return {"error": "Invalid item for %s" % slot.key}
		elif item.get("category") != slot.category:
			return {"error": "Invalid material category for %s" % slot.key}
		costs[id] = int(costs.get(id, 0)) + int(slot.quantity)
		weight_kg += float(item.attributes.weight_kg) * int(slot.quantity)
	return {"output_id": recipe.output_id, "costs": costs, "weight_kg": weight_kg}
