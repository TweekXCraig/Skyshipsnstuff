extends RefCounted

const Recipes := preload("res://crafting/recipes.gd")
const SAVE_PATH := "user://learned_schematics.cfg"
const MAX_KNOWLEDGE := 9223372036854775807

var knowledge: int:
	get:
		return _knowledge

var _knowledge := 0
var _learned_recipes: Dictionary = {}
var _save_path: String


func _init(path := SAVE_PATH) -> void:
	_save_path = path
	var saved := ConfigFile.new()
	if saved.load(_save_path) != OK:
		return
	# The original schematic save lacks a knowledge section.
	var balance: Variant = saved.get_value("progression", "knowledge", 0)
	if balance is int and balance >= 0:
		_knowledge = balance
	if saved.has_section("learned"):
		for id in saved.get_section_keys("learned"):
			if saved.get_value("learned", id) == true:
				_learned_recipes[id] = true


func is_recipe_unlocked(id: String) -> bool:
	var recipe: Dictionary = Recipes.RECIPES.get(id, {})
	return not recipe.is_empty() and (not recipe.get("requires_learning", false) or _learned_recipes.has(id))


## Both schematic learning and research use this path. Commit the unlock and cost together.
func unlock_recipe(id: String, knowledge_cost := 0) -> Error:
	if not Recipes.RECIPES.has(id) or knowledge_cost < 0:
		return ERR_INVALID_PARAMETER
	if is_recipe_unlocked(id):
		return ERR_ALREADY_EXISTS
	if knowledge_cost > _knowledge:
		return ERR_UNAVAILABLE
	var updated := _learned_recipes.duplicate()
	updated[id] = true
	return _save(updated, _knowledge - knowledge_cost)


func add_knowledge(amount: int) -> Error:
	if amount <= 0 or amount > MAX_KNOWLEDGE - _knowledge:
		return ERR_INVALID_PARAMETER
	return _save(_learned_recipes, _knowledge + amount)


func _save(recipes: Dictionary, balance: int) -> Error:
	var saved := ConfigFile.new()
	saved.set_value("progression", "knowledge", balance)
	for id in recipes:
		saved.set_value("learned", id, true)
	var temporary := _save_path + ".tmp"
	var error := saved.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, _save_path)
	if error == OK:
		_learned_recipes = recipes
		_knowledge = balance
	return error
