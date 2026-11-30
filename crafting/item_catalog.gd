extends RefCounted

const PINE := 1000
const CEDAR := 1001
const IRON := 2001
const SKY_CRYSTAL := 3000
const CANVAS := 3001
const STORAGE_BOX := 4000
const ENGINE := 5000
const WING := 6000
const SMALL_LAMP := 4010
const SMALL_LAMP_SCHEMATIC := 8000
const SCHEMATIC_SIZE := Vector2i(2, 2)

# IDs are permanent. 1–999: legacy, 1000–1999: wood, 2000–2999: metal,
# 3000–3999: ingredients, 4000–4999: general parts, 5000–5999: engines,
# 6000-6999: wings, 7000-7999: cannons, 8000-8999: schematics. Zero is reserved.
const LEGACY_IDS := {"timber": PINE, "iron": 1, "crystal": SKY_CRYSTAL}
const ITEMS := {
	1: {"key": "legacy.iron_ore", "name": "Iron Ore", "type": "legacy", "status": "legacy", "size": Vector2i(2, 2), "stack_limit": 50, "color": Color("#b8cadb")},
	1000: {"key": "wood.pine", "name": "Pine", "type": "material", "status": "planned", "category": "wood", "attributes": {"weight_kg": 0.6, "strength": 30, "thermal_conductivity": 12}, "size": Vector2i(3, 1), "stack_limit": 50, "color": Color("#e5b588")},
	1001: {"key": "wood.cedar", "name": "Cedar", "type": "material", "status": "planned", "category": "wood", "attributes": {"weight_kg": 0.7, "strength": 35, "thermal_conductivity": 6}, "size": Vector2i(3, 1), "stack_limit": 50, "color": Color("#c28568")},
	1002: {"key": "wood.birch", "name": "Birch", "type": "material", "status": "planned", "category": "wood", "attributes": {"weight_kg": 0.9, "strength": 50, "thermal_conductivity": 16}, "size": Vector2i(3, 1), "stack_limit": 50, "color": Color("#b5c5cc")},
	1003: {"key": "wood.ash", "name": "Ash", "type": "material", "status": "planned", "category": "wood", "attributes": {"weight_kg": 1.1, "strength": 65, "thermal_conductivity": 20}, "size": Vector2i(3, 1), "stack_limit": 50, "color": Color("#b5c5cc")},
	1004: {"key": "wood.oak", "name": "Oak", "type": "material", "status": "planned", "category": "wood", "attributes": {"weight_kg": 1.4, "strength": 78, "thermal_conductivity": 24}, "size": Vector2i(3, 1), "stack_limit": 50, "color": Color("#b5c5cc")},
	2000: {"key": "metal.aluminum", "name": "Aluminum", "type": "material", "status": "planned", "category": "metal", "attributes": {"weight_kg": 1.4, "strength": 52, "thermal_conductivity": 72, "electric_conductivity": 62}, "size": Vector2i(2, 2), "stack_limit": 50, "color": Color("#b5c5cc")},
	2001: {"key": "metal.iron", "name": "Iron", "type": "material", "status": "planned", "category": "metal", "attributes": {"weight_kg": 2.7, "strength": 68, "thermal_conductivity": 38, "electric_conductivity": 27}, "size": Vector2i(2, 2), "stack_limit": 50, "color": Color("#b8cadb")},
	2002: {"key": "metal.steel", "name": "Steel", "type": "material", "status": "planned", "category": "metal", "attributes": {"weight_kg": 3, "strength": 90, "thermal_conductivity": 26, "electric_conductivity": 18}, "size": Vector2i(2, 2), "stack_limit": 50, "color": Color("#b5c5cc")},
	2003: {"key": "metal.copper", "name": "Copper", "type": "material", "status": "planned", "category": "metal", "attributes": {"weight_kg": 3.2, "strength": 42, "thermal_conductivity": 95, "electric_conductivity": 96}, "size": Vector2i(2, 2), "stack_limit": 50, "color": Color("#b5c5cc")},
	2004: {"key": "metal.brass", "name": "Brass", "type": "material", "status": "planned", "category": "metal", "attributes": {"weight_kg": 2.9, "strength": 56, "thermal_conductivity": 53, "electric_conductivity": 36}, "size": Vector2i(2, 2), "stack_limit": 50, "color": Color("#b5c5cc")},
	3000: {"key": "ingredient.sky_crystal", "name": "Sky Crystal", "type": "ingredient", "status": "planned", "size": Vector2i(1, 2), "stack_limit": 50, "color": Color("#97e5cf")},
	3001: {"attributes": {"weight_kg": 0.2}, "key": "ingredient.canvas", "name": "Canvas", "type": "ingredient", "status": "planned", "size": Vector2i(2, 1), "stack_limit": 50, "color": Color("#b5c5cc")},
	3002: {"key": "ingredient.plant_fiber", "name": "Plant Fiber", "type": "ingredient", "status": "planned", "size": Vector2i(1, 1), "stack_limit": 50, "color": Color("#b5c5cc")},
	3003: {"key": "ingredient.glass", "name": "Glass", "type": "ingredient", "status": "planned", "size": Vector2i(2, 1), "stack_limit": 50, "color": Color("#b5c5cc")},
	3004: {"key": "ingredient.fuel", "name": "Fuel", "type": "ingredient", "status": "planned", "size": Vector2i(1, 2), "stack_limit": 50, "color": Color("#b5c5cc")},
	3005: {"key": "ingredient.berries", "name": "Berries", "type": "ingredient", "status": "planned", "size": Vector2i(1, 1), "stack_limit": 50, "color": Color("#b5c5cc")},
	4000: {"key": "part.storage_box", "name": "Storage Box", "type": "part", "status": "planned", "delivery": "world"},
	4001: {"key": "part.cargo_chest", "name": "Cargo Chest", "type": "part", "status": "planned", "delivery": "world"},
	4004: {"key": "part.helm", "name": "Helm", "type": "part", "status": "planned", "delivery": "world"},
	4005: {"key": "part.assembly_station", "name": "Assembly Station", "type": "part", "status": "planned", "delivery": "world"},
	4006: {"key": "part.ship_frame", "name": "Ship Frame", "type": "part", "status": "planned", "delivery": "world"},
	4010: {"key": "part.small_lamp", "name": "Small Lamp", "type": "part", "delivery": "world"},
	5000: {"key": "part.engine", "name": "Engine", "type": "part", "status": "planned", "delivery": "world"},
	6000: {"key": "part.wing", "name": "Wing", "type": "part", "status": "planned", "delivery": "world"},
	8000: {"key": "schematic.small_lamp", "name": "Small Lamp Schematic", "type": "schematic", "recipe_id": "recipe.small_lamp", "stack_limit": 1, "color": Color("#a7c7f5")},
}


static func stack_limit(id: int) -> int:
	return ITEMS.get(id, {}).get("stack_limit", 0)


static func restored_id(value: Variant) -> int:
	if value is int:
		return value
	if value is String:
		return LEGACY_IDS.get(value, 0)
	return 0
