extends Control

const InventorySlots := preload("res://player/inventory_slots.gd")
const Recipes := preload("res://crafting/recipes.gd")
const Catalog := preload("res://crafting/item_catalog.gd")
const PlayerProgression := preload("res://player/player_progression.gd")
var inventory := InventorySlots.new()
var progression: PlayerProgression
var learn_menu: PopupMenu
var pending_schematic := 0


class Selection extends RefCounted:
	signal changed
	var origin: RefCounted
	var index := -1
	var quantity := 0
	var rotated := false


class InventoryGrid extends Control:
	signal schematic_menu_requested(id: int)
	const CELL := 66
	var inventory: RefCounted
	var selection: Selection
	var crafting_drag := false
	var can_learn := false
	var hover := Vector2i(-1, -1)

	func _ready() -> void:
		selection.changed.connect(queue_redraw)
		mouse_exited.connect(_clear_hover)

	func _clear_hover() -> void:
		_set_hover(Vector2i(-1, -1))


	func _set_hover(cell: Vector2i) -> void:
		if hover == cell:
			return
		hover = cell
		# Only a held stack has a hover preview. Selection changes redraw both grids.
		if selection.index != -1:
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			_set_hover(Vector2i((event.position / CELL).floor()))
		if not event is InputEventMouseButton or not event.pressed:
			return
		if crafting_drag:
			return
		var cell := Vector2i((event.position / CELL).floor())
		if event.button_index == MOUSE_BUTTON_RIGHT and selection.index != -1:
			selection.rotated = not selection.rotated
		elif event.button_index == MOUSE_BUTTON_RIGHT and can_learn:
			var index: int = inventory.stack_at(cell)
			if index != -1:
				var id: int = inventory.stacks[index].id
				if Catalog.ITEMS[id].type == "schematic":
					schematic_menu_requested.emit(id)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if selection.index == -1:
				selection.index = inventory.stack_at(cell)
				if selection.index != -1:
					var stack: Dictionary = inventory.stacks[selection.index]
					selection.origin = inventory
					selection.quantity = ceili(stack.count * 0.5) if event.shift_pressed else stack.count
					selection.rotated = stack.rotated
			elif inventory.place_from(selection.origin, selection.index, cell, selection.rotated, selection.quantity):
				selection.index = -1
		else:
			return
		hover = cell
		selection.changed.emit()
		accept_event()

	func _get_drag_data(at_position: Vector2) -> Variant:
		var index: int = inventory.stack_at(Vector2i((at_position / CELL).floor()))
		if index == -1:
			return null
		var id: int = inventory.stacks[index].id
		var item: Dictionary = Catalog.ITEMS[id]
		if not crafting_drag and item.type != "schematic":
			return null
		selection.index = -1
		selection.origin = null
		selection.changed.emit()
		var preview := Label.new()
		preview.text = item.name
		preview.add_theme_color_override("font_color", item.color)
		set_drag_preview(preview)
		return {"inventory": inventory, "item_id": id, "schematic_index": index if not crafting_drag else -1}

	func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
		if crafting_drag or not data is Dictionary or data.get("schematic_index", -1) < 0:
			return false
		var cell := Vector2i((at_position / CELL).floor())
		return inventory.can_place_from(data.inventory, data.schematic_index, cell, false, 1)

	func _drop_data(at_position: Vector2, data: Variant) -> void:
		var cell := Vector2i((at_position / CELL).floor())
		if inventory.place_from(data.inventory, data.schematic_index, cell, false, 1):
			selection.changed.emit()


	func _draw() -> void:
		if inventory == null:
			return
		for y in inventory.grid_size.y:
			for x in inventory.grid_size.x:
				draw_rect(Rect2(Vector2(x, y) * CELL, Vector2.ONE * (CELL - 2)), Color("#213640"))
		for index in inventory.stacks.size():
			var stack: Dictionary = inventory.stacks[index]
			var item: Dictionary = Catalog.ITEMS[stack.id]
			var tint: Color = item.color
			if selection.origin == inventory and index == selection.index:
				tint.a = 0.35
			_draw_stack(stack.cell, inventory.footprint(stack.id, stack.rotated), item.name, stack.count, tint)
		if selection.index != -1 and Rect2i(Vector2i.ZERO, inventory.grid_size).has_point(hover):
			var stack: Dictionary = selection.origin.stacks[selection.index]
			var valid: bool = inventory.can_place_from(selection.origin, selection.index, hover, selection.rotated, selection.quantity)
			var target: int = inventory.stack_at(hover)
			var tint := Color("#a1efc4") if valid else Color("#fa9b91")
			var same_stack := selection.origin == inventory and target == selection.index
			if target != -1 and not same_stack and inventory.stacks[target].id == stack.id:
				var destination: Dictionary = inventory.stacks[target]
				_draw_stack(destination.cell, inventory.footprint(destination.id, destination.rotated), "Merge", selection.quantity, tint)
			else:
				_draw_stack(hover, inventory.footprint(stack.id, selection.rotated), Catalog.ITEMS[stack.id].name, selection.quantity, tint)


	func _draw_stack(cell: Vector2i, footprint: Vector2i, label: String, count: int, tint: Color) -> void:
		var rect := Rect2(Vector2(cell * CELL) + Vector2.ONE * 2, Vector2(footprint * CELL) - Vector2.ONE * 6)
		draw_rect(rect, Color("#0c1e28").lerp(tint, 0.24))
		draw_rect(rect, tint, false, 1.0)
		var font := get_theme_default_font()
		draw_string(font, rect.position + Vector2(6, 19), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 10, 12, tint)
		draw_string(font, rect.end - Vector2(34, 8), str(count), HORIZONTAL_ALIGNMENT_RIGHT, 27, 14, tint)


class MaterialSlot extends Button:
	signal material_dropped(item_id: int)
	var inventory: RefCounted
	var definition: Dictionary

	func _can_drop_data(_position: Vector2, data: Variant) -> bool:
		if not data is Dictionary or data.get("inventory") != inventory:
			return false
		var id: Variant = data.get("item_id")
		return id is int and Recipes.accepts(definition, id)

	func _drop_data(_position: Vector2, data: Variant) -> void:
		material_dropped.emit(data.item_id)


var grid: InventoryGrid
var storage_grid: InventoryGrid
var storage_column: VBoxContainer
var storage_title: Label
var selection := Selection.new()
var crafting_column: VBoxContainer
var recipe_details: Label
var craft_button: Button
var craft_feedback: Label
var craft_requested := false
var schematic_column: VBoxContainer
var schematic_buttons := ButtonGroup.new()
var slot_column: VBoxContainer
var recipe_id := ""
var materials: Dictionary = {}
var stacks_before_reservation: Array[Dictionary] = []
var inventory_hint: Label

func _ready() -> void:
	learn_menu = PopupMenu.new()
	add_child(learn_menu)
	learn_menu.id_pressed.connect(_learn_selected)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.025, 0.045, 0.07, 0.76)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#14242e")
	style.border_color = Color("#547781")
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 22)
	content.add_child(columns)
	storage_column = VBoxContainer.new()
	columns.add_child(storage_column)
	storage_grid = _add_grid(storage_column, "Box", Vector2i(4, 4))
	storage_title = storage_column.get_child(0)
	schematic_column = VBoxContainer.new()
	schematic_column.custom_minimum_size.x = 135
	columns.add_child(schematic_column)
	var schematic_title := Label.new()
	schematic_title.text = "Schematics"
	schematic_title.add_theme_font_size_override("font_size", 24)
	schematic_column.add_child(schematic_title)
	for id in Recipes.RECIPES:
		var recipe: Dictionary = Recipes.RECIPES[id]
		if recipe.station != "bench" or not recipe.has("scene"):
			continue
		var button := Button.new()
		button.text = Catalog.ITEMS[recipe.output_id].name
		button.toggle_mode = true
		button.button_group = schematic_buttons
		button.set_meta("recipe_id", id)
		button.pressed.connect(_select_recipe.bind(id))
		schematic_column.add_child(button)
	crafting_column = VBoxContainer.new()
	crafting_column.custom_minimum_size.x = 220
	columns.add_child(crafting_column)
	var crafting_title := Label.new()
	crafting_title.text = "Crafting bench"
	crafting_title.add_theme_font_size_override("font_size", 24)
	crafting_column.add_child(crafting_title)
	slot_column = VBoxContainer.new()
	crafting_column.add_child(slot_column)
	recipe_details = Label.new()
	crafting_column.add_child(recipe_details)
	craft_button = Button.new()
	craft_button.text = "Craft storage box"
	craft_button.pressed.connect(func() -> void: craft_requested = not craft_button.disabled)
	crafting_column.add_child(craft_button)
	craft_feedback = Label.new()
	crafting_column.add_child(craft_feedback)
	var player_column := VBoxContainer.new()
	columns.add_child(player_column)
	grid = _add_grid(player_column, "Inventory", inventory.grid_size)
	grid.inventory = inventory
	grid.can_learn = true
	grid.schematic_menu_requested.connect(_show_schematic_menu)
	inventory_hint = Label.new()
	inventory_hint.text = "Click to pick up or place    Right-click to rotate\nShift-click to split    I / Esc to close"
	content.add_child(inventory_hint)
	visibility_changed.connect(_return_materials_when_closed)
	hide()


func _show_schematic_menu(id: int) -> void:
	pending_schematic = id
	var recipe_id_to_learn: String = Catalog.ITEMS[id].recipe_id
	learn_menu.clear()
	var known := progression.is_recipe_unlocked(recipe_id_to_learn)
	learn_menu.add_item("Already learned" if known else "Learn", 0)
	learn_menu.set_item_disabled(0, known)
	learn_menu.popup(Rect2i(Vector2i(get_viewport().get_mouse_position()), Vector2i.ZERO))


func _learn_selected(_option: int) -> void:
	if not visible or pending_schematic == 0:
		return
	var id := pending_schematic
	pending_schematic = 0
	var recipe_id_to_learn: String = Catalog.ITEMS[id].recipe_id
	if inventory.count_item(id) < 1:
		return
	# Save the unlock before consuming the schematic so a write failure leaves the item available.
	var result := progression.unlock_recipe(recipe_id_to_learn)
	if result == ERR_ALREADY_EXISTS:
		return
	if result != OK:
		inventory_hint.text = "Could not save schematic. The item is still in your inventory."
		return
	inventory.consume({id: 1})
	inventory_hint.text = "Learned " + Catalog.ITEMS[Recipes.RECIPES[recipe_id_to_learn].output_id].name
	selection.changed.emit()


func _add_grid(column: VBoxContainer, caption: String, dimensions: Vector2i) -> InventoryGrid:
	var title := Label.new()
	title.text = caption
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	var result := InventoryGrid.new()
	result.selection = selection
	result.custom_minimum_size = Vector2(dimensions * InventoryGrid.CELL)
	result.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	result.clip_contents = true
	column.add_child(result)
	return result


func open(storage: RefCounted = null, caption := "Box") -> void:
	_release_materials()
	selection.index = -1
	selection.origin = null
	crafting_column.hide()
	schematic_column.hide()
	inventory_hint.text = "Click to pick up or place    Right-click to rotate\nShift-click to split    I / Esc to close"
	craft_requested = false
	grid.crafting_drag = false
	storage_grid.inventory = storage
	storage_column.visible = storage != null
	if storage != null:
		storage_title.text = caption
		storage_grid.custom_minimum_size = Vector2(storage.grid_size * InventoryGrid.CELL)
	grid._clear_hover()
	storage_grid._clear_hover()
	grid.queue_redraw()
	storage_grid.queue_redraw()
	show()


func open_crafting() -> void:
	open()
	grid.crafting_drag = true
	inventory_hint.text = "Drag materials into slots    Click a filled slot to clear    I / Esc to close"
	schematic_column.show()
	crafting_column.show()
	for button in schematic_buttons.get_buttons():
		button.visible = progression.is_recipe_unlocked(button.get_meta("recipe_id"))
	_select_recipe("recipe.storage_box")


func _select_recipe(id: String) -> void:
	if not progression.is_recipe_unlocked(id):
		return
	_release_materials()
	recipe_id = id
	craft_feedback.text = ""
	craft_requested = false
	for child in slot_column.get_children():
		slot_column.remove_child(child)
		child.queue_free()
	for definition in Recipes.RECIPES[id].slots:
		var slot := MaterialSlot.new()
		slot.inventory = inventory
		slot.definition = definition
		slot.custom_minimum_size.y = 42
		slot.material_dropped.connect(_select_material.bind(definition.key))
		slot.pressed.connect(_select_material.bind(0, definition.key))
		slot_column.add_child(slot)
	for button in schematic_buttons.get_buttons():
		button.set_pressed_no_signal(button.get_meta("recipe_id") == id)
	refresh_crafting()


func _select_material(id: int, key: String) -> void:
	craft_requested = false
	craft_feedback.text = ""
	var next := materials.duplicate()
	if id == 0:
		next.erase(key)
	else:
		next[key] = id
	if next == materials:
		return

	# Rebuild reservations against the original stacks so replacing or
	# clearing a slot restores the exact inventory positions.
	var current := inventory.stacks
	var base: Array[Dictionary] = current if materials.is_empty() else stacks_before_reservation
	inventory.stacks = base.duplicate(true)
	var costs := {}
	for slot in Recipes.RECIPES[recipe_id].slots:
		if next.has(slot.key):
			var material: int = next[slot.key]
			costs[material] = int(costs.get(material, 0)) + int(slot.quantity)
	if not inventory.consume(costs):
		inventory.stacks = current
		craft_feedback.text = "Not enough " + Catalog.ITEMS[id].name
		return
	stacks_before_reservation = base
	materials = next
	refresh_crafting()


func _release_materials() -> void:
	if not materials.is_empty():
		inventory.stacks = stacks_before_reservation
		materials = {}
	stacks_before_reservation = []


func _return_materials_when_closed() -> void:
	if not visible:
		craft_requested = false
		_release_materials()


func complete_craft(message: String, crafted: bool) -> void:
	if crafted:
		materials = {}
		stacks_before_reservation = []
	craft_feedback.text = message
	refresh_crafting()


func refresh_crafting() -> void:
	var recipe: Dictionary = Recipes.RECIPES[recipe_id]
	var preview := Recipes.preview(recipe_id, materials)
	for node in slot_column.get_children():
		var slot := node as MaterialSlot
		var definition := slot.definition
		var id: int = materials.get(definition.key, 0)
		var requirement: String = definition.get("category", "").capitalize()
		if definition.has("item_id"):
			requirement = Catalog.ITEMS[definition.item_id].name
		if id != 0:
			requirement = Catalog.ITEMS[id].name
		slot.text = "%s · %s (%d/%d)" % [
			definition.key.capitalize(), requirement,
			0 if id == 0 else definition.quantity, definition.quantity,
		]
	craft_button.text = "Craft " + Catalog.ITEMS[recipe.output_id].name
	craft_button.disabled = preview.has("error")
	recipe_details.text = "Fill the material slots"
	if not craft_button.disabled:
		recipe_details.text = "%.1f kg" % preview.weight_kg
		if preview.has("engine_power"):
			recipe_details.text += " · %.0f N max thrust" % preview.engine_power
		if preview.has("steering_bonus"):
			var bonus: Vector3 = preview.steering_bonus
			recipe_details.text += "\nPitch +%.1f°    Yaw +%.1f°/s\nRoll +%.1f°" % [bonus.x, bonus.y, bonus.z]
	grid.queue_redraw()
