extends Control

const InventorySlots := preload("res://player/inventory_slots.gd")
const Catalog := preload("res://crafting/item_catalog.gd")
var inventory := InventorySlots.new()


class Selection extends RefCounted:
	signal changed
	var origin: RefCounted
	var index := -1
	var quantity := 0
	var rotated := false


class InventoryGrid extends Control:
	const CELL := 66
	var inventory: RefCounted
	var selection: Selection
	var hover := Vector2i(-1, -1)

	func _ready() -> void:
		selection.changed.connect(queue_redraw)
		mouse_exited.connect(_clear_hover)

	func _clear_hover() -> void:
		hover = Vector2i(-1, -1)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			hover = Vector2i((event.position / CELL).floor())
			queue_redraw()
		if not event is InputEventMouseButton or not event.pressed:
			return
		var cell := Vector2i((event.position / CELL).floor())
		if event.button_index == MOUSE_BUTTON_RIGHT and selection.index != -1:
			selection.rotated = not selection.rotated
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
var crafting_preview: Dictionary

func _ready() -> void:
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
	crafting_column = VBoxContainer.new()
	crafting_column.custom_minimum_size.x = 220
	columns.add_child(crafting_column)
	var crafting_title := Label.new()
	crafting_title.text = "Crafting bench"
	crafting_title.add_theme_font_size_override("font_size", 24)
	crafting_column.add_child(crafting_title)
	recipe_details = Label.new()
	crafting_column.add_child(recipe_details)
	craft_button = Button.new()
	craft_button.text = "Craft storage box"
	craft_button.pressed.connect(func() -> void: craft_requested = true)
	crafting_column.add_child(craft_button)
	craft_feedback = Label.new()
	crafting_column.add_child(craft_feedback)
	var player_column := VBoxContainer.new()
	columns.add_child(player_column)
	grid = _add_grid(player_column, "Inventory", inventory.grid_size)
	grid.inventory = inventory
	var hint := Label.new()
	hint.text = "Click to pick up or place    Right-click to rotate\nShift-click to split    I / Esc to close"
	content.add_child(hint)
	hide()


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
	selection.index = -1
	selection.origin = null
	crafting_column.hide()
	craft_requested = false
	storage_grid.inventory = storage
	storage_column.visible = storage != null
	if storage != null:
		storage_title.text = caption
		storage_grid.custom_minimum_size = Vector2(storage.grid_size * InventoryGrid.CELL)
	grid._clear_hover()
	storage_grid._clear_hover()
	show()


func open_crafting(preview: Dictionary) -> void:
	open()
	crafting_preview = preview
	craft_feedback.text = ""
	crafting_column.show()
	refresh_crafting()


func refresh_crafting() -> void:
	selection.index = -1
	selection.origin = null
	var required: int = crafting_preview.costs[Catalog.PINE]
	var available := inventory.count_item(Catalog.PINE)
	recipe_details.text = "Storage box · %.1f kg\nPine required: %d\nPine in inventory: %d" % [
		crafting_preview.weight_kg, required, available,
	]
	craft_button.disabled = available < required
	grid.queue_redraw()
