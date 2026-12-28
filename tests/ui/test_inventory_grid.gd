extends GutTest
## Inventory stacks of at most 99, and the square slots that show them.

const GRID_SCENE: PackedScene = preload("res://Scenes/UI/CharacterInventoryGrid.tscn")

var _inventory: Inventory


func before_each() -> void:
	_inventory = Inventory.new()


func _potion(id: String = "pot_test") -> ItemData:
	var item: ItemData = ItemData.new()
	item.item_id = id
	item.item_name = id
	item.item_type = ItemData.ItemType.POTION
	item.is_consumable = true
	return item


func _sword() -> ItemData:
	var item: ItemData = ItemData.new()
	item.item_id = "sword_test"
	item.item_name = "Sword"
	item.item_type = ItemData.ItemType.WEAPON
	item.equipment_slot = ItemData.EquipmentSlot.RIGHT_HAND
	return item


func _quantities() -> Array[int]:
	var result: Array[int] = []
	for item: ItemData in _inventory.get_items():
		result.append(item.quantity)
	return result


func test_more_than_99_starts_a_new_stack() -> void:
	assert_true(_inventory.add_item(_potion(), 90))
	assert_true(_inventory.add_item(_potion(), 20))
	assert_eq(_quantities(), [99, 11] as Array[int])
	assert_true(_inventory.add_item(_potion(), 200))
	assert_eq(_quantities(), [99, 99, 99, 13] as Array[int])
	assert_eq(_inventory.get_item_count("pot_test"), 310)


func test_full_pack_takes_all_or_nothing() -> void:
	_inventory.max_slots = 1
	assert_true(_inventory.add_item(_potion(), 95))
	assert_false(_inventory.add_item(_potion(), 5))
	assert_engine_error("Inventory full")
	assert_eq(_quantities(), [95] as Array[int])
	assert_true(_inventory.add_item(_potion(), 4), "tops up the open stack without a free slot")


func test_old_saves_are_split_without_losing_items() -> void:
	var big: ItemData = _potion()
	big.quantity = 250
	_inventory.max_slots = 2
	_inventory._items = [big, _potion()] as Array[ItemData]
	_inventory.normalize_stacks()
	assert_eq(_quantities(), [99, 99, 53] as Array[int])
	_inventory.normalize_stacks()
	assert_eq(_quantities(), [99, 99, 53] as Array[int], "a second pass changes nothing")


func _grid() -> CharacterInventoryGrid:
	var grid: CharacterInventoryGrid = GRID_SCENE.instantiate() as CharacterInventoryGrid
	grid.size = Vector2(700, 300)
	add_child_autofree(grid)
	grid.display_inventory(_inventory)
	return grid


func test_each_stack_has_its_own_slot_and_badge() -> void:
	_inventory.add_item(_potion(), 120)
	_inventory.add_item(_potion("other"), 1)
	_inventory.add_item(_sword(), 1)
	_inventory.add_item(_sword(), 1)
	var grid: CharacterInventoryGrid = _grid()
	var badges: Array[String] = []
	for i: int in 4:
		var label: Label = grid.grid_container.get_child(i).get_node_or_null("AmountBadge/Amount") as Label
		badges.append(label.text if label != null else "")
	assert_eq(badges, ["99", "21", "", "2"] as Array[String])


func test_slots_are_square_and_the_badge_stays_inside() -> void:
	_inventory.add_item(_potion(), 99)
	var grid: CharacterInventoryGrid = _grid()
	await wait_physics_frames(3)
	var slot: InventorySlot = grid.grid_container.get_child(0) as InventorySlot
	assert_eq(slot.size.x, slot.size.y)
	var badge: Control = slot.get_node("AmountBadge") as Control
	var inside: Rect2 = Rect2(Vector2.ZERO, slot.size).grow(-InventorySlot.BORDER_WIDTH)
	assert_true(inside.encloses(badge.get_rect()))
	assert_eq(badge.get_rect().end, inside.end, "badge sits on the slot's right and bottom border")
	assert_lte(grid.grid_container.size.x, grid.scroll_container.size.x)


func test_full_pack_fits_the_sheet_without_scrolling() -> void:
	var side: float = CharacterInventoryGrid.slot_side(Vector2(690, 230), 48, 12, 4)
	assert_lte(side * 4.0 + 12.0, 230.0)
	var tall: float = CharacterInventoryGrid.slot_side(Vector2(690, 230), 120, 12, 4)
	assert_lte(tall * 12.0 + 44.0, 680.0, "leaves room for the scroll bar")
