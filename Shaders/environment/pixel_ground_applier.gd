class_name PixelGroundApplier
extends Node
## Drop-in: swaps ground materials to the pixel-art presets at runtime, without editing the
## MeshLibrary or the level scene's GridMap data.
##
## The live overworld maps (GreenGrove, VeroWood, StoneTrail...) paint their FloorMap with
## resources/mesh_library/knature_mesh_library.tres, whose materials are embedded sub-resources
## named "grass", "dirt", "dirtDark", "water". forest_mesh_tiles.tres uses Materials/M_Grass*.tres.
## material_map matches a surface material by resource_path first, then by resource_name.
##
## The GridMap's MeshLibrary is duplicated (meshes duplicated too), so the shared .tres on disk
## and other maps using it are untouched.

## GridMaps whose MeshLibrary surfaces get swapped. Empty = use %FloorMap of the owner scene.
@export var grid_maps: Array[GridMap] = []
## Optional Node3D roots (e.g. WoodPaths) whose MeshInstance3D surfaces get surface overrides.
@export var mesh_roots: Array[Node3D] = []
## Key = original material resource_path (res://Materials/M_GrassGreen.tres) or resource_name ("dirt").
@export var material_map: Dictionary[String, Material] = {}
## Per-level additions / replacements merged over material_map (e.g. "grass" -> PG_KGrassWorn for
## a marsh), so a level can restyle one surface without copying the whole map.
@export var surface_overrides: Dictionary[String, Material] = {}
## Turn off to compare against the original look without removing the node.
@export var enabled: bool = true


func _ready() -> void:
	if not surface_overrides.is_empty():
		material_map = material_map.duplicate()
		material_map.merge(surface_overrides, true)
	if not enabled or material_map.is_empty():
		return
	var maps: Array[GridMap] = grid_maps.duplicate()
	if maps.is_empty():
		var floor_map: GridMap = get_node_or_null("%FloorMap") as GridMap
		if floor_map != null:
			maps.append(floor_map)
	for grid_map: GridMap in maps:
		if grid_map != null:
			apply_to_grid_map(grid_map)
	for root: Node3D in mesh_roots:
		if root != null:
			apply_to_mesh_tree(root)


## Replaces grid_map.mesh_library with a copy whose matching surfaces use the presets.
func apply_to_grid_map(grid_map: GridMap) -> int:
	var source: MeshLibrary = grid_map.mesh_library
	if source == null:
		return 0
	var lib: MeshLibrary = source.duplicate(false) as MeshLibrary
	var swapped: int = 0
	for item_id: int in lib.get_item_list():
		var mesh: Mesh = lib.get_item_mesh(item_id)
		if mesh == null:
			continue
		var copy: Mesh = mesh.duplicate(false) as Mesh
		var count: int = _swap_mesh_surfaces(copy)
		if count > 0:
			lib.set_item_mesh(item_id, copy)
			swapped += count
	grid_map.mesh_library = lib
	return swapped


## Sets surface override materials on every MeshInstance3D under root whose material matches.
func apply_to_mesh_tree(root: Node3D) -> int:
	var swapped: int = 0
	var instances: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		instances.append(root)
	for node: Node in instances:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null:
			continue
		for surface: int in mi.mesh.get_surface_count():
			var preset: Material = lookup(mi.get_active_material(surface))
			if preset != null:
				mi.set_surface_override_material(surface, preset)
				swapped += 1
	return swapped


## Returns the preset for an original material, or null when it should be left alone.
func lookup(original: Material) -> Material:
	if original == null:
		return null
	if not original.resource_path.is_empty() and material_map.has(original.resource_path):
		return material_map[original.resource_path]
	if not original.resource_name.is_empty() and material_map.has(original.resource_name):
		return material_map[original.resource_name]
	return null


func _swap_mesh_surfaces(mesh: Mesh) -> int:
	var primitive: PrimitiveMesh = mesh as PrimitiveMesh
	if primitive != null:
		# PlaneMesh etc. (forest_mesh_tiles.tres): single surface, material property.
		var preset_p: Material = lookup(primitive.material)
		if preset_p == null:
			return 0
		primitive.material = preset_p
		return 1
	var array_mesh: ArrayMesh = mesh as ArrayMesh
	if array_mesh == null:
		return 0
	var swapped: int = 0
	for surface: int in array_mesh.get_surface_count():
		var preset: Material = lookup(array_mesh.surface_get_material(surface))
		if preset != null:
			array_mesh.surface_set_material(surface, preset)
			swapped += 1
	return swapped
