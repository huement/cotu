extends GutTest

const FOREST: GDScript = preload("res://Scripts/Dungeon/ForestGenerator.gd")
const SCENE: PackedScene = preload("res://Scenes/Evershaw.tscn")
var previous: Dictionary

func before_each() -> void:
	previous = GameState.environment_states
	GameState.environment_states = {}

func after_each() -> void:
	GameState.environment_states = previous

func test_crossings_match_and_departed_sections_are_removed() -> void:
	var forest: FOREST = SCENE.instantiate() as FOREST
	add_child_autofree(forest)
	forest._stream(Vector2i(-4, 4))
	assert_eq(forest.sections.size(), 4)
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.DOWN]:
		var openings: int = 0
		for offset: int in range(-6, 7):
			var cell: Vector2i = direction * 6 + Vector2i(direction.y, direction.x) * offset
			var neighbor: Vector2i = cell + direction
			var a: int = forest.walls.get_cell_item(Vector3i(cell.x, 0, cell.y))
			var b: int = forest.walls.get_cell_item(Vector3i(neighbor.x, 0, neighbor.y))
			assert_eq(a, b)
			if a == -1:
				openings += 1
		assert_eq(openings, 1)
	forest._stream(Vector2i(-17, 0))
	assert_false(forest.layouts.has(Vector2i.ZERO))
	assert_eq(forest.ground.get_cell_item(Vector3i.ZERO), -1)
	assert_eq(forest.walls.get_cell_item(Vector3i(6, 0, 6)), -1)

func test_totem_is_single_use_across_save_round_trip() -> void:
	var forest: FOREST = SCENE.instantiate() as FOREST
	add_child(forest)
	var relic: DungeonInteractable = forest.find_child("Charm", true, false).get_parent() as DungeonInteractable
	relic.interact(null)
	relic.interact(null)
	assert_eq(forest._state().count, 1)
	var save: SaveGame = SaveGame.new()
	save.environment_states = GameState.environment_states.duplicate(true)
	var path: String = "user://gut_evershaw_round_trip.tres"
	assert_eq(ResourceSaver.save(save, path), OK)
	var loaded: SaveGame = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as SaveGame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	forest.free()
	GameState.environment_states = loaded.environment_states
	forest = SCENE.instantiate() as FOREST
	add_child_autofree(forest)
	assert_eq(forest._state().count, 1)
	assert_null(forest.find_child("Charm", true, false))
	forest._save("count", 4)
	forest._stream(Vector2i(13, 0))
	assert_eq(forest.layouts[Vector2i.RIGHT].kind, "shrine")

func test_hut_grass_covers_trail_verges_but_skips_water() -> void:
	var hut: FOREST = load("res://Scenes/WitchHut.tscn").instantiate() as FOREST
	add_child_autofree(hut)
	var grass: Node = hut.get_node("GrassScatter")
	var transforms: Array[Transform3D] = grass.compute_pixel_placements()["transforms"]
	var covered: Dictionary = {}
	var wet: int = 0
	var narrowest: float = 1.0
	for placement: Transform3D in transforms:
		var pos: Vector3 = placement.origin
		var cell: Vector3i = hut.ground.local_to_map(pos)
		covered[cell] = true
		var item: int = hut.ground.get_cell_item(cell)
		if item == 28:
			wet += 1
		elif item == 13:
			var offset: Vector3 = hut.ground.get_cell_item_basis(cell).inverse() * (pos - hut.ground.map_to_local(cell))
			narrowest = minf(narrowest, absf(offset.x))
	assert_eq(wet, 0)
	assert_gt(narrowest, 0.5)
	assert_eq(covered.size(), hut.ground.get_used_cells().size() - 27)
