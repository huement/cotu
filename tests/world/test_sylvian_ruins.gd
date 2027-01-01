extends GutTest


func test_boundary_is_enclosed() -> void:
	var town: Node = (load("res://Scenes/SylvianRuins.tscn") as PackedScene).instantiate()
	var ground: GridMap = town.get_node("FloorMap") as GridMap
	var trees: GridMap = town.get_node("WallMap") as GridMap
	var gaps: Array[Vector3i] = []
	for cell: Vector3i in ground.get_used_cells():
		for direction: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			if ground.get_cell_item(cell + direction) == GridMap.INVALID_CELL_ITEM and trees.get_cell_item(cell) != 0:
				gaps.append(cell)
	town.free()
	assert_true(gaps.is_empty(), "Missing boundary trees at %s" % [gaps])


func test_market_has_independent_stock_and_spell_books() -> void:
	var town: Node = (load("res://Scenes/SylvianRuins.tscn") as PackedScene).instantiate()
	var ids: Array[String] = []
	var has_book: bool = false
	for shop: String in ["Potions", "Remedies", "Gear", "Weapons", "Books"]:
		var machine: VendingMachine = town.get_node("Dispensers/" + shop) as VendingMachine
		assert_false(machine.object_id.is_empty())
		assert_false(ids.has(machine.object_id))
		ids.append(machine.object_id)
		assert_gt(machine.stock_entries.size(), 0)
		for slot: ShopStockEntry in machine.stock_entries:
			assert_not_null(slot.item)
			assert_ne(slot.stock, 0)
			assert_gt(slot.get_price(), 0)
			if shop == "Books" and slot.item == load("res://Data/Items/Loot/LrnSpellBook.tres"):
				has_book = true
	town.free()
	assert_true(has_book)
