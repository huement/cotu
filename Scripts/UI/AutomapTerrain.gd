extends RefCounted
## Build the atlas only when the map opens. No dynamic actors count toward coverage.
const WALK: Array[String] = ["floor", "path"]
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var revealed: Dictionary[Vector2i, String] = {}
var percent: int = 0
var bounds: Rect2i


func survey(manager: MapManager, start: Vector2i, visited: Array[Vector2i]) -> void:
	revealed.clear()
	bounds = Rect2i(start, Vector2i.ONE)
	var cells: Dictionary[Vector2i, String] = {}
	var nav: GridMap = manager.get_nav_grid()
	if nav != null:
		for tile: Vector3i in nav.get_used_cells():
			if tile.y == 0:
				cells[Vector2i(tile.x, tile.z)] = manager.map_surface(tile)
	# Modular dungeons have an empty FloorMap. Their corridors have nav blockers
	# and rooms have static colliders. Bound the search so a gap cannot flood space.
	var modular: bool = cells.is_empty()
	var limits: Rect2i = bounds
	if modular and manager.dungeon_grid != null:
		for wall: Vector3i in manager.dungeon_grid.get_used_cells():
			var pos: Vector3i = manager.grid_cell_to_nav_cell(manager.dungeon_grid, wall)
			limits = limits.expand(Vector2i(pos.x, pos.z))
		limits = limits.grow(16)
	var pending: Array[Vector2i] = [start]
	var accessible: Dictionary[Vector2i, bool] = {start: true}
	cells[start] = "floor"
	var i: int = 0
	while i < pending.size():
		var here: Vector2i = pending[i]
		i += 1
		for offset: Vector2i in DIRECTIONS:
			var next: Vector2i = here + offset
			if accessible.has(next):
				continue
			if modular and limits.has_point(next) and not cells.has(next):
				var tile: Vector3i = Vector3i(next.x, 0, next.y)
				var surface: String = manager.map_surface(tile)
				if surface in WALK and not manager.static_obstacle_reason(tile).is_empty():
					surface = "wall"
				cells[next] = surface
			if cells.get(next, "") in WALK:
				accessible[next] = true
				pending.append(next)
	var seen: int = 0
	for cell: Vector2i in visited:
		var surface: String = cells.get(cell, "")
		if accessible.has(cell):
			seen += 1
		elif surface.is_empty() or surface in WALK:
			surface = manager.map_surface(Vector3i(cell.x, 0, cell.y))
			if surface in WALK:
				continue
		revealed[cell] = surface
		bounds = bounds.expand(cell)
	percent = floori(100.0 * seen / accessible.size())
