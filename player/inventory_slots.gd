extends RefCounted

const GRID_SIZE := Vector2i(6, 5)
const STACK_LIMIT := 50
const ITEMS := {
	"timber": {"name": "Timber", "color": Color("#e5b588"), "size": Vector2i(3, 1)},
	"iron": {"name": "Iron ore", "color": Color("#b8cadb"), "size": Vector2i(2, 2)},
	"crystal": {"name": "Sky crystal", "color": Color("#97e5cf"), "size": Vector2i(1, 2)},
}

# Store one record per stack. Its footprint determines every occupied cell.
var stacks: Array[Dictionary] = []


func footprint(id: String, rotated: bool) -> Vector2i:
	var size: Vector2i = ITEMS[id].size
	return Vector2i(size.y, size.x) if rotated else size


func stack_at(cell: Vector2i) -> int:
	for index in stacks.size():
		var stack := stacks[index]
		if Rect2i(stack.cell, footprint(stack.id, stack.rotated)).has_point(cell):
			return index
	return -1


func fits(id: String, cell: Vector2i, rotated: bool, ignore := -1) -> bool:
	var area := Rect2i(cell, footprint(id, rotated))
	if not Rect2i(Vector2i.ZERO, GRID_SIZE).encloses(area):
		return false
	for index in stacks.size():
		var stack := stacks[index]
		if index != ignore and area.intersects(Rect2i(stack.cell, footprint(stack.id, stack.rotated))):
			return false
	return true


## Returns the accepted quantity, leaving any remainder with the caller.
func add(id: String, quantity: int) -> int:
	if not ITEMS.has(id) or quantity <= 0:
		return 0
	var remaining := quantity
	for stack in stacks:
		if stack.id == id:
			var accepted := mini(remaining, STACK_LIMIT - int(stack.count))
			stack.count += accepted
			remaining -= accepted
	for y in GRID_SIZE.y:
		for x in GRID_SIZE.x:
			if remaining == 0:
				return quantity
			var cell := Vector2i(x, y)
			for rotated in [false, true]:
				if fits(id, cell, rotated):
					var accepted := mini(remaining, STACK_LIMIT)
					stacks.append({"id": id, "count": accepted, "cell": cell, "rotated": rotated})
					remaining -= accepted
					break
	return quantity - remaining


func can_place(source: int, cell: Vector2i, rotated: bool, quantity: int) -> bool:
	if not Rect2i(Vector2i.ZERO, GRID_SIZE).has_point(cell):
		return false
	var stack := stacks[source]
	var target := stack_at(cell)
	if target != -1 and target != source and stacks[target].id == stack.id:
		return stacks[target].count < STACK_LIMIT
	return fits(stack.id, cell, rotated, source if quantity == stack.count else -1)


func place(source: int, cell: Vector2i, rotated: bool, quantity: int) -> bool:
	var stack := stacks[source]
	if quantity <= 0 or quantity > stack.count or not can_place(source, cell, rotated, quantity):
		return false
	var target := stack_at(cell)
	if target != -1 and target != source and stacks[target].id == stack.id:
		var moved := mini(quantity, STACK_LIMIT - int(stacks[target].count))
		stacks[target].count += moved
		stack.count -= moved
		if stack.count == 0:
			stacks.remove_at(source)
	elif quantity == stack.count:
		stack.cell = cell
		stack.rotated = rotated
	else:
		stack.count -= quantity
		stacks.append({"id": stack.id, "count": quantity, "cell": cell, "rotated": rotated})
	return true
