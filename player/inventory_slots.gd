extends RefCounted

signal received_transfer

const Catalog := preload("res://crafting/item_catalog.gd")

# Store one record per stack. Its footprint determines every occupied cell.
var stacks: Array[Dictionary] = []
var grid_size: Vector2i


func _init(dimensions := Vector2i(6, 5)) -> void:
	grid_size = dimensions


## Validate into a separate grid so a damaged layout never changes the live inventory.
func restored_copy(data: Variant) -> RefCounted:
	if not data is Array or data.size() > grid_size.x * grid_size.y:
		return null
	var restored = get_script().new(grid_size)
	for stack in data:
		if not stack is Dictionary:
			return null
		var id := Catalog.restored_id(stack.get("id"))
		var count: Variant = stack.get("count")
		var cell: Variant = stack.get("cell")
		var rotated: Variant = stack.get("rotated")
		if not count is int or count < 1 or count > Catalog.stack_limit(id):
			return null
		if not cell is Vector2i or not rotated is bool or not restored.fits(id, cell, rotated):
			return null
		restored.stacks.append({"id": id, "count": count, "cell": cell, "rotated": rotated})
	return restored


func footprint(id: int, rotated: bool) -> Vector2i:
	if Catalog.ITEMS[id].type == "schematic":
		return Catalog.SCHEMATIC_SIZE
	var size: Vector2i = Catalog.ITEMS[id].size
	return Vector2i(size.y, size.x) if rotated else size


func stack_at(cell: Vector2i) -> int:
	for index in stacks.size():
		var stack := stacks[index]
		if Rect2i(stack.cell, footprint(stack.id, stack.rotated)).has_point(cell):
			return index
	return -1


func fits(id: int, cell: Vector2i, rotated: bool, ignore := -1) -> bool:
	var area := Rect2i(cell, footprint(id, rotated))
	var bounds := Rect2i(Vector2i.ZERO, grid_size)
	if not bounds.has_point(cell) or not bounds.encloses(area):
		return false
	for index in stacks.size():
		var stack := stacks[index]
		if index != ignore and area.intersects(Rect2i(stack.cell, footprint(stack.id, stack.rotated))):
			return false
	return true


## Returns the accepted quantity, leaving any remainder with the caller.
func add(id: int, quantity: int) -> int:
	var stack_limit := Catalog.stack_limit(id)
	if stack_limit == 0 or quantity <= 0:
		return 0
	var remaining := quantity
	for stack in stacks:
		if stack.id == id:
			var accepted := mini(remaining, stack_limit - int(stack.count))
			stack.count += accepted
			remaining -= accepted
	for y in grid_size.y:
		for x in grid_size.x:
			if remaining == 0:
				return quantity
			var cell := Vector2i(x, y)
			for rotated in [false, true]:
				if fits(id, cell, rotated):
					var accepted := mini(remaining, stack_limit)
					stacks.append({"id": id, "count": accepted, "cell": cell, "rotated": rotated})
					remaining -= accepted
					break
	return quantity - remaining


func can_place_from(origin: RefCounted, source: int, cell: Vector2i, rotated: bool, quantity: int) -> bool:
	if not Rect2i(Vector2i.ZERO, grid_size).has_point(cell):
		return false
	var stack: Dictionary = origin.stacks[source]
	if quantity <= 0 or quantity > stack.count:
		return false
	var target := stack_at(cell)
	var same_stack := origin == self and target == source
	if target != -1 and not same_stack and stacks[target].id == stack.id:
		return stacks[target].count < Catalog.stack_limit(stack.id)
	return fits(stack.id, cell, rotated, source if origin == self and quantity == stack.count else -1)


## Move between grids only after validating the destination. Partial merges leave the remainder at the source.
func place_from(origin: RefCounted, source: int, cell: Vector2i, rotated: bool, quantity: int) -> bool:
	if not can_place_from(origin, source, cell, rotated, quantity):
		return false
	var stack: Dictionary = origin.stacks[source]
	var target := stack_at(cell)
	var same_stack := origin == self and target == source
	var moved := quantity
	if target != -1 and not same_stack and stacks[target].id == stack.id:
		moved = mini(quantity, Catalog.stack_limit(stack.id) - int(stacks[target].count))
		stacks[target].count += moved
	elif origin == self and quantity == stack.count:
		stack.cell = cell
		stack.rotated = rotated
		return true
	else:
		stacks.append({"id": stack.id, "count": quantity, "cell": cell, "rotated": rotated})
	stack.count -= moved
	if stack.count == 0:
		origin.stacks.remove_at(source)
	if origin != self:
		received_transfer.emit()
	return true

func count_item(id: int) -> int:
	var total := 0
	for stack in stacks:
		if stack.id == id:
			total += int(stack.count)
	return total


## Validate all costs before touching any stack.
func consume(costs: Dictionary) -> bool:
	for id in costs:
		if not id is int or not costs[id] is int or costs[id] <= 0 or count_item(id) < costs[id]:
			return false
	var remaining := costs.duplicate()
	for index in range(stacks.size() - 1, -1, -1):
		var stack := stacks[index]
		var used := mini(stack.count, remaining.get(stack.id, 0))
		if used == 0:
			continue
		remaining[stack.id] -= used
		stack.count -= used
		if stack.count == 0:
			stacks.remove_at(index)
	return true
