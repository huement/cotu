extends GutTest


func test_river_maze_has_a_64_step_solution_through_the_crest_lock() -> void:
	var hollow: Node = (load("res://Scenes/CastleHollow.tscn") as PackedScene).instantiate()
	var maze: GridMap = hollow.get_node("RiverMaze") as GridMap
	var entry: Vector3i = maze.local_to_map((hollow.get_node("RoseDoor") as Node3D).position)
	var crest: Vector3i = maze.local_to_map((hollow.get_node("CrestDoor") as Node3D).position)
	var stone: Vector3i = maze.local_to_map((hollow.get_node("SumStone") as Node3D).position)
	assert_eq(_distance(maze, entry, [stone, crest]), -1)
	assert_eq(_distance(maze, entry, [stone]), 64)
	hollow.free()


func _distance(maze: GridMap, entry: Vector3i, blocked: Array[Vector3i]) -> int:
	var queue: Array[Vector3i] = [entry]
	var distance: Dictionary = {entry: 0}
	while not queue.is_empty():
		var cell: Vector3i = queue.pop_front()
		if cell == Vector3i(31, 0, 32):
			return int(distance[cell])
		for direction: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			var step: Vector3i = cell + direction
			if not Rect2i(25, 32, 15, 17).has_point(Vector2i(step.x, step.z)) or step in blocked or distance.has(step):
				continue
			if maze.get_cell_item(step) == GridMap.INVALID_CELL_ITEM:
				distance[step] = int(distance[cell]) + 1
				queue.append(step)
	return -1
