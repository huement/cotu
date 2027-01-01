extends Node3D

const RIME: Shader = preload("res://Shaders/environment/GloomRime.gdshader")

func _enter_tree() -> void:
	# Keep the original tile IDs, shapes and transforms for navigation and ambushes.
	_dress($FloorMap as GridMap, false)
	_dress($WallMap3 as GridMap, true)


func _dress(grid: GridMap, cliff: bool) -> void:
	var library: MeshLibrary = grid.mesh_library.duplicate() as MeshLibrary
	for id: int in library.get_item_list():
		if not cliff and id in [1, 2]:
			continue
		var mesh: Mesh = library.get_item_mesh(id).duplicate() as Mesh
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = RIME
		material.set_shader_parameter("cliff", cliff)
		var snow: float = 0.04
		if cliff:
			snow = -0.13
		elif id == 4:
			snow = 0.19
		elif id == 8 or id >= 9:
			snow = -0.1
		material.set_shader_parameter("snow", snow)
		for surface: int in mesh.get_surface_count():
			mesh.surface_set_material(surface, material)
		library.set_item_mesh(id, mesh)
	grid.mesh_library = library


func _ready() -> void:
	var manager: MapManager = get_parent() as MapManager
	if manager == null:
		return
	# Thin diagonal rock colliders leave gaps between the two-metre player cells.
	var cliffs: GridMap = $WallMap3 as GridMap
	for cell: Vector3i in cliffs.get_used_cells():
		var item: int = cliffs.get_cell_item(cell)
		if cliffs.mesh_library.get_item_name(item).begins_with("cliff_"):
			manager.register_blocked_grid_cell(cliffs, cell)
	var ground: GridMap = $FloorMap as GridMap
	for cell: Vector3i in ground.get_used_cells():
		for step: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			var neighbor: Vector3i = cell + step
			if ground.get_cell_item(neighbor) == GridMap.INVALID_CELL_ITEM:
				manager.register_blocked_tile(neighbor)
