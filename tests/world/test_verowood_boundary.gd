extends GutTest


func test_every_step_off_verowood_hits_the_solid_tree_row() -> void:
	# Inspect authored cells before the forest replacer converts them into trees.
	var wood: Node = (load("res://Scenes/VeroWood.tscn") as PackedScene).instantiate()
	var ground: GridMap = wood.get_node("FloorMap") as GridMap
	var trees: GridMap = wood.get_node("WallMap") as GridMap
	var gaps: Array[Vector3i] = []
	for cell: Vector3i in ground.get_used_cells():
		for direction: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			var neighbor: Vector3i = cell + direction
			if ground.get_cell_item(neighbor) == GridMap.INVALID_CELL_ITEM and trees.get_cell_item(neighbor) != 0:
				gaps.append(neighbor)
	wood.free()
	assert_true(gaps.is_empty(), "Missing boundary trees at %s" % [gaps])
