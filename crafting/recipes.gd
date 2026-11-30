extends RefCounted

const Catalog := preload("res://crafting/item_catalog.gd")

const RECIPES := {
	"recipe.small_lamp": {
		"station": "bench",
		"output_id": Catalog.SMALL_LAMP,
		"scene": preload("res://tools/small_lamp.tscn"),
		"requires_learning": true,
		"slots": [
			{"key": "housing", "quantity": 2, "category": "metal"},
			{"key": "base", "quantity": 2, "category": "wood"},
		],
	},
	"recipe.storage_box": {
		"station": "bench",
		"output_id": Catalog.STORAGE_BOX,
		"scene": preload("res://tools/cargo_chest.tscn"),
		"slots": [
			{"key": "panels", "quantity": 6, "category": "wood"},
		],
	},
	"recipe.helm": {
		"station": "bench",
		"output_id": 4004,
		"scene": preload("res://tools/test_helm.tscn"),
		"slots": [
			{"key": "housing", "quantity": 6, "category": "wood"},
			{"key": "controls", "quantity": 6, "category": "metal"},
		],
	},
	"recipe.basic_engine": {
		"station": "bench",
		"output_id": Catalog.ENGINE,
		"scene": preload("res://tools/test_engine.tscn"),
		"slots": [
			{"key": "casing", "quantity": 8, "category": "metal"},
			{"key": "internals", "quantity": 12, "category": "metal"},
			{"key": "propeller", "quantity": 6, "category": "wood"},
			{"key": "heat_sink", "quantity": 4, "category": "metal"},
		],
	},
	"recipe.basic_wing": {
		"station": "bench",
		"output_id": Catalog.WING,
		"scene": preload("res://tools/wing_part.tscn"),
		"steering_bonus": Vector3(4.0, 9.0, 6.0),
		"slots": [
			{"key": "spar", "quantity": 8, "category": "wood"},
			{"key": "ribs", "quantity": 6, "category": "wood"},
			{"key": "covering", "quantity": 4, "item_id": Catalog.CANVAS},
		],
	},
}


static func accepts(slot: Dictionary, id: int) -> bool:
	if slot.has("item_id"):
		return id == slot.item_id
	return Catalog.ITEMS.get(id, {}).get("category") == slot.category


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
		if not accepts(slot, id):
			return {"error": "Invalid material for %s" % slot.key}
		costs[id] = int(costs.get(id, 0)) + int(slot.quantity)
		weight_kg += float(item.attributes.weight_kg) * int(slot.quantity)
	var result := {"output_id": recipe.output_id, "costs": costs, "weight_kg": weight_kg}
	if recipe.output_id == Catalog.ENGINE:
		var casing: Dictionary = Catalog.ITEMS[selections.casing].attributes
		var internals: Dictionary = Catalog.ITEMS[selections.internals].attributes
		var propeller: Dictionary = Catalog.ITEMS[selections.propeller].attributes
		var baseline := 55.0 + 0.65 * float(internals.strength)
		var casing_limit := 72.0 + 0.60 * float(casing.strength)
		var propeller_limit := 90.0 + 0.55 * float(propeller.strength)
		result.engine_power = minf(baseline, minf(casing_limit, propeller_limit))
	if recipe.has("steering_bonus"):
		var spar: Dictionary = Catalog.ITEMS[selections.spar].attributes
		var ribs: Dictionary = Catalog.ITEMS[selections.ribs].attributes
		# The ribs can cap the spar's contribution to the steering limits.
		var strength_factor := minf(spar.strength, float(ribs.strength) * 1.25) / 50.0
		result.steering_bonus = recipe.steering_bonus * strength_factor
	return result
