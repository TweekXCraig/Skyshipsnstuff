extends Control

const InventorySlots := preload("res://player/inventory_slots.gd")
var inventory := InventorySlots.new()


class InventoryGrid extends Control:
	const CELL := 66
	var inventory: RefCounted
	var selected := -1
	var quantity := 0
	var rotated := false
	var hover := Vector2i(-1, -1)

	func _ready() -> void:
		custom_minimum_size = Vector2(InventorySlots.GRID_SIZE * CELL)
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
		if event.button_index == MOUSE_BUTTON_RIGHT and selected != -1:
			rotated = not rotated
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if selected == -1:
				selected = inventory.stack_at(cell)
				if selected != -1:
					var stack: Dictionary = inventory.stacks[selected]
					quantity = ceili(stack.count * 0.5) if event.shift_pressed else stack.count
					rotated = stack.rotated
			elif inventory.place(selected, cell, rotated, quantity):
				selected = -1
		else:
			return
		hover = cell
		queue_redraw()
		accept_event()

	func _draw() -> void:
		for y in InventorySlots.GRID_SIZE.y:
			for x in InventorySlots.GRID_SIZE.x:
				draw_rect(Rect2(Vector2(x, y) * CELL, Vector2.ONE * (CELL - 2)), Color("#213640"))
		for index in inventory.stacks.size():
			var stack: Dictionary = inventory.stacks[index]
			var item: Dictionary = InventorySlots.ITEMS[stack.id]
			var tint: Color = item.color
			if index == selected:
				tint.a = 0.35
			_draw_stack(stack.cell, inventory.footprint(stack.id, stack.rotated), item.name, stack.count, tint)
		if selected != -1 and Rect2i(Vector2i.ZERO, InventorySlots.GRID_SIZE).has_point(hover):
			var stack: Dictionary = inventory.stacks[selected]
			var valid: bool = inventory.can_place(selected, hover, rotated, quantity)
			var target: int = inventory.stack_at(hover)
			var tint := Color("#a1efc4") if valid else Color("#fa9b91")
			if target != -1 and target != selected and inventory.stacks[target].id == stack.id:
				var destination: Dictionary = inventory.stacks[target]
				_draw_stack(destination.cell, inventory.footprint(destination.id, destination.rotated), "Merge", quantity, tint)
			else:
				_draw_stack(hover, inventory.footprint(stack.id, rotated), InventorySlots.ITEMS[stack.id].name, quantity, tint)

	func _draw_stack(cell: Vector2i, footprint: Vector2i, label: String, count: int, tint: Color) -> void:
		var rect := Rect2(Vector2(cell * CELL) + Vector2.ONE * 2, Vector2(footprint * CELL) - Vector2.ONE * 6)
		draw_rect(rect, Color("#0c1e28").lerp(tint, 0.24))
		draw_rect(rect, tint, false, 1.0)
		var font := get_theme_default_font()
		draw_string(font, rect.position + Vector2(6, 19), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 10, 12, tint)
		draw_string(font, rect.end - Vector2(34, 8), str(count), HORIZONTAL_ALIGNMENT_RIGHT, 27, 14, tint)


var grid: InventoryGrid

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
	var title := Label.new()
	title.text = "Inventory"
	title.add_theme_font_size_override("font_size", 28)
	content.add_child(title)
	grid = InventoryGrid.new()
	grid.inventory = inventory
	grid.clip_contents = true
	content.add_child(grid)
	var hint := Label.new()
	hint.text = "Click to pick up or place  •  Right-click to rotate\nShift-click to split  •  I / Esc to close"
	content.add_child(hint)
	hide()


func open() -> void:
	grid.selected = -1
	grid.queue_redraw()
	show()