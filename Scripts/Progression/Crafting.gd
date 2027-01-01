extends RefCounted

const BOOK = preload("res://Data/Recipes.tres")
const CELL: ItemData = preload("res://Data/Items/Loot/TokenPowerCell.tres")

static func check(bag: Inventory, output: ItemData) -> String:
	if not BOOK.recipes.has(output):
		return "Unknown recipe"
	if output == CELL and (bag.get_item_count(CELL) > 0 or powered()):
		return "Cell already built"
	var space: bool = bag.size() < bag.max_slots or (bag.is_stackable(output) and bag.find_stack(output) != null)
	var costs: Dictionary = BOOK.recipes[output]
	for item: ItemData in costs:
		var owned: int = bag.get_item_count(item)
		if owned < costs[item]:
			return "Missing ingredients"
		if owned == costs[item] or not bag.is_stackable(item):
			space = true
	return "" if space else "Inventory full"

static func powered() -> bool:
	return GameState.get_object_state("GreenGrove", "south_gate").get("powered", false)

static func craft(bag: Inventory, output: ItemData) -> bool:
	if not check(bag, output).is_empty():
		return false
	var costs: Dictionary = BOOK.recipes[output]
	for item: ItemData in costs:
		var remaining: int = costs[item]
		while remaining > 0:
			var stack: ItemData = bag.find_stack(item)
			var used: int = mini(stack.quantity, remaining)
			bag.remove_item(stack, used)
			remaining -= used
	return bag.add_item(output)
